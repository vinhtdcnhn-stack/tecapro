import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../home/widgets/stat_card.dart';
import 'cin_data.dart';
import 'supplier_warranty_forms.dart';

final supplierWarrantiesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, inId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contract-ins/$inId/supplier-warranty', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

final warrantyClaimsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, inId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contract-ins/$inId/warranty-claims', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Tab "Bảo hành NCC" HĐ nhập — bản app của `ContractInSupplierWarrantyTab`: claim bảo hành gửi
/// NCC + bảo hành theo chủng loại hàng (khởi tạo từ nhận hàng, thêm tay, nhập nhanh ngày cho nhiều
/// dòng, bật/tắt bảo lãnh BH). Ghi: chủ HĐ nhập.
class SupplierWarrantyTab extends ConsumerStatefulWidget {
  const SupplierWarrantyTab({super.key, required this.scope});
  final CinScope scope;
  @override
  ConsumerState<SupplierWarrantyTab> createState() => _SupplierWarrantyTabState();
}

class _SupplierWarrantyTabState extends ConsumerState<SupplierWarrantyTab> {
  bool _selecting = false, _initing = false;
  final _selected = <String>{};

  CinScope get s => widget.scope;
  bool get _can => s.canEdit;

  void _reload() {
    ref.invalidate(supplierWarrantiesProvider(s.id));
    ref.invalidate(warrantyClaimsProvider(s.id));
  }

  Future<void> _run(Future<void> Function(Api api) fn) async {
    try {
      await fn(ref.read(apiProvider));
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _init() async {
    if (!await confirm(context, 'Tự động tạo bảo hành từ tất cả chủng loại hàng đã nhận chưa có bảo hành?')) return;
    setState(() => _initing = true);
    try {
      final r = await ref.read(apiProvider).post<dynamic>('/contract-ins/${s.id}/supplier-warranty/init');
      final created = r is Map ? toNum(r['created']).toInt() : 0;
      _reload();
      if (mounted) {
        showOk(
          context,
          created == 0 ? '${r is Map ? r['message'] ?? '' : ''}'.ifEmpty('Tất cả hàng nhận đã có bảo hành') : 'Đã tạo $created dòng bảo hành',
        );
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _initing = false);
    }
  }

  Future<void> _warranty([Json? w]) async {
    final body = await showRecordSheet<Json>(
      context,
      title: w == null ? 'Thêm bảo hành thủ công' : 'Cập nhật bảo hành',
      builder: (_) => SupplierWarrantyForm(row: w),
    );
    if (body == null) return;
    await _run(
      (api) => w == null
          ? api.post<dynamic>('/contract-ins/${s.id}/supplier-warranty', data: body)
          : api.put<dynamic>('/supplier-warranty/${w['id']}', data: body),
    );
  }

  Future<void> _claim(List<Json> warranties, [Json? c]) async {
    final body = await showRecordSheet<Json>(
      context,
      title: c == null ? 'Thêm claim bảo hành' : 'Cập nhật claim bảo hành',
      builder: (_) => ClaimForm(claim: c, warranties: warranties),
    );
    if (body == null) return;
    await _run(
      (api) => c == null
          ? api.post<dynamic>('/contract-ins/${s.id}/warranty-claims', data: body)
          : api.put<dynamic>('/warranty-claims/${c['id']}', data: body),
    );
  }

  Future<void> _bulk() async {
    final v = await showRecordSheet<(String?, String?)>(
      context,
      title: 'Nhập nhanh bảo hành cho ${_selected.length} dòng',
      builder: (_) => BulkWarrantyForm(count: _selected.length),
    );
    if (v == null) return;
    await _run(
      (api) => api.post<dynamic>(
        '/contract-ins/${s.id}/supplier-warranty/bulk-update',
        data: {'ids': _selected.map(int.parse).toList(), 'warranty_start': v.$1, 'warranty_end': v.$2},
      ),
    );
    setState(() {
      _selected.clear();
      _selecting = false;
    });
  }

  void _serials(Json w) {
    final list = (w['serials'] as List?) ?? const [];
    showRecordSheet<void>(
      context,
      title: '${w['item_name']} · ${list.length} serial',
      builder: (_) => Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [for (final x in list) Chip(label: Text('${(x as Map)['serial_no']}'), visualDensity: VisualDensity.compact)],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final claimsV = ref.watch(warrantyClaimsProvider(s.id));
    return AsyncView<List<Json>>(
      value: ref.watch(supplierWarrantiesProvider(s.id)),
      onRetry: _reload,
      data: (ws) => _build(ws, claimsV.value ?? const <Json>[]),
    );
  }

  Widget _build(List<Json> ws, List<Json> claims) {
    final t = Theme.of(context);
    final muted = TextStyle(fontSize: 12, color: t.colorScheme.outline);
    final exp = [for (final w in ws) supplierWarrantyExpiry(w)];
    final expired = exp.where((e) => e?.label == 'Hết hạn').length;
    final active = exp.where((e) => e != null && e.label != 'Hết hạn').length;
    Widget head(String title, String sub, List<Widget> actions) => Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          Text(sub, style: muted),
          if (actions.isNotEmpty) Wrap(spacing: 8, children: actions),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      bottomNavigationBar: _selecting
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Expanded(child: Text('Đã chọn ${_selected.length}')),
                    if (_selected.isNotEmpty) FilledButton(onPressed: _bulk, child: Text('Nhập nhanh (${_selected.length})')),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(() {
                        _selected.clear();
                        _selecting = false;
                      }),
                    ),
                  ],
                ),
              ),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: () async => _reload(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 32),
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            if (ws.isNotEmpty)
              StatGrid(
                children: [
                  StatCard(label: 'Tổng chủng loại', value: '${ws.length}', color: const Color(0xFF3B82F6)),
                  StatCard(label: 'Còn hiệu lực', value: '$active', color: const Color(0xFF16A34A)),
                  StatCard(label: 'Hết hạn BH', value: '$expired', color: const Color(0xFFDC2626)),
                  StatCard(label: 'Claim BH', value: '${claims.length}', color: const Color(0xFFD97706)),
                ],
              ),
            head('Claim bảo hành với NCC', 'Theo dõi các yêu cầu bảo hành gửi đến nhà cung cấp', [
              if (_can) TextButton.icon(onPressed: () => _claim(ws), icon: const Icon(Icons.add), label: const Text('Thêm claim')),
            ]),
            if (claims.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Chưa có claim bảo hành nào.', style: muted),
              ),
            for (final (i, c) in claims.indexed)
              CopyMenu(
                title: '${c['title']}',
                text: () => [
                  '🛠 Claim BH: ${c['title']}',
                  if ('${c['claim_no'] ?? ''}'.isNotEmpty) 'Mã: ${c['claim_no']}',
                  if ('${c['warranty_item_name'] ?? ''}'.isNotEmpty) 'Hàng: ${c['warranty_item_name']}',
                  'Ngày báo: ${fmtDate(c['reported_date'])} · ${c['status'] ?? ''}',
                  'HĐ nhập: ${s.contractNo}',
                ].join('\n'),
                link: absLink(ref, s.link('warranty')),
                extra: [
                  if (_can)
                    CopyMenuAction(Icons.delete_outline, 'Xóa claim', () async {
                      if (!await confirm(context, 'Xóa claim "${c['title']}"?', ok: 'Xóa', danger: true)) return;
                      await _run((api) => api.delete<dynamic>('/warranty-claims/${c['id']}'));
                    }),
                ],
                child: Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: ListTile(
                    title: Text('${i + 1}. ${c['title']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      [
                        if ('${c['claim_no'] ?? ''}'.isNotEmpty) 'Mã: ${c['claim_no']}',
                        if ('${c['warranty_item_name'] ?? ''}'.isNotEmpty) '${c['warranty_item_name']}',
                        'Báo: ${fmtDate(c['reported_date'])}',
                        if (c['resolved_date'] != null) 'Giải quyết: ${fmtDate(c['resolved_date'])}',
                        if ('${c['note'] ?? ''}'.isNotEmpty) '${c['note']}',
                      ].join(' · '),
                    ),
                    trailing: CinPill('${c['status'] ?? ''}', claimStatusColor(c['status'])),
                    onTap: _can ? () => _claim(ws, c) : null,
                  ),
                ),
              ),
            head('Bảo hành theo chủng loại hàng', 'Thời hạn bảo hành NCC cho từng loại hàng đã nhận', [
              if (_can) ...[
                TextButton.icon(
                  onPressed: _initing ? null : _init,
                  icon: const Icon(Icons.auto_fix_high),
                  label: Text(_initing ? 'Đang tạo...' : 'Khởi tạo từ nhận hàng'),
                ),
                TextButton.icon(onPressed: _warranty, icon: const Icon(Icons.add), label: const Text('Thêm thủ công')),
                if (ws.isNotEmpty && !_selecting)
                  TextButton.icon(
                    onPressed: () => setState(() => _selecting = true),
                    icon: const Icon(Icons.checklist),
                    label: const Text('Chọn nhiều'),
                  ),
              ],
            ]),
            if (ws.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text('Chưa có dữ liệu bảo hành. Nhấn "Khởi tạo từ nhận hàng" để tự tạo từ danh sách đã nhận.', style: muted),
              ),
            for (final (i, w) in ws.indexed) _warrantyCard(i, w, exp[i], muted),
          ],
        ),
      ),
    );
  }

  Widget _warrantyCard(int i, Json w, ({String label, Color bg, Color fg})? ex, TextStyle muted) {
    final id = '${w['id']}';
    final serials = (w['serials'] as List?) ?? const [];
    final sel = _selected.contains(id);
    void toggle() => setState(() => sel ? _selected.remove(id) : _selected.add(id));
    Future<void> setGuarantee() =>
        _run((api) => api.put<dynamic>('/supplier-warranty/$id', data: warrantyPutBody(w, {'has_guarantee': w['has_guarantee'] != true})));
    return CopyMenu(
      title: '${w['item_name']}',
      text: () => [
        '🛡 Bảo hành NCC: ${w['item_name']}',
        if ('${w['warranty_period_text'] ?? ''}'.isNotEmpty) 'Thời hạn: ${w['warranty_period_text']}',
        'Từ ${fmtDate(w['warranty_start'])} đến ${fmtDate(w['warranty_end'])}${ex == null ? '' : ' (${ex.label})'}',
        'Bảo lãnh BH: ${w['has_guarantee'] == true ? 'Có' : 'Không'}',
        if (serials.isNotEmpty) '${serials.length} serial',
        'HĐ nhập: ${s.contractNo}',
      ].join('\n'),
      link: absLink(ref, s.link('warranty')),
      extra: [
        if (serials.isNotEmpty) CopyMenuAction(Icons.qr_code_2, 'Xem serial', () => _serials(w)),
        if (_can) ...[
          CopyMenuAction(Icons.verified_outlined, w['has_guarantee'] == true ? 'Bỏ bảo lãnh BH' : 'Đánh dấu có bảo lãnh BH', setGuarantee),
          CopyMenuAction(Icons.delete_outline, 'Xóa bảo hành', () async {
            if (!await confirm(context, 'Xóa bảo hành "${w['item_name']}"?', ok: 'Xóa', danger: true)) return;
            await _run((api) => api.delete<dynamic>('/supplier-warranty/$id'));
          }),
        ],
      ],
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 4),
        color: sel ? Theme.of(context).colorScheme.primaryContainer : null,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _selecting ? toggle : (_can ? () => _warranty(w) : () => _serials(w)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
            child: Row(
              children: [
                if (_selecting) Checkbox(value: sel, onChanged: (_) => toggle()),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('${i + 1}. ${w['item_name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          if (ex != null) CinPill(ex.label, (ex.bg, ex.fg)),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if ('${w['warranty_period_text'] ?? ''}'.isNotEmpty) '${w['warranty_period_text']}',
                          ?cinRange(w['warranty_start'], w['warranty_end']),
                          if (w['has_guarantee'] == true) 'Có bảo lãnh BH',
                        ].join(' · '),
                        style: muted,
                      ),
                      if ('${w['note'] ?? ''}'.isNotEmpty) Text('${w['note']}', style: muted),
                      if (serials.isNotEmpty)
                        Text(
                          '${serials.length} serial',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF1D4ED8), fontWeight: FontWeight.w600),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}
