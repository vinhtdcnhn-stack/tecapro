import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences nạp sẵn ở main() rồi override vào ProviderScope.
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider phải được override ở main()'));

const _kServerKey = 'server.baseUrl';

/// Địa chỉ server của doanh nghiệp (vd `https://cnhn.tecapro.com.vn`). Cùng một app dùng
/// cho nhiều doanh nghiệp — mỗi DN một VPS — nên người dùng chọn server lần đầu mở app.
/// `null` = chưa chọn → router đưa về màn Chọn máy chủ.
class ServerConfig extends Notifier<String?> {
  @override
  String? build() => ref.watch(prefsProvider).getString(_kServerKey);

  Future<void> set(String baseUrl) async {
    await ref.read(prefsProvider).setString(_kServerKey, baseUrl);
    state = baseUrl;
  }

  Future<void> clear() async {
    await ref.read(prefsProvider).remove(_kServerKey);
    state = null;
  }
}

final serverConfigProvider = NotifierProvider<ServerConfig, String?>(ServerConfig.new);

/// Chuẩn hóa chuỗi người dùng nhập thành base URL: thêm https:// nếu thiếu, bỏ `/` cuối.
/// Cho phép http:// khi gõ rõ (dev: `http://10.0.2.2:5174` từ máy ảo Android).
String normalizeServerUrl(String input) {
  var s = input.trim();
  if (s.isEmpty) return s;
  if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}
