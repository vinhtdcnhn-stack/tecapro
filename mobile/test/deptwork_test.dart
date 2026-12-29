import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/core/auth/app_user.dart';
import 'package:qlda_mobile/core/ui/timeline.dart';
import 'package:qlda_mobile/core/ui/date_range_sheet.dart';
import 'package:qlda_mobile/features/deptwork/dw_data.dart';
import 'package:qlda_mobile/features/deptwork/dw_filters.dart';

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
