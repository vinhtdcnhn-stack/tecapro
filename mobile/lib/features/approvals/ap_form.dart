import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/pickers.dart';
import 'ap_data.dart';
import 'ap_fields.dart';

/// Tạo đơn mới hoặc sửa đơn nháp ([existing] = chi tiết đầy đủ). Trả id đơn khi đã lưu/gửi.
Future<Object?> openApprovalForm(BuildContext context, {Json? existing}) => showRecordSheet<Object?>(
  context,
  title: existing == null ? 'Tạo đơn mới' : 'Sửa đơn nháp',
  builder: (_) => ApRequestForm(existing: existing),
);

class ApRequestForm extends ConsumerStatefulWidget {
  const ApRequestForm({super.key, this.existing});
  final Json? existing;

  @override
  ConsumerState<ApRequestForm> createState() => _ApRequestFormState();
}

class _ApRequestFormState extends ConsumerState<ApRequestForm> {
  Json get _e => widget.existing ?? const {};
  bool get _isEdit => widget.existing != null;
  late String _formId = _e['form_id'] == null ? '' : '${_e['form_id']}';
  late final _title = TextEditingController(text: '${_e['title'] ?? ''}');
  late Json _values = _e['form_data'] is Map ? Map<String, dynamic>.from(_e['form_data'] as Map) : {};
  final Map<String, List<String>> _picked = {};
  List<PlatformFile> _files = [];
  bool _busy = false;
  Object? _createdId; // đơn đã tạo nhưng bước sau (tải tệp / gửi) lỗi → lần sau chỉ cập nhật

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _persist(bool submit, List<Json> fields, List<Json> steps) async {
    if (_formId.isEmpty) return showApiError(context, 'Hãy chọn loại đơn.');
    final err = apValidate(title: _title.text, fields: fields, values: _values, submit: submit, previewSteps: steps, picked: _picked);
    if (err != null) return showApiError(context, err);
    setState(() => _busy = true);
    final api = ref.read(apiProvider);
    Object? id = _e['id'] ?? _createdId;
    try {
      final body = {'title': _title.text.trim(), 'form_data': _values};
      if (id != null) {
        await api.put<dynamic>('/approvals/requests/$id', data: body);
      } else {
        final r = await api.post<Map>('/approvals/requests', data: {'form_id': int.tryParse(_formId) ?? _formId, ...body});
        id = _createdId = r['id'];
      }
      for (final f in [..._files]) {
        await api.upload<dynamic>(
          '/approvals/requests/$id/attachments',
          files: {
            'file': [(f.name, await f.readAsBytes())],
          },
        );
        _files = [..._files]..remove(f);
      }
      if (submit) {
        await api.post<dynamic>(
          '/approvals/requests/$id/submit',
          data: {
            'stepApprovers': {
              for (final e in _picked.entries) e.key: [for (final u in e.value) int.tryParse(u) ?? u],
            },
          },
        );
      }
      apInvalidate(ref, id);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (!mounted) return;
      if (_createdId != null) apInvalidate(ref);
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final schema = _formId.isEmpty ? null : ref.watch(apSchemaProvider(_formId));
    final preview = _formId.isEmpty ? null : ref.watch(apPreviewProvider(_formId));
    final fields = [for (final f in (schema?.value?['fields'] as List? ?? const [])) Map<String, dynamic>.from(f as Map)];
    final followers = schema?.value?['followers'] as List? ?? const [];
    final steps = [for (final s in (preview?.value?['steps'] as List? ?? const [])) Map<String, dynamic>.from(s as Map)];
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_isEdit) ...[
          ref
              .watch(apFormOptionsProvider)
              .when(
                data: (forms) => PickField(
                  label: 'Loại đơn',
                  items: [
                    for (final f in forms) PickItem('${f['id']}', apFormLabel({'form_icon': f['icon'], 'form_name': f['name']})),
                  ],
                  value: _formId,
                  onChanged: (v) => setState(() {
                    _formId = v;
                    _values = {};
                    _picked.clear();
                  }),
                ),
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text(errorText(e)),
              ),
          gap,
        ],
        TextField(
          controller: _title,
          decoration: const InputDecoration(labelText: 'Tiêu đề', hintText: 'Tiêu đề ngắn gọn'),
        ),
        gap,
        if (schema?.isLoading ?? false) const LinearProgressIndicator(),
        if (fields.isNotEmpty)
          ApDynamicFields(
            key: ValueKey('fields-$_formId'),
            fields: fields,
            values: _values,
            onChanged: (k, v) => setState(() => _values = {..._values, k: v}),
            files: _files,
            onFiles: (fs) => setState(() => _files = fs),
          ),
        if (preview?.value != null) _ChainPreview(preview: preview!.value!, picked: _picked, onPick: (id, ids) => setState(() => _picked[id] = ids)),
        if (followers.isNotEmpty) ...[
          gap,
          Text('Người theo dõi', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [for (final f in followers) Chip(label: Text('${(f as Map)['full_name']}'), visualDensity: VisualDensity.compact)],
          ),
        ],
        const SizedBox(height: 16),
        Row(
          children: [
            const Spacer(),
            OutlinedButton(onPressed: _busy ? null : () => _persist(false, fields, steps), child: const Text('Lưu nháp')),
            const SizedBox(width: 8),
            FilledButton(onPressed: _busy ? null : () => _persist(true, fields, steps), child: Text(_busy ? 'Đang xử lý…' : 'Gửi duyệt')),
          ],
        ),
      ],
    );
  }
}

/// Quy trình duyệt áp dụng cho người đang lập đơn; bước "người gửi tự chọn" có ô chọn người.
class _ChainPreview extends StatelessWidget {
  const _ChainPreview({required this.preview, required this.picked, required this.onPick});
  final Json preview;
  final Map<String, List<String>> picked;
  final void Function(String stepId, List<String> ids) onPick;

  @override
  Widget build(BuildContext context) {
    final steps = preview['steps'] as List? ?? const [];
    final skipped = preview['skipped'] as List? ?? const [];
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Card(
      margin: const EdgeInsets.only(top: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Quy trình duyệt áp dụng cho bạn', style: Theme.of(context).textTheme.titleSmall),
            if (preview['autoApproved'] == true)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text('Không có cấp nào cần duyệt với chức danh của bạn — đơn sẽ được duyệt ngay khi gửi.'),
              ),
            for (final (i, raw) in steps.indexed) ...[
              const SizedBox(height: 8),
              Builder(
                builder: (_) {
                  final s = Map<String, dynamic>.from(raw as Map);
                  final names = [for (final a in (s['approvers'] as List? ?? const [])) '${(a as Map)['full_name'] ?? ''}']
                      .where((n) => n.isNotEmpty)
                      .join(', ');
                  final src = s['approver_source'];
                  final desc = switch (src) {
                    'direct_manager' => 'Quản lý trực tiếp của bạn${names.isEmpty ? '' : ': $names'}',
                    'fixed' => names.isEmpty ? '(chưa cấu hình)' : names,
                    _ => 'Bạn tự chọn người duyệt',
                  };
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('${i + 1}. ${s['name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(desc, style: muted),
                      if (s['unresolved'] == true) Text('Chưa gán quản lý trực tiếp — không gửi được', style: TextStyle(color: Colors.red.shade700)),
                      if (src == 'requester_pick')
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: UserMultiField(
                            label: 'Người duyệt',
                            ids: picked['${s['step_id']}'] ?? const [],
                            onChanged: (ids) => onPick('${s['step_id']}', ids),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
            if (skipped.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Bỏ qua với chức danh của bạn: ${skipped.map((s) => (s as Map)['name']).join(', ')}', style: muted),
              ),
          ],
        ),
      ),
    );
  }
}
