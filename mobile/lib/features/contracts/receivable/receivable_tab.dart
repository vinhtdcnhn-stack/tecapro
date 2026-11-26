import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/responsive.dart';
import '../boq/boq_data.dart' show boqRowsProvider;
import '../contract_data.dart' show ContractScope, invalidateContract;
import '../progress/progress_view.dart' show bbTypesProvider, progressRowsProvider;
import 'receivable_logic.dart';
import 'receivable_sheets.dart';

final receivableProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, cid) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$cid/receivable');
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

final receivablePaymentsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, cid) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$cid/receivable-payments');
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

(Color, Color) recvColors(RecvColor c) => switch (c) {
  RecvColor.green => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  RecvColor.amber => (const Color(0xFFFEF3C7), const Color(0xFFB45309)),
  RecvColor.red => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  RecvColor.blue => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  RecvColor.gray => (const Color(0xFFF3F4F6), const Color(0xFF6B7280)),
};

/// Tab "Công nợ" HĐ bán — bản app của `ContractReceivableTab` + `ReceivableMobile`: thẻ tổng
/// (Phải thu/Đã thu/Còn phải thu/Tỷ lệ thu — tính NGUYÊN TỆ), mỗi khoản phải thu là một thẻ kèm
/// các đợt tiền về. Số tiền che "•••" khi thiếu `co.receivable.amounts`; ghi cần `co.receivable.manage`.
class ReceivableTab extends ConsumerWidget {
  const ReceivableTab({super.key, required this.scope});
  final ContractScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cid = scope.id;
    final schedV = ref.watch(receivableProvider(cid));
    final payV = ref.watch(receivablePaymentsProvider(cid));
    final boq = ref.watch(boqRowsProvider(cid)).value ?? const <Json>[];
    final prog = ref.watch(progressRowsProvider('/contracts/$cid/progress')).value ?? const <Json>[];
    final types = ref.watch(bbTypesProvider).value ?? const <Json>[];

    void reload() {
      ref.invalidate(receivableProvider(cid));
      ref.invalidate(receivablePaymentsProvider(cid));
    }

    return AsyncView<List<Json>>(
      value: schedV,
      onRetry: reload,
      data: (scheds) {
        final pays = payV.value ?? const <Json>[];
        final c = scope.contract;
        final cur = scope.currency;
        final contractDate = '${c['contract_date'] ?? ''}';
        final ref0 = refTotalOf(boq, c['amount_after_vat']);
        final bb = bbDateMapOf(prog, types, contractDate);
        final show = scope.canSection('co.receivable.amounts');
        final canManage = scope.canManage('co.receivable.manage');
        final ctx = RecvCtx(
          contractId: cid,
          currency: cur,
          exRate: toNum(c['exchange_rate']) == 0 ? 1 : toNum(c['exchange_rate']),
          refTotal: ref0.total,
          bbDates: bb.dates,
          baseOptions: bb.options,
          contractDate: contractDate,
          showAmounts: show,
        );
        String amt(Object? v, [String? cu]) => show ? '${fmtMoney(v, currency: cu ?? cur)} ${(cu ?? cur) == 'VND' ? 'đ' : cu ?? cur}' : '•••';

        final expected = scheds.fold<double>(0, (s, r) => s + toNum(r['amount']));
        final received = pays.fold<double>(0, (s, r) => s + toNum(r['amount']));
        final balance = expected - received;
        final pct = expected > 0 ? (received / expected * 100).clamp(0, 100).toDouble() : 0.0;

        Future<void> openSched([Json? row]) async {
          final ok = await showScheduleSheet(context, ctx, row: row);
          if (ok == true) {
            reload();
            if (cur != 'VND') invalidateContract(ref, cid); // server đồng bộ tỷ giá HĐ theo khoản vừa lưu
          }
        }

        Future<void> openPay(Json sched, [Json? pay]) async {
          final ok = await showPaymentSheet(context, ctx, sched: sched, pay: pay);
          if (ok == true) reload();
        }

        final unlinked = pays.where((p) => !scheds.any((s) => '${s['id']}' == '${p['schedule_id']}')).toList();
        final cards = [
          _SumCard('Phải thu theo HĐ', amt(expected), '${scheds.length} khoản', const Color(0xFF1D4ED8)),
          _SumCard('Đã thu thực tế', amt(received), '${pays.length} đợt', const Color(0xFF15803D)),
          _SumCard(
            'Còn phải thu',
            amt(balance),
            balance > 0 ? 'Còn thiếu' : 'Đã thu đủ',
            balance > 0 ? const Color(0xFFC2410C) : const Color(0xFF15803D),
          ),
        ];

        return Stack(
          children: [
            RefreshIndicator(
              onRefresh: () async => reload(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 96),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  if (isTablet(context))
                    Row(children: [for (final w in cards) Expanded(child: w)])
                  else
                    Card(
                      margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Column(children: [for (final w in cards) w.asRow(context)]),
                      ),
                    ),
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Expanded(child: Text('Tỷ lệ thu')),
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
                    padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
                    child: Text(
                      'Tổng giá trị HĐ (từ ${ref0.fromBoq ? 'bảng giá' : 'thông tin HĐ'}): ${amt(ref0.total)}'
                      '${cur != 'VND' && show ? ' ≈ ${fmtMoney(ref0.total * ctx.exRate)} đ (tỷ giá ${fmtQty(ctx.exRate)})' : ''}'
                      '${ref0.total == 0 ? ' — Chưa có dữ liệu bảng giá.' : ''}',
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                    ),
                  ),
                  Text('Phải thu theo ĐKTT hợp đồng', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  if (scheds.isEmpty) const EmptyView(message: 'Chưa có khoản phải thu nào.'),
                  for (var i = 0; i < scheds.length; i++)
                    _SchedCard(
                      no: i + 1,
                      row: scheds[i],
                      linked: linkedPayments(scheds[i], pays),
                      ctx: ctx,
                      amt: amt,
                      canManage: canManage,
                      onEdit: () => openSched(scheds[i]),
                      onPay: (p) => openPay(scheds[i], p),
                    ),
                  if (unlinked.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Tiền về chưa gắn khoản (${unlinked.length})',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    for (final p in unlinked)
                      ListTile(
                        dense: true,
                        title: Text(amt(p['amount'], '${p['currency_code'] ?? cur}')),
                        subtitle: Text('${fmtDate(p['payment_date'])}  ${p['note'] ?? ''}'),
                      ),
                  ],
                ],
              ),
            ),
            if (canManage)
              Positioned(
                right: 16,
                bottom: 16,
                child: FloatingActionButton.extended(
                  heroTag: 'recv-add',
                  onPressed: () => openSched(),
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm khoản'),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SumCard extends StatelessWidget {
  const _SumCard(this.label, this.value, this.sub, this.color);
  final String label, value, sub;
  final Color color;

  /// Dạng một dòng (điện thoại): nhãn + số phụ bên trái, số tiền bên phải.
  Widget asRow(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text.rich(
            TextSpan(
              text: label,
              children: [
                TextSpan(
                  text: '  $sub',
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                ),
              ],
            ),
          ),
        ),
        Text(
          value,
          style: TextStyle(fontWeight: FontWeight.w700, color: color),
        ),
      ],
    ),
  );
  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
          Text(
            value,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: color),
          ),
          Text(sub, style: const TextStyle(fontSize: 12)),
        ],
      ),
    ),
  );
}

class _SchedCard extends StatelessWidget {
  const _SchedCard({
    required this.no,
    required this.row,
    required this.linked,
    required this.ctx,
    required this.amt,
    required this.canManage,
    required this.onEdit,
    required this.onPay,
  });
  final int no;
  final Json row;
  final List<Json> linked;
  final RecvCtx ctx;
  final String Function(Object? v, [String? cur]) amt;
  final bool canManage;
  final VoidCallback onEdit;
  final void Function(Json? pay) onPay;

  @override
  Widget build(BuildContext context) {
    final cur = '${row['currency_code'] ?? ctx.currency}';
    final due = resolveDueDate(row, ctx.bbDates, ctx.contractDate);
    final st = receivableStatus(row, linked, due);
    final sched = toNum(row['amount']);
    final got = linked.fold<double>(0, (s, p) => s + toNum(p['amount']));
    final diff = sched - got;
    final ratio = ratioOf(row['amount'], ctx.refTotal);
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
            onTap: canManage ? onEdit : null,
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
                      if (st != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
                          child: Text(
                            st.label,
                            style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${amt(row['amount'], cur)}${ratio != null && ctx.showAmounts ? '  ·  ${fmtQty(ratio)}% HĐ' : ''}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (cur != 'VND' && ctx.showAmounts)
                    Text('≈ ${fmtMoney(calcVnd(row['amount'], row['exchange_rate'], cur))} đ (tỷ giá ${fmtQty(row['exchange_rate'])})', style: muted),
                  Text('Thời hạn thu: ${fmtDate(due)}', style: muted),
                  if (reason.isNotEmpty) Text('Nguyên nhân trượt: $reason', style: muted),
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          for (var i = 0; i < linked.length; i++)
            ListTile(
              dense: true,
              visualDensity: VisualDensity.compact,
              leading: const Icon(Icons.payments_outlined, size: 20),
              title: Text(amt(linked[i]['amount'], cur)),
              subtitle: Text([fmtDate(linked[i]['payment_date']), if ('${linked[i]['note'] ?? ''}'.isNotEmpty) '${linked[i]['note']}'].join(' · ')),
              onTap: canManage ? () => onPay(linked[i]) : null,
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Đã thu ${amt(got, cur)} · ${diff < 0 ? 'Thừa' : 'Còn thiếu'} ${amt(diff.abs(), cur)}',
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
                if (canManage) TextButton.icon(onPressed: () => onPay(null), icon: const Icon(Icons.add, size: 18), label: const Text('Đợt tiền về')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
