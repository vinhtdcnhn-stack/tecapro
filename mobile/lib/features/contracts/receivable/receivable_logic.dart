// Logic tab "Công nợ" HĐ bán — bản Dart của `receivableUtils.js` web.
// QUY ƯỚC: mọi phép tính (tổng, % theo HĐ, tỷ lệ thu, Phải thu/Đã thu/Còn thiếu) dùng
// giá trị NGUYÊN TỆ (`amount`) của HĐ; cột "Quy đổi VNĐ" chỉ để hiển thị.

import '../../../core/format/formatters.dart';
import '../progress/progress_logic.dart' show addDaysIso, computeForecasts, dateDiff;

typedef Json = Map<String, dynamic>;

String? _d10(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : null;
}

/// Quy đổi VNĐ (chỉ hiển thị): VND giữ nguyên, ngoại tệ × tỷ giá (thiếu tỷ giá coi 1).
double calcVnd(Object? amount, Object? rate, Object? currency) {
  final a = toNum(amount);
  final r = toNum(rate) == 0 ? 1 : toNum(rate);
  return '${currency ?? 'VND'}' == 'VND' ? a : a * r;
}

/// Ngoại tệ mà tỷ giá chưa hợp lệ (≤ 1) → bắt nhập trước khi lưu.
bool needsRate(Object? currency, Object? rate) {
  final c = '${currency ?? ''}';
  if (c.isEmpty || c == 'VND') return false;
  return !(toNum(rate) > 1);
}

/// "% theo HĐ" của một khoản (4 chữ số thập phân) — null khi chưa có tổng tham chiếu.
double? ratioOf(Object? amount, double refTotal) {
  if (refTotal <= 0) return null;
  return double.parse((toNum(amount) / refTotal * 100).toStringAsFixed(4));
}

/// Giá trị từ % theo HĐ (làm tròn 2 số lẻ như web).
double amountFromRatio(Object? ratio, double refTotal) => double.parse((refTotal * toNum(ratio) / 100).toStringAsFixed(2));

/// Tổng tham chiếu: tổng các node GỐC của bảng giá (khớp server), không có thì giá trị HĐ.
({double total, bool fromBoq}) refTotalOf(List<Json> boqRows, Object? contractAmount) {
  final boq = boqRows.where((r) => r['parent_id'] == null).fold<double>(0, (s, r) => s + toNum(r['amount_after_vat']));
  return boq > 0 ? (total: boq, fromBoq: true) : (total: toNum(contractAmount), fromBoq: false);
}

/// Ngày hiệu lực theo từng loại biên bản (ưu tiên ngày thực tế, chưa có thì Ngày dự kiến) +
/// danh sách mốc gốc chọn được (loại BB có trong HĐ, không trùng). Giống `loadContractRef` web
/// (Ngày dự kiến tính theo planned_date thô, không giải "Ngày theo HĐ").
({Map<String, String> dates, List<(String, String)> options}) bbDateMapOf(List<Json> progressRows, List<Json> bbTypes, String? contractDate) {
  final rows = [
    for (final r in progressRows) {...r, '_key': '${r['id']}'},
  ];
  final planned = {for (final r in rows) '${r['_key']}': _d10(r['planned_date'])};
  final fc = computeForecasts(rows, contractDate, planned);
  final dates = <String, String>{};
  final options = <(String, String)>[];
  final seen = <String>{};
  for (final r in rows) {
    final t = '${r['bb_type_id'] ?? ''}';
    if (t.isEmpty) continue;
    if (!dates.containsKey(t)) {
      final eff = _d10(r['actual_date']) ?? fc['${r['_key']}'];
      if (eff != null) dates[t] = eff;
    }
    if (seen.add(t)) {
      final bb = bbTypes.where((x) => '${x['id']}' == t).firstOrNull;
      options.add((t, '${bb?['code'] ?? '—'}'));
    }
  }
  return (dates: dates, options: options);
}

/// Thời hạn thu hiệu lực: 'contract' → ngày ký + due_offset_days; theo loại BB → ngày BB đó +
/// due_offset_days; không chọn mốc → due_date nhập tay. Thiếu dữ liệu → null.
String? resolveDueDate(Json row, Map<String, String> bbDates, String? contractDate) {
  final offset = int.tryParse('${row['due_offset_days'] ?? ''}'.trim());
  if (row['due_base_anchor'] == 'contract') {
    final c = _d10(contractDate);
    return c != null && offset != null ? addDaysIso(c, offset) : null;
  }
  final t = '${row['due_base_bb_type_id'] ?? ''}';
  if (t.isNotEmpty) {
    final base = bbDates[t];
    return base != null && offset != null ? addDaysIso(base, offset) : null;
  }
  return _d10(row['due_date']);
}

enum RecvColor { green, amber, red, blue, gray }

class RecvStatus {
  const RecvStatus(this.key, this.label, this.color);
  final String key, label;
  final RecvColor color;
}

/// Trạng thái một khoản phải thu theo tiền về thực tế & thời hạn (so NGUYÊN TỆ):
/// đã thu đủ → so hạn với ngày nhận gần nhất; chưa đủ → so hạn với hôm nay.
RecvStatus? receivableStatus(Json row, List<Json> linked, String? due, {String? today}) {
  final sched = toNum(row['amount']);
  if (sched <= 0) return null;
  final received = linked.fold<double>(0, (s, p) => s + toNum(p['amount']));
  final shortage = sched - received;
  final t = today ?? todayIso();
  final left = due == null ? null : dateDiff(t, due); // âm = đã qua hạn
  if (shortage <= 0) {
    final dates = [for (final p in linked) ?_d10(p['payment_date'])]..sort();
    final late = due != null && dates.isNotEmpty ? dateDiff(due, dates.last)! : 0;
    if (late > 0) return RecvStatus('paid-late', 'Đã thu đủ · trễ $late ngày', RecvColor.amber);
    return const RecvStatus('paid', 'Đã thu đủ', RecvColor.green);
  }
  if (left != null && left < 0) {
    return received > 0
        ? RecvStatus('overdue-partial', 'Quá hạn ${-left} ngày · thu một phần', RecvColor.red)
        : RecvStatus('overdue', 'Quá hạn ${-left} ngày', RecvColor.red);
  }
  if (received > 0) return const RecvStatus('partial', 'Đang thu', RecvColor.blue);
  return const RecvStatus('pending', 'Chưa đến hạn', RecvColor.gray);
}

/// Các đợt tiền về gắn vào một khoản phải thu.
List<Json> linkedPayments(Json sched, List<Json> payments) => [
  for (final p in payments)
    if ('${p['schedule_id']}' == '${sched['id']}') p,
];
