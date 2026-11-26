import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/auth/auth_controller.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_range_sheet.dart';
import '../widgets/stat_card.dart';
import 'exec_data.dart';
import 'exec_details.dart';
import 'exec_details_more.dart';

/// "Tổng quan hệ thống" — dashboard điều hành (Giám đốc/BGĐ), bản app của `Dashboard.jsx`:
/// 12 thẻ KPI (tiền, rủi ro, đấu thầu); bấm thẻ mở chi tiết. Lọc theo khoảng ngày ký
/// (lưu máy) và "xem tại thời điểm" (không lưu).
class ExecDashboard extends ConsumerWidget {
  const ExecDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final asOf = ref.watch(dashAsOfProvider);
    final range = ref.watch(dashRangeProvider);
    final value = ref.watch(execDataProvider);
    final t = Theme.of(context);

    final head = [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Text(
          '${[user?.fullName, user?.departmentName].whereType<String>().join(' — ')}\n'
          'Số liệu cập nhật ngày ${fmtDate(asOf ?? todayIso())} · bấm vào từng thẻ để xem chi tiết',
          style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.outline),
        ),
      ),
      if (asOf != null)
        Container(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
          decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(8)),
          child: Row(
            children: [
              Expanded(child: Text('🕐 Đang xem số liệu tại ngày ${fmtDate(asOf)} (xem lại quá khứ)')),
              TextButton(onPressed: () => ref.read(dashAsOfProvider.notifier).set(null), child: const Text('Về hiện tại')),
            ],
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionChip(avatar: const Icon(Icons.date_range, size: 18), label: Text(range.label), onPressed: () => _pickRange(context, ref, range)),
            ActionChip(
              avatar: const Icon(Icons.history, size: 18),
              label: Text(asOf == null ? 'Xem tại thời điểm' : 'Tại ${fmtDate(asOf)}'),
              onPressed: () => _pickAsOf(context, ref, asOf),
            ),
          ],
        ),
      ),
    ];

    return RefreshIndicator(
      onRefresh: () => ref.refresh(execDataProvider.future),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          ...head,
          if (value.hasError && !value.hasValue)
            ErrorView(error: value.error!, onRetry: () => ref.invalidate(execDataProvider))
          else if (!value.hasValue)
            const Padding(
              padding: EdgeInsets.all(48),
              child: Center(child: CircularProgressIndicator()),
            )
          else
            StatGrid(children: [for (final c in execCards(context, value.requireValue, asOf)) c.stat]),
        ],
      ),
    );
  }

  Future<void> _pickAsOf(BuildContext context, WidgetRef ref, String? asOf) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.tryParse(asOf ?? '') ?? now,
      firstDate: DateTime(2015),
      lastDate: now,
      helpText: 'Xem số liệu tại ngày',
    );
    if (d == null) return;
    final iso = '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    ref.read(dashAsOfProvider.notifier).set(iso == todayIso() ? null : iso);
  }

  Future<void> _pickRange(BuildContext context, WidgetRef ref, DashRange cur) => showDateRangeSheet(
    context,
    title: 'Khoảng ngày ký hợp đồng',
    initial: cur,
    onPick: (r) => ref.read(dashRangeProvider.notifier).set(r),
    defaultRange: defaultDashRange(),
    defaultLabel: 'Mặc định (3 năm gần nhất)',
  );
}

/// Một thẻ KPI: [stat] hiện trên lưới, [detail] là trang chi tiết (route `/tong-quan/:key`).
class ExecCard {
  const ExecCard(this.key, this.title, this.detail, this.stat);
  final String key, title;
  final Widget Function() detail;
  final StatCard stat;
}

List<ExecCard> execCards(BuildContext context, (ExecData, List<Json>) v, String? asOf) {
  final (d, asOfAll) = v;
  final brand = Theme.of(context).colorScheme.primary;
  String m(Object? n) => n == null ? '—' : fmtCompact(n);
  Map bt(Json? j) => (j?['totals'] as Map?) ?? const {};
  final cf = d.cashflow, td = d.tender;
  final year = int.tryParse('${cf?['year'] ?? ''}') ?? (asOf != null ? int.parse(asOf.substring(0, 4)) : DateTime.now().year);
  Map tg(String k) => (td?[k] as Map?) ?? const {};
  List<Json> trows(String k) => rowsOf(Map<String, dynamic>.from(tg(k)));
  final won = toNum(tg('winrate')['won']).toInt(), lost = toNum(tg('winrate')['lost']).toInt();

  ExecCard card(
    String key,
    String icon,
    String label,
    String value,
    Color color,
    Widget Function() detail, {
    String? sub,
    bool danger = false,
    String? title,
  }) => ExecCard(
    key,
    title ?? label,
    detail,
    StatCard(icon: icon, label: label, value: value, color: color, sub: sub, danger: danger, onTap: () => context.push('/tong-quan/$key')),
  );

  return [
    card(
      'portfolio',
      '📊',
      'Tổng giá trị hợp đồng',
      m(bt(d.byContract)['value']),
      brand,
      () => PortfolioDetail(contracts: d.contracts, byContract: d.byContract),
      sub: '${d.contracts.length} hợp đồng',
    ),
    card(
      'collected',
      '💰',
      'Doanh thu đã thu',
      m(bt(d.byCustomer)['total_paid']),
      const Color(0xFF16A34A),
      () => CollectedDetail(byCustomer: d.byCustomer),
      sub: d.byCustomer == null ? null : 'Tỷ lệ thu ${pct(bt(d.byCustomer)['collection_ratio'])}',
    ),
    card(
      'outstanding',
      '🧾',
      'Công nợ phải thu',
      m(bt(d.byCustomer)['total_outstanding']),
      const Color(0xFF2563EB),
      () => OutstandingDetail(byCustomer: d.byCustomer, byContract: d.byContract),
    ),
    card(
      'overdueDebt',
      '⚠️',
      'Nợ quá hạn',
      m(cf?['overdue_total_vnd']),
      kDanger,
      () => OverdueDebtDetail(asOf: asOf),
      sub: cf == null ? null : '${cf['overdue_count'] ?? 0} khoản',
      danger: true,
    ),
    card(
      'overdueTasks',
      '⏰',
      'Công việc quá hạn',
      d.overdueTasks == null ? '—' : '${d.overdueTasks!['count'] ?? 0}',
      kDanger,
      () => OverdueTasksDetail(overdueTasks: d.overdueTasks),
      sub: 'công việc cần xử lý',
      danger: true,
    ),
    card(
      'revenue',
      '📈',
      'Doanh thu xuất HĐ $year',
      m(cf?['revenue_ytd']),
      const Color(0xFF0891B2),
      () => RevenueDetail(cashflow: cf, byContract: d.byContract),
      title: 'Doanh thu xuất hóa đơn năm $year',
    ),
    card(
      'cashflowMonth',
      '🔁',
      asOf != null ? 'Dự kiến thu / chi (tháng của ngày xem)' : 'Dự kiến thu / chi tháng này',
      cf == null ? '—' : fmtCompact(cf['expected_receipt_month']),
      const Color(0xFF7C3AED),
      () => CashflowMonthDetail(asOf: asOf),
      sub: cf == null ? null : 'Chi dự kiến ${fmtCompact(cf['expected_payment_month'])}',
      title: 'Dự kiến thu / chi trong tháng',
    ),
    card(
      'momentum',
      '✍️',
      'Giá trị HĐ ký năm $year',
      fmtCompact(signedYearVnd(asOfAll, year)),
      const Color(0xFFD97706),
      () => MomentumDetail(contracts: asOfAll),
      sub: '${signedYearCount(asOfAll, year)} hợp đồng ký mới',
      title: 'Đà ký hợp đồng',
    ),
    card(
      'tenderActive',
      '📋',
      'Gói đang theo dõi',
      td == null ? '—' : '${tg('active')['count'] ?? 0}',
      brand,
      () => TenderListDetail(rows: trows('active'), variant: TenderVariant.estimate),
      sub: td == null ? null : 'Dự toán ${fmtCompact(tg('active')['estimate_vnd'])}',
      title: 'Gói thầu đang theo dõi',
    ),
    card(
      'tenderWinRate',
      '🏆',
      'Tỷ lệ trúng thầu',
      td == null ? '—' : '${tg('winrate')['rate'] ?? 0}%',
      const Color(0xFF16A34A),
      () => TenderListDetail(rows: trows('winrate'), variant: TenderVariant.result),
      sub: td == null ? null : '$won/${won + lost} gói có kết quả',
    ),
    card(
      'tenderWonValue',
      '💵',
      'Giá trị trúng thầu',
      td == null ? '—' : fmtCompact(tg('won')['estimate_vnd']),
      const Color(0xFF0891B2),
      () => TenderListDetail(rows: trows('won'), variant: TenderVariant.result),
      sub: td == null ? null : '${tg('won')['count'] ?? 0} gói trúng',
    ),
    card(
      'tenderDueSoon',
      '⏰',
      'Gói sắp đến hạn nộp',
      td == null ? '—' : '${tg('upcoming')['count'] ?? 0}',
      kDanger,
      () => TenderListDetail(rows: trows('upcoming'), variant: TenderVariant.due),
      sub: 'trong 7 ngày tới',
      danger: true,
    ),
  ];
}

/// Trang chi tiết 1 thẻ KPI (đi bằng go_router để nút quay lại của khung app hoạt động và
/// có thể mở thẳng bằng link). Số liệu lấy lại từ execDataProvider (đã cache).
class ExecCardPage extends ConsumerWidget {
  const ExecCardPage({super.key, required this.card});
  final String card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asOf = ref.watch(dashAsOfProvider);
    return AsyncView(
      value: ref.watch(execDataProvider),
      onRetry: () => ref.invalidate(execDataProvider),
      data: (v) {
        final c = execCards(context, v, asOf).where((e) => e.key == card).firstOrNull;
        if (c == null) return const EmptyView(message: 'Không tìm thấy thẻ này.');
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(c.title, style: Theme.of(context).textTheme.titleMedium),
            ),
            Expanded(child: c.detail()),
          ],
        );
      },
    );
  }
}
