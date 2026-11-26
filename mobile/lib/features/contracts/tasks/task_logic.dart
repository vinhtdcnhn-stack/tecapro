// Logic tab "Công việc triển khai" — bản Dart của `taskUtils.js` + quyền theo dòng ở
// `ContractTaskTab.jsx` (khớp guard server canCreateTask/canWriteTask/canTransferTask/
// canChangeTaskStatus/canConfirmTaskCompletion/canReorderTasks).

import '../../../core/format/formatters.dart';
import '../progress/progress_logic.dart' show addDaysIso, dateDiff;

typedef Json = Map<String, dynamic>;

const taskPriorities = ['Thấp', 'Bình thường', 'Cao', 'Khẩn'];
const taskStatuses = ['Chờ xử lý', 'Đang thực hiện', 'Hoàn thành', 'Hủy'];

String? dayPart(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : null;
}

bool _closed(Json t) => t['status'] == 'Hoàn thành' || t['status'] == 'Hủy';

bool taskOverdue(Json t, {String? today}) {
  final due = dayPart(t['due_date']);
  if (due == null || _closed(t)) return false;
  return dateDiff(today ?? todayIso(), due)! < 0;
}

bool taskWarning(Json t, {String? today}) {
  final due = dayPart(t['due_date']);
  if (due == null || _closed(t)) return false;
  final d = dateDiff(today ?? todayIso(), due)!;
  return d >= 0 && d <= 3;
}

/// Lọc theo trạng thái nhanh (khớp bộ lọc web).
bool taskMatches(Json t, String filter) => switch (filter) {
  'waiting' => t['status'] == 'Chờ xử lý',
  'doing' => t['status'] == 'Đang thực hiện',
  'done' => t['status'] == 'Hoàn thành',
  'overdue' => taskOverdue(t),
  _ => true,
};

class TaskTree {
  TaskTree(List<Json> tasks) {
    for (final t in tasks) {
      byId['${t['id']}'] = t;
    }
    for (final t in tasks) {
      final pid = t['parent_task_id'] == null ? null : '${t['parent_task_id']}';
      if (pid != null && byId.containsKey(pid)) {
        children.putIfAbsent(pid, () => []).add(t);
      } else {
        roots.add(t);
      }
    }
  }
  final byId = <String, Json>{};
  final roots = <Json>[];
  final children = <String, List<Json>>{};
}

/// Id hiển thị theo bộ lọc: việc khớp + TẤT CẢ tổ tiên (giữ cây liền mạch).
Set<String> visibleTaskIds(List<Json> tasks, bool Function(Json) match) {
  final byId = {for (final t in tasks) '${t['id']}': t};
  final out = <String>{};
  for (final t in tasks) {
    if (!match(t)) continue;
    Json? cur = t;
    while (cur != null) {
      final id = '${cur['id']}';
      if (!out.add(id)) break;
      cur = cur['parent_task_id'] == null ? null : byId['${cur['parent_task_id']}'];
    }
  }
  return out;
}

/// Việc CHA có việc con trùng tên (dấu vết "chuyển việc" kiểu cũ) → mặc định thu lại.
Set<String> transferredParentIds(List<Json> tasks) {
  String norm(Object? s) => '${s ?? ''}'.trim().toLowerCase();
  final byId = {for (final t in tasks) '${t['id']}': t};
  final ids = <String>{};
  for (final t in tasks) {
    if (t['parent_task_id'] == null) continue;
    final p = byId['${t['parent_task_id']}'];
    if (p != null && norm(p['title']) == norm(t['title'])) ids.add('${p['id']}');
  }
  return ids;
}

/// Duyệt cây theo thứ tự trước → [(task, depth, hasChildren)], bỏ nhánh bị thu.
List<({Json task, int depth, bool hasChildren})> flattenTasks(
  List<Json> roots,
  Map<String, List<Json>> children, {
  Set<String> collapsed = const {},
  Set<String>? visible,
}) {
  final out = <({Json task, int depth, bool hasChildren})>[];
  bool vis(Json t) => visible == null || visible.contains('${t['id']}');
  void walk(Json n, int depth) {
    if (!vis(n)) return;
    final kids = (children['${n['id']}'] ?? const <Json>[]).where(vis).toList();
    out.add((task: n, depth: depth, hasChildren: kids.isNotEmpty));
    if (!collapsed.contains('${n['id']}')) {
      for (final c in kids) {
        walk(c, depth + 1);
      }
    }
  }

  for (final r in roots) {
    walk(r, 0);
  }
  return out;
}

/// Nhóm việc gốc theo phòng ban / người thực hiện ("Chưa…" xếp cuối).
List<({String key, String name, List<Json> tasks})> groupTasks(List<Json> tasks, String by) {
  final idKey = by == 'assignee' ? 'assigned_to' : 'department_id';
  final nameKey = by == 'assignee' ? 'assigned_to_name' : 'department_name';
  final empty = by == 'assignee' ? 'Chưa giao' : 'Chưa phân phòng ban';
  final map = <String, ({String key, String name, List<Json> tasks})>{};
  for (final t in tasks) {
    final k = '${t[idKey] ?? 'none'}';
    map.putIfAbsent(k, () => (key: k, name: '${t[nameKey] ?? empty}', tasks: <Json>[])).tasks.add(t);
  }
  final list = map.values.toList()..sort((a, b) => a.key == 'none' ? 1 : (b.key == 'none' ? -1 : 0));
  return list;
}

String? _stepFinish(Json? t) {
  if (t == null) return null;
  if (t['status'] == 'Hoàn thành' && t['completed_at'] != null) return dayPart(t['completed_at']);
  return dayPart(t['due_date']);
}

/// Ngày bắt đầu hiệu lực: neo theo việc cha (+offset) → MAX(ngày xong bước trước + 1 + offset)
/// → start_date thủ công → null.
String? resolveTaskStart(Json task, Map<String, Json> tasksById, Map<String, Json> milestonesById, [int guard = 0]) {
  if (guard > 50) return null;
  if (task['parent_start_offset'] != null && task['parent_task_id'] != null) {
    final p = tasksById['${task['parent_task_id']}'];
    final ps = p == null ? null : resolveTaskStart(p, tasksById, milestonesById, guard + 1);
    if (ps != null) return addDaysIso(ps, toNum(task['parent_start_offset']).toInt());
  }
  final deps = task['dependencies'] as List? ?? const [];
  if (deps.isNotEmpty) {
    String? mx;
    for (final d in deps.cast<Map>()) {
      String? finish;
      if (d['dep_type'] == 'task') {
        finish = _stepFinish(tasksById['${d['dep_task_id']}']);
      } else if (d['dep_type'] == 'milestone') {
        final m = milestonesById['${d['dep_progress_id']}'];
        finish = m == null ? null : (dayPart(m['actual_date']) ?? dayPart(m['planned_date']));
      }
      if (finish != null) {
        final c = addDaysIso(finish, toNum(d['offset_days']).toInt() + 1);
        if (mx == null || c.compareTo(mx) > 0) mx = c;
      }
    }
    if (mx != null) return mx;
  }
  return dayPart(task['start_date']);
}

/// Quyền theo dòng của người dùng hiện tại (khớp server).
class TaskPerms {
  TaskPerms({required this.uid, required this.canEdit, required this.frozen, required this.byId});
  final int? uid;
  final bool canEdit, frozen;
  final Map<String, Json> byId;

  bool _is(Object? v) => uid != null && '$v' == '$uid';
  Json? _parent(Json t) => t['parent_task_id'] == null ? null : byId['${t['parent_task_id']}'];

  bool get canCreateRoot => !frozen && canEdit;
  bool addSub(Json t) => !frozen && (canEdit || _is(t['assigned_to']));
  bool transfer(Json t) => !frozen && (canEdit || _is(t['assigned_to']) || _is(t['created_by']));
  bool write(Json t) {
    if (frozen) return false;
    if (canEdit) return true;
    if (t['parent_task_id'] == null) return false;
    if (_is(t['assigned_to'])) return true;
    final p = _parent(t);
    return p != null && _is(p['assigned_to']);
  }

  bool changeStatus(Json t) => !frozen && (write(t) || _is(t['assigned_to']) || _is(t['created_by']));
  bool confirm(Json t) => !frozen && (canEdit || _is(t['created_by']));
  bool reorder(Json t) {
    if (frozen) return false;
    if (canEdit) return true;
    if (t['parent_task_id'] == null) return false;
    final p = _parent(t);
    return p != null && _is(p['assigned_to']);
  }

  /// Chỉ người tạo (hoặc admin) mới đổi người thực hiện trong form sửa.
  bool editAssignee(Json? t, bool isAdmin) => t == null || isAdmin || _is(t['created_by']);

  /// Loại mục dòng thời gian được đăng (khớp taskEntryController.canPost).
  List<String> entryTypes(Json t) {
    if (frozen) return const [];
    final mgr = canEdit, asg = _is(t['assigned_to']), cre = _is(t['created_by']);
    return [if (asg || mgr) 'report', if (mgr) 'directive', if (mgr) 'decision', if (mgr || cre || asg) 'discussion'];
  }
}

/// Đoạn "Sao chép thông tin" của một việc (đường dẫn HĐ › việc cha › việc).
String taskCopyText(Json t, Json? contract) => [
  '📌 ${[if ('${contract?['contract_no'] ?? ''}'.isNotEmpty) 'HĐ ${contract!['contract_no']}', if ('${contract?['project_name'] ?? ''}'.isNotEmpty) '${contract!['project_name']}', if ('${t['parent_task_title'] ?? ''}'.isNotEmpty) '${t['parent_task_title']}', '${t['title'] ?? ''}'].join(' › ')}',
].join('\n');

/// Thứ tự id anh-em sau khi dời [id] lên (-1) / xuống (+1); null nếu không dời được.
List<String>? moveSibling(List<Json> siblings, String id, int dir) {
  final ids = [for (final s in siblings) '${s['id']}'];
  final i = ids.indexOf(id), j = i + dir;
  if (i < 0 || j < 0 || j >= ids.length) return null;
  ids[i] = ids[j];
  ids[j] = id;
  return ids;
}
