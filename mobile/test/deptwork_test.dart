import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/core/auth/app_user.dart';
import 'package:qlda_mobile/core/ui/timeline.dart';
import 'package:qlda_mobile/features/deptwork/dw_data.dart';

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
}
