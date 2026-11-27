import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../../core/ui/money_input.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import '../home/widgets/stat_card.dart';
import 'acc_data.dart';
import 'acc_widgets.dart';

/// Tổng hợp công nợ theo khách hàng — chạm KH bung danh sách hợp đồng; chạm HĐ mở tab
/// Công nợ. Tìm theo mã/tên KH hoặc số HĐ/dự án (khớp qua HĐ con thì chỉ hiện HĐ khớp).
class AccDebtSummaryView extends ConsumerStatefulWidget {
  const AccDebtSummaryView({super.key});
  @override
  ConsumerState<AccDebtSummaryView> createState() => _AccDebtSummaryViewState();
}

class _AccDebtSummaryViewState extends ConsumerState<AccDebtSummaryView> {
  String _q = '';
  String? _open;

  @override
  Widget build(BuildContext context) {
    return AccReportFrame(
      toolbar: AccToolbar(
        children: [AccSearchField(hint: 'Tìm mã/tên KH, số HĐ, dự án...', onChanged: (v) => setState(() => _q = v))],
      ),
      body: AsyncView<(Json, List<Json>)>(
        value: ref.watch(accDebtProvider),
        onRetry: () => ref.invalidate(accDebtProvider),
        data: (d) {
          final (cu, contracts) = d;
          final custs = accRows(cu);
          final totals = cu['totals'] as Map?;
          final kw = foldVi(_q.trim());
          bool custHit(Json c) => kw.isEmpty || [c['customer_code'], c['customer_name']].any((v) => v != null && foldVi(v).contains(kw));
          bool conHit(Json k) => kw.isEmpty || [k['contract_no'], k['project_name']].any((v) => v != null && foldVi(v).contains(kw));
          List<Json> kidsAll(Json c) => contracts.where((k) => '${k['customer_id']}' == '${c['customer_id']}').toList();
          List<Json> kidsFor(Json c) => custHit(c) ? kidsAll(c) : kidsAll(c).where(conHit).toList();
          final shown = custs.where((c) => custHit(c) || kidsAll(c).any(conHit)).toList();
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(accDebtProvider),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 32),
              children: [
                if (totals != null)
                  StatGrid(
                    children: [
                      StatCard(label: 'Tổng giá trị HĐ', value: '${accMoney(totals['total_value'])} đ', color: Theme.of(context).colorScheme.primary),
                      StatCard(label: 'Tổng đã thu', value: '${accMoney(totals['total_paid'])} đ', color: const Color(0xFF16A34A)),
                      StatCard(label: 'Tổng công nợ phải thu', value: '${accMoney(totals['total_outstanding'])} đ', color: const Color(0xFF2563EB)),
                      StatCard(label: 'Công nợ trong hạn', value: '${accMoney(totals['in_term'])} đ', color: const Color(0xFF0891B2)),
                      StatCard(label: 'Công nợ quá hạn', value: '${accMoney(totals['overdue'])} đ', color: const Color(0xFFDC2626)),
                      StatCard(label: 'Tỷ lệ thu hồi', value: accPct(totals['collection_ratio']), color: const Color(0xFF7C3AED)),
                    ],
                  ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text('Tổng hợp theo khách hàng — chạm để xem hợp đồng', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: EmptyView(message: kw.isEmpty ? 'Chưa có dữ liệu.' : 'Không có khách hàng nào khớp tìm kiếm.'),
                  ),
                for (final c in shown)
                  _CustomerCard(
                    c: c,
                    kids: kidsFor(c),
                    open: kw.isNotEmpty || _open == '${c['customer_id']}',
                    onToggle: () => setState(() => _open = _open == '${c['customer_id']}' ? null : '${c['customer_id']}'),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({required this.c, required this.kids, required this.open, required this.onToggle});
  final Json c;
  final List<Json> kids;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CopyMenu(
            title: '${c['customer_name'] ?? 'Khách hàng'}',
            text: () => accCustomerCopy(c),
            child: ListTile(
              leading: Icon(open ? Icons.expand_more : Icons.chevron_right),
              title: Text('${c['customer_name'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                [
                  if ('${c['customer_code'] ?? ''}'.isNotEmpty) '${c['customer_code']}',
                  '${c['total_contracts'] ?? 0} HĐ',
                  'Giá trị ${accMoney(c['value_vnd'])}',
                  'Đã thu ${accMoney(c['paid_vnd'])}',
                  'Còn nợ ${accMoney(c['outstanding_vnd'])}',
                ].join(' · '),
              ),
              trailing: CinPill(accPct(c['collection_ratio']), const (Color(0xFFFEF9C3), Color(0xFF854D0E))),
              onTap: onToggle,
            ),
          ),
          if (open)
            for (final k in kids)
              CopyMenu(
                title: '${k['contract_no'] ?? k['project_name'] ?? 'Hợp đồng'}',
                text: () => accDebtContractCopy(k),
                link: accContractLink(k, 'contract-debt'),
                child: ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 56, right: 16),
                  title: Text('${k['contract_no'] ?? '—'}${'${k['project_name'] ?? ''}'.isEmpty ? '' : ' · ${k['project_name']}'}'),
                  subtitle: Text(
                    'Ngày HĐ ${accDate(k['contract_date'])} · Giá trị ${accMoney(k['value_vnd'])} · Đã thu ${accMoney(k['paid_vnd'])} · Công nợ ${accMoney(k['outstanding_vnd'])}',
                    style: muted,
                  ),
                  trailing: CinPill(
                    '${k['status'] ?? ''}${toNum(k['days_overdue']) > 0 ? ' ${k['days_overdue']}n' : ''}',
                    accStatusColor(k['status']),
                  ),
                  onTap: () => context.push(accContractLink(k, 'contract-debt')),
                ),
              ),
        ],
      ),
    );
  }
}

/// Tổng kết tiến độ thu: số ngày chậm theo mốc nợ lâu nhất; lọc "Còn phải thu" > / ≤.
class AccProgressView extends ConsumerStatefulWidget {
  const AccProgressView({super.key});
  @override
  ConsumerState<AccProgressView> createState() => _AccProgressViewState();
}

class _AccProgressViewState extends ConsumerState<AccProgressView> {
  String _q = '', _min = '', _max = '';
  int _reset = 0; // đổi key ô số khi "Xoá lọc"
  static const _fields = ['contract_no', 'customer_name', 'project_name'];

  List<Json> _apply(List<Json> rows) {
    final min = num.tryParse(_min), max = num.tryParse(_max);
    return accSearch(rows, _fields, _q).where((r) {
      final v = toNum(r['remaining_vnd']);
      if (min != null && !(v > min)) return false;
      if (max != null && !(v <= max)) return false;
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final has = _q.trim().isNotEmpty || _min.isNotEmpty || _max.isNotEmpty;
    return AccReportFrame(
      toolbar: AccToolbar(
        children: [
          AccSearchField(key: ValueKey('q$_reset'), hint: 'Tìm số HĐ, CĐT, dự án...', onChanged: (v) => setState(() => _q = v)),
          SizedBox(
            width: 170,
            child: MoneyInput(
              key: ValueKey('min$_reset'),
              label: 'Còn phải thu >',
              integer: true,
              value: null,
              onChanged: (v) => setState(() => _min = v),
            ),
          ),
          SizedBox(
            width: 170,
            child: MoneyInput(
              key: ValueKey('max$_reset'),
              label: 'Còn phải thu ≤',
              integer: true,
              value: null,
              onChanged: (v) => setState(() => _max = v),
            ),
          ),
          if (has)
            TextButton(
              onPressed: () => setState(() {
                _q = _min = _max = '';
                _reset++;
              }),
              child: const Text('Xoá lọc'),
            ),
        ],
      ),
      body: AsyncView<List<Json>>(
        value: ref.watch(accProgressProvider),
        onRetry: () => ref.invalidate(accProgressProvider),
        data: (all) {
          final rows = _apply(all);
          return accTable(
            context,
            rows: rows,
            header: AccToolbar(total: '${rows.length} hợp đồng${has ? ' / ${all.length}' : ''}', children: const []),
            title: (r) => accDash(r['contract_no']),
            subtitle: (r) => r['customer_name'] as String?,
            titleLabel: 'Số HĐ / CĐT',
            trailing: (r) => CinPill('${r['category'] ?? ''}', accCategoryColor(r['category'])),
            trailingLabel: 'Phân loại',
            cols: [
              TableCol('Dự án', (r) => Text(accDash(r['project_name'])), flex: 2, cardIf: (r) => r['project_name'] != null),
              TableCol('Ngày ký', (r) => accCell(accDate(r['contract_date']))),
              TableCol('Giá trị HĐ', (r) => accCell(accMoney(r['value_vnd'])), numeric: true, flex: 2),
              TableCol('Đã thu', (r) => accCell(accMoney(r['collected_vnd'])), numeric: true, flex: 2),
              TableCol('Còn phải thu', (r) => accCell(accMoney(r['remaining_vnd'])), numeric: true, flex: 2),
              TableCol(
                'Số ngày chậm',
                (r) => Text(toNum(r['delay_days']) > 0 ? '${r['delay_days']} ngày' : '—'),
                numeric: true,
                cardIf: (r) => toNum(r['delay_days']) > 0,
              ),
            ],
            link: (r) => accContractLink(r, 'contract-debt'),
            copy: accProgressCopy,
            empty: all.isEmpty ? 'Chưa có dữ liệu.' : 'Không có hợp đồng nào khớp bộ lọc.',
            onRefresh: () async => ref.invalidate(accProgressProvider),
          );
        },
      ),
    );
  }
}
