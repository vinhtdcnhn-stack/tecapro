import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../ui/async_view.dart';
import 'documents_data.dart';

/// Chế độ curate bản gửi review của 1 đầu việc Đấu thầu (bản app của `useReviewCuration`):
/// đánh dấu LOẠI tệp/thư mục (không xóa bản gốc), tải tệp THAY THẾ, gỡ tệp thay thế.
/// Server bỏ qua khóa "Hoàn thành" cho các thao tác này (guard isItemReviewCurator).
class DocReview {
  const DocReview(this.itemId);
  final String itemId;
}

Widget _tag(String text, Color bg, Color fg) => Container(
  margin: const EdgeInsets.only(right: 4, top: 2),
  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
  child: Text(
    text,
    style: TextStyle(fontSize: 11, color: fg, fontWeight: FontWeight.w600),
  ),
);

/// Nhãn trạng thái review của tệp — hiện ở mọi chế độ (giống bảng tệp web).
List<Widget> reviewFileTags(Map<String, dynamic> f) => [
  if (f['replaces_file_id'] != null) _tag('thay thế: ${f['replaces_file_name'] ?? ''}', const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  if (f['review_excluded'] == true) _tag('đã loại', const Color(0xFFF1F5F9), const Color(0xFF64748B)),
  if (f['is_replaced'] == true) _tag('đã thay thế', const Color(0xFFF1F5F9), const Color(0xFF64748B)),
];

Widget? reviewFolderTag(DocFolder f) => f.raw['review_excluded'] == true ? _tag('đã loại', const Color(0xFFF1F5F9), const Color(0xFF64748B)) : null;

/// Mục menu ⋮ thêm cho 1 tệp ở chế độ curate.
List<PopupMenuEntry<String>> reviewFileMenu(Map<String, dynamic> f) => f['replaces_file_id'] != null
    ? const [PopupMenuItem(value: 'rv-unreplace', child: Text('Gỡ thay thế'))]
    : [
        PopupMenuItem(value: 'rv-exclude', child: Text(f['review_excluded'] == true ? 'Khôi phục vào bản review' : 'Loại khỏi bản review')),
        const PopupMenuItem(value: 'rv-replace', child: Text('Thay thế bằng bản đã sửa…')),
      ];

/// Thực hiện 1 thao tác curate trên tệp; trả true nếu đã đổi dữ liệu (cần tải lại).
Future<bool> runReviewFileAction(BuildContext context, WidgetRef ref, DocReview review, Map<String, dynamic> f, String action) async {
  final api = ref.read(apiProvider);
  try {
    switch (action) {
      case 'rv-exclude':
        await api.put<dynamic>('/tender/checklist/file/${f['id']}/review-exclude', data: {'excluded': f['review_excluded'] != true});
        return true;
      case 'rv-unreplace':
        final ok = await confirm(context, 'Gỡ tệp thay thế "${f['file_name']}"? Bản gốc sẽ hiện lại trong tập review.', ok: 'Gỡ', danger: true);
        if (!ok) return false;
        await api.delete<dynamic>('/tender/checklist/file/${f['id']}/replacement');
        return true;
      case 'rv-replace':
        final picked = await FilePicker.pickFiles();
        if (picked.isEmpty) return false;
        final file = picked.first;
        await api.upload<dynamic>(
          '/tender/checklist/${review.itemId}/review/replacement',
          files: {
            'file': [(file.name, await file.readAsBytes())],
          },
          fields: {'replacesFileId': '${f['id']}', 'folderId': '${f['folder_id'] ?? 'root'}'},
        );
        return true;
    }
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
  return false;
}

/// Loại / khôi phục cả thư mục khỏi bản review.
Future<bool> toggleFolderReview(BuildContext context, WidgetRef ref, DocFolder f) async {
  try {
    await ref.read(apiProvider).put<dynamic>('/tender/checklist/folder/${f.id}/review-exclude', data: {'excluded': f.raw['review_excluded'] != true});
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}
