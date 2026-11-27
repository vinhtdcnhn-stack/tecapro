import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/app_user.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/data/common_providers.dart';
import '../../core/format/formatters.dart';

typedef Json = Map<String, dynamic>;

/// Trạng thái HĐ bán: nhãn + màu (nền, chữ) — khớp `getStatusBadge` web.
const contractStatuses = ['Pending', 'Active', 'Completed', 'Cancelled'];

String contractStatusLabel(Object? s) => switch ('$s') {
  'Active' => 'Đang thực hiện',
  'Completed' => 'Hoàn thành',
  'Pending' => 'Chờ xử lý',
  'Cancelled' => 'Hủy bỏ',
  _ => '${s ?? ''}',
};

(Color, Color) contractStatusColor(Object? s) => switch ('$s') {
  'Active' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  'Completed' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  'Pending' => (const Color(0xFFFEF9C3), const Color(0xFFA16207)),
  'Cancelled' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
};

class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final Object? status;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = contractStatusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(
        contractStatusLabel(status),
        style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Nhãn "Liên danh" cạnh số HĐ.
class JointVentureTag extends StatelessWidget {
  const JointVentureTag({super.key});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
    decoration: BoxDecoration(
      color: const Color(0xFFFFEDD5),
      border: Border.all(color: const Color(0xFFFED7AA)),
      borderRadius: BorderRadius.circular(999),
    ),
    child: const Text(
      'Liên danh',
      style: TextStyle(color: Color(0xFFC2410C), fontSize: 10, fontWeight: FontWeight.w700),
    ),
  );
}

/// Giá trị HĐ quy đổi VND CHỈ để hiển thị (danh sách/tổng) — tính toán nghiệp vụ dùng nguyên tệ.
double? contractVnd(Object? value, Json c) {
  final n = num.tryParse('${value ?? ''}');
  if (n == null) return null;
  if ('${c['currency_code']}' == 'USD') return (n * toNum(c['exchange_rate'])).roundToDouble();
  return n.toDouble();
}

/// Người dùng có chức danh PM (PM_TEAM) — được tạo HĐ bán như web.
bool isPmUser(AppUser? u) =>
    (u?.raw['positions'] as List? ?? const []).any((p) => p is Map && p['code'] == 'PM_TEAM') || u?.raw['position_code'] == 'PM_TEAM';

/// Chi tiết một HĐ bán (`GET /contracts/:id`).
final contractDetailProvider = FutureProvider.family<Json, String>((ref, id) async {
  ref.watch(userIdProvider);
  return Map<String, dynamic>.from(await ref.watch(apiProvider).get<Map<String, dynamic>>('/contracts/$id'));
});

/// Quyền lớp B của người dùng trong HĐ (`/contracts/:id/my-permissions`).
final contractPermsProvider = FutureProvider.family<({Set<String> perms, bool canToggleCompletion}), String>((ref, id) async {
  ref.watch(userIdProvider);
  try {
    final r = await ref.watch(apiProvider).get<Map<String, dynamic>>('/contracts/$id/my-permissions');
    return (perms: {for (final p in (r['perms'] as List? ?? const [])) '$p'}, canToggleCompletion: r['canToggleCompletion'] == true);
  } catch (_) {
    return (perms: <String>{}, canToggleCompletion: false); // như web: lỗi → không quyền
  }
});

/// Quyền thao tác trên một HĐ bán đang xem — bản app của `ContractPermContext` web.
///   canEdit       = admin hoặc PM của HĐ (quyền ghi chung; server vẫn chặn thật).
///   canEditSerial = canEdit hoặc Kỹ thuật của HĐ.
///   canView/canManage/canSection = quyền lớp B (co.*) do server tính.
///   frozen        = HĐ đã Hoàn thành → khóa mọi ghi trừ phiếu/nhật ký bảo hành.
class ContractScope {
  ContractScope({required this.contract, required this.perms, required this.canToggleCompletion, required AppUser? user})
    : userId = user == null ? null : '${user.id}',
      isAdmin = user?.isAdmin ?? false,
      isPm = user != null && _ids(contract['pm_member_ids']).contains('${user.id}'),
      isTech = user != null && _ids(contract['technical_member_ids']).contains('${user.id}'),
      isImportExport = user != null && _ids(contract['import_export_member_ids']).contains('${user.id}');

  final Json contract;
  final Set<String> perms;
  final bool canToggleCompletion;
  final String? userId;
  final bool isAdmin, isPm, isTech, isImportExport;
  bool get _edit => isAdmin || isPm;

  static const _frozenExempt = {'co.warranty.cases.manage', 'co.warranty.activities.manage'};
  static Set<String> _ids(Object? v) => {for (final e in (v as List? ?? const [])) '$e'};

  String get id => '${contract['id']}';
  String get contractNo => '${contract['contract_no'] ?? ''}';
  String get currency => '${contract['currency_code'] ?? 'VND'}';
  bool get frozen => contract['status'] == 'Completed';
  bool get canEdit => !frozen && _edit;
  bool get canEditSerial => !frozen && (_edit || isTech);
  bool canView(String key) => perms.contains(key);
  bool canSection(String key) => perms.contains(key);
  bool canManage(String key) => (frozen && !_frozenExempt.contains(key)) ? false : perms.contains(key);
}

/// Gộp chi tiết HĐ + quyền + người dùng thành [ContractScope] cho các tab.
final contractScopeProvider = FutureProvider.family<ContractScope, String>((ref, id) async {
  final c = await ref.watch(contractDetailProvider(id).future);
  final p = await ref.watch(contractPermsProvider(id).future);
  return ContractScope(
    contract: c,
    perms: p.perms,
    canToggleCompletion: p.canToggleCompletion,
    user: ref.watch(authControllerProvider.select((a) => a.user)),
  );
});

/// Sau khi sửa HĐ / đổi trạng thái: làm mới chi tiết + quyền + danh sách.
void invalidateContract(WidgetRef ref, String id) {
  ref.invalidate(contractDetailProvider(id));
  ref.invalidate(contractPermsProvider(id));
  ref.invalidate(contractsProvider);
}
