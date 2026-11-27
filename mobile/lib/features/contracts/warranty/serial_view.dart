import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../../core/ui/pickers.dart';
import '../boq/boq_data.dart';
import '../contract_data.dart' show ContractScope;
import 'serial_sheets.dart';
import 'warranty_data.dart';
import 'warranty_forms.dart';
import 'warranty_logic.dart';
import 'wty_widgets.dart';

const _serPerm = 'co.warranty.serials.manage';

/// Tab con "Quản lý Serial": mỗi serial một dòng (máy + linh kiện), BH riêng hoặc kế thừa thiết bị,
/// gắn máy cha. Chạm = sửa; ấn giữ = sao chép / xem linh kiện / thay thế / xóa.
class SerialView extends ConsumerStatefulWidget {
  const SerialView({super.key, required this.scope, required this.equipment, required this.deliveries});
  final ContractScope scope;
  final List<Json> equipment, deliveries;

  @override
  ConsumerState<SerialView> createState() => _SerialViewState();
}

class _SerialViewState extends ConsumerState<SerialView> {
  final _search = TextEditingController();
  String _delivery = '', _eq = '';
  bool _selecting = false;
  final _selected = <String>{};

  ContractScope get s => widget.scope;
  bool get _canManage => s.canManage(_serPerm);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<bool> _run(Future<void> Function(Api api) fn) async {
    try {
      await fn(ref.read(apiProvider));
      reloadEquipment(ref, s.id);
      return true;
    } catch (e) {
      if (mounted) showApiError(context, e);
      return false;
    }
  }

  Future<void> _edit(Json row, List<Json> all) async {
    final v = await showRecordSheet<Json>(
      context,
      title: 'Sửa serial',
      builder: (_) => SerialEditForm(row: row, all: all),
    );
    if (v == null) return;
    await _run((api) => api.put<dynamic>('/serials/${row['id']}', data: v));
  }

  Future<void> _replace(Json row) async {
    final v = await showRecordSheet<Json>(
      context,
      title: 'Thay thế serial sau bảo hành',
      builder: (_) => ReplaceSerialForm(serial: row),
    );
    if (v == null) return;
    await _run((api) => api.post<dynamic>('/serials/${row['id']}/replace', data: v));
  }

  Future<void> _delete(Json row) async {
    if (!await confirm(context, 'Xóa serial "${row['serial_no']}"?\n(Linh kiện gắn trong máy này cũng bị xóa theo.)', ok: 'Xóa', danger: true)) {
      return;
    }
    await _run((api) => api.delete<dynamic>('/serials/${row['id']}'));
  }

  Future<void> _addComponent(List<Json> all) async {
    final forms = await showRecordSheet<List<Json>>(
      context,
      title: 'Thêm linh kiện',
      builder: (_) => ComponentForm(equipmentNames: {for (final e in widget.equipment) '${e['name']}'}.toList(), serials: all),
    );
    if (forms == null || !mounted) return;
    final api = ref.read(apiProvider);
    if (!await confirmMissingImport(context, api, [for (final f in forms) '${f['serial_no']}'])) return;
    final ok = await _run((api) => api.post<dynamic>('/contracts/${s.id}/serials/import', data: forms));
    if (ok && forms.length > 1 && mounted) showOk(context, 'Đã thêm ${forms.length} linh kiện.');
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
    if (await _run((api) => api.put<dynamic>('/serials/bulk-warranty', data: {'ids': _selected.toList(), ...v}))) _endSelect();
  }

  Future<void> _bulkDelete() async {
    if (!await confirm(context, 'Xóa ${_selected.length} serial đã chọn?', ok: 'Xóa', danger: true)) return;
    if (await _run((api) => api.post<dynamic>('/serials/bulk-delete', data: {'ids': _selected.toList()}))) _endSelect();
  }

  void _endSelect() => setState(() {
    _selected.clear();
    _selecting = false;
  });

  void _toggle(String id) => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id));

  @override
  Widget build(BuildContext context) {
    final all = flattenSerials(widget.equipment);
    final snById = {for (final x in all) '${x['id']}': '${x['serial_no']}'};
    final batch = {for (final d in widget.deliveries) '${d['id']}': '${d['batch_name'] ?? ''}'.isEmpty ? '(chưa đặt tên)' : '${d['batch_name']}'};
    final kw = foldVi(_search.text.trim());
    final rows = all
        .where(
          (x) => (_eq.isEmpty || '${x['equipment_id']}' == _eq) && (_delivery.isEmpty || '${x['delivery_id']}' == _delivery) && serialMatches(x, kw),
        )
        .toList();
    final t = Theme.of(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _canManage && !_selecting
          ? FloatingActionButton.extended(onPressed: () => _addComponent(all), icon: const Icon(Icons.add), label: const Text('Linh kiện'))
          : null,
      bottomNavigationBar: _selecting
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    Expanded(child: Text('Đã chọn ${_selected.length}')),
                    if (_selected.isNotEmpty) ...[
                      FilledButton(onPressed: _bulkWarranty, child: const Text('Sửa BH')),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                        onPressed: _bulkDelete,
                        child: const Text('Xóa'),
                      ),
                    ],
                    IconButton(icon: const Icon(Icons.close), onPressed: _endSelect),
                  ],
                ),
              ),
            )
          : null,
      body: AdaptiveTable<Json>(
        rows: rows,
        onRefresh: () async => reloadEquipment(ref, s.id),
        header: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Tìm serial, thiết bị, hãng, model...', isDense: true),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: PickField(
                      label: 'Đợt giao',
                      items: [const PickItem('', 'Tất cả đợt giao'), for (final d in widget.deliveries) PickItem('${d['id']}', batch['${d['id']}']!)],
                      value: _delivery,
                      onChanged: (v) => setState(() => _delivery = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PickField(
                      label: 'Loại thiết bị',
                      items: [const PickItem('', 'Tất cả loại'), for (final e in widget.equipment) PickItem('${e['id']}', '${e['name']}')],
                      value: _eq,
                      onChanged: (v) => setState(() => _eq = v),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(child: Text('${rows.length} serial', style: t.textTheme.bodySmall)),
                  if (_canManage && !_selecting)
                    TextButton.icon(
                      onPressed: () => setState(() => _selecting = true),
                      icon: const Icon(Icons.checklist),
                      label: const Text('Chọn nhiều'),
                    ),
                ],
              ),
            ],
          ),
        ),
        titleLabel: 'Serial',
        title: (r) => '${r['serial_no']}',
        subtitle: (r) => [
          r['eqName'],
          batch['${r['delivery_id']}'],
          if (r['replaced_by_serial_id'] != null) '↳ thay bằng ${snById['${r['replaced_by_serial_id']}'] ?? '#${r['replaced_by_serial_id']}'}',
        ].where((x) => x != null).join(' · '),
        rowColor: (r) => _selecting && _selected.contains('${r['id']}')
            ? t.colorScheme.primaryContainer
            : inactiveSerialStatuses.contains(r['status'])
            ? t.colorScheme.surfaceContainerHighest
            : null,
        trailing: (r) =>
            _selecting ? Checkbox(value: _selected.contains('${r['id']}'), onChanged: (_) => _toggle('${r['id']}')) : WtyBadge(r['effTo']),
        onTap: (r) => _selecting ? _toggle('${r['id']}') : (_canManage ? _edit(r, all) : _components(r)),
        wrap: (r, child) => CopyMenu(
          title: '${r['serial_no']}',
          text: () => _copyText(r, snById),
          link: absLink(ref, '/qlda/${s.id}?tab=contract-warranty'),
          extra: [
            CopyMenuAction(Icons.memory, 'Xem linh kiện', () => _components(r)),
            if (_canManage && r['replaced_by_serial_id'] == null) CopyMenuAction(Icons.swap_horiz, 'Thay thế serial', () => _replace(r)),
            if (_canManage) CopyMenuAction(Icons.delete_outline, 'Xóa serial', () => _delete(r)),
          ],
          child: child,
        ),
        columns: [
          TableCol('Hãng / Model', (r) => Text([r['brand'], r['model']].where((x) => (x ?? '') != '').join(' / '))),
          TableCol(
            'Bảo hành',
            (r) => Text('${fmtDate(r['effFrom'])} → ${fmtDate(r['effTo'])}${r['warranty_to'] == null && r['effTo'] != null ? ' (theo TB)' : ''}'),
          ),
          TableCol('Tình trạng', (r) => Text('${r['status'] ?? 'Đang hoạt động'}')),
          TableCol(
            'Thuộc máy',
            (r) => Text(r['parent_serial_id'] == null ? '—' : (snById['${r['parent_serial_id']}'] ?? '#${r['parent_serial_id']}')),
          ),
          TableCol(
            'Thay bằng',
            (r) =>
                Text(r['replaced_by_serial_id'] == null ? '—' : '↳ ${snById['${r['replaced_by_serial_id']}'] ?? '#${r['replaced_by_serial_id']}'}'),
            inCard: false,
          ),
        ],
      ),
    );
  }

  void _components(Json r) => showRecordSheet<void>(
    context,
    title: '🖥 ${r['serial_no']}',
    builder: (_) => SerialComponentsView(serialId: '${r['id']}', itemName: '${r['eqName'] ?? ''}'),
  );

  String _copyText(Json r, Map<String, String> snById) => [
    '🔢 Serial: ${r['serial_no']}',
    'Thiết bị: ${r['eqName'] ?? ''}${(r['model'] ?? '') != '' ? ' (${r['model']})' : ''}',
    'HĐ: ${s.contractNo}',
    'BH: ${fmtDate(r['effFrom'])} → ${fmtDate(r['effTo'])} (${warrantyStatus(r['effTo']).label})',
    'Tình trạng: ${r['status'] ?? 'Đang hoạt động'}',
    if (r['parent_serial_id'] != null) 'Thuộc máy: ${snById['${r['parent_serial_id']}'] ?? ''}',
  ].join('\n');
}
