import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/contracts/receivable/receivable_logic.dart';

void main() {
  test('Quy đổi + tỷ giá bắt buộc + % theo HĐ (nguyên tệ)', () {
    expect(calcVnd('100', '25000', 'USD'), 2500000);
    expect(calcVnd('100', null, 'VND'), 100);
    expect(needsRate('USD', '1'), isTrue);
    expect(needsRate('USD', '25000'), isFalse);
    expect(needsRate('VND', null), isFalse);
    expect(ratioOf(30, 200), 15);
    expect(ratioOf(1, 0), isNull);
    expect(amountFromRatio('12.5', 1000), 125);
  });

  test('Tổng tham chiếu = node gốc bảng giá, rỗng thì giá trị HĐ', () {
    final boq = [
      {'id': 1, 'parent_id': null, 'amount_after_vat': '100'},
      {'id': 2, 'parent_id': 1, 'amount_after_vat': '100'},
      {'id': 3, 'parent_id': null, 'amount_after_vat': '50'},
    ];
    expect(refTotalOf(boq, '999'), (total: 150.0, fromBoq: true));
    expect(refTotalOf(const [], '999'), (total: 999.0, fromBoq: false));
  });

  test('Thời hạn thu động theo biên bản / ngày ký / nhập tay', () {
    final bb = bbDateMapOf(
      [
        {'id': 1, 'bb_type_id': 7, 'planned_date': '2026-01-10', 'actual_date': '2026-01-12'},
        {'id': 2, 'bb_type_id': 8, 'offset_days': 5},
      ],
      [
        {'id': 7, 'code': 'FAT'},
        {'id': 8, 'code': 'HOM'},
      ],
      '2026-01-01',
    );
    expect(bb.dates, {'7': '2026-01-12', '8': '2026-01-17'});
    expect(bb.options, [('7', 'FAT'), ('8', 'HOM')]);
    expect(resolveDueDate({'due_base_bb_type_id': 8, 'due_offset_days': '30'}, bb.dates, null), '2026-02-16');
    expect(resolveDueDate({'due_base_anchor': 'contract', 'due_offset_days': 10}, bb.dates, '2026-01-01'), '2026-01-11');
    expect(resolveDueDate({'due_date': '2026-03-03T00:00:00Z'}, bb.dates, null), '2026-03-03');
    expect(resolveDueDate({'due_base_bb_type_id': 9, 'due_offset_days': 1}, bb.dates, null), isNull);
  });

  test('Trạng thái khoản phải thu', () {
    final r = {'amount': '100'};
    expect(receivableStatus({'amount': 0}, const [], null), isNull);
    expect(receivableStatus(r, const [], '2026-02-10', today: '2026-02-01')!.key, 'pending');
    expect(receivableStatus(r, const [], '2026-02-01', today: '2026-02-05')!.label, 'Quá hạn 4 ngày');
    final part = [
      {'amount': '40', 'payment_date': '2026-01-20'},
    ];
    expect(receivableStatus(r, part, '2026-02-10', today: '2026-02-01')!.key, 'partial');
    expect(receivableStatus(r, part, '2026-01-30', today: '2026-02-01')!.key, 'overdue-partial');
    final full = [
      ...part,
      {'amount': '60', 'payment_date': '2026-02-03'},
    ];
    expect(receivableStatus(r, full, '2026-02-01')!.label, 'Đã thu đủ · trễ 2 ngày');
    expect(receivableStatus(r, full, '2026-02-10')!.key, 'paid');
  });
}
