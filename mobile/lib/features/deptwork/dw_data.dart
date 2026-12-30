import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/app_user.dart';
import '../../core/data/common_providers.dart';
import '../../core/format/formatters.dart';

typedef Json = Map<String, dynamic>;

/// Module "Dự án và chuyển giao công nghệ" (web: `/cong-viec/kt-co-dien/:section`).
const dwBase = '/cong-viec/kt-co-dien';
const dwSections = {'board': 'Bảng công việc', 'logs': 'Nhật ký', 'capacity': 'Năng lực', 'stats': 'Thống kê'};

/// Mục chỉ quản lý (Trưởng/Phó ban, admin) thấy.
const dwManageSections = {'stats'};

List<Json> _list(Object? r) => [for (final e in (r as List? ?? const [])) Map<String, dynamic>.from(e as Map)];

final dwTeamsProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/dept-work/teams'));
});

/// Thành viên phòng (`{user_id, full_name, is_active, ...}`).
final dwMembersProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/dept-work/members'));
});

/// Bảng việc của phòng (kèm assignees, unread_count, latest_directive).
final dwTasksProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/dept-work/tasks'));
});

final dwTaskProvider = FutureProvider.autoDispose.family<Json, String>((ref, id) async {
  ref.watch(userIdProvider);
  return Map<String, dynamic>.from(await ref.watch(apiProvider).get<Map>('/dept-work/tasks/$id'));
});

final dwAttachmentsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, id) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/dept-work/tasks/$id/attachments'));
});

/// Dòng thời gian của việc — GET tự ghi mốc đã đọc ở server.
final dwEntriesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, id) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/dept-work/tasks/$id/entries'));
});

/// Nhật ký công việc theo (từ, đến, người).
final dwLogsProvider = FutureProvider.autoDispose.family<List<Json>, (String, String, int)>((ref, k) async {
  ref.watch(userIdProvider);
  final (from, to, uid) = k;
  return _list(await ref.watch(apiProvider).get<dynamic>('/dept-work/logs', query: {'from': from, 'to': to, 'user_id': uid}));
});

/// Báo cáo năng lực `{from, to, working_days, rows}` theo (từ, đến, segment).
final dwCapacityProvider = FutureProvider.autoDispose.family<Json, (String, String, String)>((ref, k) async {
  ref.watch(userIdProvider);
  final (from, to, seg) = k;
  return Map<String, dynamic>.from(
    await ref.watch(apiProvider).get<Map>('/dept-work/capacity', query: {'from': from, 'to': to, if (seg.isNotEmpty) 'segment': seg}),
  );
});

/// Thống kê số việc theo năm (chỉ quản lý); null = năm nay.
final dwStatsProvider = FutureProvider.autoDispose.family<Json, int?>((ref, year) async {
  ref.watch(userIdProvider);
  return Map<String, dynamic>.from(await ref.watch(apiProvider).get<Map>('/dept-work/stats', query: {'year': ?year}));
});

/// Việc ứng với một con số thống kê. [userId] null = cả ban, 'none' = chưa giao ai.
List<Json> dwStatTasks(Json stats, Object? userId, String col) => _list(stats['tasks']).where((t) {
  final inCol = col == 'total' || (col == 'overdue' ? t['overdue'] == true : t['bucket'] == col);
  if (!inCol) return false;
  if (userId == null) return true;
  final asg = dwAssignees(t);
  return userId == 'none' ? asg.isEmpty : asg.any((a) => _same(a['user_id'], userId));
}).toList();

/// Làm mới bảng việc + chi tiết 1 việc sau khi ghi.
void dwInvalidate(WidgetRef ref, [Object? taskId]) {
  ref.invalidate(dwTasksProvider);
  if (taskId != null) {
    ref.invalidate(dwTaskProvider('$taskId'));
    ref.invalidate(dwAttachmentsProvider('$taskId'));
    ref.invalidate(dwEntriesProvider('$taskId'));
  }
}

/// Quản lý việc phòng (tạo/giao/sửa/xóa): admin hoặc chức danh Trưởng ban (3) / Phó ban (4) —
/// HARDCODE như web (`canManageDeptWork`), không qua RBAC.
bool canManageDeptWork(AppUser? u) {
  if (u == null) return false;
  if (u.isAdmin) return true;
  final pos = u.raw['positions'] as List? ?? const [];
  return pos.any((p) => p is Map && const [3, 4].contains(toNum(p['id']).toInt()));
}

bool _same(Object? a, Object? b) => a != null && b != null && '$a' == '$b';

List<Json> dwAssignees(Json t) => _list(t['assignees']);

/// Đổi trạng thái: quản lý, người giao việc, nhóm trưởng việc cha hoặc bất kỳ người được giao (khớp isTaskLeadOrHead).
bool dwCanChangeStatus(Json t, int? uid, bool manage) =>
    manage || t['is_upper_lead'] == true || _same(t['created_by'], uid) || dwAssignees(t).any((a) => _same(a['assignee_id'], uid));

/// Xác nhận / trả lại kết quả: quản lý, nhóm trưởng việc cha hoặc chính người giao việc.
bool dwCanConfirm(Json t, int? uid, bool manage) => manage || t['is_upper_lead'] == true || _same(t['created_by'], uid);

/// Loại mục dòng thời gian được đăng theo vai trò (khớp `allowedEntryTypes` web/server).
List<String> dwEntryTypes(Json t, int? uid, bool manage) {
  final asg = dwAssignees(t);
  final isAssignee = asg.any((a) => _same(a['assignee_id'], uid));
  final isLead = t['is_upper_lead'] == true || asg.any((a) => a['is_lead'] == true && _same(a['assignee_id'], uid));
  final isCreator = _same(t['created_by'], uid);
  return [
    if (manage || isLead) ...['directive', 'decision'],
    if (isAssignee || manage) 'report',
    if (manage || isCreator || isAssignee || t['is_upper_member'] == true) 'discussion',
  ]..sort((a, b) => _order.indexOf(a).compareTo(_order.indexOf(b)));
}

const _order = ['discussion', 'report', 'directive', 'decision'];

/// "[mã] tên việc" — mã đầu việc / số gói thầu đứng trước tên nếu có.
String dwTitle(Json t) => '${'${t['task_code'] ?? ''}'.isEmpty ? '' : '[${t['task_code']}] '}${t['title'] ?? ''}';

/// "★ A, B" — nhóm trưởng gắn sao; chưa giao → 'Chưa giao'.
String dwAssigneesSummary(Json t) {
  final a = dwAssignees(t);
  if (a.isEmpty) return 'Chưa giao';
  return a.map((x) => x['is_lead'] == true ? '★ ${x['assignee_name']}' : '${x['assignee_name']}').join(', ');
}

/// Buổi làm — mỗi buổi 4 giờ công (khớp server).
const dwShifts = {'dem_truoc': 'Đêm hôm trước', 'sang': 'Sáng', 'chieu': 'Chiều', 'toi': 'Buổi tối'};

String dwShiftLabels(Object? keys) {
  final k = {for (final s in (keys as List? ?? const [])) '$s'};
  return dwShifts.entries.where((e) => k.contains(e.key)).map((e) => e.value).join(', ');
}

/// Buổi trùng với nhật ký KHÁC cùng ngày (1 buổi chỉ thuộc 1 nhật ký).
List<String> dwShiftConflicts(List<Json> logs, {Object? id, required String date, required List<String> shifts}) {
  final taken = {
    for (final l in logs)
      if (!_same(l['id'], id) && '${l['log_date'] ?? ''}'.startsWith(date)) ...[for (final s in (l['shifts'] as List? ?? const [])) '$s'],
  };
  return shifts.where(taken.contains).toList();
}

String dwLogHours(Json l) {
  final s = dwShiftLabels(l['shifts']);
  return s.isNotEmpty ? s : '${toNum(l['effort_hours']).toStringAsFixed(1)}h';
}

/// Màu % sử dụng năng lực: ≥90 đỏ, ≥50 vàng, còn lại xanh.
Color dwUtilColor(Object? u) {
  final v = toNum(u);
  return v >= 90
      ? const Color(0xFFDC2626)
      : v >= 50
      ? const Color(0xFFD97706)
      : const Color(0xFF16A34A);
}

String dwTaskCopyText(Json t) => [
  '📌 Việc phòng: ${dwTitle(t)}',
  if ('${t['parent_title'] ?? ''}'.isNotEmpty) 'Thuộc việc: ${t['parent_title']}',
  'Trạng thái: ${t['status'] ?? ''}${t['completion_pending'] == true ? ' (⏳ chờ xác nhận)' : ''}',
  'Người nhận: ${dwAssigneesSummary(t)}',
  if ('${t['priority'] ?? ''}'.isNotEmpty) 'Ưu tiên: ${t['priority']}',
  if (t['start_date'] != null) 'Bắt đầu: ${fmtDate(t['start_date'])}',
  if (t['due_date'] != null) 'Hạn: ${fmtDate(t['due_date'])}',
  if (t['origin'] == 'customer') 'Khách hàng: ${t['customer_name'] ?? ''}',
].join('\n');

String dwLogCopyText(Json l) =>
    '📌 Nhật ký ${fmtDate(l['log_date'])} — ${l['description'] ?? ''}'
    '${'${l['task_title'] ?? ''}'.isEmpty ? '' : ' (việc: ${l['task_title']})'} · ${dwLogHours(l)}';
