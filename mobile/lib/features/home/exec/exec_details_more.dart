import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import 'exec_data.dart';
import 'exec_details.dart';

/// Cuối tháng (yyyy-mm-dd) của tháng chứa [iso], hoặc tháng hiện tại.
String endOfMonth([String? iso]) {
  final base = iso == null ? DateTime.now() : DateTime.parse(iso);
  final last = DateTime(base.year, base.month + 1, 0);
  return '${last.year}-${last.month.toString().padLeft(2, '0')}-${last.day.toString().padLeft(2, '0')}';
}

final _cashflowMonthProvider = FutureProvider.autoDispose.family<(List<Json>, List<Json>), String?>((ref, asOf) async {
  final api = ref.read(apiProvider);
  final to = endOfMonth(asOf);
  final r = await Future.wait([
    api.get<Json>('/reports/receivables', query: {'to': to, 'basis': 'actual', 'asOf': ?asOf}, conditional: true),
    api.get<Json>('/reports/payables', query: {'to': to, 'asOf': ?asOf}, conditional: true),
  ]);
  bool left(Json x) => toNum(x['remaining_vnd']) > 0;
  return (rowsOf(r[0]).where(left).toList(), rowsOf(r[1]).where(left).toList());
});

/// Thẻ "Dự kiến thu / chi tháng": khoản phải thu & phải trả NCC đến hạn trong tháng.
class CashflowMonthDetail extends ConsumerWidget {
  const CashflowMonthDetail({super.key, this.asOf});
  final String? asOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView(
      value: ref.watch(_cashflowMonthProvider(asOf)),
      onRetry: () => ref.invalidate(_cashflowMonthProvider(asOf)),
      data: (d) {
        final (recv, pay) = d;
        final rt = recv.fold(0.0, (s, r) => s + toNum(r['remaining_vnd']));
        final pt = pay.fold(0.0, (s, r) => s + toNum(r['remaining_vnd']));
        final chips = ExecChips([
          ('Dự kiến THU', '${money(rt)} đ', kGood),
          ('Dự kiến CHI', '${money(pt)} đ', kDanger),
          ('Chênh lệch ròng', '${money(rt - pt)} đ', null),
        ]);
        return DefaultTabController(
          length: 2,
          child: Column(
            children: [
              TabBar(
                tabs: [
                  Tab(text: 'Phải thu (${recv.length})'),
                  Tab(text: 'Phải trả NCC (${pay.length})'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    execList(
                      context,
                      rows: recv,
                      header: chips,
                      title: (r) => dash(r['contract_no']),
                      subtitle: (r) => r['customer_name'] as String?,
                      cols: [
                        TableCol('Chủ đầu tư', (r) => Text(dash(r['customer_name'])), flex: 2, inCard: false),
                        TableCol('Số HĐ', (r) => Text(dash(r['contract_no'])), inCard: false),
                        TableCol('Nội dung', (r) => Text(dash(r['description'])), flex: 2),
                        TableCol('Còn thu (VNĐ)', (r) => Text(money(r['remaining_vnd'])), numeric: true),
                        TableCol('Hạn', (r) => Text(fmtDate(r['due_date']))),
                      ],
                      link: (r) => contractLink(r, 'contract-debt'),
                      copy: (r) =>
                          '📌 ${[if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['customer_name'], r['description']].whereType<Object>().join(' › ')}'
                          ' — Còn thu: ${money(r['remaining_vnd'])} đ, Hạn: ${fmtDate(r['due_date'])}',
                      empty: 'Không có khoản phải thu đến hạn.',
                    ),
                    execList(
                      context,
                      rows: pay,
                      header: chips,
                      title: (r) => dash(r['contract_no']),
                      subtitle: (r) => r['supplier_name'] as String?,
                      cols: [
                        TableCol('Nhà cung cấp', (r) => Text(dash(r['supplier_name'])), flex: 2, inCard: false),
                        TableCol('Số HĐ nhập', (r) => Text(dash(r['contract_no'])), inCard: false),
                        TableCol('Nội dung', (r) => Text(dash(r['description'])), flex: 2),
                        TableCol('Còn trả (VNĐ)', (r) => Text(money(r['remaining_vnd'])), numeric: true),
                        TableCol('Hạn', (r) => Text(fmtDate(r['due_date']))),
                      ],
                      link: (r) =>
                          r['contract_out_id'] == null ? null : contractLink(r, 'purchase-contract-info', {'inId': '${r['contract_in_id']}'}),
                      copy: (r) =>
                          '📌 ${[if (r['contract_no'] != null) 'HĐ nhập ${r['contract_no']}', r['supplier_name'], r['description']].whereType<Object>().join(' › ')}'
                          ' — Còn trả: ${money(r['remaining_vnd'])} đ, Hạn: ${fmtDate(r['due_date'])}',
                      empty: 'Không có khoản phải trả đến hạn.',
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Thẻ "Giá trị HĐ ký năm": biểu đồ cột 12 tháng gần nhất + bảng theo tháng.
class MomentumDetail extends StatelessWidget {
  const MomentumDetail({super.key, required this.contracts});
  final List<Json> contracts;

  @override
  Widget build(BuildContext context) {
    final months = signedByMonth(contracts);
    final year = DateTime.now().year;
    final max = months.fold(1.0, (m, e) => e.$2 > m ? e.$2 : m);
    final color = Theme.of(context).colorScheme.primary;
    final muted = Theme.of(context).colorScheme.outline;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        ExecChips([
          ('Giá trị HĐ ký năm nay', fmtCompact(signedYearVnd(contracts, year)), null),
          ('Số HĐ ký năm nay', '${signedYearCount(contracts, year)}', null),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text('Giá trị HĐ ký theo tháng (12 tháng gần nhất)', style: Theme.of(context).textTheme.titleSmall),
        ),
        SizedBox(
          height: 200,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (label, v, n) in months)
                  Expanded(
                    child: Tooltip(
                      message: '$label: ${fmtMoney(v)} đ · $n HĐ',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          FittedBox(
                            child: Text(v > 0 ? fmtCompact(v).replaceAll(' triệu', 'tr') : '', style: TextStyle(fontSize: 10, color: muted)),
                          ),
                          const SizedBox(height: 2),
                          Container(
                            height: 140 * (v / max),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            child: Text(label, style: TextStyle(fontSize: 10, color: muted)),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const Divider(),
        for (final (label, v, n) in months.reversed)
          CopyMenu(
            title: 'Đà ký HĐ $label',
            text: () => '📌 Đà ký HĐ $label — $n HĐ, Giá trị: ${fmtMoney(v)} đ',
            child: ListTile(
              dense: true,
              title: Text('Tháng $label'),
              subtitle: Text('$n HĐ ký'),
              trailing: Text('${fmtMoney(v)} đ', style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ),
      ],
    );
  }
}

enum TenderVariant { estimate, result, due }

/// Chi tiết chung cho 4 thẻ Đấu thầu: danh sách gói; chạm → mở gói thầu.
class TenderListDetail extends StatelessWidget {
  const TenderListDetail({super.key, required this.rows, required this.variant});
  final List<Json> rows;
  final TenderVariant variant;

  @override
  Widget build(BuildContext context) {
    final total = rows.fold(0.0, (s, r) => s + toNum(r['estimate_vnd']));
    if (rows.isEmpty) return const EmptyView(message: 'Không có gói thầu nào.');
    return execList(
      context,
      rows: rows,
      header: ExecChips([('Số gói', '${rows.length}', null), if (variant != TenderVariant.due) ('Tổng dự toán (VNĐ)', fmtCompact(total), null)]),
      title: (r) => dash(r['package_name']),
      subtitle: (r) => r['investor'] as String?,
      cols: [
        TableCol('Tên gói thầu', (r) => Text(dash(r['package_name'])), flex: 3, inCard: false),
        TableCol('Chủ đầu tư', (r) => Text(dash(r['investor'])), flex: 2, inCard: false),
        TableCol('Dự toán (VNĐ)', (r) => Text(fmtCompact(r['estimate_vnd'])), numeric: true),
        TableCol('Ngày nộp', (r) => Text(fmtDate(r['submit_date']))),
        switch (variant) {
          TenderVariant.result => TableCol('Kết quả', (r) => Text(dash(r['result']))),
          TenderVariant.due => TableCol('Còn lại', (r) => Text('${r['days_left']} ngày'), numeric: true),
          TenderVariant.estimate => TableCol('Trạng thái', (r) => Text(dash(r['workflow_status']))),
        },
      ],
      link: (r) => '/cong-viec/dau-thau/goi/${r['id']}',
      copy: (r) =>
          '📌 Gói thầu ${dash(r['package_name'])} — CĐT: ${dash(r['investor'])}, '
          'Dự toán: ${fmtMoney(toNum(r['estimate_vnd']))} đ, Ngày nộp: ${fmtDate(r['submit_date'])}',
    );
  }
}
