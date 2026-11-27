import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';

// Nhãn tiếng Việt cho bảng/cột kỹ thuật của Nhật ký thay đổi — khớp `auditLabels.js` web.
// Bảng/cột chưa khai báo → hiện key thô.

const auditTableLabels = <String, String>{
  'contract_out': 'Hợp đồng bán',
  'contract_out_member': 'Thành viên hợp đồng',
  'contract_out_boq': 'Dòng bảng giá (BOQ)',
  'contract_out_progress': 'Tiến độ theo biên bản',
  'contract_receivable': 'Lịch công nợ phải thu',
  'contract_receivable_payment': 'Tiền về (công nợ)',
  'contract_task': 'Công việc triển khai',
  'contract_task_attachment': 'Tệp đính kèm công việc',
  'contract_guarantee': 'Bảo lãnh',
  'contract_equipment': 'Thiết bị bàn giao',
  'equipment_serial': 'Serial thiết bị',
  'contract_out_delivery': 'Đợt giao hàng (HĐ bán)',
  'contract_out_invoice': 'Hóa đơn',
  'contract_out_invoice_item': 'Dòng hóa đơn',
  'warranty_case': 'Case bảo hành',
  'warranty_case_equipment': 'Thiết bị trong case bảo hành',
  'warranty_activity': 'Nhật ký xử lý bảo hành',
  'document': 'Tài liệu hợp đồng',
  'document_file': 'Tệp tài liệu',
  'document_folder': 'Thư mục tài liệu',
  'contract_in': 'Hợp đồng nhập',
  'contract_in_boq': 'Bảng giá mua (HĐ nhập)',
  'contract_in_payable': 'Lịch thanh toán (HĐ nhập)',
  'contract_in_payment': 'Thanh toán (HĐ nhập)',
  'contract_in_delivery': 'Đợt nhận hàng',
  'contract_in_delivery_item': 'Dòng nhận hàng',
  'contract_in_delivery_serial': 'Serial nhận hàng',
  'contract_in_guarantee': 'Bảo lãnh (HĐ nhập)',
  'contract_in_customs': 'Xuất nhập khẩu',
  'contract_in_logistics': 'Logistics',
  'contract_in_logistics_update': 'Cập nhật logistics',
  'contract_in_progress': 'Tiến độ theo BB (HĐ nhập)',
  'contract_in_supplier_warranty': 'Bảo hành NCC',
  'contract_in_warranty_claim': 'Yêu cầu bảo hành NCC',
};

String auditTableLabel(Object? t) => auditTableLabels['$t'] ?? '$t';

const auditFieldLabels = <String, String>{
  'description': 'Diễn giải',
  'name': 'Tên',
  'title': 'Tiêu đề',
  'note': 'Ghi chú',
  'notes': 'Ghi chú',
  'status': 'Trạng thái',
  'amount': 'Số tiền',
  'amount_before_vat': 'Thành tiền trước VAT',
  'amount_after_vat': 'Thành tiền sau VAT',
  'unit_price': 'Đơn giá',
  'quantity': 'Số lượng',
  'unit': 'Đơn vị',
  'vat_rate': 'Thuế suất VAT',
  'hide_amount': 'Ẩn số tiền (dòng hệ thống)',
  'warranty_period': 'Ghi chú bảo hành',
  'warranty_months': 'Số tháng bảo hành',
  'warranty_bb_id': 'Biên bản mốc bảo hành',
  'boq_warranty_months': 'Số tháng BH mặc định (bảng giá)',
  'boq_warranty_bb_id': 'Biên bản mốc BH mặc định (bảng giá)',
  'vat_percent': 'Thuế suất VAT',
  'currency_code': 'Loại tiền',
  'exchange_rate': 'Tỷ giá',
  'due_date': 'Ngày đến hạn',
  'delay_reason': 'Lý do trễ',
  'contract_no': 'Số hợp đồng',
  'contract_date': 'Ngày ký',
  'start_date': 'Ngày bắt đầu',
  'finish_date': 'Ngày kết thúc',
  'signed_date': 'Ngày ký',
  'invoice_no': 'Số hóa đơn',
  'invoice_date': 'Ngày hóa đơn',
  'serial': 'Serial',
  'serial_no': 'Serial',
  'model': 'Model',
  'member_role': 'Vai trò',
  'user_id': 'Người dùng',
  'created_by': 'Người tạo',
  'sort_order': 'Thứ tự',
  'is_deleted': 'Đã xóa',
  'project_name': 'Tên dự án',
  'tender_name': 'Tên gói thầu',
  'customer_id': 'Khách hàng',
  'supplier_id': 'Nhà cung cấp',
  'file_name': 'Tên tệp',
  'folder_id': 'Thư mục',
  'penalty_note': 'Ghi chú',
  'planned_date': 'Ngày theo HĐ',
  'actual_date': 'Ngày thực tế',
  'reason': 'Nguyên nhân chậm trễ',
  'hd_offset_days': 'Ngày theo HĐ — số ngày từ mốc gốc',
  'hd_base_bb_type_id': 'Ngày theo HĐ — mốc gốc (biên bản)',
  'hd_base_anchor': 'Ngày theo HĐ — mốc gốc (ngày ký HĐ)',
  'offset_days': 'Ngày dự kiến — số ngày từ mốc gốc',
  'base_bb_type_id': 'Ngày dự kiến — mốc gốc (biên bản)',
  'base_anchor': 'Ngày dự kiến — mốc gốc (ngày ký HĐ)',
};

String auditFieldLabel(String k) => auditFieldLabels[k] ?? k;

const auditOps = <String, (String, Color)>{'I': ('Tạo mới', Color(0xFF15803D)), 'U': ('Sửa', Color(0xFFB45309)), 'D': ('Xóa', Color(0xFFCC0000))};

const _hiddenKeys = {'id', 'created_at', 'updated_at', 'search_vector', 'tsv'};

/// Định dạng giá trị JSON thô như `fmtValue` web.
String auditFmtValue(Object? v) {
  if (v == null || v == '') return '(trống)';
  if (v is bool) return v ? 'Có' : 'Không';
  if (v is Map || v is List) return jsonEncode(v);
  final s = '$v';
  final dm = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(s);
  if (dm != null) return '${dm[3]}/${dm[2]}/${dm[1]}';
  if (RegExp(r'^\d{4}-\d{2}-\d{2}T').hasMatch(s)) return fmtDateTime(s);
  if (RegExp(r'^-?\d+(\.\d+)?$').hasMatch(s)) {
    final n = num.tryParse(s);
    if (n != null) return NumberFormat('#,##0.####', 'vi_VN').format(n);
  }
  return s;
}

/// Các dòng chi tiết (nhãn trường, cũ, mới) — U: chỉ trường đổi (cũ→mới);
/// I/D: giá trị bản ghi (mới / trước khi xóa), bỏ trường rỗng + khóa kỹ thuật (cũ = null).
List<(String, String?, String)> auditDiffRows(Map<String, dynamic> row) {
  Map<String, dynamic> m(Object? o) => o is Map ? Map<String, dynamic>.from(o) : const {};
  final before = m(row['before']), after = m(row['after']);
  if (row['op'] == 'U') {
    final keys = [for (final k in row['changed_keys'] as List? ?? const []) '$k'].where((k) => !_hiddenKeys.contains(k));
    return [for (final k in keys) (auditFieldLabel(k), auditFmtValue(before[k]), auditFmtValue(after[k]))];
  }
  final data = row['op'] == 'D' ? before : after;
  return [
    for (final e in data.entries)
      if (!_hiddenKeys.contains(e.key) && e.value != null && e.value != '') (auditFieldLabel(e.key), null, auditFmtValue(e.value)),
  ];
}
