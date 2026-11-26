import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../config/server_config.dart';

/// Nhận diện doanh nghiệp (tên, logo, màu) — nạp runtime từ `<server>/brand.json`, giống
/// bản web. Mỗi DN một VPS nên đổi server là đổi luôn giao diện.
class Brand {
  const Brand({required this.name, required this.tagline, required this.color, this.logoUrl});
  final String name;
  final String tagline;
  final Color color;
  final String? logoUrl;

  static const fallback = Brand(name: 'QLDA', tagline: '', color: Color(0xFF2F6B3A));

  factory Brand.fromJson(Map<String, dynamic> j, String base) {
    final colors = (j['colors'] as Map?) ?? const {};
    final logo = j['logo'] as String?;
    return Brand(
      name: (j['name'] as String?) ?? fallback.name,
      tagline: (j['tagline'] as String?) ?? '',
      color: _parseHex(colors['brand'] as String?) ?? fallback.color,
      logoUrl: logo == null ? null : (logo.startsWith('http') ? logo : '$base$logo'),
    );
  }

  static Color? _parseHex(String? hex) {
    if (hex == null) return null;
    final h = hex.replaceFirst('#', '');
    final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
    return v == null ? null : Color(v);
  }
}

final brandProvider = FutureProvider<Brand>((ref) async {
  final base = ref.watch(serverConfigProvider);
  if (base == null) return Brand.fallback;
  try {
    final res = await Dio(BaseOptions(connectTimeout: const Duration(seconds: 10))).get<Map<String, dynamic>>('$base/brand.json');
    return Brand.fromJson(res.data ?? const {}, base);
  } catch (_) {
    return Brand.fallback;
  }
});

ThemeData buildTheme(Brand brand) {
  final scheme = ColorScheme.fromSeed(seedColor: brand.color, primary: brand.color);
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    appBarTheme: AppBarTheme(backgroundColor: brand.color, foregroundColor: Colors.white),
    inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
  );
}
