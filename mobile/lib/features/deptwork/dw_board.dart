import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/data/common_providers.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../../core/ui/timeline.dart' show entryColor, entryTypes;
import '../contracts/contract_in/cin_data.dart' show CinPill;
import '../contracts/tasks/task_data.dart' show taskStatusColor, taskPriorityColor;
import '../contracts/tasks/task_logic.dart' show taskOverdue;
import 'dw_data.dart';
import 'dw_task_detail.dart';
import 'dw_task_form.dart';

/// Bảng công việc của phòng (bản app của `TaskBoard`): lọc trạng thái, thẻ/bảng việc (chấm đỏ =
/// có nội dung chưa đọc, ⏳ = chờ xác nhận hoàn thành), chạm mở trang chi tiết.
class DeptTaskBoard extends ConsumerStatefulWidget {
  const DeptTaskBoard({super.key, this.initialTaskId});
  final String? initialTaskId;

  @override
  ConsumerState<DeptTaskBoard> createState() => _DeptTaskBoardState();
}

class _DeptTaskBoardState extends ConsumerState<DeptTaskBoard> {
  static const _filters = ['Tất cả', 'Chờ xử lý', 'Đang thực hiện', 'Hoàn thành'];
  String _filter = 'Tất cả';
  bool _deepLinked = false;

  @override
  void didUpdateWidget(covariant DeptTaskBoard old) {
    super.didUpdateWidget(old);
    if (old.initialTaskId != widget.initialTaskId) _deepLinked = false;
  }

  void _maybeDeepLink() {
    if (_deepLinked || widget.initialTaskId == null) return;
    _deepLinked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) openDeptTask(context, widget.initialTaskId!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final manage = canManageDeptWork(ref.watch(authControllerProvider).user);
    ref.watch(userIdProvider);
    return AsyncView<List<Json>>(
      value: ref.watch(dwTasksProvider),
      onRetry: () => ref.invalidate(dwTasksProvider),
      data: (tasks) {
        _maybeDeepLink();
        final rows = tasks.where((t) => _filter == 'Tất cả' || t['status'] == _filter).toList();
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'dw-add',
            onPressed: () async {
              final saved = await openDeptTaskForm(context, ref, manage: manage);
              if (saved != null && context.mounted) openDeptTask(context, '${saved['id']}');
            },
            icon: const Icon(Icons.add),
            label: const Text('Thêm công việc'),
          ),
          body: AdaptiveTable<Json>(
            rows: rows,
            titleLabel: 'Công việc',
            trailingLabel: 'Trạng thái',
            onRefresh: () async => ref.invalidate(dwTasksProvider),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in _filters)
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(f == 'Tất cả' ? '$f (${tasks.length})' : f),
                              selected: _filter == f,
                              onSelected: (_) => setState(() => _filter = f),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 24),
                      child: EmptyView(message: 'Chưa có công việc nào.'),
                    ),
                ],
              ),
            ),
            rowColor: (t) => toNum(t['unread_count']) > 0 ? const Color(0x33F59E0B) : null,
            title: (t) => '${toNum(t['unread_count']) > 0 ? '● ' : ''}${t['title'] ?? ''}',
            subtitle: (t) => dwAssigneesSummary(t),
            trailing: (t) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                CinPill('${t['status'] ?? ''}', taskStatusColor(t['status'])),
                if (t['completion_pending'] == true) const Text('⏳ chờ xác nhận', style: TextStyle(fontSize: 11)),
              ],
            ),
            onTap: (t) => openDeptTask(context, '${t['id']}'),
            wrap: (t, child) =>
                CopyMenu(title: '${t['title'] ?? ''}', text: () => dwTaskCopyText(t), link: '$dwBase/board?task=${t['id']}', child: child),
            columns: [
              TableCol(
                'Nhóm / nguồn',
                (t) => Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    if (t['origin'] == 'customer')
                      CinPill('${t['customer_name'] ?? ''}'.isEmpty ? 'KH' : 'KH: ${t['customer_name']}', (
                        const Color(0xFFFFEDD5),
                        const Color(0xFFC2410C),
                      )),
                    if ('${t['team_name'] ?? ''}'.isNotEmpty) CinPill('${t['team_name']}', (const Color(0xFFF1F5F9), const Color(0xFF334155))),
                    if (t['escalated'] == true) const CinPill('Đã đẩy cấp trên', (Color(0xFFFEE2E2), Color(0xFFB91C1C))),
                  ],
                ),
                flex: 2,
                cardIf: (t) => t['origin'] == 'customer' || '${t['team_name'] ?? ''}'.isNotEmpty || t['escalated'] == true,
              ),
              TableCol(
                'Ưu tiên',
                (t) => Text(
                  '${t['priority'] ?? ''}',
                  style: TextStyle(color: taskPriorityColor(t['priority']), fontWeight: FontWeight.w600),
                ),
              ),
              TableCol(
                'Hạn',
                (t) => Text(
                  fmtDate(t['due_date']).isEmpty ? '—' : fmtDate(t['due_date']),
                  style: TextStyle(color: taskOverdue(t) ? Colors.red.shade700 : null, fontWeight: taskOverdue(t) ? FontWeight.w600 : null),
                ),
              ),
              TableCol('Chỉ đạo mới nhất', (t) => _LatestDirective(t['latest_directive']), flex: 3, cardIf: (t) => t['latest_directive'] is Map),
            ],
          ),
        );
      },
    );
  }
}

/// Chỉ đạo / quyết định mới nhất của việc — hiện gọn ngoài danh sách.
class _LatestDirective extends StatelessWidget {
  const _LatestDirective(this.entry);
  final Object? entry;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    if (e is! Map) return const Text('—');
    final type = '${e['entry_type']}';
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '${entryTypes[type] ?? type}: ',
            style: TextStyle(color: entryColor(type), fontWeight: FontWeight.w600),
          ),
          TextSpan(text: '${e['content'] ?? ''}'),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}
