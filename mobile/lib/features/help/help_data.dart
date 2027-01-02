import 'package:material_ui/material_ui.dart';

import '../../core/auth/app_user.dart';
import 'topics/help_contracts.dart';
import 'topics/help_general.dart';
import 'topics/help_system.dart';
import 'topics/help_work.dart';

/// Hướng dẫn sử dụng trong app — cùng cấu trúc với web (`helpTopics.js`):
/// NHÓM (phân hệ) → TRANG (một màn/tab) → MỤC {tiêu đề, các bước}. Nhóm/trang gắn [perm]
/// (quyền lớp A) để người không có quyền không thấy hướng dẫn của module họ không vào được.
/// Nội dung viết riêng cho app (chạm / ấn giữ / kéo xuống), không có Excel.
class HelpSection {
  const HelpSection(this.heading, this.items);
  final String heading;
  final List<String> items;
}

class HelpPage {
  const HelpPage({required this.id, required this.title, required this.sections, this.perm});
  final String id, title;
  final String? perm;
  final List<HelpSection> sections;
}

class HelpGroup {
  const HelpGroup({required this.id, required this.icon, required this.title, required this.pages, this.perm});
  final String id, title;
  final IconData icon;
  final String? perm;
  final List<HelpPage> pages;
}

/// Tab đang mở của màn chi tiết HĐ bán (tab giữ trong state, không lên URL) — màn chi
/// tiết ghi vào đây để nút ❓ mở đúng trang (giống store `activeSubTab.js` của web).
final helpScreenHint = ValueNotifier<String?>(null);

const helpGroups = <HelpGroup>[
  helpGeneral,
  helpHome,
  helpContracts,
  helpContractIn,
  helpDeptWork,
  helpTechWork,
  helpTender,
  helpApprovals,
  helpAccounting,
  helpWarrantyLookup,
  helpAdmin,
];

/// Nhóm + trang người dùng được xem (lọc quyền; nhóm rỗng thì bỏ).
List<HelpGroup> visibleHelp(AppUser? u) {
  bool ok(String? p) => p == null || (u?.has(p) ?? false);
  return [
    for (final g in helpGroups)
      if (ok(g.perm))
        HelpGroup(
          id: g.id,
          icon: g.icon,
          title: g.title,
          perm: g.perm,
          pages: [
            for (final p in g.pages)
              if (ok(p.perm)) p,
          ],
        ),
  ].where((g) => g.pages.isNotEmpty).toList();
}

/// Tìm trong tiêu đề trang/mục/bước (không phân biệt dấu do người gọi truyền [fold]).
List<(HelpGroup, HelpPage)> searchHelp(List<HelpGroup> groups, String q, String Function(String) fold) {
  final kw = fold(q.trim());
  if (kw.isEmpty) return const [];
  return [
    for (final g in groups)
      for (final p in g.pages)
        if (fold(
          [
            p.title,
            for (final s in p.sections) ...[s.heading, ...s.items],
          ].join(' '),
        ).contains(kw))
          (g, p),
  ];
}

/// Map màn hình hiện tại (đường dẫn go_router, kèm `?tab=`/`?inTab=`) → id trang hướng dẫn,
/// để nút ❓ mở đúng chỗ (bản app của `helpContext.js`). null = mở trang đầu.
String? helpPageFor(Uri uri) {
  final p = uri.path, q = uri.queryParameters;
  if (p == '/' || p.startsWith('/tong-quan')) return 'home';
  if (p.startsWith('/ke-toan')) return 'accounting';
  if (p == '/cai-dat') return 'settings';
  if (p == '/qlda') return 'contract-list';
  if (p == '/qlda/tao-moi' || RegExp(r'^/qlda/[^/]+/sua$').hasMatch(p)) return 'contract-form';
  if (p.startsWith('/qlda/')) {
    final tab = helpScreenHint.value ?? q['tab'] ?? 'contract-info';
    if (tab == 'purchase-contract-info') return q['inId'] != null ? 'cin-${q['inTab'] ?? 'info'}' : 'cin-list';
    return tab;
  }
  if (p.startsWith('/cong-viec/kt-co-dien')) return 'deptwork';
  if (p.startsWith('/cong-viec/ky-thuat')) return 'techwork';
  if (p.startsWith('/cong-viec/dau-thau/goi/')) return 'tender-detail';
  if (p.startsWith('/viec-dau-thau/') || p == '/cong-viec/dau-thau/my') return 'tender-my';
  if (p.startsWith('/cong-viec/dau-thau')) return 'tender-list';
  if (p.startsWith('/de-xuat')) return p.endsWith('/forms') ? 'approval-forms' : 'approvals';
  if (p == '/tracuu') return 'warranty-lookup';
  if (p.startsWith('/quantri')) {
    final s = p.split('/').length > 2 ? p.split('/')[2] : 'users';
    return switch (s) {
      'phan-quyen' => 'admin-perm',
      'nhat-ky-thay-doi' || 'chan-doan-hieu-nang' || 'telegram-log' || 'backup' => 'admin-tools',
      'feedback' => 'admin-feedback',
      _ => 'admin-catalog',
    };
  }
  return null;
}
