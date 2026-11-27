import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart';

/// Danh sách HĐ bán người dùng được xem (`GET /contracts`, đã lọc theo thành viên /
/// quyền xem tất cả; có ETag). Dùng chung: trang chủ (biết có tham gia dự án không,
/// dashboard điều hành) và danh sách HĐ (GĐ3).
final contractsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(userIdProvider); // đổi người dùng → tải lại
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contracts', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Id người đang đăng nhập — provider dữ liệu theo người dùng PHẢI watch cái này (apiProvider
/// không tự dựng lại khi đổi user, xem ghi chú ở api_client.dart).
final userIdProvider = Provider<int?>((ref) => ref.watch(authControllerProvider.select((a) => a.user?.id)));

/// Danh sách người dùng (`GET /users`, có ETag) — cho ô chọn người (thành viên HĐ, giao việc…).
/// Có cả người đã nghỉ (`is_active=false`): ô chọn lọc qua [selectableUsers].
final usersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/users', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Danh sách khách hàng / chủ đầu tư (`GET /customers`, có ETag).
final customersProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/customers', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Người còn làm việc (bản ghi thiếu `is_active` coi như còn — giống `userStatus.js`).
bool isUserActive(Map<String, dynamic> u) => u['is_active'] != false;

/// Lọc cho ô chọn người: người đang làm việc + người đã nghỉ đang được gán sẵn ([keepIds]),
/// để lần lưu sau không vô tình xóa người phụ trách cũ.
List<Map<String, dynamic>> selectableUsers(List<Map<String, dynamic>> users, Iterable<Object?> keepIds) {
  final keep = {
    for (final k in keepIds)
      if (k != null) '$k',
  };
  return users.where((u) => isUserActive(u) || keep.contains('${u['id']}')).toList();
}

/// Nhãn người dùng: tên (hoặc email) + " (đã nghỉ)" nếu không còn làm việc.
String userLabel(Map<String, dynamic>? u, {String fallback = ''}) {
  if (u == null) return fallback;
  final name = '${u['full_name'] ?? ''}'.isNotEmpty ? '${u['full_name']}' : '${u['email'] ?? fallback}';
  return isUserActive(u) ? name : '$name (đã nghỉ)';
}

/// Danh sách phòng ban (`/departments`) — ô chọn phòng ban khi giao/chuyển việc.
final departmentsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/departments', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Danh sách chức danh (`/positions`) — điều kiện bước duyệt theo chức danh (Đề xuất).
final positionsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/positions', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});
