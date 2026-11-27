import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/data/common_providers.dart';
import '../../core/format/formatters.dart';

typedef Json = Map<String, dynamic>;

/// Báo cáo kế toán (bản app của các tab trong bảng Kế toán ở trang chủ web).
/// key → (nhãn, biểu tượng). Thứ tự = thứ tự chip trên màn báo cáo.
const accReports = <(String, String, IconData)>[
  ('invoice', 'Xuất hóa đơn', Icons.receipt_long),
  ('overdue', 'Nợ quá hạn', Icons.warning_amber),
  ('receivables', 'Công nợ phải thu', Icons.call_received),
  ('payables', 'Công nợ phải trả', Icons.call_made),
  ('progress', 'Tiến độ thu', Icons.timeline),
  ('debt', 'Tổng hợp theo KH/HĐ', Icons.groups_outlined),
  ('warranty', 'Tình trạng bảo hành', Icons.verified_user_outlined),
];

/// Tiền như web (`toLocaleString('vi-VN', {maximumFractionDigits: 2})`): tối đa 2 số lẻ.
String accMoney(Object? v) => NumberFormat('#,##0.##', 'vi_VN').format(toNum(v));

/// Tỷ lệ 0..1 → "45%" ("—" khi null).
String accPct(Object? r) => r == null ? '—' : '${(toNum(r) * 100).round()}%';

String accDash(Object? v) => (v == null || '$v'.isEmpty) ? '—' : '$v';

String accDate(Object? v) => v == null ? '—' : fmtDate(v);

String _ymd(DateTime d) => DateFormat('yyyy-MM-dd').format(d);

/// Khoảng [đầu tháng, cuối tháng] của tháng ([year], [month] 1-based; tự tràn năm).
(String, String) accMonthRange(int year, int month) => (_ymd(DateTime(year, month, 1)), _ymd(DateTime(year, month + 1, 0)));

/// Tháng chứa [from] lệch [delta] tháng.
(String, String) accShiftMonth(String? from, int delta) {
  final base = DateTime.tryParse(from ?? '') ?? DateTime.now();
  return accMonthRange(base.year, base.month + delta);
}

/// Tháng đang chọn (theo [from]) đã là tháng hiện tại trở về sau → chặn "Tháng sau".
bool accIsCurrentOrFutureMonth(String? from) {
  final base = DateTime.tryParse(from ?? '') ?? DateTime.now();
  final now = DateTime.now();
  return base.year * 12 + base.month >= now.year * 12 + now.month;
}

/// Lọc theo từ khóa (bỏ dấu) trên các trường text [fields].
List<Json> accSearch(List<Json> rows, List<String> fields, String q) {
  final kw = foldVi(q.trim());
  if (kw.isEmpty) return rows;
  return rows.where((r) => fields.any((f) => r[f] != null && foldVi(r[f]).contains(kw))).toList();
}

double accSum(List<Json> rows, String key) => rows.fold(0.0, (s, r) => s + toNum(r[key]));

// ── Màu nhãn (khớp Accounting.css) ──────────────────────────────────────────

const _yellow = (Color(0xFFFEF9C3), Color(0xFF854D0E));
const _orange = (Color(0xFFFED7AA), Color(0xFF9A3412));
const _red = (Color(0xFFFECACA), Color(0xFF991B1B));
const _solidRed = (Color(0xFFDC2626), Colors.white);
const _green = (Color(0xFFDCFCE7), Color(0xFF166534));
const _blue = (Color(0xFFDBEAFE), Color(0xFF1E40AF));
const _amber = (Color(0xFFFEF3C7), Color(0xFF92400E));
const _rose = (Color(0xFFFEE2E2), Color(0xFF991B1B));

/// Nhóm nợ theo số ngày quá hạn ('1-7' | '8-15' | '16-30' | '>30').
(Color, Color) accTierColor(Object? tier) => switch ('$tier') {
  '1-7' => _yellow,
  '8-15' => _orange,
  '16-30' => _red,
  '>30' => _solidRed,
  _ => _yellow,
};

/// Phân loại chậm thu ở báo cáo Tiến độ thu.
(Color, Color) accCategoryColor(Object? c) => switch ('$c') {
  'Đúng hạn' => _green,
  'Từ 0-3 tháng' => _yellow,
  'Từ 3-6 tháng' => _orange,
  'Từ 6-9 tháng' => _red,
  'Trên 9 tháng' => _solidRed,
  _ => _blue,
};

/// Trạng thái công nợ HĐ / hiệu lực bảo hành.
(Color, Color) accStatusColor(Object? s) => switch ('$s') {
  'Quá hạn' || 'Hết hiệu lực' => _rose,
  'Đã thanh toán' => _green,
  'Sắp hết hạn' => _amber,
  _ => _blue,
};

const accPaidColor = _green;
const accOpenColor = _blue;

// ── Link mở đúng tab hợp đồng (đường dẫn giống web) ──────────────────────────

String accContractLink(Json r, String tab) => '/qlda/${r['contract_out_id']}?tab=$tab';

String accPayableLink(Json r) => '/qlda/${r['contract_out_id']}?tab=purchase-contract-info&inId=${r['contract_in_id']}&inTab=payment';

// ── Providers ───────────────────────────────────────────────────────────────

List<Json> accRows(Object? j, [String key = 'rows']) => [
  for (final e in ((j is Map ? j[key] : null) as List? ?? const [])) Map<String, dynamic>.from(e as Map),
];

Future<Json> _get(Ref ref, String path, [Map<String, dynamic>? query]) {
  ref.watch(userIdProvider);
  return ref.watch(apiProvider).get<Json>(path, query: query, conditional: true);
}

/// Nợ quá hạn — luôn kiểm tại hôm nay; [basis] 'actual' | 'plan'.
final accOverdueProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, basis) async =>
      accRows(await _get(ref, '/reports/overdue-receivables', {'asOf': todayIso(), 'basis': basis}))
          .where((r) => toNum(r['days_overdue']) > 0)
          .toList(),
);

/// Công nợ phải thu chốt tại ngày (asOf, basis).
final accReceivablesProvider = FutureProvider.autoDispose.family<List<Json>, (String, String)>(
  (ref, k) async => accRows(await _get(ref, '/reports/receivables', {'asOf': k.$1, 'basis': k.$2})),
);

/// Công nợ phải trả NCC chốt tại ngày.
final accPayablesProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, asOf) async => accRows(await _get(ref, '/reports/payables', {'asOf': asOf})),
);

/// Tổng hợp công nợ: (dữ liệu theo KH gồm rows+totals, rows theo HĐ).
final accDebtProvider = FutureProvider.autoDispose<(Json, List<Json>)>((ref) async {
  final r = await Future.wait([_get(ref, '/reports/debt-by-customer'), _get(ref, '/reports/debt-by-contract')]);
  return (r[0], accRows(r[1]));
});

final accProgressProvider = FutureProvider.autoDispose<List<Json>>((ref) async => accRows(await _get(ref, '/reports/progress-collection')));

/// Doanh thu xuất hóa đơn theo khoảng (from, to).
final accInvoiceProvider = FutureProvider.autoDispose.family<List<Json>, (String, String)>(
  (ref, k) async => accRows(await _get(ref, '/reports/invoice-revenue', {if (k.$1.isNotEmpty) 'from': k.$1, if (k.$2.isNotEmpty) 'to': k.$2})),
);

final accWarrantyProvider = FutureProvider.autoDispose<Json>((ref) => _get(ref, '/reports/warranty'));

// ── Text "Sao chép thông tin" (khớp web) ────────────────────────────────────

String _crumbs(List<Object?> xs) => xs.where((x) => x != null && '$x'.isNotEmpty).join(' › ');

String accOverdueCopy(Json r) =>
    '📌 ${_crumbs([if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['customer_name'], r['description']])}'
    ' — Còn nợ: ${accMoney(r['remaining'])} ${r['currency_code'] ?? ''} (${accMoney(r['remaining_vnd'])} đ), '
    'Hạn TT: ${accDate(r['due_date'])} (quá hạn ${r['days_overdue']} ngày, ${r['tier_label'] ?? ''})';

String accReceivableCopy(Json r) =>
    '📌 ${_crumbs([if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['customer_name'], r['description']])}'
    ' — Cần thu: ${accMoney(r['amount'])} ${r['currency_code'] ?? ''}, Đã thu: ${accMoney(r['paid'])}, '
    'Còn nợ: ${accMoney(r['remaining'])} (${accMoney(r['remaining_vnd'])} đ), Hạn thu: ${accDate(r['due_date'])}'
    '${toNum(r['days_overdue']) > 0 ? ' (quá hạn ${r['days_overdue']} ngày)' : ''}';

String accPayableCopy(Json r) =>
    '📌 ${_crumbs([if (r['contract_no'] != null) 'HĐ nhập ${r['contract_no']}', r['supplier_name'], r['description']])}'
    ' — Cần trả: ${accMoney(r['amount'])} ${r['currency_code'] ?? ''}, Đã trả: ${accMoney(r['paid'])}, '
    'Còn nợ: ${accMoney(r['remaining'])} (${accMoney(r['remaining_vnd'])} đ), Hạn trả: ${accDate(r['due_date'])}'
    '${toNum(r['days_overdue']) > 0 ? ' (quá hạn ${r['days_overdue']} ngày)' : ''}';

String accProgressCopy(Json r) =>
    '📌 ${_crumbs([if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['project_name'], r['customer_name']])}'
    ' — Giá trị: ${accMoney(r['value_vnd'])} đ, Đã thu: ${accMoney(r['collected_vnd'])} đ, '
    'Còn phải thu: ${accMoney(r['remaining_vnd'])} đ${toNum(r['delay_days']) > 0 ? ', chậm ${r['delay_days']} ngày' : ''} (${r['category'] ?? ''})';

String accCustomerCopy(Json c) =>
    '📌 ${c['customer_name'] ?? 'Khách hàng'} — ${c['total_contracts']} HĐ, Tổng giá trị: ${accMoney(c['value_vnd'])} đ, '
    'Đã thu: ${accMoney(c['paid_vnd'])} đ, Công nợ còn lại: ${accMoney(c['outstanding_vnd'])} đ (tỷ lệ thu ${accPct(c['collection_ratio'])})';

String accDebtContractCopy(Json k) =>
    '📌 ${_crumbs([if (k['contract_no'] != null) 'HĐ ${k['contract_no']}', k['project_name']])}'
    ' — Giá trị: ${accMoney(k['value_vnd'])} đ, Đã thu: ${accMoney(k['paid_vnd'])} đ, '
    'Công nợ: ${accMoney(k['outstanding_vnd'])} đ, ${k['status'] ?? ''}${toNum(k['days_overdue']) > 0 ? ' (quá hạn ${k['days_overdue']} ngày)' : ''}';

bool _foreign(Json r) => r['currency_code'] != null && '${r['currency_code']}'.isNotEmpty && r['currency_code'] != 'VND';

/// Giá trị hóa đơn hiển thị: ngoại tệ → nguyên tệ + mã; VND → đ.
String accInvoiceAmount(Json r, String nativeKey, [String? vndKey]) =>
    _foreign(r) ? '${accMoney(r[nativeKey])} ${r['currency_code']}' : '${accMoney(r[vndKey ?? nativeKey])} đ';

String accInvoiceCopy(Json r) =>
    '🧾 HĐ ${r['invoice_no'] ?? '(chưa số)'} — ${_crumbs([if (r['contract_no'] != null) 'HĐ ${r['contract_no']}', r['project_name'], r['customer_name']])}: '
    '${accMoney(r['amount_vnd'])} đ${_foreign(r) ? ' (${accMoney(r['amount_native'])} ${r['currency_code']})' : ''}'
    ' (trước VAT ${accMoney(r['before_vat_vnd'])} đ), ngày ${accDate(r['invoice_date'])}';

String accWarrantyContractCopy(Json c) =>
    '📌 HĐ ${c['contract_no'] ?? ''}${c['customer_name'] != null ? ' › ${c['customer_name']}' : ''} — ${c['device_count']} TB '
    '(còn hạn ${c['valid_count']}, hết hạn ${c['expired_count']}), Hết BH: ${accDate(c['earliest_expiry'])} → ${accDate(c['latest_expiry'])}, ${c['status'] ?? ''}';

String accWarrantyCaseCopy(Json c) =>
    '📌 Phiếu BH ${c['case_no'] ?? c['id']}${c['contract_no'] != null ? ' › HĐ ${c['contract_no']}' : ''} — ${c['title'] ?? ''}'
    '${c['reported_by'] != null ? ', báo bởi ${c['reported_by']}' : ''}, tiếp nhận ${accDate(c['reported_date'])}, ${c['status'] ?? ''}';
