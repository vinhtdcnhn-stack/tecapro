import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/pickers.dart';
import '../../../core/files/documents_data.dart' show fmtFileSize;
import '../progress/progress_logic.dart' show addDaysIso;
import 'task_dep_row.dart';
import 'task_logic.dart';

/// Mở form thêm/sửa công việc HĐ (bản app của `TaskModal`). [parent] ≠ null = tạo việc con;
/// [defaults] điền sẵn tiêu đề/mô tả (vd "Gửi lệnh xuất hóa đơn"). Trả việc đã lưu hoặc null.
Future<Json?> showTaskForm(
  BuildContext context, {
  required String contractId,
  required List<Json> tasks,
  required List<Json> milestones,
  required List<Json> bbTypes,
  Json? task,
  Json? parent,
  ({String title, String description})? defaults,
  bool canAttach = true,
}) => showRecordSheet<Json>(
  context,
  title: task != null ? 'Cập nhật công việc' : (parent != null ? 'Thêm công việc con' : 'Thêm công việc mới'),
  builder: (_) => _TaskForm(
    contractId: contractId,
    tasks: tasks,
    milestones: milestones,
    bbTypes: bbTypes,
    task: task,
    parent: parent,
    defaults: defaults,
    canAttach: canAttach,
  ),
);

class _TaskForm extends ConsumerStatefulWidget {
  const _TaskForm({
    required this.contractId,
    required this.tasks,
    required this.milestones,
    required this.bbTypes,
    this.task,
    this.parent,
    this.defaults,
    this.canAttach = true,
  });
  final String contractId;
  final List<Json> tasks, milestones, bbTypes;
  final Json? task, parent;
  final ({String title, String description})? defaults;
  final bool canAttach;
  @override
  ConsumerState<_TaskForm> createState() => _TaskFormState();
}

class _TaskFormState extends ConsumerState<_TaskForm> {
  Json? get t => widget.task;
  bool get _isEdit => t != null;
  late final Json? _parentOf =
      widget.parent ?? (t?['parent_task_id'] == null ? null : widget.tasks.where((x) => '${x['id']}' == '${t!['parent_task_id']}').firstOrNull);

  late final _title = TextEditingController(text: '${t?['title'] ?? widget.defaults?.title ?? ''}');
  late final _desc = TextEditingController(text: '${t?['description'] ?? widget.defaults?.description ?? ''}');
  late final _note = TextEditingController(text: '${t?['note'] ?? ''}');
  final _assignNote = TextEditingController();
  late String? _dept = t?['department_id'] == null ? null : '${t!['department_id']}';
  late String? _assignee = t?['assigned_to'] == null ? null : '${t!['assigned_to']}';
  late String _priority = '${t?['priority'] ?? 'Bình thường'}';
  late String _status = '${t?['status'] ?? 'Chờ xử lý'}';
  late String? _start = dayPart(t?['start_date']);
  late String? _due = dayPart(t?['due_date']);
  late String? _completed = dayPart(t?['completed_at']);
  late String _startMode = t?['parent_start_offset'] != null ? 'parent' : ((t?['dependencies'] as List? ?? const []).isNotEmpty ? 'deps' : 'fixed');
  late final List<Json> _deps = [
    for (final d in (t?['dependencies'] as List? ?? const []).cast<Map>())
      {
        'dep_type': d['dep_type'] ?? 'task',
        'dep_task_id': d['dep_task_id'],
        'dep_progress_id': d['dep_progress_id'],
        'offset_days': d['offset_days'] ?? 0,
      },
  ];
  late int _parentOffset = toNum(t?['parent_start_offset']).toInt();
  late String _dueMode = t?['duration_days'] != null ? 'duration' : 'fixed';
  late int _duration = t?['duration_days'] == null ? 1 : toNum(t!['duration_days']).toInt();
  List<Json> _attachments = [];
  final List<PlatformFile> _pending = [];
  final _errors = <String, String>{};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_isEdit) _loadAttachments();
  }

  Future<void> _loadAttachments() async {
    try {
      final list = await ref.read(apiProvider).get<List<dynamic>>('/tasks/${t!['id']}/attachments');
      if (mounted) setState(() => _attachments = [for (final e in list) Map<String, dynamic>.from(e as Map)]);
    } catch (_) {}
  }

  @override
  void dispose() {
    for (final c in [_title, _desc, _note, _assignNote]) {
      c.dispose();
    }
    super.dispose();
  }

  List<Json> get _cleanDeps => _startMode != 'deps'
      ? const []
      : [
          for (final d in _deps)
            if (d['dep_type'] == 'task' ? d['dep_task_id'] != null : d['dep_progress_id'] != null)
              {
                'dep_type': d['dep_type'],
                'dep_task_id': d['dep_type'] == 'task' ? int.tryParse('${d['dep_task_id']}') : null,
                'dep_progress_id': d['dep_type'] == 'milestone' ? int.tryParse('${d['dep_progress_id']}') : null,
                'offset_days': toNum(d['offset_days']).toInt(),
              },
        ];

  String? get _baseStart => resolveTaskStart(
    {
      ...?t,
      'parent_task_id': _parentOf?['id'] ?? t?['parent_task_id'],
      'parent_start_offset': _startMode == 'parent' ? _parentOffset : null,
      'start_date': _startMode == 'fixed' ? _start : null,
      'dependencies': _cleanDeps,
    },
    {for (final x in widget.tasks) '${x['id']}': x},
    {for (final m in widget.milestones) '${m['id']}': m},
  );

  String? get _effectiveDue {
    if (_dueMode != 'duration') return _due;
    final b = _baseStart;
    return b == null ? null : addDaysIso(b, (_duration < 1 ? 1 : _duration) - 1);
  }

  bool get _canEditAssignee =>
      ref.read(authControllerProvider).user?.isAdmin == true || t == null || '${t!['created_by']}' == '${ref.read(userIdProvider)}';
  bool get _assigneeChanged => _isEdit && _canEditAssignee && (_assignee ?? '') != '${t!['assigned_to'] ?? ''}';

  bool _validate() {
    _errors.clear();
    if (_title.text.trim().isEmpty) _errors['title'] = 'Tên công việc không được để trống';
    if (_dueMode == 'duration') {
      if (_baseStart == null) _errors['due'] = 'Cần có ngày bắt đầu (cố định hoặc bước trước) để tính thời hạn';
    } else if (_due == null) {
      _errors['due'] = 'Vui lòng chọn thời hạn hoàn thành';
    }
    if (_dept == null) _errors['dept'] = 'Vui lòng chọn phòng ban';
    final ps = _baseStart ?? _due, ed = _effectiveDue;
    if (!_errors.containsKey('due') && ps != null && ed != null && ps.compareTo(ed) > 0) _errors['due'] = 'Ngày hoàn thành phải sau ngày bắt đầu';
    setState(() {});
    return _errors.isEmpty;
  }

  Future<void> _save() async {
    if (!_validate()) return;
    setState(() => _busy = true);
    final uid = ref.read(userIdProvider);
    final body = <String, dynamic>{
      'title': _title.text.trim(),
      'description': _desc.text,
      'department_id': _dept,
      'assigned_to': _assignee ?? '',
      'priority': _priority,
      'status': _status,
      'completed_at': _status == 'Hoàn thành' ? (_completed ?? todayIso()) : (_completed ?? ''),
      'note': _note.text,
      'start_date': _startMode == 'fixed' ? _start : null,
      'due_date': _effectiveDue,
      'duration_days': _dueMode == 'duration' ? (_duration < 1 ? 1 : _duration) : null,
      'dependencies': _cleanDeps,
      'parent_start_offset': _startMode == 'parent' ? _parentOffset : null,
      if (_assigneeChanged) 'assignment_note': _assignNote.text.trim().isEmpty ? null : _assignNote.text.trim(),
      'created_by': uid,
      if (!_isEdit && widget.parent != null) 'parent_task_id': widget.parent!['id'],
    };
    try {
      final api = ref.read(apiProvider);
      final saved = Map<String, dynamic>.from(
        await (_isEdit
            ? api.put<Map<String, dynamic>>('/tasks/${t!['id']}', data: body)
            : api.post<Map<String, dynamic>>('/contracts/${widget.contractId}/tasks', data: body)),
      );
      for (final f in _pending) {
        try {
          final bytes = await f.readAsBytes();
          await api.upload<dynamic>(
            '/tasks/${saved['id']}/attachments',
            files: {
              'file': [(f.name, bytes)],
            },
            fields: {'uploaded_by': '$uid'},
          );
        } catch (_) {} // tệp lỗi không chặn tệp khác
      }
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  Future<void> _deleteAttachment(Json a) async {
    if (!await confirm(context, 'Xóa file "${a['file_name']}"?', ok: 'Xóa', danger: true)) return;
    try {
      await ref.read(apiProvider).delete<dynamic>('/task-attachments/${a['id']}');
      setState(() => _attachments.remove(a));
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  String _msLabel(Json m) {
    final ty = widget.bbTypes.where((b) => '${b['id']}' == '${m['bb_type_id']}').firstOrNull;
    return ty == null ? 'Biên bản #${m['id']}' : '${ty['code']} – ${ty['name']}';
  }

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(usersProvider).value ?? const <Json>[];
    final depts = ref.watch(departmentsProvider).value ?? const <Json>[];
    final deptUsers = selectableUsers(
      [
        for (final u in users)
          if (_dept == null || '${u['department_id']}' == _dept) u,
      ],
      [_assignee],
    );
    const gap = SizedBox(height: 12);
    final muted = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline);
    final others = widget.tasks.where((x) => '${x['id']}' != '${t?['id']}').toList();
    final digits = [FilteringTextInputFormatter.allow(RegExp(r'-?\d*'))];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.parent != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('Việc con của: ${widget.parent!['title']}', style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          TextField(
            controller: _title,
            maxLines: null,
            decoration: InputDecoration(labelText: 'Tên công việc *', errorText: _errors['title']),
          ),
          gap,
          TextField(
            controller: _desc,
            maxLines: null,
            minLines: 2,
            decoration: const InputDecoration(labelText: 'Mô tả'),
          ),
          gap,
          PickField(
            label: 'Phòng ban *',
            errorText: _errors['dept'],
            items: [for (final d in depts) PickItem('${d['id']}', '${d['name']}')],
            value: _dept,
            onChanged: (v) => setState(() {
              _dept = v;
              if (_canEditAssignee) _assignee = null;
            }),
          ),
          gap,
          if (_canEditAssignee) ...[
            PickField(
              label: 'Người thực hiện',
              items: [const PickItem('', '-- Chưa giao --'), for (final u in deptUsers) PickItem('${u['id']}', userLabel(u))],
              value: _assignee ?? '',
              onChanged: (v) => setState(() => _assignee = v.isEmpty ? null : v),
            ),
            if (_dept == null) Text('Chọn phòng ban để lọc nhân viên', style: muted),
            if (_assigneeChanged) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _assignNote,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Lý do chuyển việc (tùy chọn)', hintText: 'Lưu vào nhật ký & báo người được giao'),
              ),
            ],
          ] else ...[
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Người thực hiện', enabled: false),
              child: Text('${t?['assigned_to_name'] ?? 'Chưa giao'}'),
            ),
            Text('Chỉ người tạo công việc mới được đổi người thực hiện', style: muted),
          ],
          gap,
          DropdownButtonFormField<String>(
            initialValue: taskPriorities.contains(_priority) ? _priority : 'Bình thường',
            decoration: const InputDecoration(labelText: 'Mức độ ưu tiên'),
            items: [for (final p in taskPriorities) DropdownMenuItem(value: p, child: Text(p))],
            onChanged: (v) => setState(() => _priority = v ?? _priority),
          ),
          gap,
          Text('Trạng thái', style: muted),
          Wrap(
            spacing: 6,
            children: [
              for (final s in taskStatuses)
                ChoiceChip(
                  label: Text(s),
                  selected: _status == s,
                  onSelected: (_) => setState(() {
                    _status = s;
                    if (s == 'Hoàn thành') _completed ??= todayIso();
                  }),
                ),
            ],
          ),
          if (_status == 'Hoàn thành') ...[
            gap,
            DateInput(label: 'Ngày hoàn thành', value: _completed, onChanged: (v) => setState(() => _completed = v)),
          ],
          const Divider(height: 28),
          Text('Bắt đầu', style: Theme.of(context).textTheme.titleSmall),
          SegmentedButton<String>(
            segments: [
              const ButtonSegment(value: 'fixed', label: Text('Ngày cố định')),
              const ButtonSegment(value: 'deps', label: Text('Sau bước trước')),
              if (_parentOf != null) const ButtonSegment(value: 'parent', label: Text('Theo việc cha')),
            ],
            selected: {_startMode},
            onSelectionChanged: (v) => setState(() => _startMode = v.first),
          ),
          const SizedBox(height: 8),
          if (_startMode == 'fixed')
            DateInput(label: 'Ngày bắt đầu', value: _start, onChanged: (v) => setState(() => _start = v))
          else if (_startMode == 'parent')
            TextFormField(
              initialValue: '$_parentOffset',
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              inputFormatters: digits,
              decoration: InputDecoration(labelText: 'Số ngày sau ngày bắt đầu của việc cha', helperText: 'Việc cha: ${_parentOf?['title'] ?? ''}'),
              onChanged: (v) => setState(() => _parentOffset = int.tryParse(v) ?? 0),
            )
          else ...[
            for (final d in _deps)
              TaskDepRow(
                key: ObjectKey(d),
                d: d,
                others: others,
                milestones: widget.milestones,
                msLabel: _msLabel,
                onChanged: setState,
                onRemove: () => setState(() => _deps.remove(d)),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _deps.add({'dep_type': 'task', 'dep_task_id': null, 'dep_progress_id': null, 'offset_days': 0})),
                icon: const Icon(Icons.add),
                label: const Text('Thêm bước trước'),
              ),
            ),
          ],
          Text('Ngày bắt đầu hiệu lực: ${_baseStart == null ? '—' : fmtDate(_baseStart)}', style: muted),
          const Divider(height: 28),
          Text('Hoàn thành', style: Theme.of(context).textTheme.titleSmall),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'fixed', label: Text('Ngày cố định')),
              ButtonSegment(value: 'duration', label: Text('Theo số ngày')),
            ],
            selected: {_dueMode},
            onSelectionChanged: (v) => setState(() => _dueMode = v.first),
          ),
          const SizedBox(height: 8),
          if (_dueMode == 'fixed')
            DateInput(label: 'Thời hạn hoàn thành *', value: _due, onChanged: (v) => setState(() => _due = v))
          else ...[
            TextFormField(
              initialValue: '$_duration',
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Số ngày thực hiện'),
              onChanged: (v) => setState(() => _duration = int.tryParse(v) ?? 1),
            ),
            Text('Thời hạn (tự tính): ${_effectiveDue == null ? '—' : fmtDate(_effectiveDue)}', style: muted),
          ],
          if (_errors['due'] != null) Text(_errors['due']!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
          gap,
          TextField(
            controller: _note,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Ghi chú'),
          ),
          if (widget.canAttach) ...[
            const Divider(height: 28),
            Row(
              children: [
                Expanded(child: Text('Tài liệu đính kèm', style: Theme.of(context).textTheme.titleSmall)),
                TextButton.icon(
                  onPressed: () async {
                    final files = await FilePicker.pickFiles();
                    if (files.isNotEmpty) setState(() => _pending.addAll(files));
                  },
                  icon: const Icon(Icons.attach_file),
                  label: const Text('Chọn tệp'),
                ),
              ],
            ),
            for (final a in _attachments)
              ListTile(
                dense: true,
                leading: const Icon(Icons.description_outlined),
                title: Text('${a['file_name']}'),
                subtitle: Text(fmtFileSize(a['file_size'])),
                trailing: IconButton(icon: const Icon(Icons.delete_outline), onPressed: () => _deleteAttachment(a)),
              ),
            for (final f in _pending)
              ListTile(
                dense: true,
                leading: const Icon(Icons.upload_file),
                title: Text(f.name),
                subtitle: const Text('Sẽ tải lên khi lưu'),
                trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _pending.remove(f))),
              ),
          ],
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : (_isEdit ? 'Cập nhật' : 'Thêm công việc'))),
        ],
      ),
    );
  }
}
