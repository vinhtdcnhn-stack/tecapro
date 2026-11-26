import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/contracts/progress/progress_logic.dart';

Json r(
  String k, {
  String? type,
  Object? off,
  String? base,
  String? anchor,
  Object? hdOff,
  String? hdBase,
  String? hdAnchor,
  String? planned,
  String? actual,
}) => {
  '_key': k,
  'bb_type_id': type,
  'offset_days': off,
  'base_bb_type_id': base,
  'base_anchor': anchor,
  'hd_offset_days': hdOff,
  'hd_base_bb_type_id': hdBase,
  'hd_base_anchor': hdAnchor,
  'planned_date': planned,
  'actual_date': actual,
};

void main() {
  test('Ngày theo HĐ: tay / ngày ký + offset / theo BB gốc (đệ quy), chặn vòng', () {
    final rows = [
      r('a', type: '1', hdAnchor: 'contract', hdOff: 10),
      r('b', type: '2', hdBase: '1', hdOff: '5'),
      r('c', type: '3', planned: '2026-03-01T00:00:00Z'),
      r('d', type: '4', hdBase: '5', hdOff: 1),
      r('e', type: '5', hdBase: '4', hdOff: 1),
    ];
    final p = computePlannedDates(rows, '2026-01-25');
    expect(p['a'], '2026-02-04');
    expect(p['b'], '2026-02-09');
    expect(p['c'], '2026-03-01');
    expect(p['d'], isNull);
    expect(p['e'], isNull);
  });

  test('Ngày dự kiến: theo ngày THỰC TẾ của mốc gốc, mặc định BB trước, dòng đầu = Ngày theo HĐ', () {
    final rows = [
      r('a', type: '1', planned: '2026-02-01', actual: '2026-02-03'),
      r('b', type: '2', off: 7),
      r('c', type: '3', off: 2, base: '1'),
      r('d', type: '4', off: 3, anchor: 'contract'),
      r('e', type: '5', off: 3),
    ];
    final p = computePlannedDates(rows, '2026-01-01');
    final f = computeForecasts(rows, '2026-01-01', p);
    expect(f['a'], '2026-02-01');
    expect(f['b'], '2026-02-10');
    expect(f['c'], '2026-02-05');
    expect(f['d'], '2026-01-04');
    expect(f['e'], isNull); // BB trước chưa có ngày thực tế
  });

  test('Trạng thái + nhắc giục', () {
    expect(progStatus('2026-02-01', '2026-02-01').type, ProgType.ok);
    expect(progStatus('2026-02-01', '2026-02-04').label, 'Trễ 3 ngày');
    expect(progStatus('2026-02-01', null, today: '2026-02-05').label, 'Quá hạn 4 ngày');
    expect(progStatus('2026-02-10', null, today: '2026-02-05').type, ProgType.pending);
    expect(progStatus(null, '2026-02-01').type, ProgType.done);
    expect(forecastHint('2026-02-08', today: '2026-02-05'), 'Cần giục: còn 3 ngày');
    expect(forecastHint('2026-02-20', today: '2026-02-05'), isNull);
    final row = <String, dynamic>{};
    applyBase(row, 'hd_', '7');
    expect(baseValue(row['hd_base_anchor'], row['hd_base_bb_type_id']), '7');
    applyBase(row, 'hd_', 'contract');
    expect(baseValue(row['hd_base_anchor'], row['hd_base_bb_type_id']), 'contract');
  });
}
