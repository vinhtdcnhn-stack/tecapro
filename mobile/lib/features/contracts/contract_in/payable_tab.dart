import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../home/widgets/stat_card.dart';
import '../receivable/receivable_logic.dart' show calcVnd, ratioOf;
import '../receivable/receivable_tab.dart' show recvColors;
import 'cin_data.dart';
import 'payable_logic.dart';
import 'payable_sheets.dart';
import 'purchase_boq_tab.dart' show purchaseBoqProvider;

final inPayablesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, inId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contract-ins/$inId/payables');
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

final inPaymentsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, inId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contract-ins/$inId/payments');
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Tab "Thanh toán" HĐ nhập — bản app của `ContractInPayableTab`: thẻ tổng (quy đổi VNĐ như web),
/// mỗi khoản phải trả là một thẻ kèm các đợt thanh toán đã gắn (so sánh trên nguyên tệ của khoản),
/// mục "Đợt thanh toán chưa gắn khoản" để gắn lại. Số tiền che "•••" khi thiếu `ci.payment.amounts`.
class PayableTab extends ConsumerWidget {
  const PayableTab({super.key, required this.scope});
  final CinScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final payV = ref.watch(inPaymentsProvider(s.id));
    final boq = ref.watch(purchaseBoqProvider(s.id)).value ?? const <Json>[];
    void reload() {
      ref.invalidate(inPayablesProvider(s.id));
      ref.invalidate(inPaymentsProvider(s.id));
    }

    return AsyncView<List<Json>>(
      value: ref.watch(inPayablesProvider(s.id)),
      onRetry: reload,
      data: (rows) {
        final pays = payV.value ?? const <Json>[];
        final show = s.canSection('ci.payment.amounts');
        final refTotal = purchaseBoqTotal(boq);
        String vnd(double v) => show ? '${fmtMoney(v)} đ' : '•••';
        String amt(Object? v, String cur) => show ? '${cinMoney(v, cur)} ${cur == 'VND' ? 'đ' : cur}' : '•••';

        final expected = rows.fold<double>(0, (a, r) => a + calcVnd(r['amount'], r['exchange_rate'], r['currency_code']));
        final paid = pays.fold<double>(0, (a, r) => a + calcVnd(r['amount'], r['exchange_rate'], r['currency_code']));
        final balance = expected - paid;
        final pct = expected > 0 ? (paid / expected * 100).clamp(0, 100).toDouble() : 0.0;
        final orphans = orphanPayments(rows, pays);

        Future<void> openPayable([Json? r]) async {
          final ok = await showPayableSheet(
            context,
            inId: s.id,
            currency: s.currency,
            rate: s.rate,
            refTotal: refTotal,
            showAmounts: show,
            linkedCount: r == null ? 0 : paymentsOf(r, pays).length,
            row: r,
          );
          if (ok == true) reload();
        }

        Future<void> openPay({Json? payable, Json? pay}) async {
          final ok = await showInPaymentSheet(context, inId: s.id, payables: rows, payable: payable, pay: pay, showAmounts: show);
          if (ok == true) reload();
        }

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: s.canEdit
              ? FloatingActionButton.extended(
                  heroTag: 'pay-add',
                  onPressed: openPayable,
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm khoản'),
                )
              : null,
          body: RefreshIndicator(
            onRefresh: () async => reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                StatGrid(
                  children: [
                    StatCard(label: 'Phải trả theo HĐ · ${rows.length} khoản', value: vnd(expected), color: const Color(0xFF1D4ED8)),
                    StatCard(label: 'Đã thanh toán · ${pays.length} đợt', value: vnd(paid), color: const Color(0xFF15803D)),
                    StatCard(
                      label: balance > 0 ? 'Còn phải trả' : (balance < 0 ? 'Trả thừa' : 'Đã thanh toán đủ'),
                      value: vnd(balance.abs()),
                      color: balance > 0 ? const Color(0xFFC2410C) : const Color(0xFF15803D),
                    ),
                  ],
                ),
                Card(
                  margin: const EdgeInsets.symmetric(vertical: 4),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Expanded(child: Text('Tiến độ thanh toán')),
                            Text('${pct.toStringAsFixed(1)}%', style: const TextStyle(fontWeight: FontWeight.w700)),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: pct / 100,
                          minHeight: 8,
                          borderRadius: BorderRadius.circular(4),
                          color: pct >= 100
                              ? const Color(0xFF15803D)
                              : pct >= 60
                              ? const Color(0xFF2563EB)
                              : const Color(0xFFF59E0B),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                  child: Text(
                    'Giá trị HĐ nhập (theo bảng giá mua): ${amt(refTotal, s.currency)}'
                    '${s.currency != 'VND' && show ? ' ≈ ${fmtMoney(refTotal * s.rate)} đ (tỷ giá ${fmtQty(s.rate)})' : ''}'
                    '${refTotal == 0 ? ' — Chưa có dữ liệu bảng giá mua.' : ' — nhập % giá trị để tự tính giá trị từng khoản.'}',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                  ),
                ),
                Text('Phải trả theo ĐKTT hợp đồng', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                if (rows.isEmpty) const EmptyView(message: 'Chưa có khoản phải trả nào.'),
                for (final (i, r) in rows.indexed)
                  CopyMenu(
                    title: '${r['description'] ?? 'Khoản phải trả'}',
                    text: () => [
                      '💸 Khoản phải trả: ${r['description'] ?? ''}',
                      'Giá trị: ${amt(r['amount'], '${r['currency_code'] ?? 'VND'}')} (${r['payment_method'] ?? ''})',
                      'Thời hạn trả: ${fmtDate(r['due_date'])}',
                      'HĐ nhập: ${s.contractNo}',
                    ].join('\n'),
                    link: absLink(ref, s.link('payment')),
                    child: _PayableCard(
                      no: i + 1,
                      row: r,
                      linked: paymentsOf(r, pays),
                      refTotal: refTotal,
                      show: show,
                      amt: amt,
                      canEdit: s.canEdit,
                      onEdit: () => openPayable(r),
                      onPay: (p) => openPay(payable: r, pay: p),
                    ),
                  ),
                if (orphans.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Đợt thanh toán chưa gắn khoản (${orphans.length})',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (s.canEdit)
                    Text(
                      'Chạm một đợt để chọn khoản phải trả tương ứng rồi lưu.',
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                    ),
                  for (final p in orphans)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.link_off, size: 20),
                      title: Text(amt(p['amount'], '${p['currency_code'] ?? 'VND'}')),
                      subtitle: Text([fmtDate(p['payment_date']), if ('${p['note'] ?? ''}'.isNotEmpty) '${p['note']}'].join(' · ')),
                      onTap: s.canEdit ? () => openPay(pay: p) : null,
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _PayableCard extends StatelessWidget {
  const _PayableCard({
    required this.no,
    required this.row,
    required this.linked,
    required this.refTotal,
    required this.show,
    required this.amt,
    required this.canEdit,
    required this.onEdit,
    required this.onPay,
  });
  final int no;
  final Json row;
  final List<Json> linked;
  final double refTotal;
  final bool show, canEdit;
  final String Function(Object? v, String cur) amt;
  final VoidCallback onEdit;
  final void Function(Json? pay) onPay;

  @override
  Widget build(BuildContext context) {
    final cur = '${row['currency_code'] ?? 'VND'}';
    final st = payableStatus(row, linked);
    final due = toNum(row['amount']);
    final got = linked.fold<double>(0, (a, p) => a + toNum(p['amount']));
    final diff = due - got;
    final ratio = ratioOf(row['amount'], refTotal);
    final muted = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline);
    final (bg, fg) = st == null ? (null, null) : recvColors(st.color);
    final reason = '${row['delay_reason'] ?? ''}';
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: fg?.withValues(alpha: 0.4) ?? Theme.of(context).dividerColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: canEdit ? onEdit : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          '$no. ${'${row['description'] ?? ''}'.isEmpty ? '(chưa có mô tả)' : row['description']}',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      if (st != null) CinPill(st.label, (bg!, fg!)),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${amt(row['amount'], cur)}${ratio != null && show ? '  ·  ${fmtQty(ratio)}% giá trị' : ''}  ·  ${row['payment_method'] ?? 'TT'}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (cur != 'VND' && show)
                    Text('≈ ${fmtMoney(calcVnd(row['amount'], row['exchange_rate'], cur))} đ (tỷ giá ${fmtQty(row['exchange_rate'])})', style: muted),
                  Text('Thời hạn trả: ${row['due_date'] == null ? '—' : fmtDate(row['due_date'])}', style: muted),
                  if (reason.isNotEmpty) Text('Nguyên nhân trượt: $reason', style: muted),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          for (final p in linked)
            ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.payments_outlined, size: 20),
              title: Text(amt(p['amount'], cur)),
              subtitle: Text([fmtDate(p['payment_date']), if ('${p['note'] ?? ''}'.isNotEmpty) '${p['note']}'].join(' · ')),
              onTap: canEdit ? () => onPay(p) : null,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Đã trả ${amt(got, cur)} · ${diff < 0 ? 'Thừa' : 'Còn thiếu'} ${amt(diff.abs(), cur)}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: diff < 0
                          ? const Color(0xFF7C3AED)
                          : diff > 0
                          ? const Color(0xFFC2410C)
                          : const Color(0xFF15803D),
                    ),
                  ),
                ),
                if (canEdit) TextButton.icon(onPressed: () => onPay(null), icon: const Icon(Icons.add, size: 18), label: const Text('Đợt TT')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
