import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/auth_image.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'adm_data.dart';
import 'adm_paged.dart';

const fbCategories = <(String, String)>[
  ('feature', 'Đề xuất tính năng'),
  ('ui', 'Giao diện'),
  ('performance', 'Hiệu năng'),
  ('bug', 'Báo lỗi'),
  ('other', 'Khác'),
];

const fbStatuses = <(String, String, Color, Color)>[
  ('open', 'Mới', Color(0xFFEFF6FF), Color(0xFF2563EB)),
  ('in_progress', 'Đang xử lý', Color(0xFFFFFBEB), Color(0xFFB45309)),
  ('done', 'Đã xong', Color(0xFFF0FDF4), Color(0xFF15803D)),
  ('rejected', 'Không tiếp nhận', Color(0xFFFEF2F2), Color(0xFFB91C1C)),
];

String fbCategoryLabel(Object? c) => fbCategories.where((e) => e.$1 == '$c').firstOrNull?.$2 ?? 'Khác';
(String, String, Color, Color) fbStatus(Object? s) => fbStatuses.where((e) => e.$1 == '$s').firstOrNull ?? fbStatuses.first;

/// Góp ý cải thiện phần mềm (bản app của `FeedbackPanel`): mọi người gửi góp ý + ảnh, xem
/// góp ý của mình; admin xem tất cả, đổi trạng thái / phản hồi (cần `system.feedback.manage`).
class AdmFeedbackView extends ConsumerStatefulWidget {
  const AdmFeedbackView({super.key});
  @override
  ConsumerState<AdmFeedbackView> createState() => _State();
}

class _State extends AdmPagedState<AdmFeedbackView> {
  String _filter = 'open'; // mặc định chỉ xem góp ý "Mới" như web

  @override
  (String, Map<String, dynamic>) request(int p) => ('/feedback', {if (_filter.isNotEmpty) 'status': _filter});

  Future<void> _update(Json it, Map<String, dynamic> body) async {
    try {
      await api.put<dynamic>('/feedback/${it['id']}', data: body);
      final st = body['status'];
      setState(() {
        if (st != null && _filter.isNotEmpty && st != _filter) {
          items = [...items]..remove(it);
          total = (total - 1).clamp(0, 1 << 30);
        } else {
          it.addAll(body);
        }
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _delete(Json it) async {
    if (!await confirm(context, 'Xóa góp ý này?', ok: 'Xóa', danger: true)) return;
    try {
      await api.delete<dynamic>('/feedback/${it['id']}');
      setState(() {
        items = [...items]..remove(it);
        total = (total - 1).clamp(0, 1 << 30);
      });
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _note(Json it) async {
    final ctl = TextEditingController(text: '${it['admin_note'] ?? ''}');
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Phản hồi cho người góp ý'),
        content: TextField(controller: ctl, autofocus: true, minLines: 2, maxLines: 6),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: const Text('Lưu')),
        ],
      ),
    );
    if (v != null) await _update(it, {'admin_note': v});
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authControllerProvider).user;
    final isAdmin = me?.isAdmin ?? false;
    final canManage = me?.has('system.feedback.manage') ?? false;
    return RefreshIndicator(
      onRefresh: () => load(1),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 88),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _Composer(onSent: () => load(1)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('${isAdmin ? 'Tất cả góp ý' : 'Góp ý của tôi'} ($total)', style: Theme.of(context).textTheme.titleMedium),
              SizedBox(
                width: 200,
                child: DropdownButtonFormField<String>(
                  initialValue: _filter,
                  isDense: true,
                  decoration: const InputDecoration(labelText: 'Lọc trạng thái', isDense: true),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('Tất cả')),
                    for (final s in fbStatuses) DropdownMenuItem(value: s.$1, child: Text(s.$2)),
                  ],
                  onChanged: (v) {
                    _filter = v ?? '';
                    load(1);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (error != null && items.isEmpty) ErrorView(error: error!, onRetry: () => load(1)),
          if (loading && items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (!loading && error == null && items.isEmpty) const EmptyView(message: 'Chưa có góp ý nào.'),
          for (final it in items)
            _FeedbackCard(
              item: it,
              isAdmin: isAdmin,
              canManage: canManage,
              canDelete: isAdmin || '${it['user_id']}' == '${me?.id}',
              onStatus: (s) => _update(it, {'status': s}),
              onNote: () => _note(it),
              onDelete: () => _delete(it),
            ),
          footer,
        ],
      ),
    );
  }
}

/// Khung gửi góp ý: loại + nội dung + ảnh đính kèm (chọn từ máy, xem trước, bỏ được).
class _Composer extends ConsumerStatefulWidget {
  const _Composer({required this.onSent});
  final VoidCallback onSent;
  @override
  ConsumerState<_Composer> createState() => _ComposerState();
}

class _ComposerState extends ConsumerState<_Composer> {
  final _ctl = TextEditingController();
  String _cat = 'feature';
  final _imgs = <(String, Uint8List)>[];
  bool _busy = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final r = await FilePicker.pickFiles(type: FileType.image);
    for (final f in r) {
      final b = await f.readAsBytes();
      if (mounted) setState(() => _imgs.add((f.name, b)));
    }
  }

  Future<void> _send() async {
    final text = _ctl.text.trim();
    if (text.isEmpty) return showOk(context, 'Vui lòng nhập nội dung góp ý.');
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      final fb = Map<String, dynamic>.from(await api.post<Map>('/feedback', data: {'content': text, 'category': _cat}));
      for (final (name, bytes) in _imgs) {
        await api.upload<dynamic>(
          '/feedback/${fb['id']}/images',
          files: {
            'image': [(name, bytes)],
          },
        );
      }
      _ctl.clear();
      setState(() {
        _imgs.clear();
        _cat = 'feature';
      });
      if (mounted) showOk(context, 'Đã gửi góp ý. Cảm ơn bạn!');
      widget.onSent();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Gửi góp ý cải thiện phần mềm', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final (v, l) in fbCategories) ChoiceChip(label: Text(l), selected: _cat == v, onSelected: (_) => setState(() => _cat = v)),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _ctl,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(hintText: 'Nhập nội dung góp ý của bạn…', border: OutlineInputBorder()),
            ),
            if (_imgs.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, (_, b)) in _imgs.indexed)
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(6),
                          child: Image.memory(b, width: 80, height: 80, fit: BoxFit.cover),
                        ),
                        Positioned(
                          top: -10,
                          right: -10,
                          child: IconButton.filled(
                            iconSize: 14,
                            visualDensity: VisualDensity.compact,
                            style: IconButton.styleFrom(backgroundColor: Colors.red),
                            onPressed: () => setState(() => _imgs.removeAt(i)),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                FilledButton.icon(
                  onPressed: _busy ? null : _send,
                  icon: const Icon(Icons.send, size: 18),
                  label: Text(_busy ? 'Đang gửi…' : 'Gửi góp ý'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(onPressed: _busy ? null : _pick, icon: const Icon(Icons.image_outlined, size: 18), label: const Text('Chọn ảnh')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackCard extends StatelessWidget {
  const _FeedbackCard({
    required this.item,
    required this.isAdmin,
    required this.canManage,
    required this.canDelete,
    required this.onStatus,
    required this.onNote,
    required this.onDelete,
  });
  final Json item;
  final bool isAdmin, canManage, canDelete;
  final ValueChanged<String> onStatus;
  final VoidCallback onNote, onDelete;

  @override
  Widget build(BuildContext context) {
    final st = fbStatus(item['status']);
    final note = '${item['admin_note'] ?? ''}';
    final who = '${item['user_name'] ?? item['user_email'] ?? '#${item['user_id']}'}';
    final imgs = [for (final e in item['images'] as List? ?? const []) Map<String, dynamic>.from(e as Map)];
    return CopyMenu(
      title: 'Góp ý',
      text: () => [
        'Góp ý (${fbCategoryLabel(item['category'])}) — ${st.$2}',
        if (isAdmin) 'Người gửi: $who',
        'Thời gian: ${fmtDateTime(item['created_at'])}',
        '${item['content'] ?? ''}',
        if (note.isNotEmpty) 'Phản hồi: $note',
      ].join('\n'),
      child: Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        CinPill(st.$2, (st.$3, st.$4)),
                        Text(fbCategoryLabel(item['category']), style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (isAdmin) Text('· $who', style: const TextStyle(color: Colors.grey)),
                        Text('· ${fmtDateTime(item['created_at'])}', style: const TextStyle(color: Colors.grey, fontSize: 12)),
                      ],
                    ),
                  ),
                  if (canManage)
                    PopupMenuButton<String>(
                      tooltip: 'Đổi trạng thái',
                      icon: const Icon(Icons.swap_horiz),
                      onSelected: onStatus,
                      itemBuilder: (_) => [for (final s in fbStatuses) CheckedPopupMenuItem(value: s.$1, checked: s.$1 == st.$1, child: Text(s.$2))],
                    ),
                  if (canDelete)
                    IconButton(
                      tooltip: 'Xóa',
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline, color: Colors.red),
                    ),
                ],
              ),
              Padding(padding: const EdgeInsets.only(top: 6, right: 8), child: Text('${item['content'] ?? ''}')),
              if (imgs.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Wrap(spacing: 8, runSpacing: 8, children: [for (final im in imgs) AuthImage('${im['file_path']}')]),
                ),
              if (note.isNotEmpty || canManage) ...[
                const Divider(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: 'Phản hồi: ',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                            TextSpan(
                              text: note.isEmpty ? '(chưa có)' : note,
                              style: note.isEmpty ? const TextStyle(color: Colors.grey) : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (canManage) TextButton(onPressed: onNote, child: Text(note.isEmpty ? 'Thêm phản hồi' : 'Sửa')),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
