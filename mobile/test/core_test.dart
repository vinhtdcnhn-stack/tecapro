import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/core/auth/app_user.dart';
import 'package:qlda_mobile/core/config/server_config.dart';
import 'package:qlda_mobile/core/format/formatters.dart';
import 'package:qlda_mobile/core/version/version_gate.dart';

void main() {
  group('fmtDate', () {
    test('cột DATE yyyy-mm-dd không lệch múi giờ', () {
      expect(fmtDate('2026-01-01'), '01/01/2026');
      expect(fmtDate('2026-12-31'), '31/12/2026');
    });
    test('rỗng / null', () {
      expect(fmtDate(null), '');
      expect(fmtDate(''), '');
    });
  });

  group('fmtMoney', () {
    test('VND số nguyên, phân nhóm vi-VN', () {
      expect(fmtMoney(1234567.6), '1.234.568');
    });
    test('ngoại tệ 2 số lẻ', () {
      expect(fmtMoney(1234.5, currency: 'USD'), '1.234,50');
      expect(fmtMoney(10, currency: 'usd', withCode: true), '10,00 USD');
    });
    test('chuỗi số từ API (numeric của pg)', () {
      expect(fmtMoney('2500000.00'), '2.500.000');
    });
  });

  test('compareVersions', () {
    expect(compareVersions('1.2.0', '1.10.0'), lessThan(0));
    expect(compareVersions('1.0.0+5', '1.0.0'), 0);
    expect(compareVersions('2.0', '1.9.9'), greaterThan(0));
  });

  test('normalizeServerUrl', () {
    expect(normalizeServerUrl(' cnhn.tecapro.com.vn/ '), 'https://cnhn.tecapro.com.vn');
    expect(normalizeServerUrl('http://10.0.2.2:5174'), 'http://10.0.2.2:5174');
    expect(normalizeServerUrl(kDefaultServer), 'https://cnhn.tecapro.com.vn');
  });

  test('AppUser: role chuỗi "1" là admin, quyền theo danh sách', () {
    final admin = AppUser.fromJson({'id': 1, 'email': 'a', 'full_name': 'A', 'role': '1', 'permissions': []});
    final user = AppUser.fromJson({
      'id': 2,
      'email': 'b',
      'full_name': 'B',
      'role': 2,
      'permissions': ['module.contracts.view'],
    });
    expect(admin.isAdmin, isTrue);
    expect(admin.has('bất.kỳ'), isTrue);
    expect(user.isAdmin, isFalse);
    expect(user.has('module.contracts.view'), isTrue);
    expect(user.has('module.tender.view'), isFalse);
  });
}
