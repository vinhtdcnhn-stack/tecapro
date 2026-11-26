// Logic tab "Quản lý hóa đơn" (xuất hóa đơn theo đợt) — bản Dart của `ContractInvoiceTab` +
// `InvoiceBatchModal` web. Tên/ĐVT/đơn giá/VAT mỗi dòng CHỐT CỨNG theo bảng giá; người dùng
// chỉ chọn mặt hàng và nhập SL. Đợt "nháp" = thiếu Số HĐ hoặc Ngày xuất.

import '../../../core/format/formatters.dart';
import '../boq/boq_logic.dart' show roundMoney;

typedef Json = Map<String, dynamic>;

bool isIssued(Json inv) => '${inv['invoice_date'] ?? ''}'.isNotEmpty && '${inv['invoice_no'] ?? ''}'.trim().isNotEmpty;

List<Json> itemsOf(Json inv) => [for (final e in (inv['items'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];

/// Tổng đã xuất (chỉ đợt đã xuất thực sự).
double totalInvoiced(List<Json> invoices) => invoices.where(isIssued).fold(0, (s, i) => s + toNum(i['total_after_vat']));

/// SL đang nằm trong các đợt nháp, theo boq_id.
Map<String, double> draftQtyByBoq(List<Json> invoices) {
  final m = <String, double>{};
  for (final inv in invoices) {
    if (isIssued(inv)) continue;
    for (final it in itemsOf(inv)) {
      if (it['boq_id'] == null) continue;
      m.update('${it['boq_id']}', (v) => v + toNum(it['quantity']), ifAbsent: () => toNum(it['quantity']));
    }
  }
  return m;
}

/// Giá trị tồn chưa xuất SAU VAT (khớp Tổng HĐ = Đã xuất + Tồn).
double remainValue(List<Json> summary, String currency) => summary.fold(0, (s, r) {
  final before = toNum(r['qty_remaining']) * toNum(r['unit_price']);
  return s + roundMoney(before * (1 + toNum(r['vat_rate']) / 100), currency);
});

/// SL còn có thể xuất cho một mặt hàng = SL hợp đồng − SL ở MỌI đợt khác (nháp lẫn đã xuất),
/// trừ đợt đang sửa [editingId].
Map<String, double> remainByBoq(List<Json> summary, List<Json> invoices, String? editingId) {
  final others = <String, double>{};
  for (final inv in invoices) {
    if (editingId != null && '${inv['id']}' == editingId) continue;
    for (final it in itemsOf(inv)) {
      if (it['boq_id'] == null) continue;
      others.update('${it['boq_id']}', (v) => v + toNum(it['quantity']), ifAbsent: () => toNum(it['quantity']));
    }
  }
  return {for (final s in summary) '${s['boq_id']}': toNum(s['qty_contract']) - (others['${s['boq_id']}'] ?? 0)};
}

/// Kiểm tra trước khi lưu: mọi dòng phải thuộc bảng giá và tổng SL mỗi mặt hàng không vượt
/// phần còn có thể xuất. Trả thông báo lỗi hoặc null.
String? validateInvoiceItems(List<Json> items, Map<String, double> remain, Map<String, String> names) {
  final qty = <String, double>{};
  for (final r in items) {
    final id = '${r['boq_id'] ?? ''}';
    if (id.isEmpty || !remain.containsKey(id)) return 'Có dòng chưa chọn mặt hàng trong bảng giá: ${r['item_name'] ?? '(chưa chọn)'}.';
    qty.update(id, (v) => v + toNum(r['quantity']), ifAbsent: () => toNum(r['quantity']));
  }
  final over = [
    for (final e in qty.entries)
      if (e.value > (remain[e.key] ?? 0) + 1e-6)
        '${names[e.key] ?? ''}: xuất ${fmtQty(e.value)} / còn có thể xuất ${fmtQty((remain[e.key] ?? 0) < 0 ? 0 : remain[e.key])}',
  ];
  return over.isEmpty ? null : 'Số lượng vượt SL còn lại theo hợp đồng (đã tính cả các đợt nháp khác):\n${over.join('\n')}';
}

/// Tổng trước/sau VAT của các dòng trong đợt.
({double before, double after}) invoiceTotals(List<Json> items) {
  var b = 0.0, a = 0.0;
  for (final r in items) {
    final x = toNum(r['quantity']) * toNum(r['unit_price']);
    b += x;
    a += x * (1 + toNum(r['vat_rate']) / 100);
  }
  return (before: b, after: a);
}

/// Quyền khóa đợt (khớp guard `canToggleInvoiceLock` server): KHÓA = kế toán của dự án,
/// MỞ = đúng người đã khóa; admin được cả hai; HĐ Hoàn thành thì không ai.
bool canLockInvoice({required bool frozen, required bool isAdmin, required bool isAccountant}) => !frozen && (isAdmin || isAccountant);
bool canUnlockInvoice(Json inv, {required bool frozen, required bool isAdmin, required String userId}) =>
    !frozen && (isAdmin || '${inv['locked_by'] ?? ''}' == userId);
