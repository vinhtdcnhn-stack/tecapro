import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../warranty/serial_sheets.dart' show SerialComponentsView;
import '../warranty/warranty_logic.dart' show shortList;
import '../warranty/wty_widgets.dart' show SerialAddBox;
import 'cin_data.dart';
import 'delivery_data.dart';
import 'delivery_forms.dart';
import 'in_scan_forms.dart';
import 'purchase_boq_sheet.dart' show stripNum;

/// Sheet 1 chủng loại hàng trong đợt nhận: thông tin + Sửa/Xóa (chủ HĐ nhập), serial (chip; chạm =
/// xem linh kiện), ô thêm serial (gõ / dán Excel / quét), nhập máy + linh kiện. Đợt khóa → chỉ xem.
Future<void> openDeliveryItemSheet(BuildContext context, CinScope s, Json delivery, Json item) => showRecordSheet<void>(
  context,
  title: '${item['item_name']}',
  builder: (_) => _ItemSheet(scope: s, delivery: delivery, itemId: '${item['id']}'),
);

class _ItemSheet extends ConsumerWidget {
  const _ItemSheet({required this.scope, required this.delivery, required this.itemId});
  final CinScope scope;
  final Json delivery;
  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final did = '${delivery['id']}';
    final locked = delivery['locked'] == true;
    final items = ref.watch(deliveryItemsProvider(did)).value ?? const <Json>[];
    final item = items.where((x) => '${x['id']}' == itemId).firstOrNull;
    if (item == null) return const Padding(padding: EdgeInsets.all(24), child: Text('Hàng hóa không còn tồn tại.'));
    final canEdit = s.canEdit && !locked;
    final canSer = s.canEditSerial && !locked;
    final api = ref.read(apiProvider);
    final t = Theme.of(context);
    void reload() => reloadInDelivery(ref, s.id);

    Future<void> edit() async {
      final body = await showRecordSheet<Json>(
        context,
        title: 'Sửa hàng hóa',
        builder: (_) => DeliveryItemForm(item: item),
      );
      if (body == null) return;
      try {
        await api.put<dynamic>('/delivery-items/$itemId', data: body);
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> delete() async {
      if (!await confirm(context, 'Xóa "${item['item_name']}"? Serial cũng sẽ bị xóa.', ok: 'Xóa', danger: true)) return;
      try {
        await api.delete<dynamic>('/delivery-items/$itemId');
        reload();
        if (context.mounted) Navigator.pop(context);
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<List<String>> addSerials(List<String> list) async {
      final failed = <String>[], errs = <String>[];
      for (final sn in list) {
        try {
          await api.post<dynamic>('/delivery-items/$itemId/serials', data: {'serial_no': sn});
        } catch (e) {
          failed.add(sn);
          if (errs.length < 3) errs.add(errorText(e));
        }
      }
      reload();
      if (failed.isNotEmpty && context.mounted) {
        showApiError(
          context,
          'Thêm được ${list.length - failed.length}/${list.length} serial. Không thêm được: ${shortList(failed)}\n${errs.join('\n')}',
        );
      }
      return failed;
    }

    Future<void> deleteSerial(Json sn) async {
      if (!await confirm(context, 'Xóa serial "${sn['serial_no']}"?', ok: 'Xóa', danger: true)) return;
      try {
        await api.delete<dynamic>('/delivery-serials/${sn['id']}');
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> scanMachine() async {
      final names = (await ref.read(inAllItemsProvider(s.id).future)).map((x) => '${x['item_name']}').toSet().toList()..sort();
      if (!context.mounted) return;
      await showRecordSheet<void>(
        context,
        title: 'Nhập máy + linh kiện',
        builder: (_) => MachineScanForm(deliveryId: did, machineItem: item, itemNames: names),
      );
      reload();
    }

    final serialsV = ref.watch(deliveryItemSerialsProvider(itemId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'ĐVT: ${item['unit'] ?? '—'} · SL đặt: ${stripNum(item['ordered_quantity'])} · SL nhận: ${stripNum(item['received_quantity'])}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        if ((item['note'] ?? '') != '') Text('Ghi chú: ${item['note']}'),
        if (locked) Text('🔒 Đợt đã khóa — mở khóa để thêm/sửa.', style: TextStyle(color: t.colorScheme.error, fontSize: 12)),
        if (canEdit)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                OutlinedButton.icon(onPressed: edit, icon: const Icon(Icons.edit_outlined), label: const Text('Sửa')),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: t.colorScheme.error),
                  onPressed: delete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Xóa'),
                ),
              ],
            ),
          ),
        const Divider(height: 28),
        AsyncView<List<Json>>(
          value: serialsV,
          onRetry: () => ref.invalidate(deliveryItemSerialsProvider(itemId)),
          data: (serials) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Serial (${serials.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
              if (canSer) ...[
                const SizedBox(height: 8),
                SerialAddBox(onSubmit: addSerials),
                const SizedBox(height: 6),
                OutlinedButton.icon(onPressed: scanMachine, icon: const Icon(Icons.memory), label: const Text('Nhập máy + linh kiện')),
                const SizedBox(height: 12),
              ],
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
                      label: Text('${sn['serial_no']}'),
                      onPressed: () => showRecordSheet<void>(
                        context,
                        title: '🖥 ${sn['serial_no']}',
                        builder: (_) => SerialComponentsView(serialId: '${sn['id']}', itemName: '${item['item_name']}', inSide: true),
                      ),
                      onDeleted: canSer ? () => deleteSerial(sn) : null,
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
