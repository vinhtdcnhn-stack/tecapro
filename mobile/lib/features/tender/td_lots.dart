import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'td_data.dart';
import 'td_item_form.dart' show tdRun;
import 'td_lot_forms.dart';

/// Tab "Kết quả dự thầu" (bản app của `TenderLotsTab` + `TenderLotBidders`): các LÔ của gói (dự
/// toán + kết quả) và nhà thầu trong từng lô xếp hạng theo giá (thấp nhất = #1). Gói không
/// chia lô = 1 lô "Toàn gói". Sửa = người làm thầu / Trưởng ban.
class TenderLotsTab extends ConsumerWidget {
  const TenderLotsTab({super.key, required this.tender, required this.canEdit});
  final Json tender;
  final bool canEdit;

  String get _id => '${tender['id']}';
  String get _ccy => '${tender['currency_code'] ?? 'VND'}';

  Future<void> _wholeLot(BuildContext context, WidgetRef ref) async {
    final ok = await tdRun(
      context,
      () => ref
          .read(apiProvider)
          .post<dynamic>('/tender/$_id/lots', data: {'lot_name': 'Toàn gói', 'estimate': '${tender['estimate'] ?? ''}', 'result': tender['result']}),
    );
    if (ok) tdInvalidate(ref, _id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView<List<Json>>(
    value: ref.watch(tenderLotsProvider(_id)),
    onRetry: () => ref.invalidate(tenderLotsProvider(_id)),
    data: (lots) {
      final whole = lots.length == 1 && lots.first['lot_name'] == 'Toàn gói';
      final total = lots.fold<double>(0, (s, l) => s + toNum(l['estimate']));
      return RefreshIndicator(
        onRefresh: () async => ref.invalidate(tenderLotsProvider(_id)),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 32),
          children: [
            if (lots.isNotEmpty)
              Text('Tổng dự toán ${lots.length} lô: ${tdAmount(total, _ccy)}', style: const TextStyle(fontWeight: FontWeight.w600)),
            if (canEdit)
              Wrap(
                spacing: 8,
                children: [
                  if (lots.isEmpty) OutlinedButton(onPressed: () => _wholeLot(context, ref), child: const Text('Gói không chia lô')),
                  if (!whole)
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.add),
                      label: const Text('Thêm lô'),
                      onPressed: () async {
                        if (await openLotForm(context, tenderId: _id, ccy: _ccy)) tdInvalidate(ref, _id);
                      },
                    ),
                ],
              ),
            if (lots.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: EmptyView(message: 'Chưa khai báo lô nào.${canEdit ? ' Bấm "Thêm lô" hoặc "Gói không chia lô" để bắt đầu.' : ''}'),
              ),
            for (final l in lots) _LotCard(tender: tender, lot: l, canEdit: canEdit),
          ],
        ),
      );
    },
  );
}

class _LotCard extends ConsumerWidget {
  const _LotCard({required this.tender, required this.lot, required this.canEdit});
  final Json tender;
  final Json lot;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tid = '${tender['id']}';
    final ccy = '${tender['currency_code'] ?? 'VND'}';
    final rate = tender['exchange_rate'];
    final bidders = [for (final b in (lot['bidders'] as List? ?? const [])) Map<String, dynamic>.from(b as Map)];
    final (ranks, total) = tdRanks(bidders);
    final self = bidders.where((b) => b['is_self'] == true).firstOrNull;
    final selfRank = self == null ? null : ranks['${self['id']}'];
    final rc = tdResultColor(lot['result']);
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5);
    final vnd = tdVnd(lot['estimate'], ccy, rate);
    return Card(
      margin: const EdgeInsets.only(top: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${lot['lot_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      if ('${lot['lot_code'] ?? ''}'.isNotEmpty) Text('${lot['lot_code']}', style: muted),
                      if (rc != null) CinPill('${lot['result']}', rc),
                    ],
                  ),
                ),
                if (canEdit)
                  PopupMenuButton<String>(
                    onSelected: (v) async {
                      if (v == 'edit') {
                        if (await openLotForm(context, tenderId: tid, ccy: ccy, lot: lot)) tdInvalidate(ref, tid);
                        return;
                      }
                      final ok = await confirm(context, 'Xoá lô "${lot['lot_name']}" cùng toàn bộ nhà thầu trong lô?', ok: 'Xóa', danger: true);
                      if (!ok || !context.mounted) return;
                      if (await tdRun(context, () => ref.read(apiProvider).delete<dynamic>('/tender/lots/${lot['id']}'))) tdInvalidate(ref, tid);
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Sửa lô')),
                      PopupMenuItem(value: 'delete', child: Text('Xoá lô')),
                    ],
                  ),
              ],
            ),
            if (lot['estimate'] != null) Text('Dự toán: ${tdAmount(lot['estimate'], ccy)}${vnd.isEmpty ? '' : ' ($vnd)'}'),
            if ('${lot['note'] ?? ''}'.isNotEmpty) Text('${lot['note']}', style: muted),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.all(8),
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(color: const Color(0x142563EB), borderRadius: BorderRadius.circular(8)),
              child: Text(
                self == null
                    ? 'Chưa đánh dấu đơn vị của bạn. Mở một nhà thầu và tích "Đây là công ty của tôi" để biết giá của bạn đứng thứ mấy.'
                    : selfRank == null
                    ? 'Đã đánh dấu đơn vị của bạn — nhập giá dự thầu để biết xếp hạng.'
                    : 'Giá của bạn: ${tdAmount(self['bid_price'], ccy)} — đứng thứ $selfRank/$total đơn vị',
              ),
            ),
            if (bidders.isEmpty)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text('Chưa có nhà thầu nào.', style: muted),
              ),
            for (final b in bidders) _bidderTile(context, ref, b, ranks['${b['id']}'], total, ccy, rate),
            if (canEdit)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm nhà thầu'),
                  onPressed: () async {
                    if (await openBidderForm(context, lotId: '${lot['id']}', ccy: ccy)) tdInvalidate(ref, tid);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _bidderTile(BuildContext context, WidgetRef ref, Json b, int? rank, int total, String ccy, Object? rate) {
    final price = tdAmount(b['bid_price'], ccy);
    final vnd = tdVnd(b['bid_price'], ccy, rate);
    final tc = tdTechColor(b['tech_result']);
    final self = b['is_self'] == true;
    return CopyMenu(
      title: '${b['bidder_name'] ?? ''}',
      text: () => [
        'Nhà thầu: ${b['bidder_name'] ?? '(chưa đặt tên)'}${self ? ' (Đơn vị của tôi)' : ''}',
        'Giá dự thầu: ${price.isEmpty ? '—' : price}',
        if (rank != null) 'Xếp hạng giá: $rank/$total',
        if (b['tech_result'] != null) 'Kỹ thuật: ${b['tech_result']}',
      ].join('\n'),
      link: '$tdBase/goi/${tender['id']}?tab=bidders',
      child: ListTile(
        dense: true,
        contentPadding: const EdgeInsets.only(left: 4, right: 8),
        tileColor: self ? const Color(0x1A16A34A) : null,
        leading: CircleAvatar(radius: 16, child: Text(rank == null ? '—' : '#$rank', style: const TextStyle(fontSize: 12))),
        title: Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('${b['bidder_name'] ?? '(chưa đặt tên)'}', style: const TextStyle(fontWeight: FontWeight.w600)),
            if (self) const CinPill('Đơn vị của tôi', (Color(0xFFDCFCE7), Color(0xFF15803D))),
            if (tc != null) CinPill('KT: ${b['tech_result']}', tc),
          ],
        ),
        subtitle: Text([price.isEmpty ? '—' : price, if (vnd.isNotEmpty) '($vnd)', if ('${b['note'] ?? ''}'.isNotEmpty) '${b['note']}'].join(' · ')),
        onTap: canEdit
            ? () async {
                if (await openBidderForm(context, lotId: '${lot['id']}', ccy: ccy, bidder: b)) tdInvalidate(ref, '${tender['id']}');
              }
            : null,
      ),
    );
  }
}
