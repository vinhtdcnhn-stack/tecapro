import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';
import '../files/file_opener.dart';
import '../format/formatters.dart';
import 'async_view.dart';
import 'auth_image.dart';

/// Loại mục dòng thời gian — dùng chung cho việc phòng, việc HĐ, đầu việc đấu thầu.
const entryTypes = <String, String>{'report': 'Báo cáo', 'directive': 'Chỉ đạo', 'decision': 'Quyết định', 'discussion': 'Trao đổi'};

Color entryColor(String type) => switch (type) {
  'report' => const Color(0xFF2563EB),
  'directive' => const Color(0xFFDC2626),
  'decision' => const Color(0xFF7C3AED),
  _ => const Color(0xFF6B7280),
};

/// Id có thể về dạng số hoặc CHUỖI (cột bigint, vd việc phòng) — đọc được cả hai.
int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

class TimelineFile {
  const TimelineFile({required this.id, required this.name, required this.path, this.mime});
  final int id;
  final String name;
  final String path;
  final String? mime;
  bool get isImage => (mime ?? '').startsWith('image/') || RegExp(r'\.(png|jpe?g|gif|webp)$', caseSensitive: false).hasMatch(name);

  factory TimelineFile.fromJson(Map<String, dynamic> j) =>
      TimelineFile(id: _int(j['id']) ?? 0, name: '${j['file_name'] ?? 'tệp'}', path: '${j['file_path'] ?? ''}', mime: j['mime_type'] as String?);
}

/// Một mục dòng thời gian (khớp `{id, entry_type, content, author_id, author_name, created_at, images}`).
class TimelineEntry {
  const TimelineEntry({
    required this.id,
    required this.type,
    required this.content,
    required this.authorId,
    required this.authorName,
    required this.createdAt,
    this.files = const [],
  });
  final int id;
  final String type;
  final String content;
  final int? authorId;
  final String authorName;
  final DateTime createdAt;
  final List<TimelineFile> files;

  factory TimelineEntry.fromJson(Map<String, dynamic> j) => TimelineEntry(
    id: _int(j['id']) ?? 0,
    type: '${j['entry_type'] ?? 'discussion'}',
    content: '${j['content'] ?? ''}',
    authorId: _int(j['author_id']),
    authorName: '${j['author_name'] ?? ''}',
    createdAt: DateTime.tryParse('${j['created_at']}')?.toLocal() ?? DateTime.now(),
    files: [for (final f in (j['images'] ?? j['files'] ?? const []) as List) TimelineFile.fromJson(f as Map<String, dynamic>)],
  );

  /// Luật xóa chung (server/utils/entryDelete.js): tác giả trong 3 phút đầu, sau đó chỉ admin.
  bool canDelete(int? userId, bool isAdmin) =>
      isAdmin || (authorId != null && authorId == userId && DateTime.now().difference(createdAt) < const Duration(minutes: 3));
}

/// Dòng thời gian trao đổi: danh sách mục (mới nhất lên đầu khi [newestFirst]) + ô soạn.
/// Gọi API là việc của màn sở hữu qua [onPost] / [onDelete]; [allowedTypes] = loại người
/// dùng được đăng (server quyết định, vd chỉ quản lý mới được "Chỉ đạo").
class TimelineView extends ConsumerWidget {
  const TimelineView({
    super.key,
    required this.entries,
    this.onPost,
    this.onDelete,
    this.allowedTypes = const ['report', 'discussion'],
    this.newestFirst = true,
  });

  final List<TimelineEntry> entries;
  final Future<void> Function(String type, String content, List<PlatformFile> files)? onPost;
  final Future<void> Function(TimelineEntry e)? onDelete;
  final List<String> allowedTypes;
  final bool newestFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final list = newestFirst ? entries.reversed.toList() : entries;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onPost != null && allowedTypes.isNotEmpty) _Composer(types: allowedTypes, onPost: onPost!),
        if (list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(16),
            child: EmptyView(message: 'Chưa có trao đổi'),
          ),
        for (final e in list)
          _EntryTile(entry: e, onDelete: onDelete != null && e.canDelete(user?.id, user?.isAdmin ?? false) ? () => onDelete!(e) : null),
      ],
    );
  }
}

class _EntryTile extends ConsumerWidget {
  const _EntryTile({required this.entry, this.onDelete});
  final TimelineEntry entry;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = entryColor(entry.type);
    final muted = Theme.of(context).colorScheme.outline;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: c, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
                child: Text(
                  entryTypes[entry.type] ?? entry.type,
                  style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.authorName,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(fmtDateTime(entry.createdAt), style: TextStyle(color: muted, fontSize: 12)),
              if (onDelete != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.delete_outline, size: 18),
                  tooltip: 'Xóa',
                  onPressed: () async {
                    if (await confirm(context, 'Xóa mục này?', ok: 'Xóa', danger: true)) onDelete!();
                  },
                ),
            ],
          ),
          if (entry.content.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: SelectableText(entry.content)),
          if (entry.files.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final f in entry.files)
                    f.isImage
                        ? AuthImage(f.path, size: 72)
                        : ActionChip(
                            avatar: const Icon(Icons.attach_file, size: 16),
                            label: Text(f.name, overflow: TextOverflow.ellipsis),
                            onPressed: () => openServerFile(context, ref, f.path, f.name),
                          ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Composer extends StatefulWidget {
  const _Composer({required this.types, required this.onPost});
  final List<String> types;
  final Future<void> Function(String type, String content, List<PlatformFile> files) onPost;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  final _ctl = TextEditingController();
  late String _type = widget.types.first;
  final _files = <PlatformFile>[];
  bool _busy = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final r = await FilePicker.pickFiles();
    if (r.isNotEmpty) setState(() => _files.addAll(r));
  }

  Future<void> _send() async {
    final text = _ctl.text.trim();
    if (text.isEmpty && _files.isEmpty) return;
    setState(() => _busy = true);
    try {
      await widget.onPost(_type, text, List.of(_files));
      _ctl.clear();
      setState(_files.clear);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.types.length > 1)
              Wrap(
                spacing: 6,
                children: [
                  for (final t in widget.types)
                    ChoiceChip(label: Text(entryTypes[t] ?? t), selected: _type == t, onSelected: (_) => setState(() => _type = t)),
                ],
              ),
            TextField(
              controller: _ctl,
              minLines: 1,
              maxLines: 6,
              decoration: const InputDecoration(hintText: 'Nhập nội dung…', border: InputBorder.none),
            ),
            if (_files.isNotEmpty)
              Wrap(
                spacing: 6,
                children: [for (final f in _files) InputChip(label: Text(f.name), onDeleted: () => setState(() => _files.remove(f)))],
              ),
            Row(
              children: [
                IconButton(icon: const Icon(Icons.attach_file), tooltip: 'Đính tệp / ảnh', onPressed: _busy ? null : _pick),
                const Spacer(),
                FilledButton.icon(
                  onPressed: _busy ? null : _send,
                  icon: _busy
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send, size: 18),
                  label: const Text('Gửi'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
