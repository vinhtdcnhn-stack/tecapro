import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../help/help_panel.dart' show HelpButton;

import '../../core/api/api_client.dart';
import '../../core/data/common_providers.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/pickers.dart';
import 'ap_builder_fields.dart';
import 'ap_builder_steps.dart';
import 'ap_data.dart';

Future<void> openFormBuilder(BuildContext context, String formId) =>
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(builder: (_) => ApFormBuilderPage(formId: formId)));

/// Chuẩn hóa cấu hình bước từ API về dạng sửa được (như `FormBuilder` web).
Json apStepFromApi(Json s) => {
  'name': s['name'] ?? '',
  'rule': s['rule'] ?? 'any',
  'approver_source': s['approver_source'] ?? 'fixed',
  'approvers': [
    for (final a in (s['approvers'] as List? ?? const [])) {'approver_type': (a as Map)['approver_type'], 'approver_ref': '${a['approver_ref']}'},
  ],
  'condition_mode': s['condition_mode'] ?? 'always',
  'condition_positions': [for (final p in (s['condition_positions'] is List ? s['condition_positions'] as List : const [])) '$p'],
};

/// Lỗi cấu hình trước khi lưu (null = hợp lệ).
String? apBuilderError(List<Json> fields, List<Json> steps) {
  for (final f in fields) {
    if ('${f['label'] ?? ''}'.trim().isEmpty || '${f['field_key'] ?? ''}'.trim().isEmpty) return 'Mỗi trường cần nhãn và khóa.';
  }
  for (final s in steps) {
    if ('${s['name'] ?? ''}'.trim().isEmpty) return 'Mỗi bước duyệt cần có tên.';
    if ((s['approver_source'] ?? 'fixed') == 'fixed' && (s['approvers'] as List? ?? const []).isEmpty) {
      return 'Bước "${s['name']}" cần ít nhất một người duyệt.';
    }
  }
  return null;
}

/// Cấu hình 1 loại đơn (bản app của `FormBuilder`): trường, chuỗi bước duyệt, phòng ban được
/// dùng, người theo dõi — lưu cả 4 phần một lượt.
class ApFormBuilderPage extends ConsumerWidget {
  const ApFormBuilderPage({super.key, required this.formId});
  final String formId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(apFormProvider(formId));
    if (async.hasValue) return _Builder(key: ValueKey(async.requireValue), form: async.requireValue);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cấu hình loại đơn'),
        actions: const [HelpButton(pageId: 'approval-forms')],
      ),
      body: AsyncView<Json>(value: async, onRetry: () => ref.invalidate(apFormProvider(formId)), data: (_) => const SizedBox.shrink()),
    );
  }
}

class _Builder extends ConsumerStatefulWidget {
  const _Builder({super.key, required this.form});
  final Json form;

  @override
  ConsumerState<_Builder> createState() => _BuilderState();
}

class _BuilderState extends ConsumerState<_Builder> {
  late final List<Json> _fields = [for (final f in (widget.form['fields'] as List? ?? const [])) Map<String, dynamic>.from(f as Map)];
  late final List<Json> _steps = [for (final s in (widget.form['steps'] as List? ?? const [])) apStepFromApi(Map<String, dynamic>.from(s as Map))];
  late List<String> _followers = [for (final f in (widget.form['followers'] as List? ?? const [])) '${(f as Map)['user_id']}'];
  late List<String> _depts = [for (final d in (widget.form['departments'] as List? ?? const [])) '${(d as Map)['department_id']}'];
  bool _busy = false;

  void _touch() => setState(() {});

  ApMoveButtons _move(List<Json> list, int i) => ApMoveButtons(
    onUp: i == 0 ? null : () => setState(() => list.insert(i - 1, list.removeAt(i))),
    onDown: i == list.length - 1 ? null : () => setState(() => list.insert(i + 1, list.removeAt(i))),
    onRemove: () => setState(() => list.removeAt(i)),
  );

  Future<void> _save() async {
    final err = apBuilderError(_fields, _steps);
    if (err != null) return showApiError(context, err);
    setState(() => _busy = true);
    final api = ref.read(apiProvider);
    final id = widget.form['id'];
    try {
      await api.put<dynamic>(
        '/approvals/forms/$id/fields',
        data: {
          'fields': [
            for (final f in _fields)
              {
                for (final e in f.entries)
                  if (e.key != '_autoKey' && e.key != 'id') e.key: e.value,
              },
          ],
        },
      );
      await api.put<dynamic>('/approvals/forms/$id/steps', data: {'steps': _steps});
      await api.put<dynamic>('/approvals/forms/$id/followers', data: {'user_ids': _followers.map(int.parse).toList()});
      await api.put<dynamic>('/approvals/forms/$id/departments', data: {'department_ids': _depts.map(int.parse).toList()});
      ref.invalidate(apFormsProvider);
      ref.invalidate(apFormOptionsProvider);
      ref.invalidate(apSchemaProvider);
      ref.invalidate(apPreviewProvider);
      if (mounted) showOk(context, 'Đã lưu cấu hình loại đơn.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _head(String title, {VoidCallback? onAdd, String addLabel = ''}) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 6),
    child: Row(
      children: [
        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
        if (onAdd != null) TextButton.icon(onPressed: onAdd, icon: const Icon(Icons.add), label: Text(addLabel)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final f = widget.form;
    final depts = ref.watch(departmentsProvider).value ?? const [];
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Scaffold(
      appBar: AppBar(
        title: Text('${'${f['icon'] ?? ''}'.isEmpty ? '' : '${f['icon']} '}${f['name'] ?? ''}'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.tonal(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : 'Lưu cấu hình')),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          _head(
            'Các trường của đơn',
            addLabel: 'Thêm trường',
            onAdd: () => setState(() => _fields.add({'label': '', 'field_key': '', 'field_type': 'text', 'is_required': false, '_autoKey': true})),
          ),
          if (_fields.isEmpty) const Text('Chưa có trường nào.'),
          for (final (i, x) in _fields.indexed) ApFieldCard(key: ObjectKey(x), index: i, field: x, onChanged: _touch, move: _move(_fields, i)),
          _head(
            'Chuỗi bước duyệt (tuần tự)',
            addLabel: 'Thêm bước',
            onAdd: () => setState(
              () => _steps.add({
                'name': 'Cấp duyệt ${_steps.length + 1}',
                'rule': 'any',
                'approver_source': 'fixed',
                'approvers': <Json>[],
                'condition_mode': 'always',
                'condition_positions': <String>[],
              }),
            ),
          ),
          if (_steps.isEmpty) const Text('Chưa có bước duyệt nào.'),
          for (final (i, s) in _steps.indexed) ApStepCard(key: ObjectKey(s), index: i, step: s, onChanged: _touch, move: _move(_steps, i)),
          _head('Phòng ban được dùng'),
          Text('Chỉ nhân sự thuộc các phòng ban được chọn mới tạo được loại đơn này. Để trống = áp dụng cho mọi phòng ban.', style: muted),
          const SizedBox(height: 8),
          ApMultiPick(
            label: 'Phòng ban',
            items: [for (final d in depts) PickItem('${d['id']}', '${d['name'] ?? '#${d['id']}'}', sub: d['code'] as String?)],
            ids: _depts,
            onChanged: (ids) => setState(() => _depts = ids),
          ),
          _head('Người theo dõi'),
          Text('Những người này được xem đề xuất và nhận thông báo về diễn biến. Người gửi không thay đổi được.', style: muted),
          const SizedBox(height: 8),
          UserMultiField(label: 'Người theo dõi', ids: _followers, onChanged: (ids) => setState(() => _followers = ids)),
        ],
      ),
    );
  }
}
