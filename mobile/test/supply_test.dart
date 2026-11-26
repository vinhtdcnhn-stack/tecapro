import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/contracts/supply/supply_data.dart';

void main() {
  test('supplyPct: chặn 100, needed ≤ 0 coi 100%', () {
    expect(supplyPct(4, 10), 40);
    expect(supplyPct(15, 10), 100);
    expect(supplyPct(0, 0), 100);
    expect(supplyPct(null, '3'), 0);
    expect(supplyStatusMeta('partial').label, 'Nhập một phần');
    expect(supplyStatusMeta('xyz').label, 'Chưa nhập');
    expect(supplyQtyLine('10', '4', 'bộ'), 'Cần 10 bộ · Đã 4 (40%)');
  });
}
