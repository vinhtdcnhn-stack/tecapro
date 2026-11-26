import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../home/widgets/stat_card.dart';
import '../boq/boq_data.dart';
import '../boq/boq_logic.dart' show BienBan, BoqKind, boqKind, normMonths;
import '../contract_data.dart' show ContractScope;
import 'equipment_sheet.dart';
import 'warranty_data.dart';
import 'warranty_forms.dart';
import 'warranty_logic.dart';
import 'wty_widgets.dart';

const _equipPerm = 'co.warranty.equipment.manage';

/// Tab con "Thiết bị bàn giao": thẻ theo ĐỢT GIAO HÀNG, trong đó là thiết bị CHA (thiết bị
/// linh kiện chỉ quản lý ở "Quản lý Serial"). Chạm thiết bị → sheet serial (thêm/quét/xóa).
class EquipmentView extends ConsumerStatefulWidget {
  const EquipmentView({super.key, required this.scope, required this.equipment, required this.deliveries});
  final ContractScope scope;
  final List<Json> equipment, deliveries;

  @override
  ConsumerState<EquipmentView> createState() => _EquipmentViewState();
}

class _EquipmentViewState extends ConsumerState<EquipmentView> {
  final _search = TextEditingController();
  final _selected = <String>{};
  String? _selectBatch; // đợt đang ở chế độ chọn nhiều

  ContractScope get s => widget.scope;
  bool get _canManage => s.canManage(_equipPerm);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function(Api api) fn, {String? ok}) async {
    try {
      await fn(ref.read(apiProvider));
      reloadEquipment(ref, s.id);
      if (ok != null && mounted) showOk(context, ok);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _batchForm([Json? batch]) async {
    final v = await showRecordSheet<Json>(
      context,
      title: batch == null ? 'Thêm đợt giao hàng' : 'Cập nhật đợt giao hàng',
      builder: (_) => BatchForm(batch: batch),
    );
    if (v == null) return;
    await _run(
      (api) =>
          batch == null ? api.post<dynamic>('/contracts/${s.id}/deliveries', data: v) : api.put<dynamic>('/out-deliveries/${batch['id']}', data: v),
    );
  }

  Future<void> _deleteBatch(Json d) async {
    final name = '${d['batch_name'] ?? ''}'.isEmpty ? '(chưa đặt tên)' : d['batch_name'];
    if (!await confirm(context, 'Xóa đợt giao "$name"? Toàn bộ thiết bị & serial của đợt sẽ bị xóa.', ok: 'Xóa', danger: true)) return;
    await _run((api) => api.delete<dynamic>('/out-deliveries/${d['id']}'));
  }

  Future<void> _bulkWarranty() async {
    final bbs = await ref.read(bienBanProvider(('out', s.id)).future);
    if (!mounted) return;
    final v = await showRecordSheet<Json>(
      context,
      title: 'Sửa bảo hành hàng loạt',
      builder: (_) => BulkWarrantyForm(count: _selected.length, bbList: bbs),
    );
    if (v == null) return;
    await _run((api) async {
      final r = await api.put<Map<String, dynamic>>('/equipment/bulk-warranty', data: {'ids': _selected.toList(), ...v});
      final skipped = (r['skipped_linked'] as num?)?.toInt() ?? 0;
      if (skipped > 0 && mounted) {
        showOk(context, '$skipped thiết bị lấy BH từ BẢNG GIÁ nên được bỏ qua — sửa ở tab Bảng giá hoặc sửa từng thiết bị.');
      }
    });
    setState(() {
      _selected.clear();
      _selectBatch = null;
    });
  }

  Future<void> _bulkDelete() async {
    if (!await confirm(
      context,
      'Xóa ${_selected.length} thiết bị đã chọn? Toàn bộ serial và liên kết bảo hành sẽ bị xóa.',
      ok: 'Xóa',
      danger: true,
    )) {
      return;
    }
    await _run((api) async {
      for (final id in _selected) {
        await api.delete<dynamic>('/equipment/$id');
      }
    });
    setState(() {
      _selected.clear();
      _selectBatch = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final main = widget.equipment.where((e) => !isComponentEquipment(e)).toList();
    final c = warrantyCounts(main);
    final kw = foldVi(_search.text.trim());
    return RefreshIndicator(
      onRefresh: () async => reloadEquipment(ref, s.id),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          StatGrid(
            children: [
              StatCard(label: 'Tổng thiết bị', value: '${main.length}', sub: 'loại thiết bị', color: Colors.blue),
              StatCard(label: 'Tổng serial', value: '${c.totalSerials}', sub: 'đã quản lý', color: Colors.green),
              StatCard(label: 'Sắp hết BH', value: '${c.expiring}', sub: '≤ 30 ngày', color: Colors.orange),
              StatCard(label: 'Hết bảo hành', value: '${c.expired}', sub: 'thiết bị', color: Colors.red),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Tìm tên, hãng, model, vị trí...', isDense: true),
                  ),
                ),
                if (_canManage) ...[
                  const SizedBox(width: 8),
                  FilledButton.tonalIcon(onPressed: _batchForm, icon: const Icon(Icons.add), label: const Text('Đợt giao')),
                ],
              ],
            ),
          ),
          if (widget.deliveries.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('Chưa có đợt giao hàng nào.', textAlign: TextAlign.center)),
            ),
          for (final (i, d) in widget.deliveries.indexed) _batchCard(d, main, kw, initiallyExpanded: i == 0),
        ],
      ),
    );
  }

  Widget _batchCard(Json d, List<Json> main, String kw, {required bool initiallyExpanded}) {
    final did = '${d['id']}';
    final all = main.where((e) => '${e['delivery_id']}' == did).toList();
    final rows = all.where((e) => equipmentMatches(e, kw)).toList();
    final selecting = _selectBatch == did;
    final name = '${d['batch_name'] ?? ''}'.isEmpty ? '(Chưa đặt tên)' : '${d['batch_name']}';
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        key: PageStorageKey('batch-$did'),
        initiallyExpanded: initiallyExpanded || kw.isNotEmpty,
        title: Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text([if (d['delivery_date'] != null) 'Giao ${fmtDate(d['delivery_date'])}', '${all.length} thiết bị'].join(' · ')),
        trailing: _canManage
            ? PopupMenuButton<String>(
                onSelected: (v) => switch (v) {
                  'add' => _openEquipForm(deliveryId: did),
                  'select' => setState(() {
                    _selectBatch = selecting ? null : did;
                    _selected.clear();
                  }),
                  'edit' => _batchForm(d),
                  _ => _deleteBatch(d),
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'add', child: Text('➕ Thêm thiết bị')),
                  PopupMenuItem(value: 'select', child: Text(selecting ? '✖ Thôi chọn nhiều' : '☑ Chọn nhiều')),
                  const PopupMenuItem(value: 'edit', child: Text('✏️ Sửa đợt')),
                  const PopupMenuItem(value: 'delete', child: Text('🗑 Xóa đợt')),
                ],
              )
            : null,
        children: [
          if (rows.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Chưa có thiết bị nào trong đợt này.')),
          for (final (i, e) in rows.indexed) _equipTile(e, i + 1, selecting),
          if (selecting && _selected.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(12),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton(onPressed: _bulkWarranty, child: Text('Sửa BH ${_selected.length} thiết bị')),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                    onPressed: _bulkDelete,
                    child: Text('Xóa ${_selected.length}'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _equipTile(Json e, int no, bool selecting) {
    final id = '${e['id']}';
    final serials = serialsOf(e);
    final t = Theme.of(context);
    final tile = ListTile(
      onTap: selecting
          ? () => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id))
          : () => openEquipmentSheet(context, s, id),
      leading: selecting
          ? Checkbox(
              value: _selected.contains(id),
              onChanged: (_) => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id)),
            )
          : CircleAvatar(radius: 13, child: Text('$no', style: const TextStyle(fontSize: 11))),
      title: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '${e['name']}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (e['boq_id'] != null)
              TextSpan(
                text: '  🔗 bảng giá',
                style: TextStyle(fontSize: 11, color: t.colorScheme.primary),
              ),
          ],
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              [e['brand'], e['model']].where((x) => (x ?? '') != '').join(' / '),
              'SL ${qtyText(e['quantity'])}',
              if (e['has_serial'] == true) '${serials.length} serial' else 'không serial',
              if ((e['location'] ?? '') != '') '📍 ${e['location']}',
            ].where((x) => x.isNotEmpty).join(' · '),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Flexible(child: Text('BH ${fmtDate(e['warranty_from'])} → ${fmtDate(e['warranty_to'])}  ', style: t.textTheme.bodySmall)),
              WtyBadge(e['warranty_to']),
            ],
          ),
        ],
      ),
    );
    return CopyMenu(
      title: '${e['name']}',
      text: () => [
        '📦 ${e['name']}${(e['model'] ?? '') != '' ? ' (${e['model']})' : ''}',
        'HĐ: ${s.contractNo}',
        'SL: ${qtyText(e['quantity'])}${(e['location'] ?? '') != '' ? ' · Vị trí: ${e['location']}' : ''}',
        'BH: ${fmtDate(e['warranty_from'])} → ${fmtDate(e['warranty_to'])} (${warrantyStatus(e['warranty_to']).label})',
        if (serials.isNotEmpty) 'Serial: ${serials.map((x) => x['serial_no']).join(', ')}',
      ].join('\n'),
      link: absLink(ref, '/qlda/${s.id}?tab=contract-warranty'),
      child: tile,
    );
  }

  Future<void> _openEquipForm({required String deliveryId}) => openEquipmentForm(context, ref, s, deliveryId: deliveryId);
}

/// Mở form thêm/sửa thiết bị (nạp dòng bảng giá + biên bản trước). Dùng ở thẻ đợt và sheet thiết bị.
Future<void> openEquipmentForm(BuildContext context, WidgetRef ref, ContractScope s, {String? deliveryId, Json? item}) async {
  final List<Json> rows;
  final List<BienBan> bbs;
  try {
    rows = await ref.read(boqRowsProvider(s.id).future);
    bbs = await ref.read(bienBanProvider(('out', s.id)).future);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return;
  }
  if (!context.mounted) return;
  final v = await showRecordSheet<Json>(
    context,
    title: item == null ? 'Thêm thiết bị bàn giao' : 'Cập nhật thiết bị',
    builder: (_) => EquipmentForm(
      item: item,
      leaves: rows.where((r) => boqKind(r) == BoqKind.leaf).toList(),
      bbList: bbs,
      defaults: (bbId: s.contract['boq_warranty_bb_id']?.toString(), months: normMonths(s.contract['boq_warranty_months'])),
      canWriteBoq: s.canManage('co.boq.manage'),
      boqLocked: s.contract['boq_locked'] == true,
    ),
  );
  if (v == null) return;
  try {
    final api = ref.read(apiProvider);
    if (item == null) {
      await api.post<dynamic>('/contracts/${s.id}/equipment', data: {...v, 'delivery_id': deliveryId});
    } else {
      await api.put<dynamic>('/equipment/${item['id']}', data: v);
    }
    reloadEquipment(ref, s.id);
    if (v['boq_id'] != null) ref.invalidate(boqRowsProvider(s.id));
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}
