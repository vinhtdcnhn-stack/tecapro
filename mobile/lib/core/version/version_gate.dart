import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../config/server_config.dart';

/// So phiên bản app với `minMobileVersion` mà `/api/health` trả về. true = app quá cũ,
/// phải cập nhật trước khi dùng (API đã đổi không tương thích ngược).
final needsUpdateProvider = FutureProvider<bool>((ref) async {
  final base = ref.watch(serverConfigProvider);
  if (base == null) return false;
  try {
    final res = await Dio(BaseOptions(connectTimeout: const Duration(seconds: 10))).get<Map<String, dynamic>>('$base/api/health');
    final min = res.data?['minMobileVersion'] as String?;
    if (min == null || min.isEmpty) return false;
    final info = await PackageInfo.fromPlatform();
    return compareVersions(info.version, min) < 0;
  } catch (_) {
    return false; // mất mạng → không chặn
  }
});

/// So sánh `a.b.c`: âm nếu [a] < [b], 0 nếu bằng, dương nếu lớn hơn.
int compareVersions(String a, String b) {
  List<int> parts(String s) => s.split('+').first.split('.').map((p) => int.tryParse(p) ?? 0).toList();
  final pa = parts(a), pb = parts(b);
  for (var i = 0; i < 3; i++) {
    final x = i < pa.length ? pa[i] : 0, y = i < pb.length ? pb[i] : 0;
    if (x != y) return x - y;
  }
  return 0;
}
