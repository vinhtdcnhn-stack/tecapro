import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences nạp sẵn ở main() rồi override vào ProviderScope.
final prefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('prefsProvider phải được override ở main()'));

/// Máy chủ duy nhất của app (VPS CNHN) — người dùng KHÔNG chọn máy chủ.
const kDefaultServer = 'https://cnhn.tecapro.com.vn';

/// Chỉ để phát triển/thử: `flutter run --dart-define=QLDA_SERVER=http://10.0.2.2:5174`
/// (máy ảo Android gọi API chạy trên máy tính). Bản phát hành không truyền → [kDefaultServer].
const _kServerOverride = String.fromEnvironment('QLDA_SERVER');

/// Base URL máy chủ (không có `/` cuối).
final serverConfigProvider = Provider<String>((ref) => normalizeServerUrl(_kServerOverride.isEmpty ? kDefaultServer : _kServerOverride));

/// Chuẩn hóa base URL: thêm https:// nếu thiếu, bỏ `/` cuối. Giữ http:// khi ghi rõ (dev).
String normalizeServerUrl(String input) {
  var s = input.trim();
  if (s.isEmpty) return s;
  if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'https://$s';
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  return s;
}
