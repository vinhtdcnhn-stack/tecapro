import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../push/push_service.dart';
import 'app_user.dart';

/// Phiên đăng nhập: token (Bearer) + người dùng. Token lưu secure storage, nạp lại ở main().
class AuthState {
  const AuthState({this.token, this.user});
  final String? token;
  final AppUser? user;
  bool get isLoggedIn => token != null && user != null;
}

/// Phiên khôi phục từ secure storage ở main() — override vào ProviderScope.
final initialAuthProvider = Provider<AuthState>((ref) => const AuthState());

const _kToken = 'auth.token';
const _kUser = 'auth.user';

class AuthController extends Notifier<AuthState> {
  @override
  AuthState build() => ref.read(initialAuthProvider);

  /// Đọc phiên đã lưu (gọi trong main() trước runApp).
  static Future<AuthState> restore(FlutterSecureStorage storage) async {
    final token = await storage.read(key: _kToken);
    final userJson = await storage.read(key: _kUser);
    if (token == null || userJson == null) return const AuthState();
    try {
      return AuthState(token: token, user: AppUser.fromJson(jsonDecode(userJson)));
    } catch (_) {
      return const AuthState();
    }
  }

  Future<void> login(String email, String password) async {
    final data = await ref
        .read(apiProvider)
        .post<Map<String, dynamic>>('/auth/login', data: {'email': email.trim(), 'password': password, 'client': 'mobile'});
    final token = data['token'] as String?;
    if (token == null) {
      throw const ApiException('Máy chủ chưa hỗ trợ đăng nhập từ app. Cần cập nhật máy chủ.');
    }
    await _save(token, AppUser.fromJson(data));
    ref.read(pushServiceProvider).registerDevice();
  }

  /// Làm mới thông tin + quyền người dùng (gọi khi mở app / quay lại app).
  Future<void> refreshMe() async {
    if (state.token == null) return;
    try {
      final data = await ref.read(apiProvider).get<Map<String, dynamic>>('/auth/me');
      await _save(state.token!, AppUser.fromJson(data));
    } on ApiException catch (_) {
      // 401 đã được interceptor xử lý; lỗi mạng thì giữ dữ liệu cache.
    }
  }

  Future<void> logout() async {
    if (state.token != null) {
      await ref.read(pushServiceProvider).unregisterDevice();
      try {
        await ref.read(apiProvider).post<dynamic>('/auth/logout');
      } catch (_) {}
    }
    await _clear();
  }

  /// Server trả 401 với token hiện có → phiên không còn hiệu lực, xóa cục bộ.
  void handleUnauthorized() {
    if (state.token == null) return;
    _clear();
  }

  Future<void> _save(String token, AppUser user) async {
    final storage = ref.read(secureStorageProvider);
    await storage.write(key: _kToken, value: token);
    await storage.write(key: _kUser, value: jsonEncode(user.toJson()));
    if (state.user?.id != user.id) ref.read(apiProvider).clearConditional();
    state = AuthState(token: token, user: user);
  }

  Future<void> _clear() async {
    final storage = ref.read(secureStorageProvider);
    await storage.delete(key: _kToken);
    await storage.delete(key: _kUser);
    ref.read(apiProvider).clearConditional();
    state = const AuthState();
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);
