import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_controller.dart';
import 'tracking_item.dart';

/// Nguồn dữ liệu của 4 bảng theo dõi trên trang chủ.
enum TrackingSource {
  pm('pm', 'dashboard'),
  assignee('pm', 'assigned-tasks'),
  unread('pm', 'unread-inbox'),
  dept('dept', 'work-dashboard');

  const TrackingSource(this.prefix, this.path);
  final String prefix;
  final String path;
  String url(int uid) => '/$prefix/$uid/$path';
}

class TrackingData {
  const TrackingData({required this.items, this.summary = const {}});
  final List<TrackingItem> items;
  final Map<String, dynamic> summary;
}

/// Bảng theo dõi theo [TrackingSource]. Giữ cache khi đổi qua lại giữa các dashboard;
/// kéo để làm mới / quay lại từ màn chi tiết thì `ref.invalidate` (vẫn hiện dữ liệu cũ
/// trong lúc tải). Ghim/nhắc cập nhật LẠC QUAN, lỗi thì tải lại — như web.
class TrackingNotifier extends AsyncNotifier<TrackingData> {
  TrackingNotifier(this.source);
  final TrackingSource source;

  int? get _uid => ref.read(authControllerProvider).user?.id;

  @override
  Future<TrackingData> build() async {
    final uid = ref.watch(authControllerProvider.select((a) => a.user?.id));
    if (uid == null) return const TrackingData(items: []);
    final j = await ref.watch(apiProvider).get<Map<String, dynamic>>(source.url(uid));
    return TrackingData(
      items: [for (final e in (j['items'] as List? ?? const [])) TrackingItem(Map<String, dynamic>.from(e as Map))],
      summary: Map<String, dynamic>.from(j['summary'] as Map? ?? const {}),
    );
  }

  /// Ghim / bỏ ghim, đặt / xóa ngày nhắc (`remindAt` = null → về mặc định hạn − 7 ngày).
  Future<void> save(TrackingItem it, {bool? pinned, Object? remindAt = #keep}) async {
    final uid = _uid;
    final cur = state.value;
    if (uid == null || cur == null) return;
    final next = remindAt == #keep ? it.copyWith(pinned: pinned) : it.copyWith(pinned: pinned, remindAt: remindAt);
    state = AsyncData(TrackingData(items: [for (final x in cur.items) x.key == it.key ? next : x], summary: cur.summary));
    try {
      await ref
          .read(apiProvider)
          .put<dynamic>(
            '/pm/$uid/tracking',
            data: {'source_type': it.sourceType, 'source_id': it.raw['source_id'], 'pinned': next.pinned, 'remind_at': next.remindAt},
          );
    } catch (e) {
      ref.invalidateSelf();
      rethrow;
    }
  }
}

final trackingProvider = AsyncNotifierProvider.family<TrackingNotifier, TrackingData, TrackingSource>(TrackingNotifier.new);
