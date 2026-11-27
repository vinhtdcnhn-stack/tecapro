import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/core/auth/app_user.dart';
import 'package:qlda_mobile/features/tender/td_data.dart';

AppUser _u(int id, {String role = '2'}) => AppUser.fromJson({'id': id, 'email': 'u$id@x', 'full_name': 'U$id', 'role': role});

void main() {
  test('tdTree: thứ tự cây + cấp', () {
    final items = [
      {'id': 1, 'parent_item_id': null},
      {'id': 2, 'parent_item_id': 1},
      {'id': 3, 'parent_item_id': null},
      {'id': 4, 'parent_item_id': 2},
    ];
    final tree = tdTree(items);
    expect([for (final (it, l) in tree) '${it['id']}:$l'], ['1:0', '2:1', '4:2', '3:0']);
  });

  test('tdProgress bỏ đầu việc Hủy', () {
    expect(tdProgress([]), 0);
    expect(
      tdProgress([
        {'status': 'Hoàn thành'},
        {'status': 'Đang làm'},
        {'status': 'Hủy'},
      ]),
      50,
    );
  });

  test('tdRanks: giá thấp nhất hạng 1, đồng giá đồng hạng, bỏ đơn vị chưa có giá', () {
    final (ranks, total) = tdRanks([
      {'id': 'a', 'bid_price': '300'},
      {'id': 'b', 'bid_price': '100'},
      {'id': 'c', 'bid_price': '100'},
      {'id': 'd', 'bid_price': null},
    ]);
    expect(total, 3);
    expect(ranks, {'b': 1, 'c': 1, 'a': 3});
  });

  test('tdAmount theo tiền tệ', () {
    expect(tdAmount(null, 'VND'), '');
    expect(tdAmount('1500000', 'VND'), '1.500.000 đ');
    expect(tdAmount(2000, 'USD'), '2.000 USD');
  });

  test('isTenderHead / tdCanEdit', () {
    final members = [
      {'user_id': 5, 'dept_role': 'HEAD'},
      {'user_id': 6, 'dept_role': 'MEMBER'},
    ];
    expect(isTenderHead(_u(5), members), isTrue);
    expect(isTenderHead(_u(6), members), isFalse);
    expect(isTenderHead(_u(9, role: '1'), members), isTrue);
    expect(isTenderHead(null, members), isFalse);
    expect(tdCanEdit({'bid_maker_id': 6}, 6, false), isTrue);
    expect(tdCanEdit({'bid_maker_id': 6}, 7, false), isFalse);
    expect(tdCanEdit({'bid_maker_id': null}, 7, true), isTrue);
  });

  test('tdEntryTypes theo vai', () {
    final it = {'assignee_id': 2, 'created_by': 3};
    expect(tdEntryTypes(it, 2, false), ['discussion', 'report']);
    expect(tdEntryTypes(it, 3, false), ['discussion']);
    expect(tdEntryTypes(it, 9, false), isEmpty);
    expect(tdEntryTypes(it, 9, true), ['discussion', 'report', 'directive', 'decision']);
  });
}
