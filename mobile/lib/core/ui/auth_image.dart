import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../config/server_config.dart';

/// URL tuyệt đối tới tệp trên server (`file_path` dạng `/uploads/...` hoặc `/api/files/:id/view`).
String fileUrl(WidgetRef ref, String path) => path.startsWith('http') ? path : '${ref.read(serverConfigProvider) ?? ''}$path';

/// Header Bearer cho tệp (ảnh/tài liệu ở `/uploads` và `/api/files` đều sau `requireAuth`).
Map<String, String> authHeaders(WidgetRef ref) {
  final t = ref.read(authControllerProvider).token;
  return t == null ? const {} : {'Authorization': 'Bearer $t'};
}

/// Ảnh từ server có gắn token. Chạm → xem toàn màn hình (phóng to được).
class AuthImage extends ConsumerWidget {
  const AuthImage(this.path, {super.key, this.size = 96, this.fit = BoxFit.cover});
  final String path;
  final double size;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final url = fileUrl(ref, path);
    final headers = authHeaders(ref);
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
            body: InteractiveViewer(
              maxScale: 6,
              child: Center(child: Image.network(url, headers: headers)),
            ),
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(
          url,
          headers: headers,
          width: size,
          height: size,
          fit: fit,
          cacheWidth: (size * 3).round(),
          errorBuilder: (_, _, _) => SizedBox(width: size, height: size, child: const Icon(Icons.broken_image_outlined)),
        ),
      ),
    );
  }
}
