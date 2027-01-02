import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/core/auth/app_user.dart';
import 'package:qlda_mobile/core/format/formatters.dart';
import 'package:qlda_mobile/features/contracts/contract_in/cin_data.dart' show cinTabs;
import 'package:qlda_mobile/features/contracts/detail/contract_detail_page.dart' show contractTabs;
import 'package:qlda_mobile/features/help/help_data.dart';

void main() {
  final allIds = [
    for (final g in helpGroups)
      for (final p in g.pages) p.id,
  ];

  test('id trang hướng dẫn không trùng, trang nào cũng có nội dung', () {
    expect(allIds.toSet().length, allIds.length);
    for (final g in helpGroups) {
      for (final p in g.pages) {
        expect(p.sections, isNotEmpty, reason: p.id);
        for (final s in p.sections) {
          expect(s.items, isNotEmpty, reason: '${p.id}/${s.heading}');
        }
      }
    }
  });

  test('mọi tab HĐ bán / HĐ nhập đều có trang hướng dẫn', () {
    for (final t in contractTabs) {
      if (t.id == 'purchase-contract-info') continue;
      expect(allIds, contains(t.id));
    }
    for (final t in cinTabs) {
      expect(allIds, contains('cin-${t.$1}'));
    }
  });

  test('helpPageFor map màn hình → trang, trang đích luôn tồn tại', () {
    final cases = {
      '/': 'home',
      '/tong-quan/revenue': 'home',
      '/ke-toan/invoice': 'accounting',
      '/cai-dat': 'settings',
      '/qlda': 'contract-list',
      '/qlda/tao-moi': 'contract-form',
      '/qlda/12/sua': 'contract-form',
      '/qlda/12?tab=contract-debt': 'contract-debt',
      '/qlda/12?tab=purchase-contract-info': 'cin-list',
      '/qlda/12?tab=purchase-contract-info&inId=3&inTab=payment': 'cin-payment',
      '/cong-viec/kt-co-dien/logs': 'deptwork',
      '/cong-viec/ky-thuat/board?task=3': 'techwork',
      '/cong-viec/dau-thau/goi/5?tab=lots': 'tender-detail',
      '/viec-dau-thau/9': 'tender-my',
      '/cong-viec/dau-thau/reports': 'tender-list',
      '/de-xuat/inbox': 'approvals',
      '/de-xuat/forms': 'approval-forms',
      '/tracuu': 'warranty-lookup',
      '/quantri/phan-quyen': 'admin-perm',
      '/quantri/backup': 'admin-tools',
      '/quantri/feedback': 'admin-feedback',
      '/quantri/customers': 'admin-catalog',
    };
    cases.forEach((loc, id) {
      expect(helpPageFor(Uri.parse(loc)), id, reason: loc);
      expect(allIds, contains(id));
    });
    expect(helpPageFor(Uri.parse('/khong-co')), isNull);
  });

  test('gợi ý tab đang mở thắng ?tab= trên URL', () {
    helpScreenHint.value = 'contract-warranty';
    expect(helpPageFor(Uri.parse('/qlda/1?tab=contract-info')), 'contract-warranty');
    helpScreenHint.value = null;
    expect(helpPageFor(Uri.parse('/qlda/1')), 'contract-info');
  });

  test('visibleHelp lọc theo quyền; admin thấy hết', () {
    AppUser u(Set<String> perms, {String role = '2'}) => AppUser(id: 1, email: '', fullName: '', role: role, permissions: perms);
    final basic = visibleHelp(u(const {}));
    expect(basic.map((g) => g.id), ['general', 'home']);
    final withC = visibleHelp(u({'module.contracts.view', 'module.approvals.view'}));
    expect(withC.map((g) => g.id), containsAll(['contracts', 'contract-in', 'approvals']));
    // Trang quản trị loại đơn cần quyền riêng.
    final ap = withC.firstWhere((g) => g.id == 'approvals');
    expect(ap.pages.map((p) => p.id), ['approvals']);
    expect(visibleHelp(u(const {}, role: '1')).length, helpGroups.length);
  });

  test('searchHelp không phân biệt dấu', () {
    final r = searchHelp(helpGroups, 'doi mat khau', foldVi);
    expect(r.map((e) => e.$2.id), contains('settings'));
    expect(searchHelp(helpGroups, '  ', foldVi), isEmpty);
  });
}
