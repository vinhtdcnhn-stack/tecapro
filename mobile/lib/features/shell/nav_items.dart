import 'package:material_ui/material_ui.dart';

import '../../core/auth/app_user.dart';

/// Mục điều hướng chính — khớp thanh đáy bản web (BottomNav.jsx) và quyền RBAC lớp A.
class NavItem {
  const NavItem({required this.label, required this.icon, required this.path, this.children = const [], this.match = const []});
  final String label;
  final IconData icon;
  final String path;

  /// Mục con (vd "Công việc" → KT Cơ điện / Đấu thầu). Có ≥2 con thì bấm sẽ mở chọn.
  final List<NavItem> children;

  /// Tiền tố đường dẫn coi là thuộc mục này (để tô sáng mục đang chọn).
  final List<String> match;

  /// [location] là màn gốc của mục này (không phải màn chi tiết được mở từ nó).
  bool isRoot(String location) => location == path || children.any((c) => c.path == location);

  bool owns(String location) {
    final prefixes = match.isEmpty ? [path] : match;
    if (path == '/') return location == '/' || match.any((p) => location == p || location.startsWith('$p/'));
    return prefixes.any((p) => location == p || location.startsWith('$p/'));
  }
}

List<NavItem> buildNavItems(AppUser user) {
  final work = [
    if (user.has('module.deptwork.view'))
      const NavItem(label: 'Dự án và chuyển giao công nghệ', icon: Icons.engineering, path: '/cong-viec/kt-co-dien'),
    if (user.has('module.tender.view')) const NavItem(label: 'Kế hoạch đấu thầu', icon: Icons.gavel, path: '/cong-viec/dau-thau'),
  ];
  return [
    const NavItem(label: 'Trang chủ', icon: Icons.home_outlined, path: '/', match: ['/tong-quan', '/ke-toan']),
    if (user.has('module.contracts.view')) const NavItem(label: 'Hợp đồng', icon: Icons.description_outlined, path: '/qlda'),
    if (work.isNotEmpty)
      NavItem(label: 'Công việc', icon: Icons.work_outline, path: work.first.path, children: work, match: const ['/cong-viec', '/viec-dau-thau']),
    if (user.has('module.approvals.view')) const NavItem(label: 'Đề xuất', icon: Icons.inbox_outlined, path: '/de-xuat'),
    if (user.has('module.warranty_lookup.view')) const NavItem(label: 'Bảo hành', icon: Icons.verified_user_outlined, path: '/tracuu'),
    if (user.has('module.system.view') || user.isAdmin) const NavItem(label: 'Hệ thống', icon: Icons.settings_outlined, path: '/quantri'),
  ];
}
