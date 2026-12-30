import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/date_input.dart';
import '../../core/ui/pickers.dart';
import '../contracts/tasks/task_logic.dart' show taskPriorities;
import 'dw_data.dart';
import 'dw_tree.dart';

/// Mở form tạo/sửa việc phòng. Trả việc đã lưu (có id) hoặc null khi hủy.
Future<Json?> openDeptTaskForm(BuildContext context, WidgetRef ref, {required bool manage, Json? task, Json? parent}) async {
  final saved = await showRecordSheet<Json>(
    context,
    title: task != null
        ? 'Cập nhật công việc'
        : parent != null
        ? 'Thêm việc con'
        : 'Thêm công việc',
    builder: (_) => DeptTaskForm(manage: manage, task: task, parent: parent),
  );
  if (saved != null) dwInvalidate(ref, saved['id']);
  return saved;
}

/// Form việc phòng (bản app của `DeptWorkTaskModal`). Quản lý: giao nhiều người + ★ nhóm trưởng +
/// nguồn nội bộ/khách. Nhân viên: chỉ tạo việc khách hàng, tự nhận (server ép).
/// [parent] ≠ null = tạo VIỆC CON của việc đó: ai thêm được việc con thì giao được cho cả ban.
class DeptTaskForm extends ConsumerStatefulWidget {
  const DeptTaskForm({super.key, required this.manage, this.task, this.parent});
  final bool manage;
  final Json? task;
  final Json? parent;

  @override
  ConsumerState<DeptTaskForm> createState() => _DeptTaskFormState();
}

class _DeptTaskFormState extends ConsumerState<DeptTaskForm> {
  Json get _t => widget.task ?? const {};
  Json get _p => widget.parent ?? const {};
  bool get _canAssign => widget.manage || widget.parent != null;
  late String _parentId = '${_t['parent_id'] ?? _p['id'] ?? ''}';
  late final _title = TextEditingController(text: '${_t['title'] ?? ''}');
  late final _code = TextEditingController(text: '${_t['task_code'] ?? ''}');
  late final _desc = TextEditingController(text: '${_t['description'] ?? ''}');
  late final _instr = TextEditingController(text: '${_t['instructions'] ?? ''}');
  late final _custName = TextEditingController(text: '${_t['customer_name'] ?? _p['customer_name'] ?? ''}');
  late final _custContact = TextEditingController(text: '${_t['customer_contact'] ?? _p['customer_contact'] ?? ''}');
  late String? _team = (_t['team_id'] ?? _p['team_id']) == null ? null : '${_t['team_id'] ?? _p['team_id']}';
  late String _priority = '${_t['priority'] ?? 'Bình thường'}';
  static String? _day(Object? v) => '${v ?? ''}'.length >= 10 ? '$v'.substring(0, 10) : null;
  late String? _start = _day(_t['start_date']) ?? (widget.task == null ? todayIso() : null);
  late String? _due = _day(_t['due_date']);
  late String _origin = '${_t['origin'] ?? _p['origin'] ?? (widget.manage ? 'internal' : 'customer')}';
  late final List<String> _assignees = [for (final a in dwAssignees(_t)) '${a['assignee_id']}'];
  late String? _lead = dwAssignees(_t).where((a) => a['is_lead'] == true).map((a) => '${a['assignee_id']}').firstOrNull;
  // Người nhận lúc mở form — chỉ gửi khi có đổi, tránh đè lượt chuyển việc vừa diễn ra.
  late final Set<String> _assignees0 = {..._assignees};
  late final String? _lead0 = _lead;
  final _files = <PlatformFile>[];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Chốt giá trị ban đầu (biến late) trước khi người dùng kịp đổi.
    _assignees0;
    _lead0;
  }

  bool get _assigneesChanged =>
      widget.task == null || _lead != _lead0 || _assignees.length != _assignees0.length || !_assignees0.containsAll(_assignees);

  @override
  void dispose() {
    for (final c in [_title, _code, _desc, _instr, _custName, _custContact]) {
      c.dispose();
    }
    super.dispose();
  }

  void _toggle(String uid) => setState(() {
    _assignees.contains(uid) ? _assignees.remove(uid) : _assignees.add(uid);
    if (!_assignees.contains(_lead)) _lead = _assignees.firstOrNull;
  });

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return showApiError(context, 'Vui lòng nhập tên công việc.');
    if (_start == null) return showApiError(context, 'Vui lòng chọn ngày bắt đầu.');
    // Việc cũ có ngày bắt đầu lấy tạm từ ngày tạo, có thể sau thời hạn → chỉ kiểm khi có đổi ngày.
    final datesChanged = widget.task == null || _start != _day(_t['start_date']) || _due != _day(_t['due_date']);
    if (datesChanged && _due != null && _start!.compareTo(_due!) > 0) {
      return showApiError(context, 'Ngày bắt đầu không được sau thời hạn hoàn thành.');
    }
    final body = <String, dynamic>{
      'start_date': _start,
      'task_code': _code.text.trim(),
      'title': _title.text.trim(),
      'description': _desc.text,
      'instructions': _instr.text,
      'team_id': _team == null ? null : int.tryParse(_team!),
      'priority': _priority,
      'due_date': _due,
      'customer_name': _custName.text,
      'customer_contact': _custContact.text,
      // Chỉ gửi việc cha khi có đặt/đổi (null = tách ra thành việc riêng).
      if (_parentId != '${_t['parent_id'] ?? ''}') 'parent_id': _parentId.isEmpty ? null : int.tryParse(_parentId),
      if (widget.manage) 'origin': _origin,
      if (_canAssign && _assigneesChanged)
        'assignees': [
          for (final u in _assignees) {'user_id': int.tryParse(u) ?? u, 'is_lead': u == _lead},
        ],
    };
    setState(() => _busy = true);
    final api = ref.read(apiProvider);
    try {
      final saved = Map<String, dynamic>.from(
        widget.task == null ? await api.post<Map>('/dept-work/tasks', data: body) : await api.put<Map>('/dept-work/tasks/${_t['id']}', data: body),
      );
      for (final f in _files) {
        try {
          await api.upload<dynamic>(
            '/dept-work/tasks/${saved['id']}/attachments',
            files: {
              'file': [(f.name, await f.readAsBytes())],
            },
          );
        } catch (_) {
          // Bỏ qua tệp lỗi, tiếp tục (giống web).
        }
      }
      if (mounted) Navigator.pop(context, saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final teams = ref.watch(dwTeamsProvider).value ?? const <Json>[];
    final members = (ref.watch(dwMembersProvider).value ?? const <Json>[]).where((m) => m['is_active'] != false).toList();
    // Việc con do nhân viên tạo: nguồn việc + khách hàng server lấy theo việc cha.
    final showCustomer = widget.manage ? _origin == 'customer' : widget.parent == null;
    final tasks = ref.watch(dwTasksProvider).value ?? const <Json>[];
    final parent = tasks.where((t) => '${t['id']}' == _parentId).firstOrNull ?? widget.parent;
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.manage) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Thuộc việc cha'),
            subtitle: Text(_parentId.isEmpty ? 'Không — đây là việc riêng' : dwTitle(parent ?? {'title': _t['parent_title']})),
            trailing: _parentId.isEmpty
                ? const Icon(Icons.chevron_right)
                : IconButton(icon: const Icon(Icons.close), tooltip: 'Bỏ việc cha', onPressed: () => setState(() => _parentId = '')),
            onTap: () async {
              final picked = await showSearchPicker(
                context,
                title: 'Chọn việc cha',
                items: [for (final t in dwParentOptions(tasks, widget.task)) PickItem('${t['id']}', dwTitle(t))],
              );
              if (picked != null && picked.isNotEmpty && mounted) setState(() => _parentId = picked.first);
            },
          ),
          gap,
        ] else if (widget.parent != null) ...[
          Text('Việc con của: ${dwTitle(_p)}', style: const TextStyle(fontWeight: FontWeight.w600)),
          gap,
        ],
        TextField(
          controller: _title,
          decoration: const InputDecoration(labelText: 'Tên công việc *'),
        ),
        gap,
        TextField(
          controller: _code,
          maxLength: 100,
          decoration: const InputDecoration(labelText: 'Mã đầu việc / số gói thầu', counterText: ''),
        ),
        gap,
        TextField(
          controller: _desc,
          minLines: 2,
          maxLines: 6,
          decoration: const InputDecoration(labelText: 'Mô tả'),
        ),
        gap,
        TextField(
          controller: _instr,
          minLines: 1,
          maxLines: 5,
          decoration: const InputDecoration(labelText: 'Chỉ đạo / yêu cầu cụ thể'),
        ),
        gap,
        DropdownButtonFormField<String?>(
          initialValue: teams.any((t) => '${t['id']}' == _team) ? _team : null,
          decoration: const InputDecoration(labelText: 'Nhóm'),
          items: [
            const DropdownMenuItem(value: null, child: Text('— Không —')),
            for (final t in teams) DropdownMenuItem(value: '${t['id']}', child: Text('${t['name']}')),
          ],
          onChanged: (v) => setState(() => _team = v),
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: taskPriorities.contains(_priority) ? _priority : 'Bình thường',
          decoration: const InputDecoration(labelText: 'Ưu tiên'),
          items: [for (final p in taskPriorities) DropdownMenuItem(value: p, child: Text(p))],
          onChanged: (v) => setState(() => _priority = v ?? _priority),
        ),
        gap,
        DateInput(label: 'Ngày bắt đầu *', value: _start, onChanged: (v) => _start = v),
        gap,
        DateInput(label: 'Thời hạn hoàn thành', value: _due, onChanged: (v) => _due = v),
        if (widget.manage) ...[
          gap,
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'internal', label: Text('Nội bộ')),
              ButtonSegment(value: 'customer', label: Text('Khách hàng')),
            ],
            selected: {_origin},
            onSelectionChanged: (v) => setState(() => _origin = v.first),
          ),
        ],
        if (showCustomer) ...[
          gap,
          TextField(
            controller: _custName,
            decoration: const InputDecoration(labelText: 'Tên khách hàng'),
          ),
          gap,
          TextField(
            controller: _custContact,
            decoration: const InputDecoration(labelText: 'Liên hệ khách (SĐT / email)'),
          ),
        ],
        gap,
        if (_canAssign) ...[
          Text(
            widget.manage ? 'Giao cho (chạm ★ để chọn nhóm trưởng)' : 'Giao cho (chạm ★ để chọn nhóm trưởng; không chọn ai = tự nhận)',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          for (final m in members)
            Builder(
              builder: (_) {
                final uid = '${m['user_id']}';
                final on = _assignees.contains(uid);
                return CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: on,
                  onChanged: (_) => _toggle(uid),
                  title: Text('${m['full_name']}'),
                  secondary: on
                      ? IconButton(
                          tooltip: 'Đặt làm nhóm trưởng',
                          icon: Icon(_lead == uid ? Icons.star : Icons.star_border, color: _lead == uid ? Colors.amber.shade700 : null),
                          onPressed: () => setState(() => _lead = uid),
                        )
                      : null,
                );
              },
            ),
        ] else
          Text(
            'Việc khách hàng — bạn sẽ tự nhận và là nhóm trưởng. Nếu không tự xử lý được, hãy "Đẩy cấp trên" sau khi tạo.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        gap,
        Wrap(
          spacing: 6,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final f in _files) InputChip(label: Text(f.name), onDeleted: () => setState(() => _files.remove(f))),
            ActionChip(
              avatar: const Icon(Icons.attach_file, size: 18),
              label: Text(widget.task == null ? 'Đính kèm tệp' : 'Thêm tệp'),
              onPressed: () async {
                final r = await FilePicker.pickFiles();
                if (r.isNotEmpty) setState(() => _files.addAll(r));
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : (widget.task == null ? 'Tạo việc' : 'Cập nhật'))),
      ],
    );
  }
}
