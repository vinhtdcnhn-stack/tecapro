import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import 'boq_logic.dart';

/// Các dòng bảng giá HĐ bán (`GET /contracts/:id/boq`, đã sort theo sort_order; có ETag).
final boqRowsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, contractId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$contractId/boq', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Biên bản làm mốc bảo hành: `out` = tiến độ HĐ bán, `in` = tiến độ của chính HĐ nhập.
/// Bản app của `useBienBanOptions` (chỉ lấy dòng có loại biên bản).
final bienBanProvider = FutureProvider.autoDispose.family<List<BienBan>, (String, String)>((ref, key) async {
  ref.watch(userIdProvider);
  final (side, id) = key;
  final path = side == 'in' ? '/contract-ins/$id/progress' : '/contracts/$id/progress';
  try {
    final list = await ref.watch(apiProvider).get<List<dynamic>>(path, conditional: true);
    return [
      for (final e in list)
        if ((e as Map)['bb_type_id'] != null)
          BienBan(
            '${e['id']}',
            '${e['bb_code'] ?? e['bb_name'] ?? 'Biên bản'}',
            '${e['actual_date'] ?? ''}'.length >= 10 ? '${e['actual_date']}'.substring(0, 10) : '',
          ),
    ];
  } catch (_) {
    return const []; // không có quyền xem tiến độ → không có mốc để chọn (như web)
  }
});
