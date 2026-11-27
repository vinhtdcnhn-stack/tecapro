import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../../core/ui/password_prompt.dart';
import '../../home/widgets/stat_card.dart';
import 'cin_data.dart';
import 'delivery_data.dart';
import 'delivery_forms.dart';
import 'delivery_item_sheet.dart';
import 'purchase_boq_tab.dart' show purchaseBoqProvider;
import 'purchase_boq_sheet.dart' show stripNum;

/// Tab "Nhận hàng" HĐ nhập — bản app của `ContractInDeliveryTab` (trừ Excel): thẻ tổng, các đợt
/// nhận (mở ra xem hàng hóa), thêm/sửa/xóa/khóa đợt, thêm hàng, gửi lệnh nhập serial cho Kỹ thuật.
class DeliveryTab extends ConsumerWidget {
  const DeliveryTab({super.key, required this.scope});
  final CinScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final api = ref.read(apiProvider);
    void reload() => reloadInDelivery(ref, s.id);

    Future<void> batchForm([Json? b]) async {
      final body = await showRecordSheet<Json>(
        context,
        title: b == null ? 'Thêm đợt nhận hàng' : 'Cập nhật đợt nhận hàng',
        builder: (_) => DeliveryBatchForm(batch: b),
      );
      if (body == null) return;
      try {
        if (b == null) {
          await api.post<dynamic>('/contract-ins/${s.id}/deliveries', data: body);
        } else {
          await api.put<dynamic>('/deliveries/${b['id']}', data: body);
        }
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    return AsyncView<List<Json>>(
      value: ref.watch(inDeliveriesProvider(s.id)),
      onRetry: reload,
      data: (list) {
        final received = list.where((d) => d['status'] == 'Đã nhận đủ').length;
        final totalQty = list.fold<double>(0, (a, d) => a + toNum(d['total_received']));
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: s.canEdit
              ? FloatingActionButton.extended(heroTag: 'dlv-add', onPressed: batchForm, icon: const Icon(Icons.add), label: const Text('Đợt nhận'))
              : null,
          body: RefreshIndicator(
            onRefresh: () async => reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 88),
              children: [
                StatGrid(
                  children: [
                    StatCard(label: 'Tổng đợt nhận', value: '${list.length}', color: const Color(0xFF3B82F6)),
                    StatCard(label: 'Đã nhận đủ', value: '$received', color: const Color(0xFF16A34A)),
                    StatCard(label: 'Tổng SL nhận', value: fmtQty(totalQty), color: const Color(0xFF8B5CF6)),
                  ],
                ),
                if (s.canEdit)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => showRecordSheet<void>(
                        context,
                        title: 'Gửi lệnh nhập serial',
                        builder: (_) => SerialOrderForm(inId: s.id),
                      ),
                      icon: const Icon(Icons.send_outlined),
                      label: const Text('Gửi lệnh nhập serial'),
                    ),
                  ),
                if (list.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: EmptyView(message: 'Chưa có đợt nhận hàng nào.'),
                  ),
                for (final d in list) _BatchCard(scope: s, delivery: d, onEdit: () => batchForm(d)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BatchCard extends ConsumerWidget {
  const _BatchCard({required this.scope, required this.delivery, required this.onEdit});
  final CinScope scope;
  final Json delivery;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final d = delivery;
    final did = '${d['id']}';
    final locked = d['locked'] == true;
    final api = ref.read(apiProvider);
    final t = Theme.of(context);
    void reload() => reloadInDelivery(ref, s.id);

    Future<void> toggleLock() async {
      String? pw;
      if (locked) {
        pw = await askPassword(context, title: 'Mở khóa đợt nhận hàng', message: 'Nhập mật khẩu của bạn để mở khóa đợt này.');
        if (pw == null) return;
      }
      try {
        await api.patch<dynamic>('/deliveries/$did/lock', data: {'locked': !locked, 'password': ?pw});
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> delete() async {
      if (!await confirm(
        context,
        'Xóa đợt nhận "${d['batch_name'] ?? fmtDate(d['receive_date'])}"? Tất cả hàng hóa và serial sẽ bị xóa.',
        ok: 'Xóa',
        danger: true,
      )) {
        return;
      }
      try {
        await api.delete<dynamic>('/deliveries/$did');
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> addItem(List<Json> items) async {
      final boq = await ref.read(purchaseBoqProvider(s.id).future);
      if (!context.mounted) return;
      final body = await showRecordSheet<Json>(
        context,
        title: 'Thêm hàng hóa vào đợt nhận',
        builder: (_) => DeliveryItemForm(boqItems: boq, existingNames: [for (final i in items) '${i['item_name'] ?? ''}']),
      );
      if (body == null) return;
      try {
        await api.post<dynamic>('/deliveries/$did/items', data: body);
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    final pill = locked
        ? CinPill('🔒 Đã khóa${(d['locked_by_name'] ?? '') == '' ? '' : ' · ${d['locked_by_name']}'}', (
            const Color(0xFFFEF3C7),
            const Color(0xFF92400E),
          ))
        : CinPill('${d['status'] ?? ''}', deliveryStatusColor(d['status']));

    return CopyMenu(
      title: '${d['batch_name'] ?? 'Đợt nhận'}',
      text: () => [
        '📦 Đợt nhận: ${d['batch_name'] ?? ''} (${fmtDate(d['receive_date'])})',
        if ((d['warehouse'] ?? '') != '') 'Kho: ${d['warehouse']}',
        'Trạng thái: ${d['status'] ?? ''}${locked ? ' · đã khóa' : ''}',
        '${d['item_count'] ?? 0} loại hàng',
        'HĐ nhập: ${s.contractNo}',
      ].join('\n'),
      link: absLink(ref, s.link('delivery')),
      extra: [
        if (s.canEdit) ...[
          CopyMenuAction(locked ? Icons.lock_open : Icons.lock_outline, locked ? 'Mở khóa đợt' : 'Khóa đợt', toggleLock),
          if (!locked) CopyMenuAction(Icons.edit_outlined, 'Sửa đợt', onEdit),
          if (!locked) CopyMenuAction(Icons.delete_outline, 'Xóa đợt', delete),
        ],
      ],
      child: Card(
        margin: const EdgeInsets.only(top: 10),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          title: Text('${d['batch_name'] ?? ''}'.isEmpty ? 'Đợt nhận' : '${d['batch_name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  fmtDate(d['receive_date']),
                  if ((d['warehouse'] ?? '') != '') '📦 ${d['warehouse']}',
                  '${d['item_count'] ?? 0} loại hàng',
                ].join(' · '),
                style: t.textTheme.bodySmall,
              ),
              const SizedBox(height: 4),
              pill,
            ],
          ),
          trailing: s.canEdit
              ? PopupMenuButton<String>(
                  onSelected: (v) => switch (v) {
                    'lock' => toggleLock(),
                    'edit' => onEdit(),
                    _ => delete(),
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'lock', child: Text(locked ? 'Mở khóa đợt' : 'Khóa đợt')),
                    if (!locked) const PopupMenuItem(value: 'edit', child: Text('Sửa đợt')),
                    if (!locked) const PopupMenuItem(value: 'delete', child: Text('Xóa đợt')),
                  ],
                )
              : null,
          children: [
            AsyncView<List<Json>>(
              value: ref.watch(deliveryItemsProvider(did)),
              onRetry: () => ref.invalidate(deliveryItemsProvider(did)),
              data: (items) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if ((d['note'] ?? '') != '') Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 6), child: Text('Ghi chú: ${d['note']}')),
                  if (items.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Chưa có hàng hóa.')),
                  for (final (i, it) in items.indexed)
                    ListTile(
                      dense: true,
                      leading: CircleAvatar(radius: 13, child: Text('${i + 1}', style: const TextStyle(fontSize: 11))),
                      title: Text('${it['item_name']}'),
                      subtitle: Text(
                        'Đặt ${stripNum(it['ordered_quantity'])} · Nhận ${stripNum(it['received_quantity'])} ${it['unit'] ?? ''}'
                        '${(it['note'] ?? '') == '' ? '' : ' · ${it['note']}'}',
                      ),
                      trailing: Text(
                        '${it['serial_count'] ?? 0} serial',
                        style: const TextStyle(color: Color(0xFF1D4ED8), fontWeight: FontWeight.w600),
                      ),
                      onTap: () => openDeliveryItemSheet(context, s, d, it),
                    ),
                  if (locked)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text('🔒 Đợt đã khóa — mở khóa để thêm/sửa hàng hóa.', style: TextStyle(color: t.colorScheme.error, fontSize: 12)),
                    )
                  else if (s.canEdit)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: OutlinedButton.icon(onPressed: () => addItem(items), icon: const Icon(Icons.add), label: const Text('Thêm hàng')),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
