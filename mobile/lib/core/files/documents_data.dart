import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../data/common_providers.dart';

/// Một thư mục tài liệu (cây từ `GET /<resource>/folders`, có `children`).
class DocFolder {
  DocFolder(this.raw) : children = [for (final c in (raw['children'] as List? ?? const [])) DocFolder(Map<String, dynamic>.from(c as Map))];
  final Map<String, dynamic> raw;
  final List<DocFolder> children;

  String get id => '${raw['id']}';
  String get name => '${raw['folder_name'] ?? ''}';
}

/// Đường dẫn từ gốc tới thư mục [id] (null nếu không thấy) — bản app của `getFolderPath`.
List<DocFolder>? folderPath(List<DocFolder> list, String id) {
  for (final f in list) {
    if (f.id == id) return [f];
    final sub = folderPath(f.children, id);
    if (sub != null) return [f, ...sub];
  }
  return null;
}

/// Cây thư mục phẳng theo thứ tự hiển thị kèm cấp (để chọn thư mục cha / vẽ cây).
List<(DocFolder, int)> flattenFolders(List<DocFolder> list, [int level = 0]) => [
  for (final f in list) ...[(f, level), ...flattenFolders(f.children, level + 1)],
];

/// "1,6 MB" — giống `formatFileSize` web.
String fmtFileSize(Object? bytes) {
  var n = double.tryParse('${bytes ?? ''}') ?? 0;
  if (n <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB'];
  var i = 0;
  while (n >= 1024 && i < units.length - 1) {
    n /= 1024;
    i++;
  }
  final s = n.toStringAsFixed(1).replaceAll(RegExp(r'\.0$'), '').replaceAll('.', ',');
  return '$s ${units[i]}';
}

/// Biểu tượng + màu theo loại tệp.
(IconData, Color) fileIcon(String name, Object? mime) {
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  final m = '${mime ?? ''}';
  if (ext == 'pdf' || m.contains('pdf')) return (Icons.picture_as_pdf, const Color(0xFFDC2626));
  if (['xls', 'xlsx', 'csv'].contains(ext)) return (Icons.table_chart, const Color(0xFF16A34A));
  if (['doc', 'docx'].contains(ext)) return (Icons.description, const Color(0xFF2563EB));
  if (['ppt', 'pptx'].contains(ext)) return (Icons.slideshow, const Color(0xFFEA580C));
  if (m.startsWith('image/') || ['png', 'jpg', 'jpeg', 'gif', 'webp', 'heic'].contains(ext)) return (Icons.image, const Color(0xFF7C3AED));
  if (['zip', 'rar', '7z'].contains(ext)) return (Icons.folder_zip, const Color(0xFF6B7280));
  return (Icons.insert_drive_file, const Color(0xFF6B7280));
}

/// Cây thư mục của một tài nguyên: `contracts/12`, `contract-ins/5`, `tender/3/...`.
final docFoldersProvider = FutureProvider.autoDispose.family<List<DocFolder>, String>((ref, resource) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/$resource/folders');
  return [for (final e in list) DocFolder(Map<String, dynamic>.from(e as Map))];
});

/// Tệp trong một thư mục ('root' = tệp ở gốc, chỉ nơi cho phép tải vào gốc).
final docFilesProvider = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, (String, String)>((ref, key) async {
  ref.watch(userIdProvider);
  final (resource, folderId) = key;
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/$resource/files', query: {'folderId': folderId});
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});
