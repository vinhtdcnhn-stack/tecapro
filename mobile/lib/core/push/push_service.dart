// API register()/onRegistered mới của firebase_messaging 17 trả Firebase Installation ID
// cho "direct-send" — CHƯA dùng: server gửi qua FCM HTTP v1 `message.token` (registration
// token) nên vẫn dùng getToken/onTokenRefresh/deleteToken. Đổi khi server chuyển sang FID.
// ignore_for_file: deprecated_member_use
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../api/api_client.dart';
import '../live/live_counts.dart';
import '../router/app_router.dart';

/// true khi Firebase.initializeApp() thành công ở main() (có google-services.json /
/// GoogleService-Info.plist). false → push tắt, app vẫn chạy bình thường.
final firebaseReadyProvider = Provider<bool>((ref) => false);

/// Thông báo đẩy (FCM). Server gửi `data.link` (vd `/qlda/123?tab=tasks`) và `data.kind`
/// (`action` = cần xử lý, `info` = nắm tin). Bấm thông báo → mở đúng màn hình qua go_router.
class PushService {
  PushService(this._ref);
  final Ref _ref;

  static const _actionChannel = AndroidNotificationChannel(
    'action',
    'Cần xử lý',
    description: 'Việc cần bạn xử lý (được giao, chờ duyệt, đến hạn…)',
    importance: Importance.high,
  );
  static const _infoChannel = AndroidNotificationChannel(
    'info',
    'Thông tin',
    description: 'Thông báo để nắm tình hình',
    importance: Importance.defaultImportance,
  );

  final _local = FlutterLocalNotificationsPlugin();
  bool _started = false;
  String? _lastToken;

  bool get _ready => _ref.read(firebaseReadyProvider);

  /// Gọi một lần sau khi router sẵn sàng (trong App).
  Future<void> start() async {
    if (!_ready || _started) return;
    _started = true;

    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(requestAlertPermission: false, requestBadgePermission: false, requestSoundPermission: false),
      ),
      onDidReceiveNotificationResponse: (r) => _open(r.payload),
    );
    final android = _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(_actionChannel);
    await android?.createNotificationChannel(_infoChannel);

    // App đang mở: FCM không tự hiện thông báo trên Android → tự hiện qua local notification.
    FirebaseMessaging.onMessage.listen(_showForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data['link'] as String?));
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) _open(initial.data['link'] as String?);
    FirebaseMessaging.instance.onTokenRefresh.listen(_sendToken);

    // Đã đăng nhập sẵn (mở lại app) → đăng ký lại token để cập nhật last_seen.
    registerDevice();
  }

  /// Xin quyền + gửi token thiết bị lên server. Gọi sau khi đăng nhập.
  Future<void> registerDevice() async {
    if (!_ready) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission();
      if (settings.authorizationStatus == AuthorizationStatus.denied) return;
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _sendToken(token);
    } catch (e) {
      debugPrint('[push] registerDevice: $e');
    }
  }

  /// Gỡ token khỏi server + hủy token cục bộ. Gọi TRƯỚC khi đăng xuất (cần còn phiên).
  Future<void> unregisterDevice() async {
    if (!_ready) return;
    try {
      final token = _lastToken ?? await FirebaseMessaging.instance.getToken();
      if (token != null) {
        await _ref.read(apiProvider).delete<dynamic>('/devices', data: {'token': token});
      }
      await FirebaseMessaging.instance.deleteToken();
      _lastToken = null;
    } catch (e) {
      debugPrint('[push] unregisterDevice: $e');
    }
  }

  Future<void> _sendToken(String token) async {
    try {
      final info = await PackageInfo.fromPlatform();
      await _ref
          .read(apiProvider)
          .post<dynamic>('/devices', data: {'token': token, 'platform': Platform.isIOS ? 'ios' : 'android', 'app_version': info.version});
      _lastToken = token;
    } catch (e) {
      debugPrint('[push] gửi token lỗi: $e');
    }
  }

  void _showForeground(RemoteMessage m) {
    // Có tin mới → số chưa đọc/chờ duyệt vừa đổi: hỏi lại ngay (badge trong app + icon).
    _ref.read(liveCountsProvider.notifier).refresh();
    final n = m.notification;
    if (n == null) return;
    final action = m.data['kind'] == 'action';
    final ch = action ? _actionChannel : _infoChannel;
    _local.show(
      id: m.hashCode,
      title: n.title,
      body: n.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          ch.id,
          ch.name,
          channelDescription: ch.description,
          importance: ch.importance,
          priority: action ? Priority.high : Priority.defaultPriority,
          styleInformation: BigTextStyleInformation(n.body ?? ''),
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      payload: m.data['link'] as String?,
    );
  }

  void _open(String? link) {
    final target = (link == null || link.isEmpty || !link.startsWith('/')) ? '/' : link;
    openExternalLink(_ref.read(routerProvider), target);
  }
}

final pushServiceProvider = Provider<PushService>((ref) => PushService(ref));
