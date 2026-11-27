import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../help/help_panel.dart' show HelpButton;

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/data/common_providers.dart';
import '../../core/files/file_opener.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import '../deptwork/dw_actions.dart' show dwPromptText;
import 'ap_data.dart';
import 'ap_form.dart';

/// Mở trang chi tiết đơn (push trên root navigator — tránh 2 AppBar trong shell).
Future<void> openApprovalRequest(BuildContext context, Object id) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => ApRequestDetailPage(id: '$id')));

/// Chi tiết đơn (bản app của `RequestDetail`): dữ liệu, quy trình duyệt, người theo dõi, tệp;
/// Duyệt/Từ chối khi tới lượt tôi; người gửi gửi/sửa/xóa nháp hoặc hủy đơn chờ; quản trị xóa/khôi phục.
class ApRequestDetailPage extends ConsumerWidget {
  const ApRequestDetailPage({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(apRequestProvider(id));
    final uid = ref.watch(userIdProvider);
    final admin = canManageApprovals(ref.watch(authControllerProvider).user);
    final r = async.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(r == null ? 'Chi tiết đơn' : '${r['title'] ?? ''}'),
        actions: [
          const HelpButton(pageId: 'approvals'),
          if (r != null) _Menu(r: r, admin: admin),
        ],
      ),
      body: AsyncView<Json>(
        value: async,
        onRetry: () => ref.invalidate(apRequestProvider(id)),
        data: (r) => RefreshIndicator(
          onRefresh: () async => ref.invalidate(apRequestProvider(id)),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              _Head(r: r),
              if (r['deleted_at'] != null) _DeletedBanner(r: r),
              _Fields(r: r),
              _Steps(r: r),
              _Followers(r: r),
              _Attachments(r: r, canAttach: apCanAttach(r, uid)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: r == null ? null : _ActionBar(r: r, uid: uid),
    );
  }
}

class _Head extends StatelessWidget {
  const _Head({required this.r});
  final Json r;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(apFormLabel(r), style: const TextStyle(fontWeight: FontWeight.w600)),
        CinPill(apStatusLabels[r['status']] ?? '${r['status']}', apStatusColor(r['status'])),
        if (r['deleted_at'] != null) CinPill('Đã xóa', apStatusColor('rejected')),
        if (r['status'] == 'pending' && '${r['current_step_name'] ?? ''}'.isNotEmpty) Text('Đang ở bước: ${r['current_step_name']}'),
        Text(
          'Người gửi: ${r['requester_name'] ?? ''} · ${fmtDateTime(r['submitted_at'] ?? r['created_at'])}',
          style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
      ],
    ),
  );
}

class _DeletedBanner extends StatelessWidget {
  const _DeletedBanner({required this.r});
  final Json r;

  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFFFEE2E2),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        'Đề xuất đã bị xóa bởi ${r['deleted_by_name'] ?? 'quản trị'} · ${fmtDateTime(r['deleted_at'])}'
        '${'${r['deleted_reason'] ?? ''}'.isEmpty ? '' : '\nLý do: ${r['deleted_reason']}'}',
        style: const TextStyle(color: Color(0xFF991B1B)),
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        ...children,
      ],
    ),
  );
}

class _Fields extends ConsumerWidget {
  const _Fields({required this.r});
  final Json r;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = {for (final u in ref.watch(usersProvider).value ?? const <Json>[]) '${u['id']}': u};
    final fields = [for (final f in (r['fields'] as List? ?? const [])) Map<String, dynamic>.from(f as Map)];
    if (fields.isEmpty) return const SizedBox.shrink();
    final data = r['form_data'] is Map ? r['form_data'] as Map : const {};
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return _Section('Nội dung đơn', [
      for (final f in fields)
        if (f['field_type'] == 'table')
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${f['label']}', style: muted),
                _TableValue(columns: apTableColumns(f), rows: data[f['field_key']]),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 130, child: Text('${f['label']}', style: muted)),
                Expanded(
                  child: SelectableText(
                    f['field_type'] == 'user' && users.containsKey('${data[f['field_key']]}')
                        ? userLabel(users['${data[f['field_key']]}'])
                        : apFieldValue(f, data[f['field_key']]),
                  ),
                ),
              ],
            ),
          ),
    ]);
  }
}

class _TableValue extends StatelessWidget {
  const _TableValue({required this.columns, required this.rows});
  final List<Json> columns;
  final Object? rows;

  @override
  Widget build(BuildContext context) {
    final list = rows is List ? [for (final e in rows as List) Map<String, dynamic>.from(e as Map)] : <Json>[];
    if (columns.isEmpty) return const Text('—');
    if (list.isEmpty) return const Text('Không có dòng nào.');
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: DataTable(
        headingRowHeight: 36,
        dataRowMinHeight: 32,
        dataRowMaxHeight: 56,
        columns: [
          for (final c in columns)
            DataColumn(
              label: Text('${c['label']}${c['type'] == 'money' ? ' (${c['currency'] ?? 'VND'})' : ''}'),
              numeric: c['type'] == 'money' || c['type'] == 'number',
            ),
        ],
        rows: [
          for (final row in list) DataRow(cells: [for (final c in columns) DataCell(Text(apCellValue(c, row['${c['key']}'])))]),
        ],
      ),
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps({required this.r});
  final Json r;

  @override
  Widget build(BuildContext context) {
    final steps = [for (final s in (r['steps'] as List? ?? const [])) Map<String, dynamic>.from(s as Map)];
    final cs = Theme.of(context).colorScheme;
    return _Section('Quy trình duyệt', [
      if (steps.isEmpty) const Text('Chưa gửi duyệt.'),
      for (final s in steps)
        Card(
          shape: '${s['step_order']}' == '${r['current_step']}' && r['status'] == 'pending'
              ? RoundedRectangleBorder(
                  side: BorderSide(color: cs.primary, width: 1.5),
                  borderRadius: BorderRadius.circular(12),
                )
              : null,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text('${s['step_order']}. ${s['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    CinPill(apDecisionLabels[s['status']] ?? '${s['status']}', apStatusColor(s['status'])),
                  ],
                ),
                for (final a in (s['approvers'] as List? ?? const []))
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Builder(
                      builder: (_) {
                        final m = a as Map;
                        return Wrap(
                          spacing: 6,
                          runSpacing: 2,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text('${m['approver_name'] ?? ''}'),
                            CinPill(apDecisionLabels[m['decision']] ?? '${m['decision']}', apStatusColor(m['decision'])),
                            if (m['decided_at'] != null)
                              Text(fmtDateTime(m['decided_at']), style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                            if ('${m['comment'] ?? ''}'.isNotEmpty)
                              Text(
                                '“${m['comment']}”',
                                style: TextStyle(fontStyle: FontStyle.italic, color: cs.onSurfaceVariant),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
    ]);
  }
}

class _Followers extends StatelessWidget {
  const _Followers({required this.r});
  final Json r;

  @override
  Widget build(BuildContext context) {
    final list = r['followers'] as List? ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();
    return _Section('Người theo dõi', [
      Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [for (final f in list) Chip(label: Text('${(f as Map)['full_name']}'), visualDensity: VisualDensity.compact)],
      ),
    ]);
  }
}

class _Attachments extends ConsumerWidget {
  const _Attachments({required this.r, required this.canAttach});
  final Json r;
  final bool canAttach;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = [for (final a in (r['attachments'] as List? ?? const [])) Map<String, dynamic>.from(a as Map)];
    return _Section('Tệp đính kèm', [
      if (list.isEmpty) const Text('Chưa có tệp.'),
      for (final a in list)
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.insert_drive_file_outlined),
          title: Text('${a['file_name'] ?? ''}'),
          subtitle: Text(fmtFileSize(a['file_size'])),
          onTap: () => openServerFile(context, ref, '${a['file_path']}', '${a['file_name']}'),
          trailing: canAttach
              ? IconButton(
                  tooltip: 'Xóa',
                  icon: const Icon(Icons.close),
                  onPressed: () async {
                    if (!await confirm(context, 'Xóa tệp này?', ok: 'Xóa', danger: true) || !context.mounted) return;
                    await _run(context, ref, r, (api) => api.delete<dynamic>('/approvals/request-attachments/${a['id']}'));
                  },
                )
              : null,
        ),
      if (canAttach)
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            icon: const Icon(Icons.attach_file),
            label: const Text('Thêm tệp'),
            onPressed: () async {
              final picked = await FilePicker.pickFiles();
              if (picked.isEmpty || !context.mounted) return;
              await _run(context, ref, r, (api) async {
                for (final f in picked) {
                  await api.upload<dynamic>(
                    '/approvals/requests/${r['id']}/attachments',
                    files: {
                      'file': [(f.name, await f.readAsBytes())],
                    },
                  );
                }
              });
            },
          ),
        ),
    ]);
  }
}

String fmtFileSize(Object? v) {
  final n = num.tryParse('${v ?? ''}');
  if (n == null) return '';
  if (n < 1024) return '$n B';
  if (n < 1048576) return '${(n / 1024).toStringAsFixed(0)} KB';
  return '${(n / 1048576).toStringAsFixed(1)} MB';
}

/// Chạy 1 thao tác ghi trên đơn; lỗi → snackbar; xong làm mới danh sách + chi tiết.
Future<bool> _run(BuildContext context, WidgetRef ref, Json r, Future<void> Function(Api api) fn) async {
  try {
    await fn(ref.read(apiProvider));
    apInvalidate(ref, r['id']);
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}

/// Thanh thao tác dưới đáy theo vai trò: người duyệt (Duyệt/Từ chối), người gửi (Gửi/Sửa/Xóa
/// nháp, Hủy đơn chờ duyệt).
class _ActionBar extends ConsumerWidget {
  const _ActionBar({required this.r, required this.uid});
  final Json r;
  final int? uid;

  Future<void> _decide(BuildContext context, WidgetRef ref, bool approve) async {
    final comment = await dwPromptText(
      context,
      title: approve ? 'Duyệt đơn' : 'Từ chối đơn',
      label: approve ? 'Ý kiến (tùy chọn)' : 'Lý do từ chối',
      ok: approve ? 'Duyệt' : 'Từ chối',
    );
    if (comment == null || !context.mounted) return;
    if (!approve && comment.isEmpty && !await confirm(context, 'Từ chối không kèm lý do?', ok: 'Từ chối', danger: true)) return;
    if (!context.mounted) return;
    final ok = await _run(
      context,
      ref,
      r,
      (api) =>
          api.post<dynamic>('/approvals/requests/${r['id']}/${approve ? 'approve' : 'reject'}', data: {'comment': comment.isEmpty ? null : comment}),
    );
    if (ok && context.mounted) showOk(context, approve ? 'Đã duyệt' : 'Đã từ chối');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mine = apIsMine(r, uid) && r['deleted_at'] == null;
    final buttons = <Widget>[
      if (apCanDecide(r, uid)) ...[
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
          onPressed: () => _decide(context, ref, false),
          child: const Text('Từ chối'),
        ),
        FilledButton(onPressed: () => _decide(context, ref, true), child: const Text('Duyệt')),
      ],
      if (mine && r['status'] == 'draft') ...[
        TextButton(
          onPressed: () async {
            if (!await confirm(context, 'Xóa đơn nháp này?', ok: 'Xóa', danger: true) || !context.mounted) return;
            if (await _run(context, ref, r, (api) => api.delete<dynamic>('/approvals/requests/${r['id']}')) && context.mounted) {
              Navigator.of(context).pop();
            }
          },
          child: Text('Xóa', style: TextStyle(color: Colors.red.shade700)),
        ),
        OutlinedButton(
          onPressed: () => openApprovalForm(context, existing: r),
          child: const Text('Sửa'),
        ),
        // Gửi qua form: bước "người gửi tự chọn" cần chọn người duyệt trước khi gửi.
        FilledButton(
          onPressed: () => openApprovalForm(context, existing: r),
          child: const Text('Gửi duyệt'),
        ),
      ],
      if (mine && r['status'] == 'pending')
        OutlinedButton(
          style: OutlinedButton.styleFrom(foregroundColor: Colors.red.shade700),
          onPressed: () async {
            if (!await confirm(context, 'Bạn chắc chắn muốn hủy đơn này?', ok: 'Hủy đơn', danger: true) || !context.mounted) return;
            await _run(context, ref, r, (api) => api.post<dynamic>('/approvals/requests/${r['id']}/cancel'));
          },
          child: const Text('Hủy đơn'),
        ),
    ];
    if (buttons.isEmpty) return const SizedBox.shrink();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 8, children: buttons),
      ),
    );
  }
}

class _Menu extends ConsumerWidget {
  const _Menu({required this.r, required this.admin});
  final Json r;
  final bool admin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deleted = r['deleted_at'] != null;
    return PopupMenuButton<String>(
      onSelected: (v) async {
        switch (v) {
          case 'copy':
            showCopyMenu(context, ref, title: '${r['title'] ?? ''}', text: apCopyText(r), link: absLink(ref, '$apBase/my?req=${r['id']}'));
          case 'delete':
            final reason = await dwPromptText(context, title: 'Xóa đề xuất', label: 'Lý do xóa', ok: 'Xóa', required: true);
            if (reason == null || !context.mounted) return;
            await _run(context, ref, r, (api) => api.post<dynamic>('/approvals/requests/${r['id']}/admin-delete', data: {'reason': reason}));
          case 'restore':
            if (!await confirm(context, 'Khôi phục đề xuất này?', ok: 'Khôi phục') || !context.mounted) return;
            await _run(context, ref, r, (api) => api.post<dynamic>('/approvals/requests/${r['id']}/restore'));
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'copy', child: Text('Sao chép thông tin')),
        if (admin && !deleted) const PopupMenuItem(value: 'delete', child: Text('Xóa đề xuất (quản trị)')),
        if (admin && deleted) const PopupMenuItem(value: 'restore', child: Text('Khôi phục')),
      ],
    );
  }
}
