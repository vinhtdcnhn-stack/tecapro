import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qlda_mobile/core/api/api_client.dart';
import 'package:qlda_mobile/core/ui/adaptive_table.dart';
import 'package:qlda_mobile/core/ui/copy_menu.dart';
import 'package:qlda_mobile/core/ui/date_input.dart';
import 'package:qlda_mobile/core/ui/money_input.dart';
import 'package:qlda_mobile/core/ui/timeline.dart';

/// Adapter giả: trả ETag "v1" lần đầu, 304 khi client gửi đúng If-None-Match.
class _EtagAdapter implements HttpClientAdapter {
  int full = 0, notModified = 0;
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? _, Future<void>? _) async {
    if (o.headers['If-None-Match'] == 'v1') {
      notModified++;
      return ResponseBody.fromString('', 304);
    }
    full++;
    return ResponseBody.fromString(
      jsonEncode({'n': 42}),
      200,
      headers: {
        'content-type': ['application/json'],
        'etag': ['v1'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('DateInput dd/mm/yyyy', () {
    test('chuyển đổi 2 chiều', () {
      expect(isoToDmy('2026-02-01'), '01/02/2026');
      expect(isoToDmy('2026-02-01T00:00:00.000Z'), '01/02/2026');
      expect(dmyToIso('01/02/2026'), '2026-02-01');
    });
    test('ngày không tồn tại / sai định dạng → null', () {
      expect(dmyToIso('31/02/2026'), isNull);
      expect(dmyToIso('1/2/2026'), isNull);
    });
    testWidgets('gõ 8 chữ số tự chèn dấu /', (t) async {
      String? got;
      await t.pumpWidget(
        MaterialApp(
          home: Scaffold(body: DateInput(value: null, onChanged: (v) => got = v)),
        ),
      );
      await t.enterText(find.byType(TextField), '15082026');
      expect(find.text('15/08/2026'), findsOneWidget);
      expect(got, '2026-08-15');
    });
  });

  group('MoneyInput vi-VN', () {
    test('hiển thị ↔ số thô', () {
      expect(formatRawVi('15000000.02'), '15.000.000,02');
      expect(formatRawVi(62), '62');
      expect(formatRawVi('2500000.00', integer: true), '2.500.000');
      expect(parseViToRaw('1.234,5'), '1234.5');
      expect(parseViToRaw('1.234,5', integer: true), '12345');
      expect(parseViToRaw('00012'), '12');
    });
    test('formatter chèn phân cách khi gõ', () {
      final f = ViNumberFormatter();
      TextEditingValue type(String s) => f.formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(
          text: s,
          selection: TextSelection.collapsed(offset: s.length),
        ),
      );
      expect(type('1234567').text, '1.234.567');
      expect(type('1.234567,8').text, '1.234.567,8');
      expect(type('12,').text, '12,');
      expect(type('1234567').selection.baseOffset, 9);
    });
  });

  test('parseDeepLink giống web', () {
    expect(parseDeepLink('HĐ 01\n🔗 https://cnhn.x.vn/qlda/12?tab=contract-tasks'), '/qlda/12?tab=contract-tasks');
    expect(parseDeepLink('xem /qlda/7 nhé'), '/qlda/7');
    expect(parseDeepLink('không có link'), isNull);
  });

  test('luật xóa mục dòng thời gian: tác giả 3 phút, sau đó chỉ admin', () {
    TimelineEntry e(Duration ago) =>
        TimelineEntry(id: 1, type: 'report', content: '', authorId: 5, authorName: 'A', createdAt: DateTime.now().subtract(ago));
    expect(e(const Duration(minutes: 1)).canDelete(5, false), isTrue);
    expect(e(const Duration(minutes: 4)).canDelete(5, false), isFalse);
    expect(e(const Duration(minutes: 1)).canDelete(6, false), isFalse);
    expect(e(const Duration(days: 9)).canDelete(6, true), isTrue);
  });

  test('ETag/304: lần 2 gửi If-None-Match, 304 trả lại body cũ', () async {
    final adapter = _EtagAdapter();
    final api = Api(Dio(BaseOptions(baseUrl: 'http://x/api'))..httpClientAdapter = adapter);
    final a = await api.get<Map<String, dynamic>>('/reports/x', conditional: true);
    final b = await api.get<Map<String, dynamic>>('/reports/x', conditional: true);
    expect(a['n'], 42);
    expect(b['n'], 42);
    expect(adapter.full, 1);
    expect(adapter.notModified, 1);
  });

  group('AdaptiveTable', () {
    final rows = [('HĐ-01', 1000), ('HĐ-02', 2000)];
    Widget app(Size size) => MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(
        home: Scaffold(
          body: AdaptiveTable<(String, int)>(
            rows: rows,
            title: (r) => r.$1,
            columns: [TableCol('Số HĐ', (r) => Text(r.$1)), TableCol('Giá trị', (r) => Text('${r.$2}'), numeric: true)],
          ),
        ),
      ),
    );

    testWidgets('điện thoại: thẻ', (t) async {
      t.view.physicalSize = const Size(390, 844);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(app(const Size(390, 844)));
      expect(find.byType(Card), findsNWidgets(2));
    });

    testWidgets('tablet: bảng có hàng tiêu đề', (t) async {
      t.view.physicalSize = const Size(1280, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(app(const Size(1280, 800)));
      expect(find.byType(Card), findsNothing);
      expect(find.text('Giá trị'), findsOneWidget);
    });
  });
}
