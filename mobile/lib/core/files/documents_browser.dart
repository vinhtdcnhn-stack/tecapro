import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../format/formatters.dart';
import '../ui/async_view.dart';
import '../ui/copy_menu.dart';
import '../ui/responsive.dart';
import 'doc_review.dart';
import 'documents_data.dart';
import 'file_opener.dart';

/// Trình duyệt tài liệu dùng chung (HĐ bán, HĐ nhập, gói thầu) — bản app của
/// `ContractDocumentsTab.jsx`. Điện thoại: đi vào từng thư mục (đường dẫn ở trên);
/// tablet: cây thư mục bên trái + nội dung bên phải. Chạm tệp → tải về và mở bằng ứng dụng
/// của máy; ⋮ → sao chép thông tin / xóa. [canEdit] bật tạo/đổi tên/xóa thư mục và tải lên/xóa
/// tệp (server vẫn chặn thật). Tải cả thư mục = tệp .zip giữ cấu trúc.
class DocumentsBrowser extends ConsumerStatefulWidget {
  const DocumentsBrowser({
    super.key,
    required this.resource,
    required this.canEdit,
    this.allowRootUpload = false,
    this.copyLink,
    this.copyPrefix = '',
    this.review,
  });

  /// Tiền tố API: `contracts/12`, `contract-ins/5`…
  final String resource;
  final bool canEdit;

  /// Cho tải tệp vào GỐC (Hồ sơ mời thầu). Mặc định HĐ phải chọn thư mục.
  final bool allowRootUpload;

  /// Đường dẫn 🔗 khi sao chép (vd `/qlda/12?tab=contract-documents`).
  final String? copyLink;

  /// Phần đầu đoạn sao chép (vd "HĐ 01/2024 › ").
  final String copyPrefix;

  /// Bật chế độ curate review của đầu việc Đấu thầu (loại / thay thế tệp).
  final DocReview? review;

  @override
  ConsumerState<DocumentsBrowser> createState() => _DocumentsBrowserState();
}

class _DocumentsBrowserState extends ConsumerState<DocumentsBrowser> {
  String? _folder; // null = gốc
  final _expanded = <String>{};
  final _selected = <String>{};
  bool _selecting = false;
  bool _treeInit = false;
  String? _uploading;

  String get _filesKey => _folder ?? 'root';
  bool get _canUploadHere => _folder != null || widget.allowRootUpload;

  void _open(String? id) => setState(() {
    _folder = id;
    _selected.clear();
    _selecting = false;
    if (id != null) _expanded.add(id);
  });

  void _reloadFolders() => ref.invalidate(docFoldersProvider(widget.resource));
  void _reloadFiles() => ref.invalidate(docFilesProvider((widget.resource, _filesKey)));

  Future<String?> _askName(String title, {String initial = ''}) {
    final ctl = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Tên thư mục'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('Lưu')),
        ],
      ),
    );
  }

  Future<void> _run(Future<void> Function() f) async {
    try {
      await f();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _newFolder() async {
    final name = (await _askName(_folder == null ? 'Thư mục mới (cấp gốc)' : 'Thư mục con mới'))?.trim();
    if (name == null || name.isEmpty) return;
    await _run(() async {
      await ref.read(apiProvider).post<dynamic>('/${widget.resource}/folders', data: {'folderName': name, 'parentId': _folder});
      if (_folder != null) _expanded.add(_folder!);
      _reloadFolders();
    });
  }

  Future<void> _renameFolder(DocFolder f) async {
    final name = (await _askName('Đổi tên thư mục', initial: f.name))?.trim();
    if (name == null || name.isEmpty || name == f.name) return;
    await _run(() async {
      await ref.read(apiProvider).put<dynamic>('/folders/${f.id}', data: {'folderName': name});
      _reloadFolders();
    });
  }

  Future<void> _deleteFolder(DocFolder f) async {
    if (!await confirm(context, 'Xóa thư mục "${f.name}" cùng toàn bộ thư mục con và tệp bên trong?', ok: 'Xóa', danger: true)) return;
    await _run(() async {
      await ref.read(apiProvider).delete<dynamic>('/folders/${f.id}');
      if (_folder == f.id) _folder = null;
      _reloadFolders();
    });
  }

  Future<void> _upload() async {
    if (!_canUploadHere) return showOk(context, 'Vui lòng chọn thư mục để tải tệp lên');
    final picked = await FilePicker.pickFiles();
    if (picked.isEmpty) return;
    final api = ref.read(apiProvider);
    var ok = 0;
    for (final (i, f) in picked.indexed) {
      setState(() => _uploading = '${i + 1}/${picked.length}');
      try {
        final bytes = await f.readAsBytes();
        await api.upload<dynamic>(
          '/${widget.resource}/files/upload',
          files: {
            'file': [(f.name, bytes)],
          },
          fields: {'folderId': _folder ?? 'root'},
        );
        ok++;
      } catch (e) {
        if (mounted) showApiError(context, e);
      }
    }
    if (!mounted) return;
    setState(() => _uploading = null);
    _reloadFiles();
    if (ok > 0) showOk(context, 'Đã tải lên $ok tệp');
  }

  Future<void> _deleteFiles(List<Map<String, dynamic>> files) async {
    if (files.isEmpty) return;
    final msg = files.length == 1 ? 'Xóa tệp "${files.first['file_name']}"?' : 'Xóa ${files.length} tệp đã chọn?';
    if (!await confirm(context, msg, ok: 'Xóa', danger: true)) return;
    await _run(() async {
      for (final f in files) {
        await ref.read(apiProvider).delete<dynamic>('/files/${f['id']}');
      }
      _selected.clear();
      _selecting = false;
      _reloadFiles();
    });
  }

  Future<void> _toggleFolderReview(DocFolder f) async {
    if (await toggleFolderReview(context, ref, f)) {
      _reloadFolders();
      _reloadFiles();
    }
  }

  void _openFile(Map<String, dynamic> f) => openServerFile(context, ref, '/api/files/${f['id']}/view', '${f['file_name']}');

  @override
  Widget build(BuildContext context) {
    final folders = ref.watch(docFoldersProvider(widget.resource));
    return AsyncView(
      value: folders,
      onRetry: _reloadFolders,
      data: (tree) {
        // Thư mục đang mở vừa bị xóa (ở máy khác) → về gốc.
        final path = _folder == null ? <DocFolder>[] : folderPath(tree, _folder!);
        if (path == null) {
          WidgetsBinding.instance.addPostFrameCallback((_) => _open(null));
          return const SizedBox.shrink();
        }
        final subs = path.isEmpty ? tree : path.last.children;
        final content = _content(context, path, subs);
        if (!isTablet(context)) return content;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: 280, child: _tree(context, tree)),
            const VerticalDivider(width: 1),
            Expanded(child: content),
          ],
        );
      },
    );
  }

  Widget _tree(BuildContext context, List<DocFolder> tree) {
    final rows = <Widget>[
      ListTile(dense: true, leading: const Icon(Icons.home_outlined), title: const Text('Gốc'), selected: _folder == null, onTap: () => _open(null)),
    ];
    void walk(List<DocFolder> list, int level) {
      for (final f in list) {
        final open = _expanded.contains(f.id);
        rows.add(
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.only(left: 8.0 + level * 16, right: 4),
            leading: f.children.isEmpty
                ? const SizedBox(width: 24)
                : IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(open ? Icons.expand_more : Icons.chevron_right),
                    onPressed: () => setState(() => open ? _expanded.remove(f.id) : _expanded.add(f.id)),
                  ),
            title: Row(
              children: [
                Icon(open ? Icons.folder_open : Icons.folder, size: 18, color: const Color(0xFFF59E0B)),
                const SizedBox(width: 6),
                Expanded(child: Text(f.name, overflow: TextOverflow.ellipsis)),
              ],
            ),
            selected: _folder == f.id,
            onTap: () => _open(f.id),
          ),
        );
        if (open) walk(f.children, level + 1);
      }
    }

    // Mở sẵn cấp 1 như web (một lần).
    if (!_treeInit) {
      _treeInit = true;
      _expanded.addAll(tree.map((f) => f.id));
    }
    walk(tree, 0);
    return ListView(children: rows);
  }

  Widget _content(BuildContext context, List<DocFolder> path, List<DocFolder> subs) {
    final showFiles = _folder != null || widget.allowRootUpload;
    final files = showFiles ? ref.watch(docFilesProvider((widget.resource, _filesKey))) : null;
    final fileList = files?.value ?? const <Map<String, dynamic>>[];
    final crumbs = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Row(
        children: [
          IconButton(icon: const Icon(Icons.home_outlined), tooltip: 'Gốc', onPressed: () => _open(null)),
          for (final (i, f) in path.indexed) ...[
            const Text('/'),
            TextButton(
              onPressed: i == path.length - 1 ? null : () => _open(f.id),
              child: Text(f.name, style: i == path.length - 1 ? const TextStyle(fontWeight: FontWeight.w700) : null),
            ),
          ],
        ],
      ),
    );

    final toolbar = Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 4, 4),
      child: Row(
        children: [
          if (_uploading != null)
            Expanded(child: Text('Đang tải lên $_uploading…'))
          else if (_selecting)
            Expanded(child: Text('Đã chọn ${_selected.length}'))
          else
            const Spacer(),
          if (_selecting) ...[
            if (widget.canEdit)
              IconButton(
                tooltip: 'Xóa tệp đã chọn',
                icon: const Icon(Icons.delete_outline),
                onPressed: _selected.isEmpty ? null : () => _deleteFiles(fileList.where((f) => _selected.contains('${f['id']}')).toList()),
              ),
            TextButton(onPressed: () => setState(() => _selecting = false), child: const Text('Xong')),
          ] else ...[
            if (widget.canEdit)
              FilledButton.tonalIcon(
                onPressed: _uploading == null && _canUploadHere ? _upload : null,
                icon: const Icon(Icons.upload_file),
                label: const Text('Tải lên'),
              ),
            PopupMenuButton<String>(
              onSelected: (v) => switch (v) {
                'new' => _newFolder(),
                'zip' => openServerFile(context, ref, '/api/folders/$_folder/download', '${path.last.name}.zip'),
                'select' => setState(() => _selecting = true),
                _ => null,
              },
              itemBuilder: (_) => [
                if (widget.canEdit)
                  const PopupMenuItem(
                    value: 'new',
                    child: ListTile(leading: Icon(Icons.create_new_folder_outlined), title: Text('Thư mục mới')),
                  ),
                if (_folder != null)
                  const PopupMenuItem(
                    value: 'zip',
                    child: ListTile(leading: Icon(Icons.folder_zip_outlined), title: Text('Tải cả thư mục (.zip)')),
                  ),
                if (widget.canEdit && fileList.isNotEmpty)
                  const PopupMenuItem(
                    value: 'select',
                    child: ListTile(leading: Icon(Icons.checklist), title: Text('Chọn nhiều tệp')),
                  ),
              ],
            ),
          ],
        ],
      ),
    );

    final items = <Widget>[
      crumbs,
      toolbar,
      const Divider(height: 1),
      for (final f in subs)
        ListTile(
          leading: const Icon(Icons.folder, color: Color(0xFFF59E0B)),
          title: Row(
            children: [
              Flexible(child: Text(f.name)),
              ?reviewFolderTag(f),
            ],
          ),
          subtitle: f.children.isEmpty ? null : Text('${f.children.length} thư mục con'),
          onTap: () => _open(f.id),
          trailing: widget.canEdit || widget.review != null
              ? PopupMenuButton<String>(
                  onSelected: (v) => switch (v) {
                    'rename' => _renameFolder(f),
                    'delete' => _deleteFolder(f),
                    _ => _toggleFolderReview(f),
                  },
                  itemBuilder: (_) => [
                    if (widget.canEdit) ...const [
                      PopupMenuItem(value: 'rename', child: Text('Đổi tên')),
                      PopupMenuItem(value: 'delete', child: Text('Xóa thư mục')),
                    ],
                    if (widget.review != null)
                      PopupMenuItem(
                        value: 'review',
                        child: Text(f.raw['review_excluded'] == true ? 'Khôi phục vào bản review' : 'Loại khỏi bản review'),
                      ),
                  ],
                )
              : const Icon(Icons.chevron_right),
        ),
      if (path.isNotEmpty && widget.canEdit)
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Wrap(
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Đổi tên'),
                  onPressed: () => _renameFolder(path.last),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: const Text('Xóa thư mục này'),
                  onPressed: () => _deleteFolder(path.last),
                ),
              ],
            ),
          ),
        ),
      if (files != null && files.isLoading && !files.hasValue)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(child: CircularProgressIndicator()),
        ),
      if (files != null && files.hasError) ErrorView(error: files.error!, onRetry: _reloadFiles),
      for (final f in fileList) _fileTile(context, f),
      if (subs.isEmpty && (files?.hasValue ?? true) && fileList.isEmpty)
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            _folder == null && !widget.allowRootUpload
                ? (widget.canEdit ? 'Chưa có thư mục nào. Bấm ⋮ → "Thư mục mới" để tạo.' : 'Chưa có thư mục nào.')
                : 'Thư mục trống.',
            textAlign: TextAlign.center,
          ),
        ),
    ];

    return RefreshIndicator(
      onRefresh: () async {
        _reloadFolders();
        if (showFiles) _reloadFiles();
      },
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 32), children: items),
    );
  }

  Widget _fileTile(BuildContext context, Map<String, dynamic> f) {
    final name = '${f['file_name'] ?? ''}';
    final (icon, color) = fileIcon(name, f['mime_type']);
    final id = '${f['id']}';
    final meta = [fmtFileSize(f['file_size']), fmtDateTime(f['uploaded_at']), if (f['uploaded_by_name'] != null) '${f['uploaded_by_name']}'];
    return CopyMenu(
      title: name,
      text: () => '📎 ${widget.copyPrefix}$name',
      link: widget.copyLink,
      child: ListTile(
        leading: _selecting
            ? Checkbox(value: _selected.contains(id), onChanged: (v) => setState(() => v == true ? _selected.add(id) : _selected.remove(id)))
            : Icon(icon, color: color),
        title: Text(name),
        subtitle: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ...reviewFileTags(f),
            Text(meta.join(' · '), style: const TextStyle(fontSize: 12)),
          ],
        ),
        onTap: _selecting ? () => setState(() => _selected.contains(id) ? _selected.remove(id) : _selected.add(id)) : () => _openFile(f),
        trailing: _selecting
            ? null
            : PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'open') return _openFile(f);
                  if (v == 'delete') return _deleteFiles([f]);
                  if (widget.review != null && await runReviewFileAction(context, ref, widget.review!, f, v)) _reloadFiles();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'open', child: Text('Xem')),
                  if (widget.canEdit) const PopupMenuItem(value: 'delete', child: Text('Xóa')),
                  if (widget.review != null) ...reviewFileMenu(f),
                ],
              ),
      ),
    );
  }
}
