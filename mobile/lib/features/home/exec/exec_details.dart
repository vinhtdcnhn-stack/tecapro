import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import 'exec_data.dart';

// Chi tiết các thẻ KPI dashboard điều hành — bản app của `pages/dashboard/details/*`.
// Mỗi chi tiết là 1 trang (đẩy vào navigator trong khung app): chip tổng + danh sách
// bảng (tablet) / thẻ (điện thoại); chạm dòng mở HĐ đúng tab, ấn giữ sao chép kèm 🔗.

String contractLink(Json r, String tab, [Map<String, String> extra = const {}]) {
  final q = {'tab': tab, ...extra};
  return Uri(path: '/qlda/${r['contract_out_id']}', queryParameters: q).toString();
}

String money(Object? v) => fmtMoney(toNum(v));
String pct(Object? r) => r == null ? '—' : '${(toNum(r) * 100).round()}%';
String dash(Object? v) => (v == null || '$v'.isEmpty) ? '—' : '$v';

/// Hàng chip tổng (nhãn → giá trị), [danger]/[good] tô màu.
class ExecChips extends StatelessWidget {
  const ExecChips(this.items, {super.key});
  final List<(String, String, Color?)> items;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
    child: Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (l, v, c) in items)
          Container(
            constraints: const BoxConstraints(minWidth: 140),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: (c ?? Theme.of(context).colorScheme.primary).withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(l, style: Theme.of(context).textTheme.bodySmall),
                Text(
                  v,
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: c),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

const kDanger = Color(0xFFDC2626);
const kGood = Color(0xFF16A34A);

Widget _list(
  BuildContext context, {
  required List<Json> rows,
  required List<TableCol<Json>> cols,
  required String Function(Json) title,
  String? Function(Json)? subtitle,
  Widget? header,
  String? Function(Json)? link,
  required String Function(Json) copy,
  String empty = 'Chưa có dữ liệu.',
}) {
  if (rows.isEmpty) {
    return ListView(
      children: [
        ?header,
        EmptyView(message: empty),
      ],
    );
  }
  return AdaptiveTable<Json>(
    rows: rows,
    columns: cols,
    title: title,
    subtitle: subtitle,
    header: header,
    onTap: link == null
        ? null
        : (r) {
            final l = link(r);
            if (l != null) context.push(l);
          },
    wrap: (r, child) => CopyMenu(title: title(r), text: () => copy(r), link: link?.call(r), child: child),
  );
}

List<Json> _sortDesc(List<Json> rows, String key) => [...rows]..sort((a, b) => toNum(b[key]).compareTo(toNum(a[key])));

/// Thẻ "Tổng giá trị hợp đồng": cơ cấu theo trạng thái + HĐ theo giá trị.
class PortfolioDetail extends StatelessWidget {
  const PortfolioDetail({super.key, required this.contracts, required this.byContract});
  final List<Json> contracts;
  final Json? byContract;

  @override
  Widget build(BuildContext context) {
    final rows = _sortDesc(rowsOf(byContract), 'value_vnd');
    return _list(
      context,
      rows: rows,
      header: ExecChips([for (final (s, n, v) in groupByStatus(contracts)) ('${statusLabels[s] ?? s} · $n HĐ', fmtCompact(v), null)]),
      title: (r) => dash(r['contract_no']),
      subtitle: (r) => r['customer_name'] as String?,
      cols: [
        TableCol('Số HĐ', (r) => Text(dash(r['contract_no'])), inCard: false),
        TableCol('Ngày ký', (r) => Text(fmtDate(r['contract_date']))),
        TableCol('CĐT', (r) => Text(dash(r['customer_name'])), flex: 2, inCard: false),
        TableCol('Trước VAT', (r) => Text(money(r['value_before_vnd'])), numeric: true),
        TableCol('Sau VAT', (r) => Text(money(r['value_vnd'])), numeric: true),
        TableCol('Dự án', (r) => Text(dash(r['project_name'])), flex: 2),
        TableCol('PM', (r) => Text(dash(r['pm_name']))),
      ],
      link: (r) => contractLink(r, 'contract-info'),
      copy: (r) =>
          '📌 ${[if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['project_name'], r['customer_name']].whereType<Object>().join(' › ')}'
          ' — Ngày ký: ${fmtDate(r['contract_date'])}, Giá trị trước VAT: ${money(r['value_before_vnd'])} đ, '
          'Giá trị sau VAT: ${money(r['value_vnd'])} đ, PM: ${dash(r['pm_name'])}',
      empty: 'Chưa có dữ liệu hợp đồng.',
    );
  }
}

/// Thẻ "Doanh thu đã thu": chủ đầu tư theo số đã thu.
class CollectedDetail extends StatelessWidget {
  const CollectedDetail({super.key, required this.byCustomer});
  final Json? byCustomer;

  @override
  Widget build(BuildContext context) {
    final t = (byCustomer?['totals'] as Map?) ?? const {};
    return _list(
      context,
      rows: _sortDesc(rowsOf(byCustomer), 'paid_vnd'),
      header: ExecChips([
        ('Tổng đã thu', '${money(t['total_paid'])} đ', kGood),
        ('Đã xuất hóa đơn', '${money(t['total_invoiced'])} đ', null),
        ('Tỷ lệ thu chung', pct(t['collection_ratio']), null),
      ]),
      title: (r) => dash(r['customer_name']),
      cols: [
        TableCol('Chủ đầu tư', (r) => Text(dash(r['customer_name'])), flex: 3, inCard: false),
        TableCol('Số HĐ', (r) => Text('${r['total_contracts'] ?? 0}'), numeric: true),
        TableCol('Giá trị', (r) => Text(money(r['value_vnd'])), numeric: true, flex: 2),
        TableCol('Đã thu', (r) => Text(money(r['paid_vnd'])), numeric: true, flex: 2),
        TableCol('Còn nợ', (r) => Text(money(r['outstanding_vnd'])), numeric: true, flex: 2),
        TableCol('Tỷ lệ thu', (r) => Text(pct(r['collection_ratio'])), numeric: true),
      ],
      copy: (r) =>
          '📌 ${dash(r['customer_name'])} — Giá trị: ${money(r['value_vnd'])} đ, Đã thu: ${money(r['paid_vnd'])} đ, '
          'Còn nợ: ${money(r['outstanding_vnd'])} đ (tỷ lệ thu ${pct(r['collection_ratio'])}, ${r['total_contracts']} HĐ)',
    );
  }
}

/// Thẻ "Công nợ phải thu": 2 tab — theo chủ đầu tư / hợp đồng còn nợ.
class OutstandingDetail extends StatelessWidget {
  const OutstandingDetail({super.key, required this.byCustomer, required this.byContract});
  final Json? byCustomer, byContract;

  @override
  Widget build(BuildContext context) {
    final t = (byCustomer?['totals'] as Map?) ?? const {};
    final chips = ExecChips([
      ('Tổng công nợ', '${money(t['total_outstanding'])} đ', null),
      ('Trong hạn', '${money(t['in_term'])} đ', kGood),
      ('Quá hạn', '${money(t['overdue'])} đ', kDanger),
    ]);
    bool owing(Json r) => toNum(r['outstanding_vnd']) > 0;
    final cust = _sortDesc(rowsOf(byCustomer).where(owing).toList(), 'outstanding_vnd');
    final con = _sortDesc(rowsOf(byContract).where(owing).toList(), 'outstanding_vnd');
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const TabBar(
            tabs: [
              Tab(text: 'Theo chủ đầu tư'),
              Tab(text: 'Hợp đồng còn nợ'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _list(
                  context,
                  rows: cust,
                  header: chips,
                  title: (r) => dash(r['customer_name']),
                  cols: [
                    TableCol('Chủ đầu tư', (r) => Text(dash(r['customer_name'])), flex: 3, inCard: false),
                    TableCol('Số HĐ', (r) => Text('${r['total_contracts'] ?? 0}'), numeric: true),
                    TableCol('Còn nợ (VNĐ)', (r) => Text(money(r['outstanding_vnd'])), numeric: true, flex: 2),
                  ],
                  copy: (r) => '📌 ${dash(r['customer_name'])} — Còn nợ: ${money(r['outstanding_vnd'])} đ (${r['total_contracts']} HĐ)',
                  empty: 'Không có công nợ.',
                ),
                _list(
                  context,
                  rows: con,
                  header: chips,
                  title: (r) => dash(r['contract_no']),
                  subtitle: (r) => r['customer_name'] as String?,
                  cols: [
                    TableCol('Số HĐ', (r) => Text(dash(r['contract_no'])), inCard: false),
                    TableCol('Chủ đầu tư', (r) => Text(dash(r['customer_name'])), flex: 2, inCard: false),
                    TableCol('Còn nợ', (r) => Text(money(r['outstanding_vnd'])), numeric: true),
                    TableCol('Hạn cuối', (r) => Text(fmtDate(r['last_due']))),
                    TableCol('Quá hạn', (r) => Text(toNum(r['days_overdue']) > 0 ? '${r['days_overdue']} ngày' : '—'), numeric: true),
                    TableCol('Trạng thái', (r) => Text(dash(r['status']))),
                  ],
                  link: (r) => contractLink(r, 'contract-debt'),
                  copy: (r) =>
                      '📌 ${[if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['customer_name']].whereType<Object>().join(' › ')}'
                      ' — Còn nợ: ${money(r['outstanding_vnd'])} đ'
                      '${toNum(r['days_overdue']) > 0 ? ' (quá hạn ${r['days_overdue']} ngày)' : ''}, ${r['status'] ?? ''}',
                  empty: 'Không có hợp đồng còn nợ.',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

final _overdueRecvProvider = FutureProvider.autoDispose.family<Json, String?>(
  (ref, asOf) => ref.read(apiProvider).get<Json>('/reports/overdue-receivables', query: {'basis': 'actual', 'asOf': ?asOf}, conditional: true),
);

/// Thẻ "Nợ quá hạn": tải lười khoản phải thu quá hạn (theo tiến độ thực).
class OverdueDebtDetail extends ConsumerWidget {
  const OverdueDebtDetail({super.key, this.asOf});
  final String? asOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView(
      value: ref.watch(_overdueRecvProvider(asOf)),
      onRetry: () => ref.invalidate(_overdueRecvProvider(asOf)),
      data: (data) {
        final rows = rowsOf(data).where((r) => toNum(r['days_overdue']) > 0).toList();
        final total = rows.fold(0.0, (s, r) => s + toNum(r['remaining_vnd']));
        return _list(
          context,
          rows: rows,
          header: ExecChips([('Tổng nợ quá hạn', '${money(total)} đ', kDanger), ('Số khoản', '${rows.length}', null)]),
          title: (r) => dash(r['contract_no']),
          subtitle: (r) => r['customer_name'] as String?,
          cols: [
            TableCol('Chủ đầu tư', (r) => Text(dash(r['customer_name'])), flex: 2, inCard: false),
            TableCol('Số HĐ', (r) => Text(dash(r['contract_no'])), inCard: false),
            TableCol('Nội dung', (r) => Text(dash(r['description'])), flex: 2),
            TableCol('Còn nợ (VNĐ)', (r) => Text(money(r['remaining_vnd'])), numeric: true),
            TableCol('Hạn TT', (r) => Text(fmtDate(r['due_date']))),
            TableCol('Quá hạn', (r) => Text('${r['days_overdue']} ngày', style: const TextStyle(color: kDanger)), numeric: true),
            TableCol('Nhóm nợ', (r) => Text(dash(r['tier_label']))),
          ],
          link: (r) => contractLink(r, 'contract-debt'),
          copy: (r) =>
              '📌 ${[if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['customer_name'], r['description']].whereType<Object>().join(' › ')}'
              ' — Còn nợ: ${money(r['remaining_vnd'])} đ, Hạn TT: ${fmtDate(r['due_date'])} (quá hạn ${r['days_overdue']} ngày, ${r['tier_label'] ?? ''})',
          empty: 'Không có khoản nợ quá hạn. 🎉',
        );
      },
    );
  }
}

/// Thẻ "Công việc quá hạn": việc HĐ quá hạn toàn hệ thống.
class OverdueTasksDetail extends StatelessWidget {
  const OverdueTasksDetail({super.key, required this.overdueTasks});
  final Json? overdueTasks;

  @override
  Widget build(BuildContext context) {
    final rows = rowsOf(overdueTasks);
    String link(Json r) => contractLink(r, 'contract-tasks', {'taskId': '${r['id']}'});
    return _list(
      context,
      rows: rows,
      header: ExecChips([('Tổng việc quá hạn', '${rows.length}', kDanger)]),
      title: (r) => dash(r['title']),
      subtitle: (r) => [r['contract_no'], r['customer_name']].whereType<Object>().join(' · '),
      cols: [
        TableCol('Công việc', (r) => Text(dash(r['title'])), flex: 3, inCard: false),
        TableCol('Số HĐ', (r) => Text(dash(r['contract_no'])), inCard: false),
        TableCol('Bộ phận', (r) => Text(dash(r['department_name']))),
        TableCol('Phụ trách', (r) => Text(dash(r['assigned_to_name']))),
        TableCol('Hạn', (r) => Text(fmtDate(r['due_date']))),
        TableCol('Quá hạn', (r) => Text('${r['days_overdue']} ngày', style: const TextStyle(color: kDanger)), numeric: true),
        TableCol('Trạng thái', (r) => Text(dash(r['status']))),
      ],
      link: link,
      copy: (r) {
        final meta = [r['department_name'], if (r['assigned_to_name'] != null) 'phụ trách ${r['assigned_to_name']}'].whereType<Object>();
        return '📌 ${[if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['customer_name'], r['title'] ?? 'Công việc'].whereType<Object>().join(' › ')}'
            ' — Hạn: ${fmtDate(r['due_date'])} (quá hạn ${r['days_overdue']} ngày)${meta.isEmpty ? '' : ', ${meta.join(', ')}'}, ${r['status'] ?? ''}';
      },
      empty: 'Không có công việc quá hạn. 🎉',
    );
  }
}

/// Thẻ "Doanh thu xuất HĐ {năm}": đã xuất hóa đơn theo hợp đồng (lũy kế).
class RevenueDetail extends StatelessWidget {
  const RevenueDetail({super.key, required this.cashflow, required this.byContract});
  final Json? cashflow, byContract;

  @override
  Widget build(BuildContext context) {
    final rows = _sortDesc(rowsOf(byContract).where((r) => toNum(r['invoiced_vnd']) > 0).toList(), 'invoiced_vnd');
    return _list(
      context,
      rows: rows,
      header: ExecChips([('Doanh thu xuất HĐ ${cashflow?['year'] ?? DateTime.now().year}', '${money(cashflow?['revenue_ytd'])} đ', null)]),
      title: (r) => dash(r['contract_no']),
      subtitle: (r) => r['customer_name'] as String?,
      cols: [
        TableCol('Số HĐ', (r) => Text(dash(r['contract_no'])), inCard: false),
        TableCol('Dự án', (r) => Text(dash(r['project_name'])), flex: 2),
        TableCol('Chủ đầu tư', (r) => Text(dash(r['customer_name'])), flex: 2, inCard: false),
        TableCol('Giá trị HĐ', (r) => Text(money(r['value_vnd'])), numeric: true),
        TableCol('Đã xuất HĐ', (r) => Text(money(r['invoiced_vnd'])), numeric: true),
        TableCol('Ngày ký', (r) => Text(fmtDate(r['contract_date']))),
      ],
      link: (r) => contractLink(r, 'contract-invoice'),
      copy: (r) =>
          '📌 ${[if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['project_name'], r['customer_name']].whereType<Object>().join(' › ')}'
          ' — Giá trị HĐ: ${money(r['value_vnd'])} đ, Đã xuất HĐ: ${money(r['invoiced_vnd'])} đ, Ngày ký: ${fmtDate(r['contract_date'])}',
      empty: 'Chưa có hóa đơn nào được xuất.',
    );
  }
}

/// Dùng chung cho các danh sách ở file chi tiết khác.
Widget execList(
  BuildContext context, {
  required List<Json> rows,
  required List<TableCol<Json>> cols,
  required String Function(Json) title,
  String? Function(Json)? subtitle,
  Widget? header,
  String? Function(Json)? link,
  required String Function(Json) copy,
  String empty = 'Chưa có dữ liệu.',
}) => _list(context, rows: rows, cols: cols, title: title, subtitle: subtitle, header: header, link: link, copy: copy, empty: empty);
