/// Người dùng đang đăng nhập — dữ liệu từ `/api/auth/login` hoặc `/api/auth/me`.
class AppUser {
  const AppUser({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.permissions,
    this.departmentName,
    this.positionName,
    this.raw = const {},
  });

  final int id;
  final String email;
  final String fullName;

  /// Server trả role dạng CHUỖI ("1" = admin) — luôn so qua [isAdmin].
  final String role;
  final Set<String> permissions;
  final String? departmentName;
  final String? positionName;
  final Map<String, dynamic> raw;

  bool get isAdmin => int.tryParse(role) == 1;

  /// Quyền RBAC lớp A (toàn cục). Admin luôn có đủ quyền.
  bool has(String perm) => isAdmin || permissions.contains(perm);

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
    id: (j['id'] as num).toInt(),
    email: (j['email'] ?? '') as String,
    fullName: (j['full_name'] ?? '') as String,
    role: '${j['role'] ?? ''}',
    permissions: {for (final p in (j['permissions'] as List? ?? const [])) '$p'},
    departmentName: j['department_name'] as String?,
    positionName: j['position_name'] as String?,
    raw: j,
  );

  Map<String, dynamic> toJson() => raw;
}
