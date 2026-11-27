import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../help/help_panel.dart' show HelpButton;

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/files/file_opener.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../../core/ui/timeline.dart';
import '../contract_data.dart' show ContractScope, invalidateContract;
import 'task_data.dart';
import 'task_logic.dart';
import 'task_open.dart';

/// Mở trang chi tiết một việc HĐ (đè lên trang HĐ).
Future<void> openTaskDetail(BuildContext context, ContractScope s, String taskId) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute(
    builder: (_) => TaskDetailPage(scope: s, taskId: taskId),
  ),
);

/// Chi tiết việc HĐ (bản app của `ContractTaskDetailDrawer`): thông tin, chờ xác nhận hoàn
/// thành, đính kèm, việc con, nhật ký giao việc và dòng thời gian trao đổi.
class TaskDetailPage extends ConsumerWidget {
  const TaskDetailPage({super.key, required this.scope, required this.taskId});
  final ContractScope scope;
  final String taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksV = ref.watch(contractTasksProvider(scope.id));
    final tasks = tasksV.value ?? const <Json>[];
    final t = tasks.where((x) => '${x['id']}' == taskId).firstOrNull;
    final perms = TaskPerms(
      uid: ref.watch(userIdProvider),
      canEdit: scope.canEdit,
      frozen: scope.frozen,
      byId: {for (final x in tasks) '${x['id']}': x},
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(t == null ? 'Chi tiết công việc' : '${t['title']}', maxLines: 2, style: const TextStyle(fontSize: 17)),
        actions: [
          const HelpButton(pageId: 'contract-tasks'),
          if (t != null) _ActionsMenu(scope: scope, task: t, perms: perms),
        ],
      ),
      body: tasksV.isLoading && t == null
          ? const Center(child: CircularProgressIndicator())
          : t == null
          ? const EmptyView(message: 'Không tìm thấy công việc (có thể đã bị xóa).')
          : RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(contractTasksProvider(scope.id));
                ref.invalidate(taskEntriesProvider(taskId));
                ref.invalidate(taskAssignLogProvider(taskId));
              },
              child: _Body(scope: scope, task: t, tasks: tasks, perms: perms),
            ),
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.scope, required this.task, required this.tasks, required this.perms});
  final ContractScope scope;
  final Json task;
  final List<Json> tasks;
  final TaskPerms perms;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = task;
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.outline, fontSize: 13);
    final atts = (t['attachments'] as List? ?? const []).cast<Map>();
    final kids = tasks.where((x) => '${x['parent_task_id']}' == '${t['id']}').toList();
    final rejects = toNum(t['completion_reject_count']).toInt();
    final (sb, sf) = taskStatusColor(t['status']);

    Widget info(String k, Widget v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 130, child: Text(k, style: muted)),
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

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if ('${t['parent_task_title'] ?? ''}'.isNotEmpty) Text('Việc con của: ${t['parent_task_title']}', style: muted),
        info(
          'Trạng thái',
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: perms.changeStatus(t) ? () => _changeStatus(context, ref) : null,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: sb, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  '${t['status']}${t['completion_pending'] == true ? ' · ⏳ chờ xác nhận' : ''}${perms.changeStatus(t) ? ' ▾' : ''}',
                  style: TextStyle(color: sf, fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ),
          ),
        ),
        info('Người thực hiện', Text('${t['assigned_to_name'] ?? 'Chưa giao'}')),
        info('Người giao', Text('${t['created_by_name'] ?? '—'}')),
        info('Phòng ban', Text('${t['department_name'] ?? '—'}')),
        info(
          'Ưu tiên',
          Text(
            '${t['priority'] ?? '—'}',
            style: TextStyle(color: taskPriorityColor(t['priority']), fontWeight: FontWeight.w600),
          ),
        ),
        info('Bắt đầu', Text(fmtDate(resolveTaskStart(t, perms.byId, const {}) ?? t['start_date']))),
        info(
          'Hạn hoàn thành',
          Text(
            '${fmtDate(t['due_date'])}${taskOverdue(t) ? '  (quá hạn)' : ''}',
            style: TextStyle(color: taskOverdue(t) ? Colors.red.shade700 : null),
          ),
        ),
        if (t['completed_at'] != null) info('Ngày hoàn thành', Text(fmtDate(t['completed_at']))),
        if ('${t['note'] ?? ''}'.isNotEmpty) info('Ghi chú', SelectableText('${t['note']}')),
        if (t['completion_pending'] == true) _AwaitPanel(task: t, canConfirm: perms.confirm(t)),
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
        section('Tài liệu đính kèm (${atts.length})', [
          if (atts.isEmpty) Text('Chưa có tài liệu.', style: muted),
          for (final a in atts)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.attach_file),
              title: Text('${a['file_name']}'),
              onTap: () => openServerFile(context, ref, '${a['file_path']}', '${a['file_name']}'),
            ),
        ]),
        if (kids.isNotEmpty)
          section('Công việc con (${kids.length})', [
            for (final k in kids)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.subdirectory_arrow_right, color: taskStatusColor(k['status']).$2),
                title: Text('${k['title']}'),
                subtitle: Text('${k['assigned_to_name'] ?? 'Chưa giao'} · ${k['status']} · hạn ${fmtDate(k['due_date'])}'),
                onTap: () => openTaskDetail(context, scope, '${k['id']}'),
              ),
          ]),
        _AssignLog(taskId: '${t['id']}'),
        section('Dòng thời gian trao đổi', [_Timeline(scope: scope, task: t, perms: perms)]),
      ],
    );
  }

  Future<void> _changeStatus(BuildContext context, WidgetRef ref) async {
    final st = await pickTaskStatus(context, task);
    if (st == null || st == task['status'] || !context.mounted) return;
    if (await changeTaskStatus(context, ref, task, st)) ref.invalidate(contractTasksProvider(scope.id));
  }
}

class _AwaitPanel extends ConsumerWidget {
  const _AwaitPanel({required this.task, required this.canConfirm});
  final Json task;
  final bool canConfirm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cid = '${task['contract_out_id']}';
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
                    onPressed: () async {
                      if (await confirmTaskDone(context, ref, task)) ref.invalidate(contractTasksProvider(cid));
                    },
                    icon: const Icon(Icons.check),
                    label: const Text('Xác nhận hoàn thành'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (await rejectTaskDone(context, ref, task)) {
                        ref.invalidate(contractTasksProvider(cid));
                        ref.invalidate(taskEntriesProvider('${task['id']}'));
                      }
                    },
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

class _AssignLog extends ConsumerWidget {
  const _AssignLog({required this.taskId});
  final String taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final log = ref.watch(taskAssignLogProvider(taskId)).value ?? const <Json>[];
    if (log.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: Text('Nhật ký giao / chuyển việc (${log.length})', style: Theme.of(context).textTheme.titleSmall),
        children: [
          for (final l in log)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(l['action'] == 'transfer' ? Icons.swap_horiz : Icons.person_add_alt),
              title: Text(
                l['action'] == 'transfer' ? '${l['from_name'] ?? '—'} → ${l['to_name'] ?? 'Chưa giao'}' : 'Giao cho ${l['to_name'] ?? '—'}',
              ),
              subtitle: Text(
                [
                  '${fmtDateTime(l['created_at'])} · bởi ${l['actor_name'] ?? '—'}',
                  if ('${l['note'] ?? ''}'.isNotEmpty) 'Lý do: ${l['note']}',
                ].join('\n'),
              ),
            ),
        ],
      ),
    );
  }
}

class _Timeline extends ConsumerWidget {
  const _Timeline({required this.scope, required this.task, required this.perms});
  final ContractScope scope;
  final Json task;
  final TaskPerms perms;

  String get _id => '${task['id']}';

  Future<void> _post(WidgetRef ref, String type, String content, List<PlatformFile> files) async {
    final api = ref.read(apiProvider);
    final uid = ref.read(userIdProvider);
    final e = await api.post<Map<String, dynamic>>('/tasks/$_id/entries', data: {'entry_type': type, 'content': content});
    for (final f in files) {
      await api.upload<dynamic>(
        '/task-entries/${e['id']}/attachments',
        files: {
          'file': [(f.name, await f.readAsBytes())],
        },
        fields: {'uploaded_by': '$uid'},
      );
    }
    ref.invalidate(taskEntriesProvider(_id));
    ref.invalidate(contractTasksProvider(scope.id));
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, TimelineEntry e) async {
    if (!await confirm(context, 'Xóa mục trao đổi này?', ok: 'Xóa', danger: true)) return;
    try {
      await ref.read(apiProvider).delete<dynamic>('/task-entries/${e.id}');
      ref.invalidate(taskEntriesProvider(_id));
    } catch (err) {
      if (context.mounted) showApiError(context, err);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(authControllerProvider);
    return AsyncView(
      value: ref.watch(taskEntriesProvider(_id)),
      data: (list) => TimelineView(
        entries: [for (final j in list) TimelineEntry.fromJson(j)],
        allowedTypes: perms.entryTypes(task),
        onPost: (type, content, files) => _post(ref, type, content, files),
        onDelete: (e) => _delete(context, ref, e),
      ),
    );
  }
}

class _ActionsMenu extends ConsumerWidget {
  const _ActionsMenu({required this.scope, required this.task, required this.perms});
  final ContractScope scope;
  final Json task;
  final TaskPerms perms;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = task;
    return PopupMenuButton<String>(
      onSelected: (v) async {
        switch (v) {
          case 'edit':
            await openTaskForm(context, ref, scope, task: t);
          case 'sub':
            await openTaskForm(context, ref, scope, parent: t);
          case 'status':
            final st = await pickTaskStatus(context, t);
            if (st != null && st != t['status'] && context.mounted && await changeTaskStatus(context, ref, t, st)) {
              ref.invalidate(contractTasksProvider(scope.id));
            }
          case 'transfer':
            if (await transferTask(context, ref, t, onTechAdded: () => invalidateContract(ref, scope.id))) {
              ref.invalidate(contractTasksProvider(scope.id));
              ref.invalidate(taskAssignLogProvider('${t['id']}'));
              if (context.mounted) showOk(context, 'Đã chuyển việc');
            }
          case 'copy':
            await showCopyMenu(
              context,
              ref,
              title: '${t['title']}',
              text: taskCopyText(t, scope.contract),
              link: '/qlda/${scope.id}?tab=contract-tasks&taskId=${t['id']}',
            );
          case 'delete':
            if (await deleteTask(context, ref, t)) {
              ref.invalidate(contractTasksProvider(scope.id));
              if (context.mounted) Navigator.of(context).pop();
            }
        }
      },
      itemBuilder: (_) => [
        if (perms.write(t)) const PopupMenuItem(value: 'edit', child: Text('Sửa công việc')),
        if (perms.changeStatus(t)) const PopupMenuItem(value: 'status', child: Text('Đổi trạng thái')),
        if (perms.addSub(t)) const PopupMenuItem(value: 'sub', child: Text('Thêm việc con')),
        if (perms.transfer(t)) const PopupMenuItem(value: 'transfer', child: Text('Chuyển việc')),
        const PopupMenuItem(value: 'copy', child: Text('Sao chép thông tin')),
        if (perms.write(t)) const PopupMenuItem(value: 'delete', child: Text('Xóa')),
      ],
    );
  }
}
