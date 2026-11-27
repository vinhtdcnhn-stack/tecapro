import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'acc_data.dart';
import 'acc_widgets.dart';

Widget? _tier(Json r) => r['tier'] == null || '${r['tier']}'.isEmpty ? null : CinPill('${r['tier_label'] ?? r['tier']}', accTierColor(r['tier']));

/// "Tên (mã)" cho dòng phụ — gộp cột mã để bảng tablet đỡ chật.
String _who(Object? name, Object? code) => [if (name != null) '$name', if (code != null && '$code'.isNotEmpty) '($code)'].join(' ');

Widget _overdueDays(Json r) => Text(
  toNum(r['days_overdue']) > 0 ? '${r['days_overdue']} ngày' : '—',
  style: toNum(r['days_overdue']) > 0 ? const TextStyle(color: Color(0xFFDC2626)) : null,
);

/// Cảnh báo nợ quá hạn (luôn kiểm tại hôm nay).
class AccOverdueView extends ConsumerStatefulWidget {
  const AccOverdueView({super.key});
  @override
  ConsumerState<AccOverdueView> createState() => _AccOverdueViewState();
}

class _AccOverdueViewState extends ConsumerState<AccOverdueView> {
  String _basis = 'actual', _q = '';
  static const _fields = ['customer_code', 'customer_name', 'contract_no', 'description'];

  @override
  Widget build(BuildContext context) {
    final p = accOverdueProvider(_basis);
    return AccReportFrame(
      toolbar: AccToolbar(
        children: [
          AccBasisToggle(value: _basis, onChanged: (v) => setState(() => _basis = v)),
          AccSearchField(hint: 'Tìm mã KH, khách hàng, HĐ, nội dung...', onChanged: (v) => setState(() => _q = v)),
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
            header: AccToolbar(total: 'Tổng nợ quá hạn: ${accMoney(accSum(rows, 'remaining_vnd'))} đ · ${rows.length} khoản', children: const []),
            title: (r) => accDash(r['contract_no']),
            subtitle: (r) => _who(r['customer_name'], r['customer_code']),
            titleLabel: 'Số HĐ / Khách hàng',
            trailing: _tier,
            trailingLabel: 'Nhóm nợ',
            cols: [
              TableCol('Nội dung', (r) => Text(accDash(r['description'])), flex: 2),
              TableCol('Còn nợ', (r) => accCell('${accMoney(r['remaining'])} ${r['currency_code'] ?? ''}'), numeric: true, flex: 2),
              TableCol('Quy đổi VNĐ', (r) => accCell(accMoney(r['remaining_vnd'])), numeric: true, flex: 2),
              TableCol('Hạn TT', (r) => accCell(accDate(r['due_date']))),
              TableCol('Tỷ lệ thu', (r) => Text('${(toNum(r['recovery_ratio']) * 100).round()}%'), numeric: true),
              TableCol('Quá hạn', _overdueDays, numeric: true),
            ],
            link: (r) => accContractLink(r, 'contract-debt'),
            copy: accOverdueCopy,
            empty: _q.isNotEmpty ? 'Không có khoản nợ nào khớp tìm kiếm.' : 'Không có khoản nợ quá hạn. 🎉',
            onRefresh: () async => ref.invalidate(p),
          );
        },
      ),
    );
  }
}

/// Công nợ phải thu KH (chốt tại ngày; theo kế hoạch gốc hoặc tiến độ thực). Tính NGUYÊN TỆ,
/// cột "Quy đổi VNĐ" chỉ để xem.
class AccReceivablesView extends ConsumerStatefulWidget {
  const AccReceivablesView({super.key});
  @override
  ConsumerState<AccReceivablesView> createState() => _AccReceivablesViewState();
}

class _AccReceivablesViewState extends ConsumerState<AccReceivablesView> {
  String _to = todayIso(), _basis = 'actual', _q = '';
  static const _fields = ['customer_code', 'customer_name', 'contract_no', 'description'];

  @override
  Widget build(BuildContext context) {
    final p = accReceivablesProvider((_to, _basis));
    return AccReportFrame(
      toolbar: AccToolbar(
        children: [
          AccPeriodField(value: _to, onChanged: (v) => setState(() => _to = v)),
          AccBasisToggle(value: _basis, onChanged: (v) => setState(() => _basis = v)),
          AccSearchField(hint: 'Tìm mã KH, khách hàng, HĐ, nội dung...', onChanged: (v) => setState(() => _q = v)),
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
            header: AccToolbar(total: 'Tổng còn nợ: ${accMoney(accSum(rows, 'remaining_vnd'))} đ · ${rows.length} khoản', children: const []),
            title: (r) => accDash(r['contract_no']),
            subtitle: (r) => _who(r['customer_name'], r['customer_code']),
            titleLabel: 'Số HĐ / Khách hàng',
            trailing: _tier,
            trailingLabel: 'Nhóm nợ',
            cols: [
              TableCol('Nội dung', (r) => Text(accDash(r['description'])), flex: 2),
              TableCol('% HĐ', (r) => Text(r['ratio_pct'] == null ? '—' : '${toNum(r['ratio_pct']).toStringAsFixed(1)}%'), numeric: true),
              TableCol('Cần thu', (r) => accCell('${accMoney(r['amount'])} ${r['currency_code'] ?? ''}'), numeric: true, flex: 2),
              TableCol('Đã thu', (r) => accCell(accMoney(r['paid'])), numeric: true),
              TableCol('Còn nợ', (r) => accCell(accMoney(r['remaining'])), numeric: true, flex: 2),
              TableCol('Quy đổi VNĐ', (r) => accCell(accMoney(r['remaining_vnd'])), numeric: true, flex: 2),
              TableCol('Hạn thu', (r) => accCell(accDate(r['due_date']))),
              TableCol('Quá hạn', _overdueDays, numeric: true, cardIf: (r) => toNum(r['days_overdue']) > 0),
            ],
            link: (r) => accContractLink(r, 'contract-debt'),
            copy: accReceivableCopy,
            empty: _q.isNotEmpty ? 'Không có khoản nào khớp tìm kiếm.' : 'Không có công nợ phải thu trong kỳ.',
            onRefresh: () async => ref.invalidate(p),
          );
        },
      ),
    );
  }
}

/// Công nợ phải trả NCC (đã trả phân bổ FIFO theo hạn). Chạm mở tab Thanh toán của HĐ nhập.
class AccPayablesView extends ConsumerStatefulWidget {
  const AccPayablesView({super.key});
  @override
  ConsumerState<AccPayablesView> createState() => _AccPayablesViewState();
}

class _AccPayablesViewState extends ConsumerState<AccPayablesView> {
  String _to = todayIso(), _q = '';
  static const _fields = ['supplier_code', 'supplier_name', 'contract_no', 'description'];

  @override
  Widget build(BuildContext context) {
    final p = accPayablesProvider(_to);
    return AccReportFrame(
      toolbar: AccToolbar(
        children: [
          AccPeriodField(value: _to, onChanged: (v) => setState(() => _to = v)),
          AccSearchField(hint: 'Tìm mã NCC, nhà cung cấp, HĐ, nội dung...', onChanged: (v) => setState(() => _q = v)),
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
            header: AccToolbar(total: 'Tổng phải trả: ${accMoney(accSum(rows, 'remaining_vnd'))} đ · ${rows.length} khoản', children: const []),
            title: (r) => accDash(r['contract_no']),
            subtitle: (r) => _who(r['supplier_name'], r['supplier_code']),
            titleLabel: 'Số HĐ nhập / NCC',
            trailing: _tier,
            trailingLabel: 'Nhóm nợ',
            cols: [
              TableCol('Nội dung', (r) => Text(accDash(r['description'])), flex: 2),
              TableCol('Cần trả', (r) => accCell('${accMoney(r['amount'])} ${r['currency_code'] ?? ''}'), numeric: true, flex: 2),
              TableCol('Đã trả', (r) => accCell(accMoney(r['paid'])), numeric: true),
              TableCol('Còn nợ', (r) => accCell(accMoney(r['remaining'])), numeric: true, flex: 2),
              TableCol('Quy đổi VNĐ', (r) => accCell(accMoney(r['remaining_vnd'])), numeric: true, flex: 2),
              TableCol('Hạn trả', (r) => accCell(accDate(r['due_date']))),
              TableCol('Quá hạn', _overdueDays, numeric: true, cardIf: (r) => toNum(r['days_overdue']) > 0),
            ],
            link: accPayableLink,
            copy: accPayableCopy,
            empty: _q.isNotEmpty ? 'Không có khoản nào khớp tìm kiếm.' : 'Không có công nợ phải trả trong kỳ.',
            onRefresh: () async => ref.invalidate(p),
          );
        },
      ),
    );
  }
}
