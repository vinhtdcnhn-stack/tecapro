import 'package:app_badge_plus/app_badge_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../auth/auth_controller.dart';

/// Số liệu cảnh báo của người đang đăng nhập — khớp `GET /api/live/poll`:
/// ct = mục trao đổi việc HĐ chưa đọc, dw = việc phòng, tw = việc Ban Kỹ thuật, tn = đầu việc đấu thầu,
/// inbox = đơn đề xuất đang chờ chính mình duyệt.
@immutable
class LiveCounts {
  const LiveCounts({this.ct = 0, this.dw = 0, this.tw = 0, this.tn = 0, this.inbox = 0});
  final int ct, dw, tw, tn, inbox;

  /// Tổng việc chưa đọc (badge "Trang chủ" — mở dashboard "Chưa đọc" để xem).
  int get unread => ct + dw + tw + tn;

  /// Số trên icon app — cùng công thức server gửi kèm push (push.js).
  int get badge => unread + inbox;

  factory LiveCounts.fromJson(Map<String, dynamic> j) {
    int n(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? 0;
    return LiveCounts(ct: n(j['ct']), dw: n(j['dw']), tw: n(j['tw']), tn: n(j['tn']), inbox: n(j['inbox']));
  }

  Map<String, Object> get query => {'ct': ct, 'dw': dw, 'tw': tw, 'tn': tn, 'inbox': inbox};

  @override
  bool operator ==(Object other) => other is LiveCounts && other.ct == ct && other.dw == dw && other.tw == tw && other.tn == tn && other.inbox == inbox;
  @override
  int get hashCode => Object.hash(ct, dw, tw, tn, inbox);
}

/// Long-poll hợp nhất như web (`useLiveAlerts`): server giữ request tới khi số liệu của
/// chính mình đổi hoặc ~45s, app nối lại ngay. Chỉ chạy khi đã đăng nhập VÀ app đang mở
/// (App gọi [pause]/[resume] theo vòng đời) — nền thì dựa vào push (kèm `badge`).
/// Sau thao tác ghi (đọc việc, duyệt đơn…) gọi [refresh] để cập nhật ngay.
class LiveCountsNotifier extends Notifier<LiveCounts> {
  CancelToken? _cancel;
  bool _running = false;
  bool _paused = false;
  int _gen = 0; // tăng mỗi lần dừng → vòng lặp cũ tự thoát

  @override
  LiveCounts build() {
    final uid = ref.watch(authControllerProvider.select((a) => a.user?.id));
    ref.onDispose(_stop);
    if (uid != null && !_paused) Future.microtask(_start);
    if (uid == null) _setBadge(0);
    return const LiveCounts();
  }

  void pause() {
    _paused = true;
    _stop();
  }

  void resume() {
    _paused = false;
    if (ref.read(authControllerProvider).user != null) _start();
  }

  /// Ép hỏi lại ngay: hủy request đang treo, vòng lặp tự nối lại với số hiện tại.
  void refresh() {
    if (_running) {
      _cancel?.cancel('refresh');
    } else {
      resume();
    }
  }

  void _start() {
    if (_running || _paused) return;
    _running = true;
    _loop(_gen);
  }

  void _stop() {
    _gen++;
    _running = false;
    _cancel?.cancel('stop');
  }

  Future<void> _loop(int gen) async {
    while (gen == _gen) {
      _cancel = CancelToken();
      try {
        final res = await ref
            .read(dioProvider)
            .get<dynamic>(
              '/live/poll',
              queryParameters: state.query,
              cancelToken: _cancel,
              options: Options(receiveTimeout: const Duration(seconds: 55)),
            );
        if (gen != _gen) return;
        final next = LiveCounts.fromJson(Map<String, dynamic>.from(res.data as Map));
        if (next != state) {
          state = next;
          _setBadge(next.badge);
        }
      } on DioException catch (e) {
        if (gen != _gen) return;
        if (CancelToken.isCancel(e)) continue; // refresh → nối lại ngay
        // Lỗi mạng / 5xx → lùi 5s rồi thử lại (401 đã được dio interceptor đăng xuất).
        await Future<void>.delayed(const Duration(seconds: 5));
      } catch (e) {
        debugPrint('[live] $e');
        if (gen != _gen) return;
        await Future<void>.delayed(const Duration(seconds: 5));
      }
    }
  }

  Future<void> _setBadge(int n) async {
    try {
      if (await AppBadgePlus.isSupported()) await AppBadgePlus.updateBadge(n);
    } catch (_) {
      /* launcher không hỗ trợ → bỏ qua */
    }
  }
}

final liveCountsProvider = NotifierProvider<LiveCountsNotifier, LiveCounts>(LiveCountsNotifier.new);
