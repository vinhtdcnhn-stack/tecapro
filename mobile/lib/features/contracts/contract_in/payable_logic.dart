// Logic tab "Thanh toán" HĐ nhập — bản Dart của `contractInPayableUtils.js` web.
// So sánh Phải trả / Đã trả / Còn thiếu trên GIÁ TRỊ GỐC (đồng tiền của khoản); VNĐ chỉ hiển thị.

import '../../../core/format/formatters.dart';
import '../progress/progress_logic.dart' show dateDiff;
import '../receivable/receivable_logic.dart' show RecvColor, RecvStatus;
import 'cin_data.dart' show Json;

const payCurrencies = ['VND', 'USD', 'EUR', 'JPY', 'SGD', 'CNY', 'GBP'];
const payMethods = ['TT', 'L/C', 'D/P', 'D/A', 'TTR', 'Khác'];

String? _d10(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : null;
}

/// Các đợt thanh toán gắn vào một khoản phải trả.
List<Json> paymentsOf(Json payable, List<Json> payments) => [
  for (final p in payments)
    if ('${p['payable_id'] ?? ''}' == '${payable['id']}') p,
];

/// Đợt thanh toán không gắn khoản nào còn tồn tại (dữ liệu cũ / khoản đã xóa).
List<Json> orphanPayments(List<Json> payables, List<Json> payments) {
  final ids = {for (final p in payables) '${p['id']}'};
  return [
    for (final p in payments)
      if (!ids.contains('${p['payable_id'] ?? ''}')) p,
  ];
}

/// Tổng bảng giá mua = tổng các node GỐC (nguyên tệ HĐ nhập) — mốc cho "% giá trị".
double purchaseBoqTotal(List<Json> boq) => boq.where((r) => r['parent_id'] == null).fold<double>(0, (s, r) => s + toNum(r['amount_after_vat']));

/// Tỷ lệ TT của một đợt = % trên giá trị của chính khoản phải trả (2 số lẻ).
double? paymentRatio(Object? amount, Object? dueAmount) {
  final due = toNum(dueAmount);
  if (due <= 0) return null;
  return double.parse((toNum(amount) / due * 100).toStringAsFixed(2));
}

/// Trạng thái một khoản phải trả theo tiến độ trả thực tế & thời hạn (đối xứng công nợ HĐ bán).
RecvStatus? payableStatus(Json row, List<Json> linked, {String? today}) {
  final due = toNum(row['amount']);
  if (due <= 0) return null;
  final paid = linked.fold<double>(0, (s, p) => s + toNum(p['amount']));
  final dueStr = _d10(row['due_date']);
  final left = dueStr == null ? null : dateDiff(today ?? todayIso(), dueStr);
  if (due - paid <= 0) {
    final dates = [for (final p in linked) ?_d10(p['payment_date'])]..sort();
    final late = dueStr != null && dates.isNotEmpty ? dateDiff(dueStr, dates.last)! : 0;
    if (late > 0) return RecvStatus('paid-late', 'Đã trả đủ · trễ $late ngày', RecvColor.amber);
    return const RecvStatus('paid', 'Đã trả đủ', RecvColor.green);
  }
  if (left != null && left < 0) {
    return paid > 0
        ? RecvStatus('overdue-partial', 'Quá hạn ${-left} ngày · trả một phần', RecvColor.red)
        : RecvStatus('overdue', 'Quá hạn ${-left} ngày', RecvColor.red);
  }
  if (paid > 0) return const RecvStatus('partial', 'Đang trả', RecvColor.blue);
  return const RecvStatus('pending', 'Chưa đến hạn', RecvColor.gray);
}
