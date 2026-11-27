import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/data/common_providers.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/date_input.dart';
import '../../core/ui/pickers.dart';
import 'td_data.dart';

/// Form đầu việc checklist của gói ([tenderId]) hoặc đầu việc MẪU ([tenderId] = null; mẫu chỉ
/// có tên / mô tả / phòng ban mặc định). [parentId] = thêm việc con. Trả true khi đã lưu.
Future<bool> openTenderItemForm(BuildContext context, {String? tenderId, Json? item, String? parentId}) async {
  final tpl = tenderId == null;
  final title = item != null
      ? (tpl ? 'Sửa đầu việc mẫu' : 'Sửa đầu việc')
      : parentId != null
      ? (tpl ? 'Thêm việc con (mẫu)' : 'Thêm việc con')
      : (tpl ? 'Thêm đầu việc mẫu' : 'Thêm đầu việc');
  final r = await showRecordSheet<bool>(
    context,
    title: title,
    builder: (_) => _ItemForm(tenderId: tenderId, item: item, parentId: parentId),
  );
  return r == true;
}

class _ItemForm extends ConsumerStatefulWidget {
  const _ItemForm({this.tenderId, this.item, this.parentId});
  final String? tenderId;
  final Json? item;
  final String? parentId;

  @override
  ConsumerState<_ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends ConsumerState<_ItemForm> {
  Json get _i => widget.item ?? const {};
  bool get _tpl => widget.tenderId == null;
  late final _title = TextEditingController(text: '${_i['title'] ?? ''}');
  late final _desc = TextEditingController(text: '${_i['description'] ?? ''}');
  late String _dept = '${_i['department_id'] ?? ''}';
  late String _assignee = '${_i['assignee_id'] ?? ''}';
  late String? _due = '${_i['due_date'] ?? ''}'.length >= 10 ? '${_i['due_date']}'.substring(0, 10) : null;
  String? _err;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_title.text.trim().isEmpty) return setState(() => _err = 'Tên đầu việc không được để trống.');
    setState(() {
      _saving = true;
      _err = null;
    });
    final body = <String, dynamic>{
      'title': _title.text.trim(),
      'description': _desc.text,
      'department_id': _dept,
      if (!_tpl) ...{'assignee_id': _assignee, 'due_date': _due ?? ''},
      if (widget.item == null && widget.parentId != null) 'parent_item_id': widget.parentId,
    };
    final base = _tpl ? '/tender/checklist-template' : '/tender/checklist';
    try {
      final api = ref.read(apiProvider);
      if (widget.item != null) {
        await api.put<dynamic>('$base/${_i['id']}', data: body);
      } else {
        await api.post<dynamic>(_tpl ? base : '/tender/${widget.tenderId}/checklist', data: body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final depts = ref.watch(departmentsProvider).value ?? const [];
    final users = ref.watch(usersProvider).value ?? const [];
    // Chỉ hiện nhân sự thuộc phòng ban đã chọn (chưa chọn → tất cả); giữ người đang phụ trách.
    final pool = _dept.isEmpty ? users : users.where((u) => '${u['department_id']}' == _dept).toList();
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_err != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        TextField(
          controller: _title,
          autofocus: widget.item == null,
          decoration: const InputDecoration(labelText: 'Tên đầu việc *'),
        ),
        gap,
        TextField(
          controller: _desc,
          minLines: 2,
          maxLines: null,
          decoration: const InputDecoration(labelText: 'Mô tả'),
        ),
        gap,
        PickField(
          label: _tpl ? 'Phòng ban mặc định' : 'Phòng ban chuyên môn',
          items: [const PickItem('', '—'), for (final d in depts) PickItem('${d['id']}', '${d['name'] ?? ''}')],
          value: _dept,
          onChanged: (v) => setState(() {
            _dept = v;
            final ok = v.isEmpty || users.any((u) => '${u['id']}' == _assignee && '${u['department_id']}' == v);
            if (!ok) _assignee = '';
          }),
        ),
        if (!_tpl) ...[
          gap,
          PickField(
            label: 'Người phụ trách',
            items: [
              const PickItem('', '—'),
              for (final u in selectableUsers(pool, [_assignee])) PickItem('${u['id']}', userLabel(u), sub: u['department_name'] as String?),
            ],
            value: _assignee,
            onChanged: (v) => setState(() => _assignee = v),
          ),
          gap,
          DateInput(label: 'Hạn', value: _due, onChanged: (v) => setState(() => _due = v)),
        ],
        const SizedBox(height: 16),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Đang lưu…' : 'Lưu')),
      ],
    );
  }
}

/// Hỏi lý do (bắt buộc / tùy chọn). Trả null khi hủy.
Future<String?> tdAskText(BuildContext context, String title, {String label = 'Lý do', bool required = true}) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctl,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          decoration: InputDecoration(labelText: label),
          onChanged: (_) => setS(() {}),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: required && ctl.text.trim().isEmpty ? null : () => Navigator.pop(ctx, ctl.text.trim()),
            child: const Text('Đồng ý'),
          ),
        ],
      ),
    ),
  );
}

/// Tên đầu việc kèm thụt lề theo cấp (cây checklist / mẫu).
Widget tdIndent(int level, Widget child) => Padding(
  padding: EdgeInsets.only(left: level * 16.0),
  child: child,
);

/// Gọi 1 thao tác ghi + báo lỗi; trả true nếu thành công.
Future<bool> tdRun(BuildContext context, Future<void> Function() f) async {
  try {
    await f();
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}
