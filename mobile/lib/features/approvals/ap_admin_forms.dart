import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'ap_builder.dart';
import 'ap_data.dart';

/// Quản trị loại đơn (bản app của `FormList`, bỏ "Xuất Excel"): thêm/sửa/xóa loại đơn, chạm
/// mở trang cấu hình trường + bước duyệt.
class ApFormList extends ConsumerWidget {
  const ApFormList({super.key});

  Future<void> _remove(BuildContext context, WidgetRef ref, Json f) async {
    if (!await confirm(context, 'Xóa loại đơn "${f['name']}"?', ok: 'Xóa', danger: true) || !context.mounted) return;
    try {
      await ref.read(apiProvider).delete<dynamic>('/approvals/forms/${f['id']}');
      ref.invalidate(apFormsProvider);
      ref.invalidate(apFormOptionsProvider);
    } catch (e) {
      if (context.mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView<List<Json>>(
      value: ref.watch(apFormsProvider),
      onRetry: () => ref.invalidate(apFormsProvider),
      data: (forms) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'ap-form-add',
          onPressed: () => _openMeta(context),
          icon: const Icon(Icons.add),
          label: const Text('Thêm loại đơn'),
        ),
        body: AdaptiveTable<Json>(
          rows: forms,
          titleLabel: 'Loại đơn',
          titleFlex: 4,
          trailingLabel: 'Tình trạng',
          onRefresh: () async => ref.invalidate(apFormsProvider),
          header: forms.isEmpty
              ? const Padding(
                  padding: EdgeInsets.only(top: 32),
                  child: EmptyView(message: 'Chưa có loại đơn nào. Bấm "Thêm loại đơn".'),
                )
              : null,
          title: (f) => '${'${f['icon'] ?? ''}'.isEmpty ? '📄' : f['icon']} ${f['name'] ?? ''}',
          subtitle: (f) => '${f['code'] ?? ''} · ${f['field_count'] ?? 0} trường · ${f['step_count'] ?? 0} bước duyệt',
          trailing: (f) =>
              f['is_active'] == false ? CinPill('Ngừng dùng', apStatusColor('cancelled')) : CinPill('Đang dùng', apStatusColor('approved')),
          onTap: (f) => openFormBuilder(context, '${f['id']}'),
          wrap: (f, child) => CopyMenu(
            title: '${f['name'] ?? ''}',
            text: () => '📄 Loại đơn ${f['name']} (${f['code']}) — ${f['field_count'] ?? 0} trường, ${f['step_count'] ?? 0} bước duyệt',
            extra: [
              CopyMenuAction(Icons.tune, 'Cấu hình trường & bước duyệt', () => openFormBuilder(context, '${f['id']}')),
              CopyMenuAction(Icons.edit_outlined, 'Sửa thông tin', () => _openMeta(context, f)),
              CopyMenuAction(Icons.delete_outline, 'Xóa loại đơn', () => _remove(context, ref, f)),
            ],
            child: child,
          ),
          columns: const [],
        ),
      ),
    );
  }

  Future<void> _openMeta(BuildContext context, [Json? f]) => showRecordSheet<void>(
    context,
    title: f == null ? 'Thêm loại đơn' : 'Sửa loại đơn',
    builder: (_) => _FormMeta(form: f),
  );
}

const _iconPresets = ['🏖️', '🤒', '💰', '🧾', '🛒', '✈️', '🚗', '🕒', '📝', '📄', '✍️', '🔧', '📦', '🎓', '🏥', '🏢'];

/// Thông tin chung của loại đơn: mã (khóa khi sửa), tên, icon, mô tả, thứ tự, đang dùng.
class _FormMeta extends ConsumerStatefulWidget {
  const _FormMeta({this.form});
  final Json? form;

  @override
  ConsumerState<_FormMeta> createState() => _FormMetaState();
}

class _FormMetaState extends ConsumerState<_FormMeta> {
  Json get _f => widget.form ?? const {};
  late final _code = TextEditingController(text: '${_f['code'] ?? ''}');
  late final _name = TextEditingController(text: '${_f['name'] ?? ''}');
  late final _icon = TextEditingController(text: '${_f['icon'] ?? ''}');
  late final _desc = TextEditingController(text: '${_f['description'] ?? ''}');
  late final _sort = TextEditingController(text: '${_f['sort_order'] ?? 0}');
  late bool _active = _f['is_active'] != false;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_code, _name, _icon, _desc, _sort]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final isNew = widget.form == null;
    if (_name.text.trim().isEmpty || (isNew && _code.text.trim().isEmpty)) return showApiError(context, 'Mã và tên không được để trống.');
    setState(() => _busy = true);
    final body = {
      ..._f,
      'code': _code.text.trim(),
      'name': _name.text.trim(),
      'icon': _icon.text.trim(),
      'description': _desc.text.trim(),
      'sort_order': int.tryParse(_sort.text.trim()) ?? 0,
      'is_active': _active,
    };
    try {
      final api = ref.read(apiProvider);
      isNew ? await api.post<dynamic>('/approvals/forms', data: body) : await api.put<dynamic>('/approvals/forms/${_f['id']}', data: body);
      ref.invalidate(apFormsProvider);
      ref.invalidate(apFormOptionsProvider);
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _code,
          enabled: widget.form == null,
          decoration: const InputDecoration(labelText: 'Mã loại đơn', hintText: 'VD: LEAVE'),
        ),
        gap,
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Tên hiển thị', hintText: 'VD: Đơn xin nghỉ phép'),
        ),
        gap,
        Text('Icon (chọn hoặc gõ emoji)', style: Theme.of(context).textTheme.titleSmall),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final ic in _iconPresets)
              ChoiceChip(
                label: Text(ic, style: const TextStyle(fontSize: 18)),
                selected: _icon.text == ic,
                onSelected: (_) => setState(() => _icon.text = ic),
              ),
            SizedBox(
              width: 90,
              child: TextField(
                controller: _icon,
                maxLength: 4,
                decoration: const InputDecoration(hintText: 'tự gõ', counterText: '', isDense: true),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        gap,
        TextField(
          controller: _desc,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Mô tả'),
        ),
        gap,
        TextField(
          controller: _sort,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Thứ tự hiển thị (nhỏ lên trước)'),
        ),
        if (widget.form != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Đang dùng'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : 'Lưu')),
      ],
    );
  }
}
