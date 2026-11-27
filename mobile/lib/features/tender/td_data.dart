import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/app_user.dart';
import '../../core/data/common_providers.dart';
import '../../core/format/formatters.dart';

typedef Json = Map<String, dynamic>;

/// Module "Kế hoạch đấu thầu" (web: `/cong-viec/dau-thau/:section`, chi tiết `/goi/:id`,
/// việc của người được giao `/viec-dau-thau/:itemId`).
const tdBase = '/cong-viec/dau-thau';
const tdSections = {'list': 'Danh sách gói', 'my': 'Việc của tôi', 'template': 'Mẫu checklist', 'reports': 'Báo cáo'};

const tdFields = ['Hạ tầng', 'CNTT'];
const tdResults = ['Trúng', 'Trượt', 'Hủy'];
const tdWorkflow = ['Khởi tạo', 'Đã phân công', 'Lập checklist', 'Đang thực hiện', 'Chờ review', 'Đạt', 'Chưa đạt', 'Sẵn sàng in/ký', 'Có kết quả'];
const tdBidStatuses = ['Đang làm thầu', 'Đã nộp thầu'];
const tdCurrencies = ['VND', 'USD', 'EUR', 'JPY'];
const tdItemStatuses = ['Chờ xử lý', 'Đang thực hiện', 'Hoàn thành', 'Hủy'];
const tdTechResults = ['Đạt', 'Trượt'];

typedef Pill = (Color, Color);
const _grey = (Color(0xFFF1F5F9), Color(0xFF475569));
const _green = (Color(0xFFDCFCE7), Color(0xFF15803D));
const _red = (Color(0xFFFEE2E2), Color(0xFFB91C1C));
const _yellow = (Color(0xFFFEF9C3), Color(0xFFA16207));

/// Màu badge tình trạng gói (khớp tenderUtils.js).
Pill tenderStatusColor(String s) => switch (s) {
  'Đã phân công' => (const Color(0xFFE0F2FE), const Color(0xFF0369A1)),
  'Lập checklist' => (const Color(0xFFEDE9FE), const Color(0xFF6D28D9)),
  'Đang thực hiện' => _yellow,
  'Chờ review' => (const Color(0xFFFFEDD5), const Color(0xFFC2410C)),
  'Đạt' => _green,
  'Chưa đạt' => _red,
  'Sẵn sàng in/ký' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  'Có kết quả' => (const Color(0xFFF3E8FF), const Color(0xFF7E22CE)),
  _ => _grey,
};

Pill tdBidStatusColor(String s) => switch (s) {
  'Đang làm thầu' => _yellow,
  'Đã nộp thầu' => _green,
  _ => _grey,
};

Pill? tdResultColor(Object? r) => switch ('${r ?? ''}') {
  'Trúng' => _green,
  'Trượt' => _red,
  'Hủy' => (const Color(0xFFF1F5F9), const Color(0xFF64748B)),
  _ => null,
};

Pill? tdTechColor(Object? r) => switch ('${r ?? ''}') {
  'Đạt' => _green,
  'Trượt' => _red,
  _ => null,
};

Pill tdItemStatusColor(Object? s) => switch ('${s ?? ''}') {
  'Đang thực hiện' => _yellow,
  'Hoàn thành' => _green,
  'Hủy' => _red,
  _ => _grey,
};

/// Nhãn review của đầu việc ('draft' = chưa gửi → không hiện).
(String, Pill)? tdReviewBadge(Object? s) => switch ('${s ?? ''}') {
  'pending' => ('Chờ duyệt', _yellow),
  'approved' => ('Đã duyệt', _green),
  'returned' => ('Bị trả lại', _red),
  _ => null,
};

String tdCcySuffix(Object? ccy) => ccy == null || '$ccy'.isEmpty || ccy == 'VND' ? 'đ' : '$ccy';

/// "1.000.000 đ" / "50.000,5 USD" — rỗng nếu không có số.
String tdAmount(Object? v, Object? ccy) {
  if (v == null || '$v'.isEmpty) return '';
  final n = num.tryParse('$v');
  if (n == null) return '';
  return '${fmtQty(n)} ${tdCcySuffix(ccy)}';
}

/// "(≈ 1.200.000 đ)" cho số ngoại tệ có tỷ giá.
String tdVnd(Object? v, Object? ccy, Object? rate) {
  final n = num.tryParse('${v ?? ''}');
  final r = toNum(rate);
  if (n == null || ccy == null || ccy == 'VND' || '$ccy'.isEmpty || r <= 0) return '';
  return '≈ ${fmtMoney((n * r).round())} đ';
}

/// Số ngày tới [iso] (âm = quá hạn), null nếu không có ngày.
int? tdDaysUntil(Object? iso) {
  final d = DateTime.tryParse('${iso ?? ''}'.split('T').first);
  if (d == null) return null;
  final now = DateTime.now();
  return d.difference(DateTime(now.year, now.month, now.day)).inDays;
}

/// Gói sắp tới hạn nộp (≤3 ngày) mà chưa có kết quả → tô cảnh báo.
bool tdDueSoon(Json t) {
  final d = tdDaysUntil(t['submit_date']);
  return d != null && d <= 3 && '${t['result'] ?? ''}'.isEmpty;
}

bool _same(Object? a, Object? b) => a != null && b != null && '$a' == '$b';

/// Trưởng ban Đấu thầu (dept_role HEAD) hoặc admin.
bool isTenderHead(AppUser? u, List<Json> members) {
  if (u == null) return false;
  if (u.isAdmin) return true;
  return members.any((m) => _same(m['user_id'], u.id) && m['dept_role'] == 'HEAD');
}

/// Sửa gói (thông tin, lô, checklist, curate): Trưởng ban hoặc người làm thầu của gói.
bool tdCanEdit(Json t, int? uid, bool head) => head || _same(t['bid_maker_id'], uid);

/// Cây đầu việc phẳng theo thứ tự hiển thị kèm cấp (theo parent_item_id).
List<(Json, int)> tdTree(List<Json> items) {
  final byParent = <String, List<Json>>{};
  for (final it in items) {
    byParent.putIfAbsent('${it['parent_item_id'] ?? 0}', () => []).add(it);
  }
  final out = <(Json, int)>[];
  void walk(String parent, int level) {
    for (final it in byParent[parent] ?? const <Json>[]) {
      out.add((it, level));
      walk('${it['id']}', level + 1);
    }
  }

  walk('0', 0);
  return out;
}

/// % hoàn thành checklist (bỏ đầu việc Hủy).
int tdProgress(List<Json> items) {
  final counted = items.where((i) => i['status'] != 'Hủy').toList();
  if (counted.isEmpty) return 0;
  return (counted.where((i) => i['status'] == 'Hoàn thành').length * 100 / counted.length).round();
}

/// Xếp hạng giá trong 1 lô: giá thấp nhất = 1, đồng giá đồng hạng. Trả (id→hạng, số đơn vị có giá).
(Map<String, int>, int) tdRanks(List<Json> bidders) {
  final priced = bidders.where((b) => num.tryParse('${b['bid_price'] ?? ''}') != null).toList()
    ..sort((a, b) => num.parse('${a['bid_price']}').compareTo(num.parse('${b['bid_price']}')));
  final map = <String, int>{};
  num? prev;
  var rank = 0;
  for (final (i, b) in priced.indexed) {
    final p = num.parse('${b['bid_price']}');
    if (prev == null || p != prev) {
      rank = i + 1;
      prev = p;
    }
    map['${b['id']}'] = rank;
  }
  return (map, priced.length);
}

/// Loại mục dòng thời gian được đăng (khớp `allowedEntryTypes`): quản lý = Trưởng ban/người làm thầu.
List<String> tdEntryTypes(Json item, int? uid, bool manage) {
  final assignee = _same(item['assignee_id'], uid);
  final creator = _same(item['created_by'], uid);
  return [
    if (manage || creator || assignee) 'discussion',
    if (assignee || manage) 'report',
    if (manage) ...['directive', 'decision'],
  ];
}

String tdCopyText(Json t) => [
  'Gói thầu: ${t['package_name'] ?? ''}',
  'Chủ đầu tư: ${'${t['investor'] ?? ''}'.isEmpty ? '—' : t['investor']}',
  'Dự toán: ${tdAmount(t['estimate'], t['currency_code']).isEmpty ? '—' : tdAmount(t['estimate'], t['currency_code'])}',
  'Ngày nộp: ${t['submit_date'] == null ? '—' : fmtDate(t['submit_date'])}',
  'Trạng thái: ${t['workflow_status'] ?? ''}',
].join('\n');

String tdItemCopyText(Json it, [String? pkg]) => [
  '📌 Đầu việc thầu: ${it['title'] ?? ''}',
  if (pkg != null && pkg.isNotEmpty) 'Gói thầu: $pkg',
  'Trạng thái: ${it['status'] ?? ''}',
  'Người phụ trách: ${it['assignee_name'] ?? 'Chưa giao'}',
  if (it['due_date'] != null) 'Hạn: ${fmtDate(it['due_date'])}',
].join('\n');

// ── Providers ────────────────────────────────────────────────────────────────

List<Json> _list(Object? r) => [for (final e in (r as List? ?? const [])) Map<String, dynamic>.from(e as Map)];

/// Danh sách gói: `all` = mọi gói, `my` = gói mình làm thầu (dùng cả ở dashboard).
final tendersProvider = FutureProvider.family<List<Json>, String>((ref, mode) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<List<dynamic>>(mode == 'my' ? '/tender/my' : '/tender', conditional: true));
});

/// Thành viên Ban Đấu thầu `{user_id, full_name, dept_role}` — biết ai là Trưởng ban.
final tenderMembersProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/tender/members', conditional: true));
});

Json _map(Object? r) => Map<String, dynamic>.from(r as Map);

Future<T> _get<T>(Ref ref, String path, T Function(Object? r) parse) async {
  ref.watch(userIdProvider);
  return parse(await ref.watch(apiProvider).get<dynamic>(path));
}

final tenderProvider = FutureProvider.autoDispose.family<Json, String>((ref, id) => _get(ref, '/tender/$id', _map));
final tenderChecklistProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, id) => _get(ref, '/tender/$id/checklist', _list));
final tenderLotsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, id) => _get(ref, '/tender/$id/lots', _list));
final tenderReviewProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, id) => _get(ref, '/tender/$id/review', _list));
final tenderActivityProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, id) => _get(ref, '/tender/$id/activity', _list));

/// Việc của người được giao: `{item: {..., can_manage}}` → trả item.
final tenderMyTaskProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, id) => _get(ref, '/tender/my-task/$id', (r) => _map(_map(r)['item'])),
);

/// Dòng thời gian của đầu việc — GET ghi mốc đã đọc ở server.
final tenderEntriesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, id) => _get(ref, '/tender/checklist/$id/entries', _list));

final tenderTemplateProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/tender/checklist-template'));
});

/// Báo cáo `{totals, byField, byMonth, staff, dept}` theo (từ, đến) ngày nộp.
final tenderReportsProvider = FutureProvider.autoDispose.family<Json, (String, String)>((ref, k) async {
  ref.watch(userIdProvider);
  final (from, to) = k;
  return _map(await ref.watch(apiProvider).get<dynamic>('/tender/reports', query: {if (from.isNotEmpty) 'from': from, if (to.isNotEmpty) 'to': to}));
});

/// Làm mới danh sách + các tab của 1 gói sau khi ghi.
void tdInvalidate(WidgetRef ref, [Object? tenderId]) {
  ref.invalidate(tendersProvider);
  if (tenderId != null) {
    for (final p in [tenderProvider, tenderChecklistProvider, tenderLotsProvider, tenderReviewProvider, tenderActivityProvider]) {
      ref.invalidate(p('$tenderId'));
    }
  }
}
