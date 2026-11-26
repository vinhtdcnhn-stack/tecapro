import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qlda_mobile/core/api/api_client.dart';
import 'package:qlda_mobile/core/auth/auth_controller.dart';
import 'package:qlda_mobile/core/data/common_providers.dart';

/// Server giả: /auth/login trả token + user theo email; /contracts trả HĐ riêng từng user.
class _FakeServer implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    final json = {
      'content-type': ['application/json'],
    };
    if (o.path.endsWith('/auth/login')) {
      final email = (o.data as Map)['email'] as String;
      final id = email.startsWith('a') ? 1 : 2;
      return ResponseBody.fromString(
        jsonEncode({'token': 't$id', 'id': id, 'email': email, 'full_name': 'U$id', 'role': '2', 'permissions': []}),
        200,
        headers: json,
      );
    }
    if (o.path.endsWith('/contracts')) {
      final who = o.headers['Authorization'];
      return ResponseBody.fromString(
        jsonEncode([
          {'id': 1, 'contract_no': 'of $who'},
        ]),
        200,
        headers: json,
      );
    }
    return ResponseBody.fromString('{}', 200, headers: json);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  ProviderContainer container() {
    final dio = Dio(BaseOptions(baseUrl: 'http://x/api'))..httpClientAdapter = _FakeServer();
    late ProviderContainer c;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          final t = c.read(authControllerProvider).token;
          if (t != null) o.headers['Authorization'] = 'Bearer $t';
          h.next(o);
        },
      ),
    );
    c = ProviderContainer(overrides: [dioProvider.overrideWithValue(dio)]);
    addTearDown(c.dispose);
    return c;
  }

  // Hồi quy: apiProvider từng watch authControllerProvider → login (đọc apiProvider từ
  // trong AuthController) ném CircularDependencyError và không đăng nhập được.
  test('đăng nhập không bị phụ thuộc vòng giữa Api và AuthController', () async {
    final c = container();
    await c.read(authControllerProvider.notifier).login('a@x', 'p');
    expect(c.read(authControllerProvider).user?.id, 1);
  });

  test('đổi người dùng → dữ liệu (danh sách HĐ) tải lại theo người mới', () async {
    final c = container();
    final sub = c.listen(contractsProvider, (_, _) {});
    addTearDown(sub.close);
    await c.read(authControllerProvider.notifier).login('a@x', 'p');
    expect((await c.read(contractsProvider.future)).first['contract_no'], 'of Bearer t1');
    await c.read(authControllerProvider.notifier).logout();
    await c.read(authControllerProvider.notifier).login('b@x', 'p');
    expect((await c.read(contractsProvider.future)).first['contract_no'], 'of Bearer t2');
  });
}
