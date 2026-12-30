import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/core/auth/app_user.dart';
import 'package:qlda_mobile/core/ui/timeline.dart';
import 'package:qlda_mobile/core/ui/date_range_sheet.dart';
import 'package:qlda_mobile/features/deptwork/dw_data.dart';
import 'package:qlda_mobile/features/deptwork/dw_filters.dart';
import 'package:qlda_mobile/features/deptwork/dw_tree.dart';

AppUser _u(int id, {String role = '2', List<int> pos = const []}) => AppUser.fromJson({
  'id': id,
  'email': 'u$id@x',
  'full_name': 'U$id',
  'role': role,
  'positions': [
    for (final p in pos) {'id': p},
  ],
});

void main() {
  final task = {
    'id': 1,
    'created_by': 10,
    'assignees': [
      {'id': 100, 'assignee_id': 20, 'assignee_name': 'An', 'is_lead': true},
      {'id': 101, 'assignee_id': 21, 'assignee_name': 'Bình', 'is_lead': false},
    ],
  };

  test('canManageDeptWork: admin hoặc Trưởng/Phó ban (3, 4)', () {
    expect(canManageDeptWork(_u(1, role: '1')), isTrue);
    expect(canManageDeptWork(_u(2, pos: [5, 4])), isTrue);
    expect(canManageDeptWork(_u(3, pos: [5])), isFalse);
    expect(canManageDeptWork(null), isFalse);
  });

  test('quyền đổi trạng thái / xác nhận theo vai trò', () {
    expect(dwCanChangeStatus(task, 21, false), isTrue);
    expect(dwCanChangeStatus(task, 10, false), isTrue);
    expect(dwCanChangeStatus(task, 99, false), isFalse);
    expect(dwCanConfirm(task, 20, false), isFalse);
    expect(dwCanConfirm(task, 10, false), isTrue);
    expect(dwCanConfirm(task, 99, true), isTrue);
  });

  test('dwEntryTypes: nhóm trưởng được chỉ đạo, thành viên chỉ báo cáo/trao đổi, người ngoài không đăng', () {
    expect(dwEntryTypes(task, 20, false), ['discussion', 'report', 'directive', 'decision']);
    expect(dwEntryTypes(task, 21, false), ['discussion', 'report']);
    expect(dwEntryTypes(task, 10, false), ['discussion']);
    expect(dwEntryTypes(task, 99, false), isEmpty);
  });

  test('dwAssigneesSummary gắn ★ nhóm trưởng', () {
    expect(dwAssigneesSummary(task), '★ An, Bình');
    expect(dwAssigneesSummary({'assignees': []}), 'Chưa giao');
  });

  test('buổi làm: nhãn theo thứ tự cố định + chặn trùng buổi cùng ngày', () {
    expect(dwShiftLabels(['chieu', 'sang']), 'Sáng, Chiều');
    final logs = [
      {
        'id': 1,
        'log_date': '2026-11-27',
        'shifts': ['sang'],
      },
      {
        'id': 2,
        'log_date': '2026-11-26',
        'shifts': ['chieu'],
      },
    ];
    expect(dwShiftConflicts(logs, date: '2026-11-27', shifts: ['sang', 'chieu']), ['sang']);
    expect(dwShiftConflicts(logs, id: 1, date: '2026-11-27', shifts: ['sang']), isEmpty);
    expect(dwLogHours({'shifts': [], 'effort_hours': '8'}), '8.0h');
  });

  test('TimelineEntry.fromJson đọc được id dạng chuỗi (bigint)', () {
    final e = TimelineEntry.fromJson({
      'id': '15',
      'author_id': '7',
      'entry_type': 'report',
      'content': 'x',
      'created_at': '2026-11-27T01:00:00Z',
      'images': [
        {'id': '3', 'file_name': 'a.png', 'file_path': '/uploads/a.png'},
      ],
    });
    expect(e.id, 15);
    expect(e.authorId, 7);
    expect(e.files.single.id, 3);
  });

  test('kỳ: tuần thứ Hai → Chủ nhật, tháng', () {
    expect(dwPeriodRange('week', today: '2026-12-29'), const DateRange('2026-12-28', '2027-01-03'));
    expect(dwPeriodRange('week', today: '2027-01-03'), const DateRange('2026-12-28', '2027-01-03'));
    expect(dwPeriodRange('lastWeek', today: '2026-12-28'), const DateRange('2026-12-21', '2026-12-27'));
    expect(dwPeriodRange('month', today: '2028-02-10'), const DateRange('2028-02-01', '2028-02-29'));
  });

  test('nhóm trong kỳ theo ngày bắt đầu + ngày hoàn thành giờ VN', () {
    const r = DateRange('2026-12-21', '2026-12-27');
    String? g(String s, String start, [String? done]) => dwPeriodGroup({'status': s, 'start_date': start, 'completed_at': done}, r);
    expect(g('Hoàn thành', '2026-01-01', '2026-12-20T17:30:00Z'), 'done'); // 00:30 thứ Hai giờ VN
    expect(g('Hoàn thành', '2026-01-01', '2026-12-27T17:30:00Z'), 'doing');
    expect(g('Hoàn thành', '2026-01-01', '2026-12-20T10:00:00Z'), isNull);
    expect(g('Đang thực hiện', '2026-12-27'), 'doing');
    expect(g('Đang thực hiện', '2026-12-28'), isNull);
    expect(g('Chờ xử lý', '2026-01-01'), isNull);
    expect(g('Hủy', '2026-01-01'), isNull);
  });

  test('tìm không dấu theo tên, mã, người nhận; số ngày làm', () {
    final t = {...task, 'title': 'Điều hòa', 'task_code': 'TBMT-05', 'status': 'Đang thực hiện', 'start_date': '2026-12-28'};
    for (final q in ['dieu hoa', 'tbmt-05', 'binh', '']) {
      expect(dwMatchesSearch(t, q), isTrue, reason: q);
    }
    expect(dwMatchesSearch(t, 'xyz'), isFalse);
    expect(dwDurationText(t, today: '2026-12-29'), 'đã 2 ngày');
    expect(dwDurationText({...t, 'status': 'Hoàn thành', 'completed_at': '2026-12-28T03:00:00Z'}), 'làm trong 1 ngày');
    expect(dwTitle(t), '[TBMT-05] Điều hòa');
  });

  group('việc cha / việc con', () {
    Json t(Object id, Object? parent, int level, {String s = 'Đang thực hiện', String title = '', Object? by}) => {
      'id': '$id',
      'parent_id': parent == null ? null : '$parent',
      'level': level,
      'status': s,
      'title': title,
      'created_by': by,
      'assignees': <Object>[],
    };
    final tasks = [
      t(3, 2, 3, title: 'cháu'),
      t(9, null, 1, title: 'khác'),
      t(1, null, 1, title: 'gốc'),
      t(2, 1, 2, title: 'con', s: 'Hoàn thành'),
      t(5, 4, 2, title: 'con của việc không xem được'),
    ];
    String rows(bool Function(Json) q, bool Function(Json) f) =>
        dwTreeRows(tasks, q, f).map((r) => '${r.task['id']}@${r.depth}${r.context ? '*' : ''}').join(' ');

    test('xếp cây theo vị trí việc đứng đầu; cha không xem được thì con đứng riêng', () {
      expect(rows((_) => true, (_) => true), '1@0 2@1 3@2 9@0 5@0');
    });
    test('lọc giữ việc cha làm ngữ cảnh; tìm trúng cha thì ra cả việc con', () {
      expect(rows((_) => true, (x) => x['status'] == 'Hoàn thành'), '1@0* 2@1');
      expect(rows((x) => x['title'] == 'cháu', (_) => true), '1@0* 2@1* 3@2');
      expect(rows((x) => x['title'] == 'gốc', (_) => true), '1@0 2@1 3@2');
    });
    test('đếm đầu việc bỏ việc cha làm tiêu đề; ẩn trạng thái khi việc con chưa xong hết', () {
      expect(dwCountWork(dwTreeRows(tasks, (_) => true, (_) => true)), 3); // cháu, khác, việc 5
      expect(dwCountWork(dwTreeRows(tasks, (_) => true, (x) => x['title'] == 'gốc')), 1);
      Json p(int done, int all, [String s = 'Đang thực hiện']) => {'status': s, 'child_done_count': done, 'child_count': all};
      expect(dwStatusHidden(p(0, 1)), isTrue);
      expect(dwStatusHidden(p(1, 1)), isFalse);
      expect(dwStatusHidden(p(0, 0)), isFalse);
      expect(dwStatusHidden(p(0, 1, 'Hủy')), isFalse);
    });
    test('chọn việc cha: không vòng lặp, tối đa 3 cấp, bỏ việc đã xong', () {
      List<Object?> ids(Json? x) => [for (final p in dwParentOptions(tasks, x)) p['id']];
      expect(ids(null), ['9', '1', '5']);
      expect(ids(tasks[2]), isEmpty); // gốc cao 3 cấp
      expect(ids(tasks[3]), ['9', '1']); // con (kèm cháu)
    });
    test('quyền thêm việc con', () {
      expect(dwCanAddChild(t(1, null, 1), 7, true), isTrue);
      expect(dwCanAddChild(t(1, null, 1), 7, false), isFalse);
      expect(dwCanAddChild(t(1, null, 1, by: 7), 7, false), isTrue);
      expect(dwCanAddChild(t(1, 2, 3), 7, true), isFalse);
      expect(dwCanAddChild(t(1, null, 1, s: 'Hoàn thành'), 7, true), isFalse);
      Json asg(String state) => {
        ...t(1, null, 1),
        'assignees': [
          {'assignee_id': 7, 'accept_state': state},
        ],
      };
      expect(dwCanAddChild(asg('accepted'), 7, false), isTrue);
      expect(dwCanAddChild(asg('pending'), 7, false), isFalse);
    });
  });

  test('dwStatTasks lọc đúng danh sách sau con số', () {
    final d = {
      'tasks': [
        {
          'id': 1,
          'bucket': 'doing',
          'overdue': true,
          'assignees': [
            {'user_id': 3},
          ],
        },
        {'id': 2, 'bucket': 'done', 'overdue': false, 'assignees': <Object>[]},
      ],
    };
    List<Object?> ids(Object? u, String c) => [for (final t in dwStatTasks(d, u, c)) t['id']];
    expect(ids(null, 'total'), [1, 2]);
    expect(ids(3, 'overdue'), [1]);
    expect(ids('none', 'total'), [2]);
    expect(ids(3, 'done'), isEmpty);
  });
}
