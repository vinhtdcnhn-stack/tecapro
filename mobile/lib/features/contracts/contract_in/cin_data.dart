import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../contract_data.dart' show ContractScope;

typedef Json = Map<String, dynamic>;

/// Hằng số HĐ nhập — khớp `contractInUtils.js` web.
const cinCurrencies = ['VND', 'USD', 'EUR', 'JPY', 'CNY'];
const cinPurchaseTypes = ['Trong nước', 'Nhập khẩu'];
const cinStatuses = ['Active', 'Completed', 'Cancelled'];

String cinStatusLabel(Object? s) => switch ('$s') {
  'Active' => 'Đang thực hiện',
  'Completed' => 'Hoàn thành',
  'Cancelled' => 'Hủy bỏ',
  _ => '${s ?? ''}',
};

(Color, Color) cinStatusColor(Object? s) => switch ('$s') {
  'Active' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  'Completed' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  'Cancelled' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
};

(Color, Color) purchaseTypeColor(Object? t) =>
    '$t' == 'Nhập khẩu' ? (const Color(0xFFEDE9FE), const Color(0xFF6D28D9)) : (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8));

/// Tab con của chi tiết HĐ nhập — key khớp `SUB_TABS` web và `?inTab=` của deep link.
const cinTabs = [
  ('info', 'Thông tin', Icons.info_outline),
  ('documents', 'Tài liệu', Icons.folder_outlined),
  ('pricing', 'Bảng giá mua', Icons.request_quote_outlined),
  ('delivery', 'Nhận hàng', Icons.inventory_2_outlined),
  ('serials', 'Quản lý Serial', Icons.qr_code_2),
  ('payment', 'Thanh toán', Icons.payments_outlined),
  ('progress', 'Tiến độ theo BB', Icons.timeline),
  ('warranty', 'Bảo hành NCC', Icons.verified_user_outlined),
  ('guarantee', 'Bảo lãnh', Icons.shield_outlined),
  ('customs', 'Xuất nhập khẩu', Icons.public),
  ('logistics', 'Theo dõi logistics', Icons.local_shipping_outlined),
];

/// Các HĐ nhập của một HĐ bán (gồm HĐ nhập "dùng chung" nhập cho nhiều HĐ bán).
final contractInsProvider = FutureProvider.family<List<Json>, String>((ref, contractId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$contractId/contract-ins', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Danh sách nhà cung cấp (`GET /suppliers`, có ETag).
final suppliersProvider = FutureProvider<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/suppliers', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Quyền trong MỘT HĐ nhập — bản app của `ContractPermProvider` lồng trong `ContractInTab` web:
///   owner         = admin hoặc người tạo HĐ nhập → thấy MỌI tab/mục, ghi được mọi thứ.
///   canEditSerial = owner hoặc Kỹ thuật của HĐ bán.
///   canLinkSupply = owner hoặc PM của HĐ bán đang xem (cột "Nhập cho").
///   Người khác: tab/mục theo quyền lớp B `ci.*` của HĐ bán.
/// HĐ bán đã Hoàn thành → khóa mọi ghi.
class CinScope {
  CinScope(this.parent, this.item);
  final ContractScope parent;
  final Json item;

  String get id => '${item['id']}';
  String get contractNo => '${item['contract_no'] ?? ''}';
  String get currency => '${item['currency_code'] ?? 'VND'}'.isEmpty ? 'VND' : '${item['currency_code']}';
  double get rate => toNum(item['exchange_rate']) == 0 ? 1 : toNum(item['exchange_rate']);
  bool get frozen => parent.frozen;
  bool get owner => parent.isAdmin || (parent.userId != null && '${item['created_by']}' == parent.userId);
  bool get canEdit => !frozen && owner;
  bool get canEditSerial => !frozen && (owner || parent.isTech);
  bool get canLinkSupply => !frozen && (owner || parent.isPm);
  bool canView(String key) => owner || parent.perms.contains(key);
  bool canSection(String key) => owner || parent.perms.contains(key);

  /// Link 🔗 tới một tab của HĐ nhập này (dùng chung đường dẫn web).
  String link([String? inTab]) => '/qlda/${parent.id}?tab=purchase-contract-info&inId=$id${inTab == null ? '' : '&inTab=$inTab'}';
}

/// Người dùng được tạo HĐ nhập trong HĐ bán: admin / PM / Xuất nhập khẩu (HĐ chưa khóa).
bool canCreateContractIn(ContractScope s) => !s.frozen && (s.isAdmin || s.isPm || s.isImportExport);

/// Số tiền theo tiền tệ HĐ nhập (VND số nguyên, ngoại tệ 2 số lẻ).
String cinMoney(Object? v, String currency) => fmtMoney(toNum(v), currency: currency);

/// Nhãn màu nhỏ (trạng thái, loại mua hàng…).
class CinPill extends StatelessWidget {
  const CinPill(this.text, this.colors, {super.key});
  final String text;
  final (Color, Color) colors;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: colors.$1, borderRadius: BorderRadius.circular(99)),
    child: Text(
      text,
      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: colors.$2),
    ),
  );
}

class SharedTag extends StatelessWidget {
  const SharedTag({super.key, this.others = const []});
  final List<dynamic> others;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: others.isEmpty ? 'Nhập cho nhiều HĐ bán' : 'Cũng nhập cho: ${others.join(', ')}',
    child: const CinPill('Dùng chung', (Color(0xFFFEF3C7), Color(0xFF92400E))),
  );
}

/// Giá trị HĐ nhập (nguyên tệ, tự tính từ bảng giá mua).
double cinAmount(CinScope s) => toNum(s.item['amount']);

/// "A → B" cho cặp ngày (kèm nhãn tùy chọn), bỏ vế trống; cả hai trống → null (ẩn dòng).
String? cinRange(Object? a, Object? b, {String la = '', String lb = ''}) {
  final x = fmtDate(a), y = fmtDate(b);
  if (x.isEmpty && y.isEmpty) return null;
  return '$la${x.isEmpty ? '—' : x} → $lb${y.isEmpty ? '—' : y}';
}
