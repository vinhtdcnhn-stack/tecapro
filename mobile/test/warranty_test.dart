import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/contracts/warranty/warranty_logic.dart';

void main() {
  const today = '2026-11-26';

  test('tình trạng bảo hành: hết / còn N ngày / còn / không rõ', () {
    expect(warrantyStatus('2026-11-25', today: today).kind, WtyKind.expired);
    expect(warrantyStatus('2026-12-10T00:00:00.000Z', today: today).label, 'Còn 14 ngày');
    expect(warrantyStatus('2027-06-01', today: today).kind, WtyKind.active);
    expect(warrantyStatus(null, today: today).kind, WtyKind.none);
  });

  test('serial kế thừa hạn thiết bị khi không có hạn riêng; làm phẳng kèm thông tin thiết bị', () {
    final eq = {
      'id': 1,
      'name': 'Rectifier',
      'brand': 'Megmeet',
      'model': 'R48',
      'delivery_id': 7,
      'warranty_from': '2025-01-01',
      'warranty_to': '2026-12-01',
      'serials': [
        {'id': 10, 'serial_no': 'A1'},
        {'id': 11, 'serial_no': 'A2', 'warranty_to': '2026-11-01'},
      ],
    };
    final flat = flattenSerials([eq]);
    expect(flat.map((s) => (s['serial_no'], s['effFrom'], s['effTo'], s['eqName'], s['delivery_id'])), [
      ('A1', '2025-01-01', '2026-12-01', 'Rectifier', 7),
      ('A2', '2025-01-01', '2026-11-01', 'Rectifier', 7),
    ]);
    // Đếm theo từng serial; thiết bị không serial tính 1 đơn vị theo hạn thiết bị.
    final c = warrantyCounts([
      eq,
      {'id': 2, 'warranty_to': '2026-10-01', 'serials': []},
    ], today: today);
    expect((c.totalSerials, c.expiring, c.expired), (2, 1, 2));
  });

  test('thiết bị linh kiện = mọi serial đều có máy cha', () {
    expect(
      isComponentEquipment({
        'serials': [
          {'parent_serial_id': 3},
          {'parent_serial_id': 4},
        ],
      }),
      isTrue,
    );
    expect(
      isComponentEquipment({
        'serials': [
          {'parent_serial_id': 3},
          {'parent_serial_id': null},
        ],
      }),
      isFalse,
    );
    expect(isComponentEquipment({'serials': []}), isFalse);
  });

  test('tách serial dán từ Excel: xuống dòng / Tab, bỏ trống + trùng không phân biệt hoa thường', () {
    expect(splitSerials('SN1\r\nsn1\n\n SN2 \tSN3\t'), ['SN1', 'SN2', 'SN3']);
    expect(shortList(['a', 'b', 'c'], max: 2), '"a", "b"… (+1)');
  });

  test('mã case gợi ý + số lượng gọn + tìm kiếm không dấu', () {
    expect(nextCaseNo(4, year: 2026), 'BH-2026-005');
    expect(qtyText('2.00'), '2');
    expect(qtyText('1.50'), '1.5');
    expect(equipmentMatches({'name': 'Pin Lithium', 'location': 'BTS Hà Đông'}, 'ha dong'), isTrue);
    expect(caseOpen({'status': 'Chờ phụ kiện'}), isTrue);
    expect(caseOpen({'status': 'Đóng'}), isFalse);
  });
}
