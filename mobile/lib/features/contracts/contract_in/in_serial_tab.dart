import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../../core/ui/pickers.dart';
import '../warranty/serial_sheets.dart' show SerialComponentsView;
import '../warranty/warranty_logic.dart' show inactiveSerialStatuses, serialStatuses;
import 'cin_data.dart';
import 'delivery_data.dart';
import 'in_scan_forms.dart';
import 'in_serial_forms.dart';

/// Tab "Quản lý Serial" HĐ nhập — bản app của `ContractInSerialTab` (trừ Excel): mọi serial của mọi
/// đợt nhận, lọc chủng loại / tình trạng, sửa, gắn máy cha, thay thế, xóa (nhiều), thêm linh kiện,
/// quét thiết bị lẻ. Serial thuộc đợt đã khóa: chỉ xem.
class InSerialTab extends ConsumerStatefulWidget {
  const InSerialTab({super.key, required this.scope});
  final CinScope scope;
  @override
  ConsumerState<InSerialTab> createState() => _InSerialTabState();
}

class _InSerialTabState extends ConsumerState<InSerialTab> {
  final _search = TextEditingController();
  String _item = '', _status = '';
  bool _selecting = false;
  final _selected = <String>{};

  CinScope get s => widget.scope;
  bool get _can => s.canEditSerial;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<bool> _run(Future<void> Function(Api api) fn) async {
    try {
      await fn(ref.read(apiProvider));
      reloadInDelivery(ref, s.id);
      return true;
    } catch (e) {
      if (mounted) showApiError(context, e);
      return false;
    }
  }

  bool _editable(Json r) => _can && r['batch_locked'] != true;

  Future<void> _edit(Json r, List<Json> all) async {
    final v = await showRecordSheet<Json>(
      context,
      title: 'Sửa serial',
      builder: (_) => InSerialEditForm(row: r, all: all),
    );
    if (v != null) await _run((api) => api.put<dynamic>('/delivery-serials/${r['id']}', data: v));
  }

  Future<void> _replace(Json r) async {
    final v = await showRecordSheet<Json>(
      context,
      title: 'Thay thế serial',
      builder: (_) => ReplaceInSerialForm(serial: r),
    );
    if (v != null) await _run((api) => api.post<dynamic>('/delivery-serials/${r['id']}/replace', data: v));
  }

  Future<void> _delete(Json r) async {
    if (!await confirm(context, 'Xóa serial "${r['serial_no']}"?', ok: 'Xóa', danger: true)) return;
    await _run((api) => api.delete<dynamic>('/delivery-serials/${r['id']}'));
  }

  Future<void> _addComponent(List<Json> all) async {
    final items = (await ref.read(inAllItemsProvider(s.id).future)).where((i) => i['batch_locked'] != true).toList();
    if (!mounted) return;
    final v = await showRecordSheet<(String, Json)>(
      context,
      title: 'Thêm linh kiện / serial',
      builder: (_) => AddInComponentForm(items: items, serials: all),
    );
    if (v != null) await _run((api) => api.post<dynamic>('/delivery-items/${v.$1}/serials', data: v.$2));
  }

  Future<void> _standalone() async {
    final ds = (await ref.read(inDeliveriesProvider(s.id).future)).where((d) => d['locked'] != true).toList();
    final names = (await ref.read(inAllItemsProvider(s.id).future)).map((x) => '${x['item_name']}').toSet().toList()..sort();
    if (!mounted) return;
    await showRecordSheet<void>(
      context,
      title: 'Quét thiết bị lẻ',
      builder: (_) => StandaloneScanForm(deliveries: ds, itemNames: names),
    );
    reloadInDelivery(ref, s.id);
  }

  Future<void> _bulkDelete() async {
    if (!await confirm(context, 'Xóa ${_selected.length} serial đã chọn?', ok: 'Xóa', danger: true)) return;
    final ok = await _run((api) => api.post<dynamic>('/delivery-serials/bulk-delete', data: {'ids': _selected.map(int.parse).toList()}));
    if (ok) _endSelect();
  }

  void _endSelect() => setState(() {
    _selected.clear();
    _selecting = false;
  });

  void _toggle(Json r) {
    if (r['batch_locked'] == true) return;
    final id = '${r['id']}';
    setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id));
  }

  void _components(Json r) => showRecordSheet<void>(
    context,
    title: '🖥 ${r['serial_no']}',
    builder: (_) => SerialComponentsView(serialId: '${r['id']}', itemName: '${r['item_name'] ?? ''}', inSide: true),
  );

  @override
  Widget build(BuildContext context) =>
      AsyncView<List<Json>>(value: ref.watch(inAllSerialsProvider(s.id)), onRetry: () => reloadInDelivery(ref, s.id), data: _build);

  Widget _build(List<Json> all) {
    final t = Theme.of(context);
    final snById = {for (final x in all) '${x['id']}': '${x['serial_no']}'};
    final names = {for (final x in all) '${x['item_name'] ?? ''}'}.where((x) => x.isNotEmpty).toList()..sort();
    final kw = foldVi(_search.text.trim());
    final rows = all.where((x) {
      if (_item.isNotEmpty && x['item_name'] != _item) return false;
      if (_status.isNotEmpty && '${x['status'] ?? 'Đang hoạt động'}' != _status) return false;
      return kw.isEmpty || foldVi('${x['serial_no']} ${x['item_name'] ?? ''} ${x['batch_name'] ?? ''}').contains(kw);
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: _can && !_selecting
          ? FloatingActionButton.extended(
              heroTag: 'inser-add',
              icon: const Icon(Icons.add),
              label: const Text('Thêm'),
              onPressed: () async {
                final v = await showModalBottomSheet<String>(
                  context: context,
                  useRootNavigator: true,
                  showDragHandle: true,
                  builder: (c) => SafeArea(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ListTile(leading: const Icon(Icons.add), title: const Text('Thêm linh kiện / serial'), onTap: () => Navigator.pop(c, 'comp')),
                        ListTile(
                          leading: const Icon(Icons.qr_code_scanner),
                          title: const Text('Quét thiết bị lẻ'),
                          onTap: () => Navigator.pop(c, 'scan'),
                        ),
                      ],
                    ),
                  ),
                );
                if (v == 'comp') await _addComponent(all);
                if (v == 'scan') await _standalone();
              },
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
                        child: Text('Xóa ${_selected.length}'),
                      ),
                    IconButton(icon: const Icon(Icons.close), onPressed: _endSelect),
                  ],
                ),
              ),
            )
          : null,
      body: AdaptiveTable<Json>(
        rows: rows,
        onRefresh: () async => reloadInDelivery(ref, s.id),
        header: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Tìm serial, chủng loại, đợt nhận...', isDense: true),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: PickField(
                      label: 'Chủng loại',
                      items: [const PickItem('', 'Tất cả chủng loại'), for (final n in names) PickItem(n, n)],
                      value: _item,
                      onChanged: (v) => setState(() => _item = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: PickField(
                      label: 'Tình trạng',
                      items: [const PickItem('', 'Tất cả tình trạng'), for (final x in serialStatuses) PickItem(x, x)],
                      value: _status,
                      onChanged: (v) => setState(() => _status = v),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Expanded(child: Text('${rows.length}/${all.length} serial', style: t.textTheme.bodySmall)),
                  if (_can && !_selecting && all.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => setState(() => _selecting = true),
                      icon: const Icon(Icons.checklist),
                      label: const Text('Chọn nhiều'),
                    ),
                ],
              ),
              if (all.isEmpty) const EmptyView(message: 'Chưa có serial nào. Thêm serial ở tab Nhận hàng.'),
            ],
          ),
        ),
        titleLabel: 'Serial',
        title: (r) => '${r['serial_no']}${r['batch_locked'] == true ? ' 🔒' : ''}',
        subtitle: (r) => [
          r['item_name'],
          r['batch_name'],
          if (r['parent_serial_id'] != null) '↳ thuộc ${snById['${r['parent_serial_id']}'] ?? '#${r['parent_serial_id']}'}',
          if (r['replaced_by_serial_id'] != null) '↳ thay bằng ${snById['${r['replaced_by_serial_id']}'] ?? '#${r['replaced_by_serial_id']}'}',
        ].where((x) => (x ?? '') != '').join(' · '),
        trailing: (r) => _selecting
            ? Checkbox(value: _selected.contains('${r['id']}'), onChanged: r['batch_locked'] == true ? null : (_) => _toggle(r))
            : Text('${r['status'] ?? 'Đang hoạt động'}', style: t.textTheme.bodySmall),
        rowColor: (r) => _selecting && _selected.contains('${r['id']}')
            ? t.colorScheme.primaryContainer
            : inactiveSerialStatuses.contains(r['status'])
            ? t.colorScheme.surfaceContainerHighest
            : null,
        onTap: (r) => _selecting ? _toggle(r) : (_editable(r) ? _edit(r, all) : _components(r)),
        wrap: (r, child) => CopyMenu(
          title: '${r['serial_no']}',
          text: () => [
            '🔢 Serial: ${r['serial_no']}',
            'Chủng loại: ${r['item_name'] ?? ''}',
            'Đợt nhận: ${r['batch_name'] ?? ''} (${fmtDate(r['receive_date'])})',
            'Tình trạng: ${r['status'] ?? 'Đang hoạt động'}',
            if (r['parent_serial_id'] != null) 'Thuộc máy: ${snById['${r['parent_serial_id']}'] ?? ''}',
            'HĐ nhập: ${s.contractNo}',
          ].join('\n'),
          link: absLink(ref, s.link('serials')),
          extra: [
            CopyMenuAction(Icons.memory, 'Xem linh kiện', () => _components(r)),
            if (_editable(r) && r['replaced_by_serial_id'] == null) CopyMenuAction(Icons.swap_horiz, 'Thay thế serial', () => _replace(r)),
            if (_editable(r)) CopyMenuAction(Icons.delete_outline, 'Xóa serial', () => _delete(r)),
          ],
          child: child,
        ),
        columns: [TableCol('Nhận ngày', (r) => Text(fmtDate(r['receive_date']))), TableCol('Ghi chú', (r) => Text('${r['note'] ?? ''}'), flex: 2)],
      ),
    );
  }
}
