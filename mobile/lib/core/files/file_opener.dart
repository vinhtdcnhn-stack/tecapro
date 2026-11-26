import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../ui/async_view.dart';
import '../ui/auth_image.dart';

/// Tải tệp từ server (kèm Bearer — `/uploads` và `/api/files/:id/view` đều sau requireAuth)
/// vào thư mục cache của app rồi mở bằng ứng dụng mặc định của máy (PDF, Word, ảnh…).
/// Thư mục cache không cần quyền bộ nhớ và hệ điều hành tự dọn khi thiếu chỗ.
Future<void> openServerFile(BuildContext context, WidgetRef ref, String path, String name) async {
  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(SnackBar(content: Text('Đang tải $name…'), duration: const Duration(seconds: 30)));
  try {
    final dir = await getTemporaryDirectory();
    final safe = name.replaceAll(RegExp(r'[\/:*?"<>|]'), '_');
    final file = File('${dir.path}/dl/${DateTime.now().millisecondsSinceEpoch}_$safe');
    await file.parent.create(recursive: true);
    // Dio có baseUrl `<server>/api`; URL tuyệt đối bỏ qua baseUrl nhưng vẫn qua interceptor gắn Bearer.
    await ref.read(dioProvider).download(fileUrl(ref, path), file.path);
    messenger.hideCurrentSnackBar();
    final r = await OpenFilex.open(file.path);
    if (r.type != ResultType.done) {
      messenger.showSnackBar(SnackBar(content: Text('Không có ứng dụng mở được tệp này (${r.message}).')));
    }
  } on Exception catch (e) {
    messenger.hideCurrentSnackBar();
    if (context.mounted) showApiError(context, e is ApiException ? e : ApiException('Không tải được tệp: $e'));
  }
}
