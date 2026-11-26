import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/core/auth/app_user.dart';
import 'package:qlda_mobile/core/format/formatters.dart';
import 'package:qlda_mobile/core/ui/date_range_sheet.dart';
import 'package:qlda_mobile/features/contracts/contract_data.dart';
import 'package:qlda_mobile/features/contracts/list/contract_list_logic.dart';

AppUser _u(int id, {String role = '2'}) => AppUser(id: id, email: '', fullName: '', role: role, permissions: const {});

void main() {
  test('foldVi tìm không dấu', () {
    expect(foldVi('Điều Hòa Chính Xác'), 'dieu hoa chinh xac');
    expect(foldVi(null), '');
  });

  test('DateRange: contains + tryParse', () {
    const r = DateRange('2026-01-01', '2026-12-31');
    expect(r.contains('2026-05-10'), isTrue);
    expect(r.contains('2025-12-31'), isFalse);
    expect(r.contains(null), isFalse);
    expect(const DateRange('', '').contains(null), isTrue);
    expect(DateRange.tryParse({'from': '2026-02-01', 'to': '2026-01-01'}), isNull);
    expect(DateRange.tryParse({'from': 'x', 'to': '2026-01-01'}), const DateRange('', '2026-01-01'));
  });

  group('lọc danh sách HĐ', () {
    final list = [
      {
        'id': '1',
        'contract_no': 'HD-01',
        'project_name': 'Điều hòa Hòa Khánh',
        'customer_name': 'Viettel',
        'pm_name': 'Linh',
        'status': 'Active',
        'contract_date': '2026-03-01',
        'amount_after_vat': '100',
        'currency_code': 'USD',
        'exchange_rate': '25000',
      },
      {
        'id': '2',
        'contract_no': 'HD-02',
        'project_name': 'UPS',
        'customer_name': 'CMC',
        'pm_name': 'Dũng',
        'status': 'Completed',
        'contract_date': '2026-05-01',
        'amount_after_vat': '1000000',
        'currency_code': 'VND',
      },
    ];
    test('tìm không dấu + trạng thái + PM', () {
      expect(applyContractFilter(list, const ContractFilter(text: 'dieu hoa'), null).map((c) => c['id']), ['1']);
      expect(applyContractFilter(list, const ContractFilter(status: 'Completed'), null).map((c) => c['id']), ['2']);
      expect(applyContractFilter(list, const ContractFilter(pm: 'Linh'), null).length, 1);
      expect(applyContractFilter(list, const ContractFilter(text: 'hoan thanh'), null).map((c) => c['id']), ['2']);
    });
    test('tìm theo tên hàng (server) + sắp xếp giá trị quy đổi VND', () {
      expect(applyContractFilter(list, const ContractFilter(), {'2': 3}).map((c) => c['id']), ['2']);
      expect(applyContractFilter(list, const ContractFilter(sort: ContractSort.amountDesc), null).map((c) => c['id']), ['1', '2']);
      expect(applyContractFilter(list, const ContractFilter(sort: ContractSort.dateDesc), null).map((c) => c['id']), ['2', '1']);
      expect(contractVnd('100', list[0]), 2500000);
    });
  });

  test('ContractScope: PM/admin sửa được, Kỹ thuật chỉ serial, Hoàn thành khóa trừ bảo hành', () {
    final c = {
      'id': '9',
      'status': 'Active',
      'pm_member_ids': [16],
      'technical_member_ids': [10],
    };
    final perms = {'co.boq.manage', 'co.warranty.cases.manage'};
    final pm = ContractScope(contract: c, perms: perms, canToggleCompletion: false, user: _u(16));
    final tech = ContractScope(contract: c, perms: perms, canToggleCompletion: false, user: _u(10));
    expect(pm.canEdit, isTrue);
    expect(tech.canEdit, isFalse);
    expect(tech.canEditSerial, isTrue);
    expect(
      ContractScope(
        contract: c,
        perms: perms,
        canToggleCompletion: false,
        user: _u(1, role: '1'),
      ).canEdit,
      isTrue,
    );

    final done = ContractScope(contract: {...c, 'status': 'Completed'}, perms: perms, canToggleCompletion: true, user: _u(16));
    expect(done.canEdit, isFalse);
    expect(done.canManage('co.boq.manage'), isFalse);
    expect(done.canManage('co.warranty.cases.manage'), isTrue);
  });
}
