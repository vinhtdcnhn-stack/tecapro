import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/contracts/guarantee/guarantee_view.dart';

void main() {
  test('Trạng thái bảo lãnh tự tính theo ngày hết hạn', () {
    expect(guaranteeAutoStatus('2026-01-01', 'Đã hoàn trả', daysLeft: -5), 'Đã hoàn trả');
    expect(guaranteeAutoStatus('', 'Còn hiệu lực'), 'Còn hiệu lực');
    expect(guaranteeAutoStatus('x', 'Còn hiệu lực', daysLeft: -1), 'Đã hết hạn');
    expect(guaranteeAutoStatus('x', 'Còn hiệu lực', daysLeft: 30), 'Sắp hết hạn');
    expect(guaranteeAutoStatus('x', 'Đã hết hạn', daysLeft: 31), 'Còn hiệu lực');
  });
}
