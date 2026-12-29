import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:local_auth/local_auth.dart';

import '../config/server_config.dart';

/// Khóa app bằng sinh trắc học (vân tay / khuôn mặt) hoặc khóa màn hình của máy.
///
/// Chỉ là lớp che màn hình phía máy: phiên đăng nhập (token 7 ngày) giữ nguyên, server
/// không biết gì về khóa này. Bật/tắt theo từng máy (SharedPreferences).
/// - Mở app (khởi động nguội) khi đã bật → khóa ngay.
/// - Rời app quá [graceAfterBackground] rồi quay lại → khóa. Thời gian ân hạn để việc
///   mở camera quét serial / chọn tệp / chính hộp thoại vân tay không bắt mở khóa lại.
class AppLockState {
  const AppLockState({required this.enabled, required this.locked});
  final bool enabled;
  final bool locked;

  AppLockState copyWith({bool? enabled, bool? locked}) =>
      AppLockState(enabled: enabled ?? this.enabled, locked: locked ?? this.locked);
}

/// Kết quả thử mở khóa / bật khóa — để giao diện báo đúng câu.
enum AppLockResult { ok, failed, unsupported, notEnrolled }

class AppLockController extends Notifier<AppLockState> {
  static const _prefKey = 'appLock.enabled';
  static const graceAfterBackground = Duration(seconds: 60);

  final _auth = LocalAuthentication();
  DateTime? _backgroundedAt;
  bool _authenticating = false;

  @override
  AppLockState build() {
    final enabled = ref.read(prefsProvider).getBool(_prefKey) ?? false;
    return AppLockState(enabled: enabled, locked: enabled);
  }

  /// Máy có khóa màn hình / sinh trắc học để dùng không.
  Future<bool> isSupported() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (_) {
      return false;
    }
  }

  Future<AppLockResult> _authenticate(String reason) async {
    if (_authenticating) return AppLockResult.failed;
    _authenticating = true;
    try {
      // biometricOnly=false: vân tay/khuôn mặt lỗi thì vẫn mở được bằng mã PIN/hình vẽ của máy.
      final ok = await _auth.authenticate(localizedReason: reason, persistAcrossBackgrounding: true);
      return ok ? AppLockResult.ok : AppLockResult.failed;
    } on LocalAuthException catch (e) {
      switch (e.code) {
        case LocalAuthExceptionCode.noCredentialsSet:
        case LocalAuthExceptionCode.noBiometricsEnrolled:
          return AppLockResult.notEnrolled;
        case LocalAuthExceptionCode.noBiometricHardware:
          return AppLockResult.unsupported;
        default:
          return AppLockResult.failed;
      }
    } catch (_) {
      return AppLockResult.failed;
    } finally {
      _authenticating = false;
      // Hộp thoại hệ thống có thể làm app vào nền chốc lát — không tính là rời app.
      _backgroundedAt = null;
    }
  }

  Future<AppLockResult> unlock() async {
    if (!state.locked) return AppLockResult.ok;
    final r = await _authenticate('Mở khóa ứng dụng QLDA');
    if (r == AppLockResult.ok) state = state.copyWith(locked: false);
    return r;
  }

  /// Bật khóa: bắt xác thực thành công một lần trước để chắc máy dùng được.
  Future<AppLockResult> enable() async {
    if (!await isSupported()) return AppLockResult.unsupported;
    final r = await _authenticate('Xác nhận để bật khóa ứng dụng');
    if (r == AppLockResult.ok) {
      await ref.read(prefsProvider).setBool(_prefKey, true);
      state = const AppLockState(enabled: true, locked: false);
    }
    return r;
  }

  Future<void> disable() async {
    await ref.read(prefsProvider).setBool(_prefKey, false);
    state = const AppLockState(enabled: false, locked: false);
  }

  /// Vừa đăng nhập bằng mật khẩu → không bắt mở khóa nữa.
  void markUnlocked() {
    if (state.locked) state = state.copyWith(locked: false);
  }

  void onBackground() {
    if (_authenticating) return;
    _backgroundedAt ??= DateTime.now();
  }

  void onResume() {
    final at = _backgroundedAt;
    _backgroundedAt = null;
    if (!state.enabled || at == null) return;
    if (DateTime.now().difference(at) >= graceAfterBackground) state = state.copyWith(locked: true);
  }
}

final appLockProvider = NotifierProvider<AppLockController, AppLockState>(AppLockController.new);
