import '../../../core/format/formatters.dart';
import '../../../core/ui/date_range_sheet.dart';
import '../contract_data.dart';

/// Mặc định lọc ngày ký: cả năm hiện tại (như web).
DateRange currentYearRange() {
  final y = DateTime.now().year;
  return DateRange('$y-01-01', '$y-12-31');
}

/// Các cột ẩn/hiện được ở bảng tablet: (key, nhãn, cần quyền xem tiền).
const contractListColumns = [
  ('project_name', 'Tên dự án', false),
  ('customer_name', 'Chủ đầu tư', false),
  ('contract_date', 'Ngày ký', false),
  ('tender_name', 'Gói thầu', false),
  ('amount_before_vat', 'Trước VAT', true),
  ('amount_after_vat', 'Sau VAT', true),
  ('amount_usd', 'USD', true),
  ('pm_name', 'PM chính', false),
  ('status', 'Trạng thái', false),
];

enum ContractSort {
  none('Mặc định'),
  dateDesc('Ngày ký mới nhất'),
  dateAsc('Ngày ký cũ nhất'),
  contractNo('Số HĐ (A→Z)'),
  customer('Chủ đầu tư (A→Z)'),
  amountDesc('Giá trị lớn nhất', amount: true);

  const ContractSort(this.label, {this.amount = false});
  final String label;
  final bool amount;
}

class ContractFilter {
  const ContractFilter({this.text = '', this.status, this.pm, this.sort = ContractSort.none});
  final String text;
  final String? status;
  final String? pm;
  final ContractSort sort;

  ContractFilter copyWith({String? text, String? Function()? status, String? Function()? pm, ContractSort? sort}) => ContractFilter(
    text: text ?? this.text,
    status: status == null ? this.status : status(),
    pm: pm == null ? this.pm : pm(),
    sort: sort ?? this.sort,
  );
}

/// Lọc + sắp xếp danh sách HĐ (đã cắt theo khoảng ngày ký). [itemMatches] ≠ null → chỉ giữ HĐ
/// có hàng khớp ô "tìm theo tên hàng".
List<Json> applyContractFilter(List<Json> list, ContractFilter f, Map<String, int>? itemMatches) {
  final q = foldVi(f.text.trim());
  final out = list.where((c) {
    if (q.isNotEmpty) {
      final hay = foldVi(
        '${c['contract_no'] ?? ''} ${c['project_name'] ?? ''} ${c['customer_name'] ?? ''} ${c['pm_name'] ?? ''} ${contractStatusLabel(c['status'])}',
      );
      if (!hay.contains(q)) return false;
    }
    if (f.status != null && c['status'] != f.status) return false;
    if (f.pm != null && c['pm_name'] != f.pm) return false;
    if (itemMatches != null && !itemMatches.containsKey('${c['id']}')) return false;
    return true;
  }).toList();
  int s(Object? a, Object? b) => foldVi(a).compareTo(foldVi(b));
  switch (f.sort) {
    case ContractSort.none:
      break;
    case ContractSort.dateDesc:
      out.sort((a, b) => '${b['contract_date'] ?? ''}'.compareTo('${a['contract_date'] ?? ''}'));
    case ContractSort.dateAsc:
      out.sort((a, b) => '${a['contract_date'] ?? ''}'.compareTo('${b['contract_date'] ?? ''}'));
    case ContractSort.contractNo:
      out.sort((a, b) => s(a['contract_no'], b['contract_no']));
    case ContractSort.customer:
      out.sort((a, b) => s(a['customer_name'], b['customer_name']));
    case ContractSort.amountDesc:
      out.sort((a, b) => (contractVnd(b['amount_after_vat'], b) ?? 0).compareTo(contractVnd(a['amount_after_vat'], a) ?? 0));
  }
  return out;
}
