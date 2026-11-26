import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/contracts/boq/boq_logic.dart';

Map<String, dynamic> _r(int id, {int? parent, String kind = 'leaf', String name = '', Object? qty, Object? price, Object? vat, bool mul = false}) => {
  'id': '$id',
  'parent_id': parent?.toString(),
  'row_kind': kind,
  'item_name': name.isEmpty ? 'R$id' : name,
  'quantity': qty,
  'unit_price': price,
  'vat_rate': vat,
  'multiply_qty': mul,
};

void main() {
  final rows = [
    _r(1, kind: 'zone', name: 'Phần A'),
    _r(2, parent: 1, kind: 'group', name: 'Hệ thống X', qty: '3', mul: true),
    _r(3, parent: 2, qty: '2', price: '100', vat: '10'),
    _r(4, parent: 2, qty: '1', price: '50', vat: '0'),
    _r(5, qty: '1', price: '1000', vat: '10'),
  ];

  test('cây: số thứ tự phân cấp + độ sâu', () {
    final t = buildTreeOrder(rows);
    expect(t.map((n) => n.no), ['1', '1.1', '1.1.1', '1.1.2', '2']);
    expect(t.map((n) => n.depth), [0, 1, 2, 2, 0]);
  });

  test('cộng dồn: nhóm ×SL nhân tổng con, tổng HĐ chỉ cộng gốc', () {
    final roll = computeRollup(rows, 'VND');
    expect(roll['3']!.after, 220);
    expect(roll['2']!.unitAfter, 270);
    expect(roll['2']!.after, 810);
    expect(roll['1']!.after, 810);
    final t = treeTotals(rows, roll);
    expect(t.after, 810 + 1100);
    expect(calcAmounts('3', '10.555', '10', 'USD').before, 31.68);
  });

  test('trùng tên cùng cấp, di chuyển anh em, cây con', () {
    expect(siblingNameError(rows, name: ' r3 ', parentId: '2'), isNotNull);
    expect(siblingNameError(rows, name: 'R3', parentId: '2', selfId: '3'), isNull);
    expect(siblingNameError(rows, name: 'R3', parentId: null), isNull);
    final moved = moveAmongSiblings(rows, '4', -1)!;
    expect(buildTreeOrder(moved).map((n) => n.row['id']), ['1', '2', '4', '3', '5']);
    expect(moveAmongSiblings(rows, '3', -1), isNull);
    expect(subtreeIds(rows, '1'), {'1', '2', '3', '4'});
  });

  test('bảo hành theo biên bản: cộng tháng kẹp cuối tháng, kế thừa mặc định', () {
    expect(addMonths('2024-01-31', 1), '2024-02-29');
    expect(addMonths('2024-07-24', 24), '2026-07-24');
    final bb = {'7': const BienBan('7', 'FAT', '2024-07-24'), '8': const BienBan('8', 'PAC', '')};
    final w = rowWarranty({'warranty_months': null}, (bbId: '7', months: 24), bb);
    expect(w.to, '2026-07-24');
    expect(w.usesDefault, isTrue);
    expect(rowWarranty({'warranty_bb_id': '8', 'warranty_months': 12}, (bbId: null, months: null), bb).missingHint, 'Biên bản chưa có ngày thực tế');
    expect(normMonths('1300'), isNull);
  });
}
