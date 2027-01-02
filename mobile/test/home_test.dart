import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/core/auth/app_user.dart';
import 'package:qlda_mobile/core/format/formatters.dart';
import 'package:qlda_mobile/core/live/live_counts.dart';
import 'package:qlda_mobile/features/home/exec/exec_data.dart';
import 'package:qlda_mobile/features/home/home_page.dart';
import 'package:qlda_mobile/features/home/tracking/tracking_item.dart';

String _iso(int addDays) {
  final d = DateTime.now().add(Duration(days: addDays));
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

TrackingItem _it(Map<String, dynamic> m) => TrackingItem({'source_type': 'task', 'source_id': 1, ...m});

void main() {
  group('TrackingItem.targetUrl giống web', () {
    test('việc HĐ bán kèm taskId', () {
      expect(_it({'contract_id': 12, 'source_id': 5}).targetUrl, '/qlda/12?tab=contract-tasks&taskId=5');
    });
    test('mốc HĐ nhập → tab con', () {
      expect(
        _it({'source_type': 'in_payable', 'contract_id': 12, 'contract_in_id': 3, 'side': 'Nhập'}).targetUrl,
        '/qlda/12?tab=purchase-contract-info&inId=3&inTab=payment',
      );
    });
    test('việc phòng / đầu việc thầu / không gắn HĐ', () {
      expect(_it({'source_type': 'dept_work_task', 'source_id': 9}).targetUrl, '/cong-viec/kt-co-dien/board?task=9');
      expect(_it({'source_type': 'tech_work_task', 'source_id': 9}).targetUrl, '/cong-viec/ky-thuat/board?task=9');
      expect(_it({'source_type': 'tender_checklist', 'source_id': 4}).targetUrl, '/viec-dau-thau/4?tl=1');
      expect(_it({'source_type': 'progress'}).targetUrl, isNull);
    });
  });

  test('nhãn hạn + nhắc mặc định hạn − 7 ngày', () {
    expect(_it({'due_date': _iso(-3)}).dueLabel, 'Quá hạn 3 ngày');
    expect(_it({'due_date': _iso(0)}).dueLabel, 'Đến hạn hôm nay');
    expect(_it({'due_date': _iso(5)}).reminding, isTrue);
    expect(_it({'due_date': _iso(20)}).reminding, isFalse);
    expect(_it({'due_date': '2026-03-10'}).effRemind, '2026-03-03');
    expect(_it({'due_date': '2026-03-10', 'remind_at': '2026-03-01'}).effRemind, '2026-03-01');
  });

  test('visibleItems: cửa sổ 30 ngày, ghim lên đầu, lọc quá hạn', () {
    final items = [
      _it({'source_id': 1, 'due_date': _iso(10)}),
      _it({'source_id': 2, 'due_date': _iso(60)}),
      _it({'source_id': 3, 'due_date': _iso(90), 'pinned': true}),
      _it({'source_id': 4, 'due_date': _iso(-2)}),
      _it({'source_id': 5}),
    ];
    final v = visibleItems(items, windowDays: 30);
    expect(v.map((e) => e.sourceId), ['3', '4', '1']);
    expect(visibleItems(items).length, 5);
    expect(visibleItems(items, windowDays: 30, due: DueFilter.overdue).map((e) => e.sourceId), ['4']);
  });

  test('chọn dashboard: theo quyền, nhớ lựa chọn, fallback PM khi là thành viên HĐ', () {
    AppUser u(List<String> perms) => AppUser(id: 1, email: '', fullName: '', role: '2', permissions: perms.toSet());
    final a = availableDashboards(u(['dashboard.unread.view', 'dashboard.director.view']), hasContracts: false);
    expect(a, [HomeDash.director, HomeDash.unread]);
    expect(pickDashboard(a, null), HomeDash.director);
    expect(pickDashboard(a, 'unread'), HomeDash.unread);
    expect(availableDashboards(u([]), hasContracts: true), [HomeDash.pm]);
  });

  test('fmtCompact tỷ / triệu', () {
    expect(fmtCompact(12500000000), '12,5 tỷ');
    expect(fmtCompact('850000000'), '850 triệu');
    expect(fmtCompact(950000), '950.000');
  });

  test('lọc HĐ theo khoảng ngày ký + asOf, quy đổi VND', () {
    final list = [
      {'contract_date': '2024-05-01', 'amount_after_vat': '100', 'currency_code': 'USD', 'exchange_rate': '25000', 'status': 'Active'},
      {'contract_date': '2026-01-10', 'amount_after_vat': '1000000', 'currency_code': 'VND', 'status': 'Completed'},
      {'contract_date': null, 'amount_after_vat': '5'},
    ];
    expect(filterByRange(list, const DashRange('2025-01-01', ''), null).length, 1);
    expect(filterByRange(list, const DashRange('', ''), '2025-12-31').length, 1);
    expect(toVnd(list[0]), 2500000);
    expect(groupByStatus(list.take(2).toList()).map((g) => g.$1), ['Active', 'Completed']);
  });

  test('LiveCounts: badge = chưa đọc + chờ duyệt', () {
    final c = LiveCounts.fromJson({'ct': 2, 'dw': '1', 'tn': 0, 'inbox': 3, 'changed': true});
    expect(c.unread, 3);
    expect(c.badge, 6);
    expect(c.query['dw'], 1);
  });
}
