import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../contract_data.dart' show ContractScope;
import 'task_data.dart';
import 'task_detail_page.dart';
import 'task_gantt.dart';
import 'task_logic.dart';
import 'task_open.dart';

/// Tab "Công việc triển khai" của HĐ bán: cây việc (lọc trạng thái, nhóm theo phòng ban /
/// người thực hiện / không nhóm, thu–mở nhánh, dời thứ tự) + chế độ Gantt.
class TasksTab extends ConsumerStatefulWidget {
  const TasksTab({super.key, required this.scope, this.initialTaskId});
  final ContractScope scope;
  final String? initialTaskId;
  @override
  ConsumerState<TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends ConsumerState<TasksTab> {
  ContractScope get s => widget.scope;
  String _filter = 'all';
  String _group = 'department';
  bool _gantt = false;
  Set<String>? _collapsed; // null = chưa khởi tạo (thu sẵn nhánh "chuyển việc" kiểu cũ)
  bool _deepLinked = false;

  static const _filters = {'all': 'Tất cả', 'waiting': 'Chờ', 'doing': 'Đang làm', 'done': 'Hoàn thành', 'overdue': 'Quá hạn'};

  @override
  void didUpdateWidget(TasksTab old) {
    super.didUpdateWidget(old);
    if (old.initialTaskId != widget.initialTaskId) _deepLinked = false; // link mới khi tab đang mở
  }

  void _openDeepLink(List<Json> tasks) {
    if (_deepLinked || widget.initialTaskId == null) return;
    _deepLinked = true;
    if (!tasks.any((t) => '${t['id']}' == widget.initialTaskId)) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) openTaskDetail(context, s, widget.initialTaskId!);
    });
  }

  Future<void> _move(Json t, List<Json> siblings, int dir) async {
    final ids = moveSibling(siblings, '${t['id']}', dir);
    if (ids == null) return;
    final ok = await runTaskAction(
      context,
      ref,
      (api) => api.put<dynamic>('/contracts/${s.id}/tasks/reorder', data: {'orderedIds': ids.map(int.parse).toList()}),
    );
    if (ok) ref.invalidate(contractTasksProvider(s.id));
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView(
      value: ref.watch(contractTasksProvider(s.id)),
      onRetry: () => ref.invalidate(contractTasksProvider(s.id)),
      data: (tasks) {
        _openDeepLink(tasks);
        _collapsed ??= transferredParentIds(tasks);
        final perms = TaskPerms(uid: ref.watch(userIdProvider), canEdit: s.canEdit, frozen: s.frozen, byId: {for (final t in tasks) '${t['id']}': t});
        final tree = TaskTree(tasks);
        final visible = _filter == 'all' ? null : visibleTaskIds(tasks, (t) => taskMatches(t, _filter));
        final counts = {for (final f in _filters.keys) f: f == 'all' ? tasks.length : tasks.where((t) => taskMatches(t, f)).length};

        final groups = _group == 'none' ? [(key: 'all', name: '', tasks: tree.roots)] : groupTasks(tree.roots, _group);
        final sections = <({String name, List<({Json task, int depth, bool hasChildren})> rows})>[
          for (final g in groups) (name: g.name, rows: flattenTasks(g.tasks, tree.children, collapsed: _collapsed!, visible: visible)),
        ].where((x) => x.rows.isNotEmpty).toList();

        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: perms.canCreateRoot
              ? FloatingActionButton.extended(
                  heroTag: 'task-add',
                  onPressed: () => openTaskForm(context, ref, s),
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm công việc'),
                )
              : null,
          body: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: [
                    for (final e in _filters.entries)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text('${e.value} (${counts[e.key]})'),
                          selected: _filter == e.key,
                          onSelected: (_) => setState(() => _filter = e.key),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                child: Row(
                  children: [
                    if (!_gantt)
                      Expanded(
                        child: SegmentedButton<String>(
                          showSelectedIcon: false,
                          style: const ButtonStyle(visualDensity: VisualDensity.compact),
                          segments: const [
                            ButtonSegment(value: 'department', label: Text('Phòng ban')),
                            ButtonSegment(value: 'assignee', label: Text('Người TH')),
                            ButtonSegment(value: 'none', label: Text('Không nhóm')),
                          ],
                          selected: {_group},
                          onSelectionChanged: (v) => setState(() => _group = v.first),
                        ),
                      )
                    else
                      const Expanded(
                        child: Text('Biểu đồ Gantt', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                    IconButton(
                      tooltip: _gantt ? 'Dạng danh sách' : 'Dạng Gantt',
                      onPressed: () => setState(() => _gantt = !_gantt),
                      icon: Icon(_gantt ? Icons.view_list : Icons.view_timeline_outlined),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async => ref.invalidate(contractTasksProvider(s.id)),
                  child: tasks.isEmpty
                      ? ListView(children: const [EmptyView(message: 'Chưa có công việc nào')])
                      : _gantt
                      ? TaskGantt(
                          rows: flattenTasks(tree.roots, tree.children, collapsed: _collapsed!, visible: visible),
                          byId: tree.byId,
                          onTap: (t) => openTaskDetail(context, s, '${t['id']}'),
                        )
                      : ListView(
                          padding: const EdgeInsets.only(bottom: 88),
                          children: [
                            if (_group == 'none' && tasks.any(perms.reorder))
                              const Padding(
                                padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
                                child: Text('Dùng ▲▼ để đổi thứ tự công việc', style: TextStyle(fontSize: 12, color: Colors.grey)),
                              ),
                            for (final sec in sections) ...[
                              if (sec.name.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                                  child: Text(
                                    '${sec.name} (${sec.rows.where((r) => r.depth == 0).length})',
                                    style: Theme.of(context).textTheme.titleSmall,
                                  ),
                                ),
                              for (final r in sec.rows)
                                _TaskRow(
                                  scope: s,
                                  task: r.task,
                                  depth: r.depth,
                                  hasChildren: r.hasChildren,
                                  collapsed: _collapsed!.contains('${r.task['id']}'),
                                  onToggle: () => setState(() {
                                    final id = '${r.task['id']}';
                                    _collapsed!.contains(id) ? _collapsed!.remove(id) : _collapsed!.add(id);
                                  }),
                                  onMove: _group == 'none' && _filter == 'all' && perms.reorder(r.task)
                                      ? (dir) => _move(
                                          r.task,
                                          r.task['parent_task_id'] == null ? tree.roots : (tree.children['${r.task['parent_task_id']}'] ?? const []),
                                          dir,
                                        )
                                      : null,
                                ),
                            ],
                            if (sections.isEmpty) const EmptyView(message: 'Không có công việc khớp bộ lọc'),
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TaskRow extends ConsumerWidget {
  const _TaskRow({
    required this.scope,
    required this.task,
    required this.depth,
    required this.hasChildren,
    required this.collapsed,
    required this.onToggle,
    this.onMove,
  });
  final ContractScope scope;
  final Json task;
  final int depth;
  final bool hasChildren, collapsed;
  final VoidCallback onToggle;
  final void Function(int dir)? onMove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = task;
    final (bg, fg) = taskStatusColor(t['status']);
    final overdue = taskOverdue(t), warn = taskWarning(t);
    final unread = toNum(t['unread_count']).toInt();
    final muted = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline);
    return CopyMenu(
      title: '${t['title']}',
      text: () => taskCopyText(t, scope.contract),
      link: '/qlda/${scope.id}?tab=contract-tasks&taskId=${t['id']}',
      child: Material(
        color: unread > 0 ? Colors.amber.shade50 : Colors.transparent,
        child: InkWell(
          onTap: () => openTaskDetail(context, scope, '${t['id']}'),
          child: Container(
            padding: EdgeInsets.fromLTRB(4.0 + depth * 18, 6, 8, 6),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant, width: .5)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 32,
                  child: hasChildren
                      ? IconButton(
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          onPressed: onToggle,
                          icon: Icon(collapsed ? Icons.chevron_right : Icons.expand_more),
                        )
                      : Icon(depth > 0 ? Icons.subdirectory_arrow_right : Icons.circle, size: depth > 0 ? 16 : 8, color: fg),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            if (t['completion_pending'] == true) const TextSpan(text: '⏳ '),
                            TextSpan(
                              text: '${t['title']}',
                              style: TextStyle(fontWeight: depth == 0 ? FontWeight.w600 : FontWeight.w500),
                            ),
                            if (unread > 0)
                              TextSpan(
                                text: '  💬$unread',
                                style: TextStyle(color: Colors.amber.shade900, fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
                            child: Text(
                              '${t['status']}',
                              style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text('${t['assigned_to_name'] ?? 'Chưa giao'}', style: muted),
                          Text(
                            'Hạn ${fmtDate(t['due_date'])}',
                            style: muted.copyWith(
                              color: overdue ? Colors.red.shade700 : (warn ? Colors.orange.shade800 : null),
                              fontWeight: overdue || warn ? FontWeight.w600 : null,
                            ),
                          ),
                          if (t['priority'] == 'Cao' || t['priority'] == 'Khẩn')
                            Text(
                              '${t['priority']}',
                              style: TextStyle(fontSize: 11, color: taskPriorityColor(t['priority']), fontWeight: FontWeight.w700),
                            ),
                          if (toNum(t['attachment_count']) > 0) Text('📎${t['attachment_count']}', style: muted),
                        ],
                      ),
                    ],
                  ),
                ),
                if (onMove != null)
                  Column(
                    children: [
                      InkWell(onTap: () => onMove!(-1), child: const Icon(Icons.arrow_drop_up, size: 22)),
                      InkWell(onTap: () => onMove!(1), child: const Icon(Icons.arrow_drop_down, size: 22)),
                    ],
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
