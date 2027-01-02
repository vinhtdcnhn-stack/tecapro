import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../../core/ui/date_input.dart';
import '../../core/ui/pickers.dart';
import 'tw_data.dart';

String firstOfMonthIso() => '${todayIso().substring(0, 8)}01';

/// Thanh lọc khoảng ngày (+ tùy chọn thêm) dùng chung cho Nhật ký / Năng lực.
class TwRangeBar extends StatelessWidget {
  const TwRangeBar({super.key, required this.from, required this.to, required this.onFrom, required this.onTo, this.extra = const []});
  final String from, to;
  final ValueChanged<String> onFrom, onTo;
  final List<Widget> extra;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      SizedBox(
        width: 160,
        child: DateInput(label: 'Từ', value: from, onChanged: (v) => v == null ? null : onFrom(v)),
      ),
      SizedBox(
        width: 160,
        child: DateInput(label: 'Đến', value: to, onChanged: (v) => v == null ? null : onTo(v)),
      ),
      ...extra,
    ],
  );
}

/// Nhật ký công việc hằng ngày (bản app của `WorkLogView`): chọn khoảng ngày, quản lý xem được
/// nhật ký người khác; chỉ ghi/sửa/xóa nhật ký của chính mình.
class WorkLogView extends ConsumerStatefulWidget {
  const WorkLogView({super.key});

  @override
  ConsumerState<WorkLogView> createState() => _WorkLogViewState();
}

class _WorkLogViewState extends ConsumerState<WorkLogView> {
  String _from = firstOfMonthIso(), _to = todayIso();
  int? _viewUser;

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(authControllerProvider).user;
    if (me == null) return const SizedBox.shrink();
    final manage = canManageTechWork(me);
    final viewUser = _viewUser ?? me.id;
    final own = viewUser == me.id;
    final key = (_from, _to, viewUser);
    final members = ref.watch(twMembersProvider).value ?? const <Json>[];
    final people = [
      if (!members.any((m) => '${m['user_id']}' == '${me.id}')) PickItem('${me.id}', '${me.fullName} (tôi)'),
      for (final m in members) PickItem('${m['user_id']}', '${m['full_name']}'),
    ];
    return AsyncView<List<Json>>(
      value: ref.watch(twLogsProvider(key)),
      onRetry: () => ref.invalidate(twLogsProvider(key)),
      data: (logs) {
        final total = logs.fold<double>(0, (a, l) => a + toNum(l['effort_hours']));
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: own
              ? FloatingActionButton.extended(
                  heroTag: 'tw-log-add',
                  onPressed: () => _edit(logs, null),
                  icon: const Icon(Icons.edit_note),
                  label: const Text('Ghi nhật ký'),
                )
              : null,
          body: AdaptiveTable<Json>(
            rows: logs,
            titleLabel: 'Ngày · buổi / mô tả',
            onRefresh: () async => ref.invalidate(twLogsProvider(key)),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TwRangeBar(
                    from: _from,
                    to: _to,
                    onFrom: (v) => setState(() => _from = v),
                    onTo: (v) => setState(() => _to = v),
                    extra: [
                      if (manage)
                        SizedBox(
                          width: 240,
                          child: PickField(
                            label: 'Người',
                            items: people,
                            value: '$viewUser',
                            onChanged: (v) => setState(() => _viewUser = int.tryParse(v)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('Tổng: ${total.toStringAsFixed(1)} giờ', style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (logs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 24),
                      child: EmptyView(message: 'Chưa có nhật ký trong khoảng này.'),
                    ),
                ],
              ),
            ),
            title: (l) => '${fmtDate(l['log_date'])} · ${twLogHours(l)}',
            subtitle: (l) => '${l['description'] ?? ''}',
            onTap: own ? (l) => _edit(logs, l) : null,
            wrap: (l, child) => CopyMenu(title: 'Nhật ký ${fmtDate(l['log_date'])}', text: () => twLogCopyText(l), child: child),
            columns: [
              TableCol('Việc liên quan', (l) => Text('${l['task_title'] ?? '—'}'), flex: 2, cardIf: (l) => '${l['task_title'] ?? ''}'.isNotEmpty),
              TableCol('Giờ', (l) => Text(toNum(l['effort_hours']).toStringAsFixed(1)), numeric: true, inCard: false),
            ],
          ),
        );
      },
    );
  }

  Future<void> _edit(List<Json> logs, Json? log) async {
    final tasks = await ref.read(twTasksProvider.future).catchError((_) => const <Json>[]);
    if (!mounted) return;
    final changed = await showRecordSheet<bool>(
      context,
      title: log == null ? 'Ghi nhật ký' : 'Sửa nhật ký',
      builder: (_) => _LogForm(log: log, logs: logs, tasks: tasks),
    );
    if (changed == true) ref.invalidate(twLogsProvider);
  }
}

class _LogForm extends ConsumerStatefulWidget {
  const _LogForm({required this.log, required this.logs, required this.tasks});
  final Json? log;
  final List<Json> logs, tasks;

  @override
  ConsumerState<_LogForm> createState() => _LogFormState();
}

class _LogFormState extends ConsumerState<_LogForm> {
  Json get _l => widget.log ?? const {};
  late String? _date = '${_l['log_date'] ?? ''}'.length >= 10 ? '${_l['log_date']}'.substring(0, 10) : todayIso();
  late String? _task = _l['task_id'] == null ? null : '${_l['task_id']}';
  late final _desc = TextEditingController(text: '${_l['description'] ?? ''}');
  late final Set<String> _shifts = {for (final s in (_l['shifts'] as List? ?? const [])) '$s'};
  bool _busy = false;

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final desc = _desc.text.trim();
    if (_date == null) return showApiError(context, 'Vui lòng chọn ngày.');
    if (desc.isEmpty) return showApiError(context, 'Vui lòng nhập mô tả công việc.');
    if (_shifts.isEmpty) return showApiError(context, 'Vui lòng chọn ít nhất một buổi làm.');
    final shifts = [
      for (final k in twShifts.keys)
        if (_shifts.contains(k)) k,
    ];
    final dup = twShiftConflicts(widget.logs, id: _l['id'], date: _date!, shifts: shifts);
    if (dup.isNotEmpty) {
      return showApiError(
        context,
        'Khung giờ "${twShiftLabels(dup)}" trong ngày đã có nhật ký khác. Nhiều việc trong cùng một buổi phải ghi chung vào một mô tả.',
      );
    }
    setState(() => _busy = true);
    final body = {'log_date': _date, 'task_id': _task == null ? null : int.tryParse(_task!), 'description': desc, 'shifts': shifts};
    final api = ref.read(apiProvider);
    try {
      widget.log == null ? await api.post<dynamic>('/tech-work/logs', data: body) : await api.put<dynamic>('/tech-work/logs/${_l['id']}', data: body);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Xóa dòng nhật ký này?', ok: 'Xóa', danger: true) || !mounted) return;
    try {
      await ref.read(apiProvider).delete<dynamic>('/tech-work/logs/${_l['id']}');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DateInput(label: 'Ngày', value: _date, onChanged: (v) => _date = v),
        gap,
        PickField(
          label: 'Công việc liên quan (tùy chọn)',
          items: [
            const PickItem('', '— Không gắn việc —'),
            // Nhật ký cũ gắn việc nay không còn quyền xem: vẫn hiện để không mất liên kết.
            if (_l['task_id'] != null && !widget.tasks.any((t) => '${t['id']}' == '${_l['task_id']}'))
              PickItem('${_l['task_id']}', '${_l['task_title'] ?? 'Việc đã gắn'}'),
            for (final t in widget.tasks) PickItem('${t['id']}', twTitle(t)),
          ],
          value: _task ?? '',
          onChanged: (v) => setState(() => _task = v.isEmpty ? null : v),
        ),
        gap,
        TextField(
          controller: _desc,
          minLines: 2,
          maxLines: 6,
          decoration: const InputDecoration(labelText: 'Mô tả công việc', hintText: 'Đã làm gì...'),
        ),
        gap,
        Text('Buổi làm (mỗi buổi 4 giờ)', style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: 6,
          children: [
            for (final e in twShifts.entries)
              FilterChip(
                label: Text(e.value),
                selected: _shifts.contains(e.key),
                onSelected: (on) => setState(() => on ? _shifts.add(e.key) : _shifts.remove(e.key)),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            if (widget.log != null)
              TextButton(
                onPressed: _busy ? null : _delete,
                child: Text('Xóa', style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const Spacer(),
            FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : 'Lưu')),
          ],
        ),
      ],
    );
  }
}
