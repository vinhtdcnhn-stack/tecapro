import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../contract_data.dart' show ContractScope;
import 'equipment_view.dart' show openEquipmentForm;
import 'serial_sheets.dart';
import 'warranty_data.dart';
import 'warranty_logic.dart';
import 'wty_widgets.dart';

/// Sheet một thiết bị bàn giao: thông tin + serial (chip; chạm = xem linh kiện) + ô thêm serial
/// (gõ / dán từ Excel / quét camera). Theo dõi `equipmentProvider` nên tự cập nhật sau mỗi thao tác.
Future<void> openEquipmentSheet(BuildContext context, ContractScope s, String equipmentId) => showRecordSheet<void>(
  context,
  title: 'Thiết bị bàn giao',
  builder: (_) => _EquipmentSheet(scope: s, id: equipmentId),
);

class _EquipmentSheet extends ConsumerWidget {
  const _EquipmentSheet({required this.scope, required this.id});
  final ContractScope scope;
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final list = ref.watch(equipmentProvider(s.id)).value ?? const <Json>[];
    final e = list.where((x) => '${x['id']}' == id).firstOrNull;
    if (e == null) return const Padding(padding: EdgeInsets.all(24), child: Text('Thiết bị không còn tồn tại.'));
    final canEquip = s.canManage('co.warranty.equipment.manage');
    final canSer = s.canManage('co.warranty.serials.manage');
    final serials = serialsOf(e);
    final t = Theme.of(context);
    final api = ref.read(apiProvider);

    Future<void> deleteSerial(Json sn) async {
      if (!await confirm(context, 'Xóa serial "${sn['serial_no']}"?\n(Linh kiện gắn trong máy này cũng bị xóa theo.)', ok: 'Xóa', danger: true)) {
        return;
      }
      try {
        await api.delete<dynamic>('/serials/${sn['id']}');
        reloadEquipment(ref, s.id);
      } catch (err) {
        if (context.mounted) showApiError(context, err);
      }
    }

    Future<List<String>> addSerials(List<String> list) async {
      if (!await confirmMissingImport(context, api, list)) return list;
      final r = await addSerialsTo(api, id, list);
      reloadEquipment(ref, s.id);
      if (r.message.isNotEmpty && context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (c) => AlertDialog(
            content: Text(r.message),
            actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
          ),
        );
      }
      return r.failed;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${e['name']}', style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        if (e['boq_id'] != null) Text('🔗 Tên và hạn BH lấy từ dòng bảng giá', style: TextStyle(fontSize: 12, color: t.colorScheme.primary)),
        const SizedBox(height: 8),
        _kv(context, 'Hãng / Model', [e['brand'], e['model']].where((x) => (x ?? '') != '').join(' / ')),
        _kv(context, 'Số lượng', qtyText(e['quantity'])),
        _kv(context, 'Vị trí lắp đặt', '${e['location'] ?? ''}'),
        _kv(context, 'Bảo hành', '${fmtDate(e['warranty_from'])} → ${fmtDate(e['warranty_to'])}'),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Align(alignment: Alignment.centerLeft, child: WtyBadge(e['warranty_to'])),
        ),
        if ((e['note'] ?? '') != '') _kv(context, 'Ghi chú', '${e['note']}'),
        if (canEquip)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => openEquipmentForm(context, ref, s, item: e),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Sửa'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.red),
                  onPressed: () async {
                    if (!await confirm(context, 'Xóa thiết bị "${e['name']}"? Các serial và liên kết bảo hành sẽ bị xóa.', ok: 'Xóa', danger: true)) {
                      return;
                    }
                    try {
                      await api.delete<dynamic>('/equipment/$id');
                      reloadEquipment(ref, s.id);
                      if (context.mounted) Navigator.pop(context);
                    } catch (err) {
                      if (context.mounted) showApiError(context, err);
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Xóa'),
                ),
              ],
            ),
          ),
        const Divider(height: 28),
        if (e['has_serial'] != true)
          const Text('Thiết bị này không quản lý theo serial.')
        else ...[
          Text('Serial (${serials.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
          if (canSer) ...[const SizedBox(height: 8), SerialAddBox(onSubmit: addSerials), const SizedBox(height: 12)],
          const SizedBox(height: 4),
          Text('Chạm số serial để xem linh kiện của máy.', style: t.textTheme.bodySmall),
          const SizedBox(height: 8),
          if (serials.isEmpty) const Text('Chưa có serial nào.'),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final sn in serials)
                InputChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text([sn['serial_no'], if (sn['status'] != null && sn['status'] != 'Đang hoạt động') '(${sn['status']})'].join(' ')),
                  onPressed: () => showRecordSheet<void>(
                    context,
                    title: '🖥 ${sn['serial_no']}',
                    builder: (_) => SerialComponentsView(serialId: '${sn['id']}', itemName: '${e['name']}'),
                  ),
                  onDeleted: canSer ? () => deleteSerial(sn) : null,
                ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _kv(BuildContext context, String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 110,
          child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
        Expanded(child: Text(v.isEmpty ? '—' : v)),
      ],
    ),
  );
}
