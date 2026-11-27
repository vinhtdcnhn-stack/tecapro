import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/contracts/contract_in/cin_data.dart' show cinRange;
import 'package:qlda_mobile/features/contracts/contract_in/customs_tab.dart' show customsTotalCost;
import 'package:qlda_mobile/features/contracts/contract_in/payable_logic.dart';
import 'package:qlda_mobile/features/contracts/contract_in/purchase_boq_sheet.dart' show purchaseNameDup, stripNum;
import 'package:qlda_mobile/features/contracts/contract_in/supplier_warranty_forms.dart' show supplierWarrantyExpiry, warrantyPutBody;
import 'package:qlda_mobile/features/contracts/contract_in/supply_links_sheet.dart' show maxCoverFor, targetKey;

void main() {
  group('Bảng giá mua / Nhập cho', () {
    test('purchaseNameDup không phân biệt hoa thường, bỏ qua chính dòng đang sửa', () {
      final rows = [
        {'id': 1, 'item_name': 'Máy chủ Dell R750'},
        {'id': 2, 'item_name': 'UPS 10kVA '},
      ];
      expect(purchaseNameDup(rows, 'máy chủ dell r750', null), isTrue);
      expect(purchaseNameDup(rows, 'Máy chủ Dell R750', '1'), isFalse);
      expect(purchaseNameDup(rows, 'ups 10kva', '1'), isTrue);
      expect(purchaseNameDup(rows, '  ', null), isFalse);
    });

    test('stripNum bỏ số 0 thừa', () {
      expect(stripNum('2.000'), '2');
      expect(stripNum('2.500'), '2.5');
    });

    test('targetKey ghép boq + slot, slot trống vẫn ổn định', () {
      expect(targetKey(5, 7), '5:7');
      expect(targetKey(5, null), '5:');
    });

    test('maxCoverFor = SL mua − HĐ bán khác − ghép khác, không âm; SL 0 = không giới hạn', () {
      expect(maxCoverFor(10, 3, 2), 5);
      expect(maxCoverFor(10, 8, 5), 0);
      expect(maxCoverFor(0, 3, 2), double.infinity);
    });
  });

  group('Thanh toán HĐ nhập', () {
    final payables = [
      {'id': 1, 'amount': '100', 'due_date': '2026-01-10'},
      {'id': 2, 'amount': '50', 'due_date': '2026-12-31'},
    ];
    final pays = [
      {'id': 10, 'payable_id': 1, 'amount': 60, 'payment_date': '2026-01-05'},
      {'id': 11, 'payable_id': 1, 'amount': 40, 'payment_date': '2026-01-15'},
      {'id': 12, 'payable_id': null, 'amount': 5},
      {'id': 13, 'payable_id': 99, 'amount': 7},
    ];

    test('paymentsOf / orphanPayments', () {
      expect(paymentsOf(payables[0], pays).map((p) => p['id']), [10, 11]);
      expect(orphanPayments(payables, pays).map((p) => p['id']), [12, 13]);
    });

    test('payableStatus: trả đủ nhưng trễ, quá hạn, đang trả, chưa đến hạn', () {
      final st = payableStatus(payables[0], paymentsOf(payables[0], pays), today: '2026-02-01');
      expect(st!.key, 'paid-late');
      expect(st.label, contains('trễ 5 ngày'));
      expect(payableStatus(payables[0], const [], today: '2026-01-20')!.key, 'overdue');
      expect(payableStatus(payables[0], [pays[0]], today: '2026-01-20')!.key, 'overdue-partial');
      expect(payableStatus(payables[1], [pays[2]], today: '2026-02-01')!.key, 'partial');
      expect(payableStatus(payables[1], const [], today: '2026-02-01')!.key, 'pending');
      expect(payableStatus({'amount': 0}, const []), isNull);
    });

    test('paymentRatio theo giá trị khoản; purchaseBoqTotal chỉ cộng node gốc', () {
      expect(paymentRatio(30, 120), 25);
      expect(paymentRatio(30, 0), isNull);
      expect(
        purchaseBoqTotal([
          {'parent_id': null, 'amount_after_vat': '100'},
          {'parent_id': 1, 'amount_after_vat': '40'},
          {'parent_id': null, 'amount_after_vat': 20},
        ]),
        120,
      );
    });
  });

  group('Bảo hành NCC / XNK', () {
    test('supplierWarrantyExpiry: hết hạn / sắp hết (≤30) / còn hạn / chưa có ngày', () {
      expect(supplierWarrantyExpiry({'warranty_end': '2026-01-01'}, today: '2026-02-01')!.label, 'Hết hạn');
      expect(supplierWarrantyExpiry({'warranty_end': '2026-02-11'}, today: '2026-02-01')!.label, 'Còn 10 ngày');
      expect(supplierWarrantyExpiry({'warranty_end': '2026-06-01'}, today: '2026-02-01')!.fg.toARGB32(), 0xFF15803D);
      expect(supplierWarrantyExpiry({'warranty_end': null}), isNull);
    });

    test('warrantyPutBody giữ nguyên các trường khác, chỉ ghi đè trường đổi', () {
      final b = warrantyPutBody(
        {'item_name': 'UPS', 'warranty_start': '2026-01-01T00:00:00Z', 'warranty_end': null, 'has_guarantee': true, 'note': 'x'},
        {'has_guarantee': false},
      );
      expect(b['item_name'], 'UPS');
      expect(b['warranty_start'], '2026-01-01');
      expect(b['has_guarantee'], isFalse);
      expect(b['note'], 'x');
    });

    test('customsTotalCost cộng vận chuyển + thuế + phí khác', () {
      expect(customsTotalCost({'shipping_cost': '1000', 'tax_amount': 500, 'other_fees': null}), 1500);
    });

    test('cinRange ẩn khi cả hai ngày trống, vế trống hiện —', () {
      expect(cinRange(null, ''), isNull);
      expect(cinRange('2026-01-02', null, la: 'ETD ', lb: 'ETA '), 'ETD 02/01/2026 → ETA —');
    });
  });
}
