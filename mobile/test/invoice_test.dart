import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/features/contracts/invoice/invoice_logic.dart';

void main() {
  final summary = [
    {'boq_id': 1, 'item_name': 'UPS', 'qty_contract': '10', 'qty_remaining': '6', 'unit_price': '100', 'vat_rate': '10'},
    {'boq_id': 2, 'item_name': 'Tủ', 'qty_contract': '2', 'qty_remaining': '2', 'unit_price': '50', 'vat_rate': '0'},
  ];
  final invoices = [
    {
      'id': 7,
      'invoice_no': 'HD1',
      'invoice_date': '2026-01-01',
      'total_after_vat': '440',
      'items': [
        {'boq_id': 1, 'quantity': '4'},
      ],
    },
    {
      'id': 8,
      'invoice_no': '',
      'invoice_date': null,
      'total_after_vat': '110',
      'items': [
        {'boq_id': 1, 'quantity': '1'},
      ],
    },
  ];

  test('Đã xuất chỉ tính đợt đủ Số HĐ + Ngày; nháp gom theo mặt hàng; tồn sau VAT', () {
    expect(isIssued(invoices[0]), isTrue);
    expect(isIssued(invoices[1]), isFalse);
    expect(totalInvoiced(invoices), 440);
    expect(draftQtyByBoq(invoices), {'1': 1.0});
    expect(remainValue(summary, 'VND'), 6 * 100 * 1.1 + 100);
  });

  test('Còn có thể xuất trừ mọi đợt khác (kể cả nháp) trừ đợt đang sửa + chặn vượt', () {
    expect(remainByBoq(summary, invoices, null), {'1': 5.0, '2': 2.0});
    expect(remainByBoq(summary, invoices, '8'), {'1': 6.0, '2': 2.0});
    final r = remainByBoq(summary, invoices, null);
    expect(
      validateInvoiceItems(
        [
          {'boq_id': 1, 'quantity': 5},
        ],
        r,
        {'1': 'UPS'},
      ),
      isNull,
    );
    expect(
      validateInvoiceItems(
        [
          {'boq_id': 1, 'quantity': 6},
        ],
        r,
        {'1': 'UPS'},
      ),
      contains('UPS: xuất 6'),
    );
    expect(
      validateInvoiceItems(
        [
          {'boq_id': 9, 'quantity': 1, 'item_name': 'X'},
        ],
        r,
        const {},
      ),
      contains('chưa chọn mặt hàng'),
    );
    final t = invoiceTotals([
      {'quantity': 2, 'unit_price': 100, 'vat_rate': 10},
    ]);
    expect(t.before, 200);
    expect(t.after, closeTo(220, 1e-9));
  });

  test('Khóa đợt: kế toán dự án khóa, đúng người khóa mới mở, admin cả hai, HĐ Hoàn thành không ai', () {
    expect(canLockInvoice(frozen: false, isAdmin: false, isAccountant: true), isTrue);
    expect(canLockInvoice(frozen: false, isAdmin: false, isAccountant: false), isFalse);
    expect(canLockInvoice(frozen: true, isAdmin: true, isAccountant: true), isFalse);
    final inv = {'locked': true, 'locked_by': 16};
    expect(canUnlockInvoice(inv, frozen: false, isAdmin: false, userId: '16'), isTrue);
    expect(canUnlockInvoice(inv, frozen: false, isAdmin: false, userId: '17'), isFalse);
    expect(canUnlockInvoice(inv, frozen: false, isAdmin: true, userId: '1'), isTrue);
  });
}
