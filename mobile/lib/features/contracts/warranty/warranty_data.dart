import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/ui/async_view.dart';
import 'warranty_logic.dart';

/// Providers + thao tác dùng chung của tab Bảo hành HĐ bán (ETag qua `conditional`).
List<Json> _maps(List<dynamic> l) => [for (final e in l) Map<String, dynamic>.from(e as Map)];

final equipmentProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, cid) async {
  ref.watch(userIdProvider);
  return _maps(await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$cid/equipment', conditional: true));
});

final deliveriesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, cid) async {
  ref.watch(userIdProvider);
  return _maps(await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$cid/deliveries', conditional: true));
});

final warrantyCasesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, cid) async {
  ref.watch(userIdProvider);
  return _maps(await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$cid/warranty-cases', conditional: true));
});

final allActivitiesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, cid) async {
  ref.watch(userIdProvider);
  return _maps(await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$cid/warranty-activities', conditional: true));
});

final caseEquipmentProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, caseId) async {
  ref.watch(userIdProvider);
  return _maps(await ref.watch(apiProvider).get<List<dynamic>>('/warranty-cases/$caseId/equipment'));
});

final caseActivitiesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, caseId) async {
  ref.watch(userIdProvider);
  return _maps(await ref.watch(apiProvider).get<List<dynamic>>('/warranty-cases/$caseId/activities'));
});

/// Linh kiện của 1 máy — khóa = đường dẫn đầy đủ (`/serials/:id/components` phía bán,
/// `/delivery-serials/:id/components` phía nhập; cùng dạng {machine, components}).
final serialComponentsProvider = FutureProvider.autoDispose.family<Json, String>((ref, path) async {
  ref.watch(userIdProvider);
  return Map<String, dynamic>.from(await ref.watch(apiProvider).get<Map<String, dynamic>>(path));
});

void reloadEquipment(WidgetRef ref, String cid) {
  ref.invalidate(equipmentProvider(cid));
  ref.invalidate(deliveriesProvider(cid));
}

void reloadCases(WidgetRef ref, String cid) {
  ref.invalidate(warrantyCasesProvider(cid));
  ref.invalidate(allActivitiesProvider(cid));
}

/// Serial CHƯA có trong hệ thống nhập (để cảnh báo trước khi lưu). Lỗi → coi như không thiếu.
Future<List<String>> missingInImport(Api api, List<String> serials) async {
  try {
    final r = await api.post<Map<String, dynamic>>('/serials/check-import', data: {'serials': serials});
    return [for (final s in (r['missing'] as List? ?? const [])) '$s'];
  } catch (_) {
    return const [];
  }
}

/// Hỏi xác nhận khi có serial chưa có ở phía nhập. false = người dùng hủy.
Future<bool> confirmMissingImport(BuildContext context, Api api, List<String> serials) async {
  final missing = await missingInImport(api, serials);
  if (missing.isEmpty || !context.mounted) return true;
  final msg = serials.length == 1
      ? 'Serial ${shortList(missing)} chưa có trong hệ thống nhập.\nVẫn tiếp tục cập nhật?'
      : '${missing.length}/${serials.length} serial chưa có trong hệ thống nhập: ${shortList(missing)}.\nVẫn tiếp tục cập nhật cả ${serials.length} serial?';
  return confirm(context, msg, ok: 'Tiếp tục');
}

/// Thêm lần lượt từng serial vào một thiết bị (endpoint nhận 1 serial/lần); không dừng khi 1 serial lỗi.
/// Trả về serial thêm KHÔNG được (để ô nhập giữ lại) + câu báo kết quả ('' nếu không cần báo).
Future<({List<String> failed, String message})> addSerialsTo(Api api, String equipmentId, List<String> serials) async {
  final failed = <String>[], errors = <String>[];
  var added = 0, pulled = 0;
  for (final sn in serials) {
    try {
      final r = await api.post<Map<String, dynamic>>('/equipment/$equipmentId/serials', data: {'serial_no': sn});
      added++;
      pulled += (r['pulled_components'] as num?)?.toInt() ?? 0;
    } catch (e) {
      failed.add(sn);
      errors.add(e is ApiException ? e.message : 'Lỗi thêm "$sn"');
    }
  }
  final notes = <String>[
    if (serials.length > 1) 'Đã thêm $added/${serials.length} serial.',
    if (pulled > 0) 'Đã tự thêm $pulled linh kiện kèm theo từ phía nhập.',
    if (errors.isNotEmpty) 'Không thêm được ${failed.length} serial:\n- ${errors.take(10).join('\n- ')}${errors.length > 10 ? '\n…' : ''}',
  ];
  return (failed: failed, message: notes.join('\n\n'));
}
