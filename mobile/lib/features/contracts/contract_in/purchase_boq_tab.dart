import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../boq/boq_actions.dart' show editWarrantyDefault;
import '../boq/boq_data.dart' show bienBanProvider;
import '../boq/boq_logic.dart' show BienBan, addMonths, calcAmounts, normMonths, rowWarranty;
import 'cin_data.dart';
import 'purchase_boq_sheet.dart';
import 'supply_links_sheet.dart';

/// Các dòng bảng giá mua của HĐ nhập (đã sort theo sort_order; kèm `links` "Nhập cho").
final purchaseBoqProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, inId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contract-ins/$inId/boq', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Tab "Bảng giá mua" HĐ nhập — bản app của `ContractInBOQTab` (trừ nhập Excel):
/// tổng trước/sau VAT, tìm, mốc BH mặc định, thêm/chèn/sửa/xóa, đổi thứ tự, xóa nhiều dòng,
/// và ghép "Nhập cho" (chủ HĐ nhập hoặc PM của HĐ bán đang xem).
class PurchaseBoqTab extends ConsumerStatefulWidget {
  const PurchaseBoqTab({super.key, required this.scope});
  final CinScope scope;

  @override
  ConsumerState<PurchaseBoqTab> createState() => _PurchaseBoqTabState();
}

class _PurchaseBoqTabState extends ConsumerState<PurchaseBoqTab> {
  final _search = TextEditingController();
  bool _selecting = false;
  final _selected = <String>{};

  CinScope get s => widget.scope;
  String get _cur => s.currency;
  ({String? bbId, int? months}) get _wDefault => (bbId: s.item['boq_warranty_bb_id']?.toString(), months: normMonths(s.item['boq_warranty_months']));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _reload() {
    ref.invalidate(purchaseBoqProvider(s.id));
    ref.invalidate(contractInsProvider(s.parent.id)); // giá trị HĐ nhập = tổng bảng giá mua
  }

  Future<void> _edit(List<Json> rows, List<BienBan> bbs, {Json? row, String? afterId}) async {
    final ok = await showRecordSheet<bool>(
      context,
      title: row == null ? 'Thêm dòng bảng giá mua' : 'Sửa dòng bảng giá mua',
      builder: (_) => PurchaseBoqForm(scope: s, rows: rows, bbList: bbs, warrantyDefault: _wDefault, row: row, afterId: afterId),
    );
    if (ok == true) _reload();
  }

  Future<void> _links(Json row) async {
    final ok = await showRecordSheet<bool>(
      context,
      title: 'Nhập cho (hàng bán)',
      builder: (_) => SupplyLinksForm(scope: s, row: row),
    );
    if (ok == true) {
      ref.invalidate(purchaseBoqProvider(s.id));
      ref.invalidate(supplyTargetsProvider((s.id, s.parent.id)));
    }
  }

  Future<void> _move(List<Json> rows, Json row, int delta) async {
    final i = rows.indexOf(row), j = i + delta;
    if (i < 0 || j < 0 || j >= rows.length) return;
    final ids = [for (final r in rows) r['id']];
    final t = ids[i];
    ids[i] = ids[j];
    ids[j] = t;
    try {
      await ref.read(apiProvider).post<dynamic>('/contract-ins/${s.id}/boq/reorder', data: {'ids': ids});
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
    ref.invalidate(purchaseBoqProvider(s.id));
  }

  Future<void> _bulkDelete() async {
    if (!await confirm(context, 'Xóa ${_selected.length} dòng đã chọn?', ok: 'Xóa', danger: true)) return;
    try {
      await ref.read(apiProvider).post<dynamic>('/purchase-boq/bulk-delete', data: {'ids': _selected.map(int.parse).toList()});
      setState(() {
        _selected.clear();
        _selecting = false;
      });
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bbs = ref.watch(bienBanProvider(('in', s.id))).value ?? const <BienBan>[];
    return AsyncView<List<Json>>(value: ref.watch(purchaseBoqProvider(s.id)), onRetry: _reload, data: (rows) => _build(context, rows, bbs));
  }

  Widget _build(BuildContext context, List<Json> rows, List<BienBan> bbs) {
    final t = Theme.of(context);
    final showPrice = s.canSection('ci.pricing.unit_price');
    final bbById = {for (final b in bbs) b.id: b};
    final kw = foldVi(_search.text.trim());
    final no = {for (final (i, r) in rows.indexed) '${r['id']}': i + 1};
    final visible = rows.where((r) => kw.isEmpty || foldVi(r['item_name']).contains(kw)).toList();
    var before = 0.0, after = 0.0;
    for (final r in rows) {
      final a = calcAmounts(r['quantity'], r['unit_price'], r['vat_rate'], _cur);
      before += a.before;
      after += a.after;
    }
    String money(Object? v) => showPrice ? fmtMoney(v, currency: _cur) : '•••';
    String linksText(Json r) {
      final mine = (r['links'] as List? ?? const []).where((l) => '${(l as Map)['contract_out_id']}' == s.parent.id).toList();
      if (mine.isEmpty) return '— Chưa gán —';
      final q = mine.fold<double>(0, (a, l) => a + toNum((l as Map)['covered_qty']));
      return '${mine.length} đầu bán · phủ ${stripNum(q)}';
    }

    String wtyText(Json r) {
      final w = rowWarranty(r, _wDefault, bbById);
      return w.to.isNotEmpty ? '${fmtDate(w.from)} → ${fmtDate(w.to)}${w.usesDefault ? ' (mặc định)' : ''}' : '—';
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: s.canEdit && !_selecting
          ? FloatingActionButton.extended(
              heroTag: 'pboq-add',
              onPressed: () => _edit(rows, bbs),
              icon: const Icon(Icons.add),
              label: const Text('Thêm dòng'),
            )
          : null,
      bottomNavigationBar: _selecting
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Expanded(child: Text('Đã chọn ${_selected.length}')),
                    if (_selected.isNotEmpty)
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: t.colorScheme.error),
                        onPressed: _bulkDelete,
                        child: Text('Xóa ${_selected.length} dòng'),
                      ),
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
      body: AdaptiveTable<Json>(
        rows: visible,
        onRefresh: () async => _reload(),
        header: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Text(
                    '${rows.length} dòng · Trước VAT: ${money(before)} · Sau VAT: ${money(after)} $_cur',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              _warrantyBar(bbs),
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Tìm theo tên hàng hóa...', isDense: true),
              ),
              Row(
                children: [
                  Expanded(child: Text(kw.isEmpty ? '' : 'Hiển thị ${visible.length}/${rows.length} dòng', style: t.textTheme.bodySmall)),
                  if (s.canEdit && !_selecting && rows.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => setState(() => _selecting = true),
                      icon: const Icon(Icons.checklist),
                      label: const Text('Chọn nhiều'),
                    ),
                ],
              ),
              if (rows.isEmpty) const EmptyView(message: 'Chưa có dữ liệu bảng giá mua.'),
            ],
          ),
        ),
        titleLabel: 'Hàng hóa',
        titleFlex: 4,
        title: (r) => '${no['${r['id']}']}. ${'${r['item_name'] ?? ''}'.isEmpty ? '(trống)' : r['item_name']}',
        subtitle: (r) => '${stripNum(r['quantity'])} ${r['unit'] ?? ''} × ${money(r['unit_price'])}',
        trailing: (r) => _selecting
            ? Checkbox(value: _selected.contains('${r['id']}'), onChanged: (_) => _toggle('${r['id']}'))
            : Text(money(r['amount_after_vat']), style: const TextStyle(fontWeight: FontWeight.w700)),
        rowColor: (r) => _selecting && _selected.contains('${r['id']}') ? t.colorScheme.primaryContainer : null,
        onTap: (r) => _selecting
            ? _toggle('${r['id']}')
            : s.canEdit
            ? _edit(rows, bbs, row: r)
            : (s.canLinkSupply ? _links(r) : null),
        wrap: (r, child) => CopyMenu(
          title: '${r['item_name'] ?? ''}',
          text: () => [
            '📦 ${r['item_name'] ?? ''}',
            'SL: ${stripNum(r['quantity'])} ${r['unit'] ?? ''}',
            if (showPrice) 'Đơn giá: ${money(r['unit_price'])} $_cur · Sau VAT: ${money(r['amount_after_vat'])} $_cur',
            'BH: ${wtyText(r)}',
            'HĐ nhập: ${s.contractNo}',
          ].join('\n'),
          link: absLink(ref, s.link('pricing')),
          extra: [
            if (s.canLinkSupply) CopyMenuAction(Icons.call_merge, 'Nhập cho (hàng bán)', () => _links(r)),
            if (s.canEdit) ...[
              CopyMenuAction(Icons.playlist_add, 'Chèn dòng phía dưới', () => _edit(rows, bbs, afterId: '${r['id']}')),
              if (kw.isEmpty && rows.first != r) CopyMenuAction(Icons.arrow_upward, 'Chuyển lên', () => _move(rows, r, -1)),
              if (kw.isEmpty && rows.last != r) CopyMenuAction(Icons.arrow_downward, 'Chuyển xuống', () => _move(rows, r, 1)),
            ],
          ],
          child: child,
        ),
        columns: [
          TableCol('Trước VAT', (r) => Text(money(r['amount_before_vat'])), numeric: true, inCard: false),
          TableCol('VAT', (r) => Text('${stripNum(r['vat_rate'])}%'), numeric: true),
          TableCol('Bảo hành', (r) => Text(wtyText(r)), flex: 2),
          TableCol('Nhập cho', (r) => Text(linksText(r)), flex: 2),
        ],
      ),
    );
  }

  void _toggle(String id) => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id));

  Widget _warrantyBar(List<BienBan> bbs) {
    final d = _wDefault;
    final bb = bbs.where((b) => b.id == d.bbId).firstOrNull;
    final to = bb != null && bb.date.isNotEmpty && d.months != null ? addMonths(bb.date, d.months!) : '';
    final text = bb == null && d.months == null
        ? 'Chưa đặt'
        : '${bb?.name ?? '—'} · ${d.months ?? '—'} tháng${to.isNotEmpty ? ' → ${fmtDate(bb!.date)} – ${fmtDate(to)}' : ''}';
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: const Icon(Icons.verified_user_outlined),
      title: const Text('Mốc BH mặc định (biên bản HĐ nhập)'),
      subtitle: Text(text),
      trailing: s.canEdit ? const Icon(Icons.edit_outlined) : null,
      onTap: !s.canEdit
          ? null
          : () async {
              final ok = await editWarrantyDefault(context, ref, path: '/contract-ins/${s.id}/boq-warranty-default', bbList: bbs, value: d);
              if (ok == true) ref.invalidate(contractInsProvider(s.parent.id));
            },
    );
  }
}
