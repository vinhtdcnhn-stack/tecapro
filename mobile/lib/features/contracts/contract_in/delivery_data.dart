import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import 'cin_data.dart';

/// Dữ liệu tab Nhận hàng + Quản lý Serial của HĐ nhập.

const deliveryStatuses = ['Chờ nhận', 'Đang nhận', 'Đã nhận đủ', 'Nhận một phần'];

(Color, Color) deliveryStatusColor(Object? s) => switch ('$s') {
  'Đã nhận đủ' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  'Nhận một phần' => (const Color(0xFFFEF9C3), const Color(0xFFA16207)),
  'Đang nhận' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  _ => (const Color(0xFFF3F4F6), const Color(0xFF6B7280)),
};

Future<List<Json>> _list(Ref ref, String path, {bool conditional = false}) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>(path, conditional: conditional);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
}

/// Các đợt nhận hàng của HĐ nhập.
final inDeliveriesProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, inId) => _list(ref, '/contract-ins/$inId/deliveries', conditional: true),
);

/// Hàng hóa (chủng loại) của 1 đợt nhận — kèm `serial_count`.
final deliveryItemsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, deliveryId) => _list(ref, '/deliveries/$deliveryId/items'));

/// Serial của 1 chủng loại trong đợt nhận.
final deliveryItemSerialsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, itemId) => _list(ref, '/delivery-items/$itemId/serials'),
);

/// Mọi serial của HĐ nhập (kèm item_name, batch_name, batch_locked…).
final inAllSerialsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, inId) => _list(ref, '/contract-ins/$inId/all-serials', conditional: true),
);

/// Mọi chủng loại của mọi đợt nhận (kèm batch_name, batch_locked).
final inAllItemsProvider = FutureProvider.autoDispose.family<List<Json>, String>(
  (ref, inId) => _list(ref, '/contract-ins/$inId/all-items', conditional: true),
);

/// Sau mỗi thao tác nhận hàng / serial: làm mới mọi danh sách liên quan.
void reloadInDelivery(WidgetRef ref, String inId) {
  ref.invalidate(inDeliveriesProvider(inId));
  ref.invalidate(deliveryItemsProvider);
  ref.invalidate(deliveryItemSerialsProvider);
  ref.invalidate(inAllSerialsProvider(inId));
  ref.invalidate(inAllItemsProvider(inId));
}

String itemLabel(Json it) => '${it['item_name'] ?? ''}${(it['batch_name'] ?? '') == '' ? '' : ' · ${it['batch_name']}'}';
