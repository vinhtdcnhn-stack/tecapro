import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';

/// Trạng thái độ phủ nhập hàng (khớp `supplyCoverageUtils.STATUS_META` web).
({String label, Color color}) supplyStatusMeta(Object? s) => switch ('$s') {
  'full' => (label: 'Đã đủ', color: const Color(0xFF16A34A)),
  'partial' => (label: 'Nhập một phần', color: const Color(0xFFD97706)),
  _ => (label: 'Chưa nhập', color: const Color(0xFFDC2626)),
};

const supplyStatuses = ['none', 'partial', 'full'];

/// % phủ theo SL (needed ≤ 0 → coi 100%), chặn trần 100.
int supplyPct(Object? covered, Object? needed) {
  final n = toNum(needed);
  if (n <= 0) return 100;
  final p = (toNum(covered) / n * 100).round();
  return p > 100 ? 100 : p;
}

/// "Cần 10 bộ · Đã 4 (40%)".
String supplyQtyLine(Object? needed, Object? covered, Object? unit) {
  final u = '${unit ?? ''}'.trim();
  return 'Cần ${fmtQty(needed)}${u.isEmpty ? '' : ' $u'} · Đã ${fmtQty(covered)} (${supplyPct(covered, needed)}%)';
}

/// Các dòng hàng CẦN NHẬP + đầu bán + HĐ nhập đang phủ (`GET /contracts/:id/supply-coverage`).
final supplyCoverageProvider = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>((ref, contractId) async {
  ref.watch(userIdProvider);
  final d = await ref.watch(apiProvider).get<dynamic>('/contracts/$contractId/supply-coverage', conditional: true);
  final leaves = d is Map ? d['leaves'] : null;
  return [for (final e in (leaves as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
});

/// Bản đồ `{boqId: status}` cho chấm màu ở tab Bảng giá (boqId vắng = không cần nhập / không hiện chấm).
final supplySummaryProvider = FutureProvider.autoDispose.family<Map<String, String>, String>((ref, contractId) async {
  ref.watch(userIdProvider);
  try {
    final d = await ref.watch(apiProvider).get<dynamic>('/contracts/$contractId/supply-coverage/summary', conditional: true);
    return d is Map ? {for (final e in d.entries) '${e.key}': '${e.value}'} : const {};
  } catch (_) {
    return const {};
  }
});
