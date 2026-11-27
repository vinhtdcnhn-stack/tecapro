import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/accounting/acc_data.dart';

void main() {
  test('accMoney tối đa 2 số lẻ, kiểu vi-VN', () {
    expect(accMoney(1234567), '1.234.567');
    expect(accMoney('87524.625'), '87.524,63');
    expect(accMoney(null), '0');
  });

  test('accPct', () {
    expect(accPct(null), '—');
    expect(accPct(0.456), '46%');
  });

  test('accMonthRange tràn năm + ngày cuối tháng', () {
    expect(accMonthRange(2026, 2), ('2026-02-01', '2026-02-28'));
    expect(accMonthRange(2026, 13), ('2027-01-01', '2027-01-31'));
    expect(accShiftMonth('2026-01-15', -1), ('2025-12-01', '2025-12-31'));
  });

  test('accIsCurrentOrFutureMonth', () {
    final now = DateTime.now();
    final cur = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
    expect(accIsCurrentOrFutureMonth(cur), isTrue);
    expect(accIsCurrentOrFutureMonth('2000-01-01'), isFalse);
  });

  test('accSearch bỏ dấu, nhiều trường', () {
    final rows = [
      {'customer_name': 'Tổng Công ty Mạng lưới Viettel', 'contract_no': 'HD1'},
      {'customer_name': 'FPT Telecom', 'contract_no': 'VTC-23'},
    ];
    expect(accSearch(rows, ['customer_name', 'contract_no'], 'mang luoi').length, 1);
    expect(accSearch(rows, ['customer_name', 'contract_no'], 'vtc').single['customer_name'], 'FPT Telecom');
    expect(accSearch(rows, ['customer_name'], '  ').length, 2);
  });

  test('accSum + link', () {
    expect(
      accSum([
        {'v': '1.5'},
        {'v': 2},
        {},
      ], 'v'),
      3.5,
    );
    expect(accContractLink({'contract_out_id': 7}, 'contract-debt'), '/qlda/7?tab=contract-debt');
    expect(accPayableLink({'contract_out_id': 7, 'contract_in_id': 9}), '/qlda/7?tab=purchase-contract-info&inId=9&inTab=payment');
  });

  test('accInvoiceAmount theo loại tiền', () {
    expect(accInvoiceAmount({'currency_code': 'USD', 'amount_native': 10, 'amount_vnd': 250000}, 'amount_native', 'amount_vnd'), '10 USD');
    expect(accInvoiceAmount({'currency_code': 'VND', 'amount_native': 10, 'amount_vnd': 250000}, 'amount_native', 'amount_vnd'), '250.000 đ');
  });

  test('màu nhãn có giá trị mặc định', () {
    expect(accTierColor('>30').$2, isNotNull);
    expect(accCategoryColor('lạ'), isNotNull);
    expect(accStatusColor('Quá hạn'), accStatusColor('Hết hiệu lực'));
  });
}
