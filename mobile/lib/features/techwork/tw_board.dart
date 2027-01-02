import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/data/common_providers.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../../core/ui/date_input.dart';
import '../../core/ui/date_range_sheet.dart' show DateRange;
import '../../core/ui/timeline.dart' show entryColor, entryTypes;
import '../contracts/contract_in/cin_data.dart' show CinPill;
import '../contracts/tasks/task_data.dart' show taskStatusColor, taskPriorityColor;
import '../contracts/tasks/task_logic.dart' show taskOverdue;
import 'tw_data.dart';
import 'tw_filters.dart';
import 'tw_task_detail.dart';
import 'tw_task_form.dart';
import 'tw_tree.dart';

/// Bảng công việc của phòng (bản app của `TaskBoard`): tìm kiếm, lọc trạng thái + kỳ, thẻ/bảng việc (chấm đỏ =
/// có nội dung chưa đọc, ⏳ = chờ xác nhận hoàn thành), chạm mở trang chi tiết.
class TechTaskBoard extends ConsumerStatefulWidget {
  const TechTaskBoard({super.key, this.initialTaskId});
  final String? initialTaskId;

  @override
  ConsumerState<TechTaskBoard> createState() => _TechTaskBoardState();
}

class _TechTaskBoardState extends ConsumerState<TechTaskBoard> {
  static const _filters = ['Tất cả', 'Chờ xử lý', 'Đang thực hiện', 'Hoàn thành'];
  String _filter = 'Tất cả';
  String _period = ''; // '' = không lọc theo kỳ
  DateRange _range = twPeriodRange('week');
  String _q = '';
  bool _deepLinked = false;

  @override
  void didUpdateWidget(covariant TechTaskBoard old) {
    super.didUpdateWidget(old);
    if (old.initialTaskId != widget.initialTaskId) _deepLinked = false;
  }

  void _setPeriod(String key) => setState(() {
    _period = key;
    if (key.isNotEmpty && key != 'custom') _range = twPeriodRange(key);
    // Việc chờ xử lý chưa bắt đầu nên không thuộc kỳ nào.
    if (key.isNotEmpty && _filter == 'Chờ xử lý') _filter = 'Tất cả';
  });

  /// Một cây việc cha/con chung. Có kỳ thì trạng thái tính TRONG KỲ: việc xong sau kỳ vẫn là đang làm.
  List<TwRow> _visible(List<Json> tasks) => twTreeRows(tasks, (t) => twMatchesSearch(t, _q), (t) {
    if (_period.isEmpty) return _filter == 'Tất cả' || t['status'] == _filter;
    final group = twPeriodGroup(t, _range);
    return group != null && (_filter == 'Tất cả' || _filter == (group == 'done' ? 'Hoàn thành' : 'Đang thực hiện'));
  });

  void _maybeDeepLink() {
    if (_deepLinked || widget.initialTaskId == null) return;
    _deepLinked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) openTechTask(context, widget.initialTaskId!);
    });
  }

  @override
  Widget build(BuildContext context) {
    final manage = canManageTechWork(ref.watch(authControllerProvider).user);
    ref.watch(userIdProvider);
    return AsyncView<List<Json>>(
      value: ref.watch(twTasksProvider),
      onRetry: () => ref.invalidate(twTasksProvider),
      data: (tasks) {
        _maybeDeepLink();
        final visible = _visible(tasks);
        final rows = [for (final v in visible) v.task];
        final place = Map<Json, TwRow>.identity()..addEntries(visible.map((v) => MapEntry(v.task, v)));
        int countIn(String g) => twCountWork(visible.where((v) => twPeriodGroup(v.task, _range) == g));
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: FloatingActionButton.extended(
            heroTag: 'tw-add',
            onPressed: () async {
              final saved = await openTechTaskForm(context, ref, manage: manage);
              if (saved != null && context.mounted) openTechTask(context, '${saved['id']}');
            },
            icon: const Icon(Icons.add),
            label: const Text('Thêm công việc'),
          ),
          body: AdaptiveTable<Json>(
            rows: rows,
            titleLabel: 'Công việc',
            trailingLabel: 'Trạng thái',
            onRefresh: () async => ref.invalidate(twTasksProvider),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Tìm tên việc, mã, khách hàng, người nhận…',
                      isDense: true,
                    ),
                    onChanged: (v) => setState(() => _q = v),
                  ),
                  const SizedBox(height: 8),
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
                              onSelected: _period.isNotEmpty && f == 'Chờ xử lý' ? null : (_) => setState(() => _filter = f),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _period,
                    decoration: const InputDecoration(labelText: 'Kỳ', isDense: true),
                    items: [for (final p in twPeriods.entries) DropdownMenuItem(value: p.key, child: Text(p.value))],
                    onChanged: (v) => _setPeriod(v ?? ''),
                  ),
                  if (_period == 'custom') ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DateInput(
                            label: 'Từ',
                            value: _range.from,
                            onChanged: (v) => v == null ? null : setState(() => _range = DateRange(v, _range.to)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: DateInput(
                            label: 'Đến',
                            value: _range.to,
                            onChanged: (v) => v == null ? null : setState(() => _range = DateRange(_range.from, v)),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (_period.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '${_range.label}: ${countIn('done')} việc đã hoàn thành · ${countIn('doing')} việc đang thực hiện',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  if (rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: EmptyView(message: tasks.isEmpty ? 'Chưa có công việc nào.' : 'Không có công việc nào khớp bộ lọc.'),
                    ),
                ],
              ),
            ),
            rowColor: (t) => toNum(t['unread_count']) > 0 ? const Color(0x33F59E0B) : null,
            title: (t) =>
                '${'    ' * (place[t]!.depth - 1).clamp(0, 2)}${place[t]!.depth > 0 ? '↳ ' : ''}'
                '${toNum(t['unread_count']) > 0 ? '● ' : ''}${twTitle(t)}',
            subtitle: (t) => [
              // Việc con đứng riêng (không nằm dưới việc cha trên màn hình) thì ghi rõ thuộc việc nào.
              if (place[t]!.depth == 0 && twParentPath(t).isNotEmpty) 'Thuộc việc: ${twParentPath(t)}',
              twAssigneesSummary(t),
            ].join('\n'),
            trailing: (t) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (!twStatusHidden(t)) CinPill('${t['status'] ?? ''}', taskStatusColor(t['status'])),
                if (t['completion_pending'] == true) const Text('⏳ chờ xác nhận', style: TextStyle(fontSize: 11)),
              ],
            ),
            onTap: (t) => openTechTask(context, '${t['id']}'),
            wrap: (t, child) => CopyMenu(
              title: '${t['title'] ?? ''}',
              text: () => twTaskCopyText(t),
              link: '$twBase/board?task=${t['id']}',
              // Việc cha không khớp bộ lọc, chỉ hiện để biết việc con thuộc đâu → làm mờ.
              child: place[t]!.context ? Opacity(opacity: 0.55, child: child) : child,
            ),
            columns: [
              TableCol(
                'Việc con',
                (t) => Text(toNum(t['child_count']) > 0 ? 'xong ${t['child_done_count']}/${t['child_count']}' : '—'),
                cardIf: (t) => toNum(t['child_count']) > 0,
              ),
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
              if (_period.isNotEmpty) TableCol('Trong kỳ', (t) => Text(switch (twPeriodGroup(t, _range)) { 'done' => 'Đã hoàn thành', 'doing' => 'Đang thực hiện', _ => '—' })),
              TableCol('Bắt đầu', (t) => Text([fmtDate(t['start_date']), twDurationText(t)].where((x) => x.isNotEmpty).join(' · '))),
              TableCol(
                'Hạn',
                (t) => Text(
                  fmtDate(t['due_date']).isEmpty ? '—' : fmtDate(t['due_date']),
                  style: TextStyle(color: taskOverdue(t) ? Colors.red.shade700 : null, fontWeight: taskOverdue(t) ? FontWeight.w600 : null),
                ),
              ),
              TableCol('Chỉ đạo mới nhất', (t) => _LatestEntry(t['latest_directive']), flex: 3, cardIf: (t) => t['latest_directive'] is Map),
              TableCol('Báo cáo mới nhất', (t) => _LatestEntry(t['latest_report']), flex: 3, cardIf: (t) => t['latest_report'] is Map),
            ],
          ),
        );
      },
    );
  }
}

/// Mục dòng thời gian mới nhất (chỉ đạo/quyết định hoặc báo cáo) — hiện gọn ngoài danh sách.
class _LatestEntry extends StatelessWidget {
  const _LatestEntry(this.entry);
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
          TextSpan(text: '${e['content'] ?? ''} (${fmtDate(e['created_at'])})'),
        ],
      ),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }
}
