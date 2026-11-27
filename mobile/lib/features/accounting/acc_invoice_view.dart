import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/date_input.dart';
import 'acc_data.dart';
import 'acc_widgets.dart';

/// Khoảng ngày báo cáo hóa đơn — giữ trong phiên (quay lại màn vẫn còn). "Đến ngày" mặc
/// định = hôm nay và TRƯỢT theo ngày thật nếu người dùng không chọn tay (như web).
class AccInvoiceRange extends Notifier<(String, String?)> {
  @override
  (String, String?) build() => ('${DateTime.now().year}-01-01', null);
  void set(String from, String? to) => state = (from, to);
}

final accInvoiceRangeProvider = NotifierProvider<AccInvoiceRange, (String, String?)>(AccInvoiceRange.new);

/// Doanh thu xuất hóa đơn (HĐ bán) theo khoảng ngày. Tổng trước/sau VAT cộng theo bản quy
/// VNĐ (các hóa đơn có thể khác loại tiền).
class AccInvoiceView extends ConsumerStatefulWidget {
  const AccInvoiceView({super.key});
  @override
  ConsumerState<AccInvoiceView> createState() => _AccInvoiceViewState();
}

class _AccInvoiceViewState extends ConsumerState<AccInvoiceView> {
  String _q = '';
  static const _fields = ['invoice_no', 'contract_no', 'customer_name', 'project_name'];

  @override
  Widget build(BuildContext context) {
    final (from, toSel) = ref.watch(accInvoiceRangeProvider);
    final range = ref.read(accInvoiceRangeProvider.notifier);
    final to = toSel ?? todayIso();
    final stale = to.compareTo(todayIso()) < 0;
    final p = accInvoiceProvider((from, to));
    void month((String, String) m) => range.set(m.$1, m.$2);
    return AccReportFrame(
      toolbar: AccToolbar(
        children: [
          SizedBox(
            width: 170,
            child: DateInput(key: ValueKey('f$from'), label: 'Từ ngày', value: from, onChanged: (v) => range.set(v ?? '', toSel)),
          ),
          SizedBox(
            width: 170,
            child: DateInput(key: ValueKey('t$to'), label: 'Đến ngày', value: to, onChanged: (v) => range.set(from, v == todayIso() ? null : v)),
          ),
          OutlinedButton(onPressed: () => month(accShiftMonth(from, -1)), child: const Text('Tháng trước')),
          OutlinedButton(
            onPressed: () {
              final n = DateTime.now();
              month(accMonthRange(n.year, n.month));
            },
            child: const Text('Tháng hiện tại'),
          ),
          OutlinedButton(onPressed: accIsCurrentOrFutureMonth(from) ? null : () => month(accShiftMonth(from, 1)), child: const Text('Tháng sau')),
          AccSearchField(hint: 'Tìm số hóa đơn, HĐ, CĐT, dự án...', onChanged: (v) => setState(() => _q = v)),
          if (stale)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('⚠ Chỉ tính tới ${fmtDate(to)} — hóa đơn xuất sau ngày này chưa được tính. ', style: const TextStyle(color: Color(0xFFB45309))),
                TextButton(onPressed: () => range.set(from, null), child: const Text('Tới hôm nay')),
              ],
            ),
        ],
      ),
      body: AsyncView<List<Json>>(
        value: ref.watch(p),
        onRetry: () => ref.invalidate(p),
        data: (all) {
          final rows = accSearch(all, _fields, _q);
          return accTable(
            context,
            rows: rows,
            header: AccToolbar(
              total:
                  'Tổng trước VAT: ${accMoney(accSum(rows, 'before_vat_vnd'))} đ · Tổng sau VAT: ${accMoney(accSum(rows, 'amount_vnd'))} đ (${rows.length} hóa đơn)',
              children: const [],
            ),
            title: (r) => '${r['invoice_no'] ?? '(chưa số)'}',
            subtitle: (r) => r['customer_name'] as String?,
            titleLabel: 'Số hóa đơn / CĐT',
            cols: [
              TableCol('Ngày xuất', (r) => accCell(accDate(r['invoice_date']))),
              TableCol('Số HĐ', (r) => Text(accDash(r['contract_no']))),
              TableCol('Dự án', (r) => Text(accDash(r['project_name'])), flex: 2, cardIf: (r) => r['project_name'] != null),
              TableCol('Trước VAT', (r) => accCell(accInvoiceAmount(r, 'before_vat_native')), numeric: true, flex: 2),
              TableCol('Giá trị', (r) => accCell(accInvoiceAmount(r, 'amount_native', 'amount_vnd')), numeric: true, flex: 2),
              TableCol('Quy đổi VNĐ', (r) => accCell(accMoney(r['amount_vnd'])), numeric: true, flex: 2, inCard: false),
            ],
            link: (r) => accContractLink(r, 'contract-invoice'),
            copy: accInvoiceCopy,
            empty: _q.isNotEmpty ? 'Không có hóa đơn nào khớp tìm kiếm.' : 'Không có hóa đơn nào trong khoảng ngày đã chọn.',
            onRefresh: () async => ref.invalidate(p),
          );
        },
      ),
    );
  }
}
