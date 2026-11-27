import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/admin/adm_audit_labels.dart';
import 'package:qlda_mobile/features/admin/adm_backup.dart';
import 'package:qlda_mobile/features/admin/adm_data.dart';
import 'package:qlda_mobile/features/admin/adm_perf.dart';
import 'package:qlda_mobile/features/admin/adm_perf_system.dart';
import 'package:qlda_mobile/features/admin/adm_perm_data.dart';
import 'package:qlda_mobile/features/admin/adm_telegram_log.dart';
import 'package:qlda_mobile/features/settings/account_section.dart';

void main() {
  group('admFilterUsers', () {
    final users = <Json>[
      {'id': 1, 'full_name': 'Trần Văn A', 'email': 'a@x.vn', 'role': '1', 'department_id': 7, 'is_active': true},
      {
        'id': 2,
        'full_name': 'Nguyễn Thị B',
        'email': 'b@x.vn',
        'role': '0',
        'department_id': 3,
        'is_active': true,
        'extra_departments': [
          {'id': 7, 'name': 'Ban CN'},
        ],
      },
      {'id': 3, 'full_name': 'Lê C', 'role': '0', 'department_id': 3, 'is_active': false},
    ];
    test('mặc định chỉ người đang làm việc', () {
      expect(admFilterUsers(users).map((u) => u['id']), [1, 2]);
      expect(admFilterUsers(users, status: 'inactive').map((u) => u['id']), [3]);
      expect(admFilterUsers(users, status: '').length, 3);
    });
    test('lọc phòng gồm cả kiêm nhiệm', () {
      expect(admFilterUsers(users, dept: '7').map((u) => u['id']), [1, 2]);
    });
    test('vai trò + từ khóa bỏ dấu', () {
      expect(admFilterUsers(users, role: 'admin').map((u) => u['id']), [1]);
      expect(admFilterUsers(users, q: 'nguyen thi').map((u) => u['id']), [2]);
      expect(admFilterUsers(users, q: 'ban cn').map((u) => u['id']), [2]);
    });
  });

  test('admFilterPartners tìm tên/mã/MST', () {
    final rows = <Json>[
      {'name': 'Công ty Ánh Dương', 'code': 'AD', 'tax_code': '0101'},
      {'name': 'Bình Minh', 'code': 'BM', 'tax_code': '0202'},
    ];
    expect(admFilterPartners(rows, 'anh duong').length, 1);
    expect(admFilterPartners(rows, '0202').single['code'], 'BM');
    expect(admFilterPartners(rows, '').length, 2);
  });

  group('PermGraph / permToggle', () {
    final perms = <Json>[
      {'key': 'a.view'},
      {
        'key': 'a.manage',
        'requires': ['a.view'],
      },
      {
        'key': 'a.lock',
        'requires': ['a.manage'],
      },
    ];
    final g = PermGraph(perms);
    test('bật quyền tự bật tiền đề (đệ quy)', () {
      final r = permToggle(g, {}, 'a.lock', true);
      expect(r.next, {'a.view', 'a.manage', 'a.lock'});
      expect(r.added.toSet(), {'a.view', 'a.manage'});
    });
    test('bỏ tiền đề gỡ kèm quyền phụ thuộc đang có', () {
      final r = permToggle(g, {'a.view', 'a.manage', 'a.lock'}, 'a.view', false);
      expect(r.next, isEmpty);
      expect(r.removed.toSet(), {'a.manage', 'a.lock'});
      final r2 = permToggle(g, {'a.view', 'a.manage'}, 'a.lock', false);
      expect(r2.removed, isEmpty);
    });
    test('permGroups giữ thứ tự sort_order', () {
      final gs = permGroups([
        {'key': 'x', 'group': 'B', 'sort_order': 2},
        {'key': 'y', 'group': 'A', 'sort_order': 1},
        {'key': 'z', 'group': 'B', 'sort_order': 3},
      ]);
      expect(gs.map((e) => e.$1), ['A', 'B']);
      expect(gs[1].$2.map((p) => p['key']), ['x', 'z']);
    });
    test('permSetEffect: allow/deny loại trừ nhau, chạm lại thì bỏ', () {
      var (a, d) = permSetEffect({}, {'k'}, 'k', 'allow');
      expect(a, {'k'});
      expect(d, isEmpty);
      (a, d) = permSetEffect(a, d, 'k', 'allow');
      expect(a, isEmpty);
      expect(d, isEmpty);
    });
  });

  test('auditDiffRows U chỉ trường đổi, I bỏ trường rỗng/kỹ thuật', () {
    final u = auditDiffRows({
      'op': 'U',
      'changed_keys': ['amount', 'updated_at'],
      'before': {'amount': '1000'},
      'after': {'amount': '2500.5'},
    });
    expect(u, [('Số tiền', '1.000', '2.500,5')]);
    final i = auditDiffRows({
      'op': 'I',
      'after': {'id': 1, 'note': '', 'due_date': '2026-03-05', 'hide_amount': true},
    });
    expect(i, [('Ngày đến hạn', null, '05/03/2026'), ('Ẩn số tiền (dòng hệ thống)', null, 'Có')]);
    expect(auditTableLabel('contract_in'), 'Hợp đồng nhập');
    expect(auditTableLabel('x_y'), 'x_y');
  });

  test('định dạng hiệu năng / dung lượng / telegram', () {
    expect(perfMs(950), '950ms');
    expect(perfMs(1530), '1.5s');
    expect(perfBytes(1536), '1.5 KB');
    expect(perfBytes(null), '—');
    expect(perfDur(90061), '1n 1g');
    expect(perfColor(95), perfColor(91));
    expect(admFmtSize(3 * 1024 * 1024 * 1024), '3.00 GB');
    expect(admFmtSize(5 * 1024 * 1024), '5.0 MB');
    expect(admPlainText('<b>Xin</b> &lt;chào&gt; &amp; hẹn'), 'Xin <chào> & hẹn');
    final rows = <Json>[
      {'cached': true},
      {'cached': false},
      {},
    ];
    expect(perfFilterRoutes(rows, 'cached').length, 1);
    expect(perfFilterRoutes(rows, 'uncached').length, 2);
  });

  test('validatePasswordChange giống web', () {
    expect(validatePasswordChange('', 'a', 'a'), 'Vui lòng nhập đầy đủ thông tin.');
    expect(validatePasswordChange('x', 'short', 'short'), contains('8 ký tự'));
    expect(validatePasswordChange('x', '12345678', '1234567x'), contains('không khớp'));
    expect(validatePasswordChange('x', '12345678', '12345678'), isNull);
  });
}
