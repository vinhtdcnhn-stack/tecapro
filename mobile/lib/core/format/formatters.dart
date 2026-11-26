import 'package:intl/intl.dart';

/// Định dạng dùng chung — khớp quy ước bản web.

/// Ngày dd/mm/yyyy. Nhận chuỗi `yyyy-mm-dd` (cột DATE) hoặc ISO datetime.
/// Cột DATE KHÔNG đi qua DateTime.parse (tránh lệch múi giờ) — tách chuỗi trực tiếp.
String fmtDate(Object? v) {
  if (v == null) return '';
  if (v is DateTime) return DateFormat('dd/MM/yyyy').format(v.toLocal());
  final s = '$v';
  if (s.isEmpty) return '';
  if (s.length == 10 && s[4] == '-' && s[7] == '-') {
    return '${s.substring(8, 10)}/${s.substring(5, 7)}/${s.substring(0, 4)}';
  }
  final d = DateTime.tryParse(s);
  return d == null ? s : DateFormat('dd/MM/yyyy').format(d.toLocal());
}

/// Ngày giờ dd/mm/yyyy HH:mm theo giờ máy.
String fmtDateTime(Object? v) {
  final d = v is DateTime ? v : DateTime.tryParse('${v ?? ''}');
  return d == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(d.toLocal());
}

/// Hôm nay dạng `yyyy-mm-dd` theo giờ máy (để so với cột DATE).
String todayIso() => DateFormat('yyyy-MM-dd').format(DateTime.now());

/// Tiền theo tiền tệ CỦA HỢP ĐỒNG: VND → số nguyên, ngoại tệ → 2 số lẻ; phân nhóm vi-VN.
String fmtMoney(Object? v, {String currency = 'VND', bool withCode = false}) {
  final n = v is num ? v : num.tryParse('${v ?? ''}');
  if (n == null) return '';
  final isVnd = currency.toUpperCase() == 'VND';
  final f = NumberFormat(isVnd ? '#,##0' : '#,##0.00', 'vi_VN');
  final s = f.format(n);
  return withCode ? '$s ${currency.toUpperCase()}' : s;
}

/// Số lượng: tối đa 3 số lẻ, bỏ số 0 thừa.
String fmtQty(Object? v) {
  final n = v is num ? v : num.tryParse('${v ?? ''}');
  if (n == null) return '';
  return NumberFormat('#,##0.###', 'vi_VN').format(n);
}

/// Rút gọn tiền VND cho dashboard: ≥1 tỷ → "12,5 tỷ"; ≥1 triệu → "850 triệu"; còn lại đầy đủ.
String fmtCompact(Object? v) {
  final n = (v is num ? v : num.tryParse('${v ?? ''}')) ?? 0;
  final f = NumberFormat('#,##0.#', 'vi_VN');
  if (n.abs() >= 1e9) return '${f.format(n / 1e9)} tỷ';
  if (n.abs() >= 1e6) return '${f.format(n / 1e6)} triệu';
  return fmtMoney(n);
}

/// Số thực từ JSON (pg trả NUMERIC dạng chuỗi).
double toNum(Object? v) => v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

/// Số ngày từ hôm nay tới cột DATE [iso] (âm = đã qua). Tách chuỗi, không qua múi giờ.
int? daysUntil(Object? iso) {
  final s = '${iso ?? ''}';
  if (s.length < 10) return null;
  final d = DateTime.tryParse(s.substring(0, 10));
  if (d == null) return null;
  final now = DateTime.now();
  return DateTime.utc(d.year, d.month, d.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
}

const _viFrom = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
const _viTo = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';

/// Chuẩn hóa để tìm kiếm không dấu, không phân biệt hoa thường ("Điều hòa" ~ "dieu hoa").
String foldVi(Object? v) {
  final s = '${v ?? ''}'.toLowerCase();
  final b = StringBuffer();
  for (final r in s.runes) {
    final ch = String.fromCharCode(r);
    final i = _viFrom.indexOf(ch);
    b.write(i < 0 ? ch : _viTo[i]);
  }
  return b.toString();
}
