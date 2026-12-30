import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../help/help_panel.dart' show HelpButton;

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/data/common_providers.dart';
import '../../core/files/documents_data.dart' show fmtFileSize;
import '../../core/files/file_opener.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../../core/ui/timeline.dart';
import '../contracts/tasks/task_data.dart' show taskStatusColor, taskPriorityColor, pickTaskStatus;
import '../contracts/tasks/task_logic.dart' show taskOverdue;
import 'dw_actions.dart';
import 'dw_data.dart';
import 'dw_filters.dart' show dwDurationText;
import 'dw_task_form.dart';
import 'dw_tree.dart';

/// Mở trang chi tiết việc phòng (root navigator — tránh 2 AppBar trong shell).
Future<void> openDeptTask(BuildContext context, String id) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => DeptTaskDetailPage(taskId: id)));

/// Chi tiết việc phòng (bản app của `TaskDetailDrawer`): thao tác nhận/chuyển/đẩy cấp trên,
/// chờ xác nhận hoàn thành, người nhận, tệp đính kèm, dòng thời gian trao đổi.
class DeptTaskDetailPage extends ConsumerWidget {
  const DeptTaskDetailPage({super.key, required this.taskId});
  final String taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(dwTaskProvider(taskId));
    final t = v.value;
    final manage = canManageDeptWork(ref.watch(authControllerProvider).user);
    final uid = ref.watch(userIdProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(t == null ? 'Chi tiết công việc' : '${t['title']}', maxLines: 2, style: const TextStyle(fontSize: 17)),
        actions: [
          const HelpButton(pageId: 'deptwork'),
          if (t != null) _Menu(task: t, manage: manage, uid: uid),
        ],
      ),
      body: AsyncView<Json>(
        value: v,
        onRetry: () => ref.invalidate(dwTaskProvider(taskId)),
        data: (t) => RefreshIndicator(
          onRefresh: () async => dwInvalidate(ref, taskId),
          child: _Body(task: t, manage: manage, uid: uid),
        ),
      ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.task, required this.manage, required this.uid});
  final Json task;
  final bool manage;
  final int? uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = task;
    final id = '${t['id']}';
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.outline, fontSize: 13);
    final asg = dwAssignees(t);
    final mine = asg.where((a) => '${a['assignee_id']}' == '$uid').firstOrNull;
    final rejects = toNum(t['completion_reject_count']).toInt();
    final (sb, sf) = taskStatusColor(t['status']);
    final canStatus = dwCanChangeStatus(t, uid, manage);

    Widget info(String k, Widget v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 120, child: Text(k, style: muted)),
          Expanded(child: v),
        ],
      ),
    );
    Widget section(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 6),
          ...children,
        ],
      ),
    );

    // Các việc người dùng xem được — để liệt kê việc con và biết có mở được việc cha không.
    final tasks = ref.watch(dwTasksProvider).value ?? const <Json>[];
    final kids = dwChildren(tasks, id);
    final canAddChild = dwCanAddChild(t, uid, manage);
    final parentId = '${t['parent_id'] ?? ''}';
    final canOpenParent = tasks.any((x) => '${x['id']}' == parentId);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _ActionBar(task: t, mine: mine, manage: manage),
        if (parentId.isNotEmpty)
          info(
            'Thuộc việc',
            InkWell(
              onTap: canOpenParent ? () => openDeptTask(context, parentId) : null,
              child: Text(
                dwParentPath(t),
                style: canOpenParent ? TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600) : null,
              ),
            ),
          ),
        if (!dwStatusHidden(t))
          info(
            'Trạng thái',
            Align(
              alignment: Alignment.centerLeft,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: canStatus ? () => _status(context, ref) : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: sb, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    '${t['status']}${t['completion_pending'] == true ? ' · ⏳ chờ xác nhận' : ''}${canStatus ? ' ▾' : ''}',
                    style: TextStyle(color: sf, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ),
            ),
          ),
        info('Người giao', Text('${t['created_by_name'] ?? '—'}')),
        info(
          'Ưu tiên',
          Text(
            '${t['priority'] ?? '—'}',
            style: TextStyle(color: taskPriorityColor(t['priority']), fontWeight: FontWeight.w600),
          ),
        ),
        if ('${t['task_code'] ?? ''}'.isNotEmpty) info('Mã đầu việc', SelectableText('${t['task_code']}')),
        if (t['start_date'] != null) info('Ngày bắt đầu', Text([fmtDate(t['start_date']), dwDurationText(t)].where((x) => x.isNotEmpty).join(' · '))),
        info(
          'Hạn hoàn thành',
          Text(
            '${fmtDate(t['due_date']).isEmpty ? '—' : fmtDate(t['due_date'])}${taskOverdue(t) ? '  (quá hạn)' : ''}',
            style: TextStyle(color: taskOverdue(t) ? Colors.red.shade700 : null),
          ),
        ),
        if ('${t['team_name'] ?? ''}'.isNotEmpty) info('Nhóm', Text('${t['team_name']}')),
        if (t['origin'] == 'customer')
          info('Khách hàng', SelectableText([t['customer_name'], t['customer_contact']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '))),
        if (t['escalated'] == true)
          info(
            'Đẩy cấp trên',
            Text('Đã đẩy${'${t['escalation_note'] ?? ''}'.isEmpty ? '' : ' — ${t['escalation_note']}'}', style: const TextStyle(color: Colors.red)),
          ),
        if (t['completion_pending'] == true) _AwaitPanel(task: t, canConfirm: dwCanConfirm(t, uid, manage)),
        if (t['completion_pending'] != true && rejects > 0 && '${t['completion_reject_reason'] ?? ''}'.isNotEmpty)
          Card(
            color: Colors.red.shade50,
            margin: const EdgeInsets.only(top: 12),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text('❌ Bị trả lại $rejects lần. Lý do gần nhất: ${t['completion_reject_reason']}'),
            ),
          ),
        if ('${t['description'] ?? ''}'.isNotEmpty) section('Mô tả', [SelectableText('${t['description']}')]),
        if ('${t['instructions'] ?? ''}'.isNotEmpty) section('Chỉ đạo / yêu cầu cụ thể', [SelectableText('${t['instructions']}')]),
        if (kids.isNotEmpty || canAddChild)
          section('Việc con${toNum(t['child_count']) > 0 ? ' (xong ${t['child_done_count']}/${t['child_count']})' : ''}', [
            for (final k in kids)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(dwTitle(k)),
                subtitle: Text(dwAssigneesSummary(k)),
                trailing: Text(
                  '${k['status']}${k['completion_pending'] == true ? ' ⏳' : ''}',
                  style: TextStyle(color: taskStatusColor(k['status']).$2, fontWeight: FontWeight.w600),
                ),
                onTap: () => openDeptTask(context, '${k['id']}'),
              ),
            if (canAddChild)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final saved = await openDeptTaskForm(context, ref, manage: manage, parent: t);
                    if (saved != null) ref.invalidate(dwTaskProvider(id));
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm việc con'),
                ),
              ),
          ]),
        section('Người nhận (${asg.length})', [
          if (asg.isEmpty) Text('Chưa giao cho ai.', style: muted),
          for (final a in asg)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(a['is_lead'] == true ? Icons.star : Icons.person_outline, color: a['is_lead'] == true ? Colors.amber.shade700 : null),
              title: Text('${a['assignee_name']}${a['is_lead'] == true ? ' · Nhóm trưởng' : ''}'),
              trailing: a['accept_state'] == 'pending'
                  ? const Text('Chờ nhận', style: TextStyle(color: Colors.orange))
                  : a['accept_state'] == 'rejected'
                  ? const Text('Đã từ chối', style: TextStyle(color: Colors.red))
                  : null,
            ),
        ]),
        _Attachments(taskId: id, canUpload: manage || mine != null || '${t['created_by']}' == '$uid', manage: manage, uid: uid),
        section('Dòng thời gian — báo cáo · chỉ đạo · trao đổi', [_Timeline(task: t, manage: manage, uid: uid)]),
      ],
    );
  }

  Future<void> _status(BuildContext context, WidgetRef ref) async {
    final st = await pickTaskStatus(context, task);
    if (st == null || st == task['status'] || !context.mounted) return;
    await dwPost(context, ref, task['id'], (api) => api.put<dynamic>('/dept-work/tasks/${task['id']}/status', data: {'status': st}));
  }
}

/// Thanh thao tác theo lượt giao của người dùng: chấp nhận/từ chối việc được chuyển, chuyển việc,
/// đẩy cấp trên; quản lý gỡ cờ đẩy.
class _ActionBar extends ConsumerWidget {
  const _ActionBar({required this.task, required this.mine, required this.manage});
  final Json task;
  final Json? mine;
  final bool manage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = task;
    final state = mine?['accept_state'];
    final buttons = <Widget>[
      if (state == 'pending') ...[
        FilledButton.icon(
          onPressed: () => dwPost(context, ref, t['id'], (api) => api.post<dynamic>('/dept-work/assignments/${mine!['id']}/accept')),
          icon: const Icon(Icons.check),
          label: const Text('Chấp nhận'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            if (!await confirm(context, 'Từ chối việc được chuyển cho bạn?', ok: 'Từ chối', danger: true) || !context.mounted) return;
            await dwPost(context, ref, t['id'], (api) => api.post<dynamic>('/dept-work/assignments/${mine!['id']}/reject'));
          },
          icon: const Icon(Icons.close),
          label: const Text('Từ chối'),
        ),
      ],
      if (state == 'accepted') ...[
        OutlinedButton.icon(onPressed: () => dwHandoff(context, ref, t, mine!), icon: const Icon(Icons.redo), label: const Text('Chuyển việc')),
        if (t['escalated'] != true)
          OutlinedButton.icon(
            onPressed: () => dwEscalate(context, ref, t),
            icon: const Icon(Icons.arrow_upward, color: Colors.deepOrange),
            label: const Text('Đẩy cấp trên'),
          ),
      ],
      if (manage && t['escalated'] == true)
        OutlinedButton.icon(
          onPressed: () => dwPost(context, ref, t['id'], (api) => api.post<dynamic>('/dept-work/tasks/${t['id']}/escalate-resolve')),
          icon: const Icon(Icons.done_all),
          label: const Text('Đã xử lý (gỡ cờ đẩy)'),
        ),
    ];
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Card(
      color: state == 'pending' ? Colors.blue.shade50 : null,
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (state == 'pending') const Padding(padding: EdgeInsets.only(bottom: 6), child: Text('📥 Bạn được chuyển việc này:')),
            Wrap(spacing: 8, runSpacing: 8, children: buttons),
          ],
        ),
      ),
    );
  }
}

class _AwaitPanel extends ConsumerWidget {
  const _AwaitPanel({required this.task, required this.canConfirm});
  final Json task;
  final bool canConfirm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final at = task['completion_requested_at'] == null ? '' : ' lúc ${fmtDateTime(task['completion_requested_at'])}';
    return Card(
      color: Colors.amber.shade50,
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '⏳ ${task['completion_requested_by_name'] ?? 'Người thực hiện'} đã báo hoàn thành$at.'
              '${canConfirm ? ' Bạn hãy kiểm tra rồi xác nhận, hoặc trả lại kèm lý do.' : ' Đang chờ người giao việc xác nhận.'}',
            ),
            if (canConfirm) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: () => dwConfirmDone(context, ref, task),
                    icon: const Icon(Icons.check),
                    label: const Text('Xác nhận hoàn thành'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => dwRejectDone(context, ref, task),
                    icon: const Icon(Icons.close),
                    label: const Text('Chưa đạt'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Attachments extends ConsumerWidget {
  const _Attachments({required this.taskId, required this.canUpload, required this.manage, required this.uid});
  final String taskId;
  final bool canUpload, manage;
  final int? uid;

  Future<void> _upload(BuildContext context, WidgetRef ref) async {
    final r = await FilePicker.pickFiles();
    if (r.isEmpty || !context.mounted) return;
    final f = r.first;
    final bytes = await f.readAsBytes();
    if (!context.mounted) return;
    await dwPost(
      context,
      ref,
      taskId,
      (api) => api.upload<dynamic>(
        '/dept-work/tasks/$taskId/attachments',
        files: {
          'file': [(f.name, bytes)],
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final atts = ref.watch(dwAttachmentsProvider(taskId)).value ?? const <Json>[];
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('Tài liệu đính kèm (${atts.length})', style: Theme.of(context).textTheme.titleSmall)),
              if (canUpload)
                TextButton.icon(onPressed: () => _upload(context, ref), icon: const Icon(Icons.add, size: 18), label: const Text('Thêm tệp')),
            ],
          ),
          if (atts.isEmpty) Text('Chưa có tài liệu.', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
          for (final a in atts)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.attach_file),
              title: Text('${a['file_name']}'),
              subtitle: Text(fmtFileSize(a['file_size'])),
              onTap: () => openServerFile(context, ref, '${a['file_path']}', '${a['file_name']}'),
              trailing: manage || '${a['uploaded_by']}' == '$uid'
                  ? IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: 'Xóa',
                      onPressed: () async {
                        if (!await confirm(context, 'Xóa tệp "${a['file_name']}"?', ok: 'Xóa', danger: true) || !context.mounted) return;
                        await dwPost(context, ref, taskId, (api) => api.delete<dynamic>('/dept-work/task-attachments/${a['id']}'));
                      },
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}

class _Timeline extends ConsumerWidget {
  const _Timeline({required this.task, required this.manage, required this.uid});
  final Json task;
  final bool manage;
  final int? uid;

  String get _id => '${task['id']}';

  Future<void> _post(WidgetRef ref, String type, String content, List<PlatformFile> files) async {
    final api = ref.read(apiProvider);
    final e = await api.post<Map>('/dept-work/tasks/$_id/entries', data: {'entry_type': type, 'content': content.isEmpty ? '📷 Hình ảnh' : content});
    for (final f in files) {
      await api.upload<dynamic>(
        '/dept-work/entries/${e['id']}/images',
        files: {
          'image': [(f.name, await f.readAsBytes())],
        },
      );
    }
    dwInvalidate(ref, _id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView<List<Json>>(
      value: ref.watch(dwEntriesProvider(_id)),
      data: (list) {
        // GET entries đã ghi mốc đọc ở server → bảng việc hết chấm chưa đọc khi quay lại.
        if (toNum(task['unread_count']) > 0) WidgetsBinding.instance.addPostFrameCallback((_) => ref.invalidate(dwTasksProvider));
        return TimelineView(
          entries: [for (final j in list) TimelineEntry.fromJson(j)],
          allowedTypes: dwEntryTypes(task, uid, manage),
          onPost: (type, content, files) => _post(ref, type, content, files),
          onDelete: (e) async {
            try {
              await ref.read(apiProvider).delete<dynamic>('/dept-work/entries/${e.id}');
              ref.invalidate(dwEntriesProvider(_id));
            } catch (err) {
              if (context.mounted) showApiError(context, err);
            }
          },
        );
      },
    );
  }
}

class _Menu extends ConsumerWidget {
  const _Menu({required this.task, required this.manage, required this.uid});
  final Json task;
  final bool manage;
  final int? uid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = task;
    return PopupMenuButton<String>(
      onSelected: (v) async {
        switch (v) {
          case 'edit':
            await openDeptTaskForm(context, ref, manage: manage, task: t);
          case 'copy':
            await showCopyMenu(context, ref, title: '${t['title']}', text: dwTaskCopyText(t), link: '$dwBase/board?task=${t['id']}');
          case 'delete':
            if (!await confirm(context, 'Xóa công việc "${t['title']}"?', ok: 'Xóa', danger: true) || !context.mounted) return;
            final ok = await dwPost(context, ref, null, (api) => api.delete<dynamic>('/dept-work/tasks/${t['id']}'));
            if (ok && context.mounted) Navigator.of(context).pop();
        }
      },
      itemBuilder: (_) => [
        if (manage) const PopupMenuItem(value: 'edit', child: Text('Sửa công việc')),
        const PopupMenuItem(value: 'copy', child: Text('Sao chép thông tin')),
        if (manage) const PopupMenuItem(value: 'delete', child: Text('Xóa')),
      ],
    );
  }
}
