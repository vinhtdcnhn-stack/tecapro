import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/data/common_providers.dart';
import '../../core/format/formatters.dart';
import '../contracts/contract_in/cin_data.dart' show suppliersProvider;
import '../contracts/progress/progress_view.dart' show bbTypesProvider;

typedef Json = Map<String, dynamic>;

/// Một mục của module Hệ thống (bản app của sidebar `QuantriPage`).
class AdmSection {
  const AdmSection(this.key, this.label, this.icon, {this.viewPerm, this.managePerm});
  final String key, label;
  final IconData icon;

  /// Quyền lớp A để XEM mục (null = chỉ cần vào module Hệ thống).
  final String? viewPerm;

  /// Quyền GHI (hiện nút thêm/sửa).
  final String? managePerm;
}

/// Thứ tự + quyền khớp `VALID_SECTIONS` / `SECTION_VIEW_PERM` / `SECTION_MANAGE_PERM` của web.
const admSections = <AdmSection>[
  AdmSection('users', 'Người dùng', Icons.people_outline, viewPerm: 'system.users.view', managePerm: 'system.users.manage'),
  AdmSection('departments', 'Phòng ban', Icons.apartment, viewPerm: 'system.departments.view', managePerm: 'system.departments.manage'),
  AdmSection('positions', 'Vị trí', Icons.badge_outlined, viewPerm: 'system.positions.view', managePerm: 'system.positions.manage'),
  AdmSection('customers', 'Khách hàng', Icons.business, viewPerm: 'system.customers.view', managePerm: 'system.customers.manage'),
  AdmSection('suppliers', 'Nhà cung cấp', Icons.local_shipping_outlined, viewPerm: 'system.suppliers.view', managePerm: 'system.suppliers.manage'),
  AdmSection('bb-types', 'Loại biên bản', Icons.description_outlined, viewPerm: 'system.bbtypes.view', managePerm: 'system.bbtypes.manage'),
  AdmSection('telegram-log', 'Nhật ký Telegram', Icons.send_outlined, viewPerm: 'system.telegram_log.view'),
  AdmSection('feedback', 'Góp ý', Icons.feedback_outlined),
  AdmSection('backup', 'Sao lưu', Icons.backup_outlined, viewPerm: 'system.backup.manage'),
  AdmSection('phan-quyen', 'Phân quyền', Icons.admin_panel_settings_outlined, viewPerm: 'system.permissions.manage'),
  AdmSection('nhat-ky-thay-doi', 'Nhật ký thay đổi', Icons.history, viewPerm: 'system.audit_log.view'),
  AdmSection('chan-doan-hieu-nang', 'Chẩn đoán hiệu năng', Icons.speed, viewPerm: 'system.cache_hint.view'),
];

/// Danh sách người có thể làm quản lý trực tiếp (`GET /managers`).
final managersProvider = FutureProvider<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/managers', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Danh mục đơn giản Mã + Tên (phòng ban / vị trí / loại biên bản).
class AdmCatalog {
  const AdmCatalog({
    required this.path,
    required this.title,
    required this.codeLabel,
    required this.nameLabel,
    required this.addLabel,
    this.canDelete = false,
  });
  final String path, title, codeLabel, nameLabel, addLabel;
  final bool canDelete;
}

const admDepartments = AdmCatalog(
  path: '/departments',
  title: 'phòng ban',
  codeLabel: 'Mã phòng ban',
  nameLabel: 'Tên phòng ban',
  addLabel: 'Thêm phòng ban',
);
const admPositions = AdmCatalog(path: '/positions', title: 'vị trí', codeLabel: 'Mã vị trí', nameLabel: 'Tên vị trí', addLabel: 'Thêm vị trí');
const admBbTypes = AdmCatalog(
  path: '/bb-types',
  title: 'loại biên bản',
  codeLabel: 'Mã',
  nameLabel: 'Tên đầy đủ',
  addLabel: 'Thêm loại biên bản',
  canDelete: true,
);

/// Provider danh sách của danh mục.
FutureProvider<List<Json>> admCatalogProvider(AdmCatalog c) => switch (c.path) {
  '/departments' => departmentsProvider,
  '/positions' => positionsProvider,
  _ => _bbTypesAll,
};

// bbTypesProvider là autoDispose — bọc lại để dùng chung kiểu FutureProvider.
final _bbTypesAll = FutureProvider<List<Json>>((ref) => ref.watch(bbTypesProvider.future));

/// Khách hàng / nhà cung cấp — cùng form (Mã, Tên, MST, Địa chỉ, [Ghi chú], Trạng thái).
class AdmPartner {
  const AdmPartner({required this.path, required this.noun, required this.codeLabel, required this.hasNote});
  final String path, noun, codeLabel;
  final bool hasNote;
}

const admCustomers = AdmPartner(path: '/customers', noun: 'khách hàng', codeLabel: 'Mã khách hàng', hasNote: false);
const admSuppliers = AdmPartner(path: '/suppliers', noun: 'nhà cung cấp', codeLabel: 'Mã NCC', hasNote: true);

FutureProvider<List<Json>> admPartnerProvider(AdmPartner p) => p.path == '/customers' ? customersProvider : suppliersProvider;

/// Lọc người dùng như `UserTable` web: trạng thái ('' | active | inactive), phòng (chính +
/// kiêm nhiệm), vai trò ('' | admin | user), từ khóa (bỏ dấu) trên tên/email/username/mã/sđt/phòng.
List<Json> admFilterUsers(List<Json> users, {String status = 'active', String dept = '', String role = '', String q = ''}) {
  final kw = foldVi(q.trim());
  return users.where((u) {
    final active = isUserActive(u);
    if (status == 'active' && !active) return false;
    if (status == 'inactive' && active) return false;
    final extras = [for (final d in (u['extra_departments'] as List? ?? const [])) Map<String, dynamic>.from(d as Map)];
    if (dept.isNotEmpty && '${u['department_id']}' != dept && !extras.any((d) => '${d['id']}' == dept)) return false;
    final isAdm = int.tryParse('${u['role']}') == 1;
    if (role == 'admin' && !isAdm) return false;
    if (role == 'user' && isAdm) return false;
    if (kw.isEmpty) return true;
    final hay = foldVi(
      [
        u['full_name'],
        u['email'],
        u['username'],
        u['employee_code'],
        u['phone'],
        u['department_name'],
        ...extras.map((d) => d['name']),
      ].map((v) => v ?? '').join(' '),
    );
    return hay.contains(kw);
  }).toList();
}

/// Lọc khách hàng / NCC theo tên, mã, MST, địa chỉ.
List<Json> admFilterPartners(List<Json> rows, String q) {
  final kw = foldVi(q.trim());
  if (kw.isEmpty) return rows;
  return rows.where((r) => [r['name'], r['code'], r['tax_code'], r['address']].any((v) => v != null && foldVi(v).contains(kw))).toList();
}
