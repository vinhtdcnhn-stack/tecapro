import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/config/server_config.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/date_range_sheet.dart';

typedef Json = Map<String, dynamic>;

/// Khoảng NGÀY KÝ HĐ cho dashboard điều hành. Lưu máy.
typedef DashRange = DateRange;

/// Mặc định: 3 năm gần nhất.
DashRange defaultDashRange() {
  final y = DateTime.now().year;
  return DateRange('${y - 2}-01-01', '$y-12-31');
}

class DashRangeNotifier extends Notifier<DashRange> {
  static const _key = 'execDashRange';
  @override
  DashRange build() {
    try {
      final r = DateRange.tryParse(jsonDecode(ref.read(prefsProvider).getString(_key) ?? 'null'));
      if (r != null && !r.isEmpty) return r;
    } catch (_) {}
    return defaultDashRange();
  }

  void set(DashRange r) {
    state = r;
    ref.read(prefsProvider).setString(_key, jsonEncode(r.toJson()));
  }
}

final dashRangeProvider = NotifierProvider<DashRangeNotifier, DashRange>(DashRangeNotifier.new);

/// Xem tại một ngày trong quá khứ (null = hiện tại). Không lưu.
final dashAsOfProvider = NotifierProvider<_AsOf, String?>(_AsOf.new);

class _AsOf extends Notifier<String?> {
  @override
  String? build() => null;
  void set(String? v) => state = v;
}

/// Toàn bộ số liệu của dashboard điều hành (tải song song, endpoint nào lỗi/403 → null).
class ExecData {
  const ExecData({this.cashflow, this.byCustomer, this.byContract, this.overdueTasks, this.tender, required this.contracts});
  final Json? cashflow, byCustomer, byContract, overdueTasks, tender;

  /// HĐ đã lọc theo khoảng ngày ký + asOf (nguồn: /contracts, hoặc dựng tại asOf).
  final List<Json> contracts;
}

/// (số liệu, HĐ ký tới asOf ở mọi năm — cho thẻ "ký năm Y" và Đà ký).
final execDataProvider = FutureProvider<(ExecData, List<Json>)>((ref) async {
  ref.watch(userIdProvider);
  final api = ref.watch(apiProvider);
  final range = ref.watch(dashRangeProvider);
  final asOf = ref.watch(dashAsOfProvider);
  Future<Json?> get(String path, [Map<String, dynamic>? q]) =>
      api.get<Json>(path, query: q, conditional: true).then<Json?>((v) => v).catchError((_) => null);
  final q = {if (range.from.isNotEmpty) 'from': range.from, if (range.to.isNotEmpty) 'to': range.to, 'asOf': ?asOf};
  final tq = {'asOf': ?asOf};
  final res = await Future.wait([
    get('/reports/cashflow-summary', tq),
    get('/reports/debt-by-customer', q),
    get('/reports/debt-by-contract', q),
    get('/reports/overdue-tasks', tq),
    if (asOf != null) get('/reports/contracts-asof', {'asOf': asOf}) else Future.value(null),
    get('/reports/tender-overview', q),
  ]);
  final src = asOf == null
      ? await ref.watch(contractsProvider.future).catchError((_) => <Json>[])
      : [for (final e in (res[4]?['rows'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
  final ranged = filterByRange(src, range, asOf);
  return (
    ExecData(cashflow: res[0], byCustomer: res[1], byContract: res[2], overdueTasks: res[3], tender: res[5], contracts: ranged),
    filterByRange(src, const DashRange('', ''), asOf),
  );
});

// ── Tiện ích (bản app của execUtils.js) ─────────────────────────────────────

/// Quy đổi nguyên tệ → VND chỉ để hiển thị/tổng hợp dashboard (Currency convention).
double toVnd(Json c) {
  final a = toNum(c['amount_after_vat']);
  final cur = '${c['currency_code'] ?? 'VND'}';
  return cur == 'VND' ? a : a * (toNum(c['exchange_rate']) == 0 ? 1 : toNum(c['exchange_rate']));
}

String _d(Json c) => '${c['contract_date'] ?? ''}'.length >= 10 ? '${c['contract_date']}'.substring(0, 10) : '';

List<Json> filterByRange(List<Json> list, DashRange r, String? asOf) => list.where((c) {
  final d = _d(c);
  if (d.isEmpty) return false;
  if (r.from.isNotEmpty && d.compareTo(r.from) < 0) return false;
  if (r.to.isNotEmpty && d.compareTo(r.to) > 0) return false;
  if (asOf != null && d.compareTo(asOf) > 0) return false;
  return true;
}).toList();

const statusLabels = {'Active': 'Đang thực hiện', 'Pending': 'Chờ xử lý', 'Completed': 'Hoàn thành', 'Draft': 'Nháp', 'Cancelled': 'Hủy bỏ'};

/// Gom HĐ theo trạng thái: [(status, count, valueVnd)] theo thứ tự ưu tiên.
List<(String, int, double)> groupByStatus(List<Json> list) {
  final m = <String, (int, double)>{};
  for (final c in list) {
    final k = '${c['status'] ?? 'Draft'}';
    final cur = m[k] ?? (0, 0.0);
    m[k] = (cur.$1 + 1, cur.$2 + toVnd(c));
  }
  final order = statusLabels.keys.toList();
  int rank(String k) => order.contains(k) ? order.indexOf(k) : 99;
  final keys = m.keys.toList()..sort((a, b) => rank(a) - rank(b));
  return [for (final k in keys) (k, m[k]!.$1, m[k]!.$2)];
}

/// Giá trị HĐ ký theo tháng, 12 tháng gần nhất (cũ → mới): (nhãn MM/YY, giá trị, số HĐ).
List<(String, double, int)> signedByMonth(List<Json> list, {int n = 12}) {
  final now = DateTime.now();
  final keys = <String>[];
  final b = <String, (double, int)>{};
  for (var i = n - 1; i >= 0; i--) {
    final d = DateTime(now.year, now.month - i, 1);
    final k = '${d.year}-${d.month.toString().padLeft(2, '0')}';
    keys.add(k);
    b[k] = (0, 0);
  }
  for (final c in list) {
    final d = _d(c);
    if (d.length < 7 || !b.containsKey(d.substring(0, 7))) continue;
    final cur = b[d.substring(0, 7)]!;
    b[d.substring(0, 7)] = (cur.$1 + toVnd(c), cur.$2 + 1);
  }
  return [for (final k in keys) ('${k.substring(5)}/${k.substring(2, 4)}', b[k]!.$1, b[k]!.$2)];
}

double signedYearVnd(List<Json> list, int year) => list.where((c) => _d(c).startsWith('$year')).fold(0.0, (s, c) => s + toVnd(c));
int signedYearCount(List<Json> list, int year) => list.where((c) => _d(c).startsWith('$year')).length;

List<Json> rowsOf(Json? j, [String key = 'rows']) => [for (final e in (j?[key] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
