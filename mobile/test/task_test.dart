import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/contracts/tasks/task_logic.dart';

Json t(
  int id, {
  int? parent,
  String status = 'Chờ xử lý',
  String? due,
  String title = 'Việc',
  int? assignee,
  int? creator,
  Object? deps,
  int? pOff,
  String? start,
  String? completed,
}) => {
  'id': id,
  'parent_task_id': parent,
  'status': status,
  'due_date': due,
  'title': title,
  'assigned_to': assignee,
  'created_by': creator,
  'dependencies': deps ?? const [],
  'parent_start_offset': pOff,
  'start_date': start,
  'completed_at': completed,
};

void main() {
  test('quá hạn / sắp hạn bỏ qua việc đã đóng', () {
    expect(taskOverdue(t(1, due: '2026-11-20'), today: '2026-11-26'), isTrue);
    expect(
      taskOverdue(
        t(1, due: '2026-11-20', status: 'Hoàn thành'),
        today: '2026-11-26',
      ),
      isFalse,
    );
    expect(taskWarning(t(1, due: '2026-11-28'), today: '2026-11-26'), isTrue);
    expect(taskWarning(t(1, due: '2026-12-10'), today: '2026-11-26'), isFalse);
  });

  test('cây + lọc giữ tổ tiên + thu nhánh', () {
    final tasks = [t(1), t(2, parent: 1, status: 'Hoàn thành'), t(3, parent: 2), t(4)];
    final tree = TaskTree(tasks);
    expect(tree.roots.map((e) => e['id']), [1, 4]);
    final vis = visibleTaskIds(tasks, (x) => x['status'] == 'Hoàn thành');
    expect(vis, {'2', '1'});
    final flat = flattenTasks(tree.roots, tree.children, visible: vis);
    expect(flat.map((e) => (e.task['id'], e.depth, e.hasChildren)), [(1, 0, true), (2, 1, false)]);
    final col = flattenTasks(tree.roots, tree.children, collapsed: {'1'});
    expect(col.map((e) => e.task['id']), [1, 4]);
  });

  test('nhánh chuyển việc kiểu cũ (con trùng tên cha) thu sẵn', () {
    expect(transferredParentIds([t(1, title: 'Lắp đặt'), t(2, parent: 1, title: ' lắp đặt '), t(3, parent: 1, title: 'Khác')]), {'1'});
  });

  test('ngày bắt đầu: theo việc cha, bước trước (max + 1 + offset), cố định', () {
    final byId = {
      '1': t(1, start: '2026-01-10'),
      '2': t(2, due: '2026-01-20'),
      '3': t(3, due: '2026-01-25', status: 'Hoàn thành', completed: '2026-01-15'),
    };
    expect(resolveTaskStart(t(9, parent: 1, pOff: 5), byId, const {}), '2026-01-15');
    final deps = [
      {'dep_type': 'task', 'dep_task_id': 2, 'offset_days': 0},
      {'dep_type': 'task', 'dep_task_id': 3, 'offset_days': 2},
      {'dep_type': 'milestone', 'dep_progress_id': 7, 'offset_days': 0},
    ];
    final ms = {
      '7': {'id': 7, 'planned_date': '2026-01-30', 'actual_date': null},
    };
    expect(resolveTaskStart(t(9, deps: deps), byId, ms), '2026-01-31');
    expect(resolveTaskStart(t(9, deps: deps), byId, const {}), '2026-01-21');
    expect(resolveTaskStart(t(9, start: '2026-02-01'), byId, const {}), '2026-02-01');
  });

  test('quyền theo dòng khớp server', () {
    final parent = t(1, assignee: 5, creator: 9);
    final child = t(2, parent: 1, assignee: 6, creator: 5);
    final byId = {'1': parent, '2': child};
    final p5 = TaskPerms(uid: 5, canEdit: false, frozen: false, byId: byId);
    expect(p5.canCreateRoot, isFalse);
    expect(p5.write(parent), isFalse); // việc gốc chỉ PM sửa
    expect(p5.write(child), isTrue); // người được giao việc cha sửa được việc con
    expect(p5.addSub(parent), isTrue);
    expect(p5.reorder(child), isTrue);
    expect(p5.confirm(child), isTrue); // người giao việc
    expect(p5.entryTypes(parent), ['report', 'discussion']);
    final pm = TaskPerms(uid: 1, canEdit: true, frozen: false, byId: byId);
    expect(pm.entryTypes(child), ['report', 'directive', 'decision', 'discussion']);
    final frozen = TaskPerms(uid: 1, canEdit: true, frozen: true, byId: byId);
    expect(frozen.write(child) || frozen.changeStatus(child) || frozen.entryTypes(child).isNotEmpty, isFalse);
  });

  test('nhóm + dời thứ tự anh em', () {
    final g = groupTasks([
      {'id': 1, 'department_id': null},
      {'id': 2, 'department_id': 3, 'department_name': 'Kỹ thuật'},
    ], 'department');
    expect(g.map((e) => e.name), ['Kỹ thuật', 'Chưa phân phòng ban']);
    final sib = [t(1), t(2), t(3)];
    expect(moveSibling(sib, '2', -1), ['2', '1', '3']);
    expect(moveSibling(sib, '3', 1), isNull);
  });
}
