import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/common_providers.dart';
import '../../core/ui/date_input.dart';
import '../../core/ui/money_input.dart';
import '../../core/ui/pickers.dart';
import 'ap_data.dart';

/// Các trường của đơn ở chế độ nhập (bản app của `DynamicFields`). [values] theo field_key;
/// trường kiểu "Tệp" dùng [files] tạm (tải lên sau khi lưu đơn).
class ApDynamicFields extends ConsumerWidget {
  const ApDynamicFields({super.key, required this.fields, required this.values, required this.onChanged, required this.files, required this.onFiles});
  final List<Json> fields;
  final Json values;
  final void Function(String key, Object? value) onChanged;
  final List<PlatformFile> files;
  final ValueChanged<List<PlatformFile>> onFiles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(usersProvider).value ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [for (final f in fields) Padding(padding: const EdgeInsets.only(bottom: 12), child: _control(context, f, users))],
    );
  }

  Widget _control(BuildContext context, Json f, List<Json> users) {
    final key = '${f['field_key']}';
    final label = f['is_required'] == true ? '${f['label']} *' : '${f['label']}';
    final v = values[key];
    void set(Object? val) => onChanged(key, val);
    switch (f['field_type']) {
      case 'textarea':
        return TextFormField(
          key: ValueKey('ap-$key'),
          initialValue: '${v ?? ''}',
          minLines: 2,
          maxLines: 6,
          decoration: InputDecoration(labelText: label),
          onChanged: set,
        );
      case 'number':
        return TextFormField(
          key: ValueKey('ap-$key'),
          initialValue: '${v ?? ''}',
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          decoration: InputDecoration(labelText: label),
          onChanged: set,
        );
      case 'money':
        final cur = apCurrency(f['config']);
        return MoneyInput(label: label, value: v, integer: cur == 'VND', suffix: cur == 'VND' ? '₫' : cur, onChanged: set);
      case 'date':
        return DateInput(label: label, value: v is String && v.isNotEmpty ? v : null, onChanged: set);
      case 'date_range':
        final r = v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{'from': '', 'to': ''};
        String? iso(Object? x) => x is String && x.isNotEmpty ? x : null;
        return InputDecorator(
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          child: Row(
            children: [
              Expanded(
                child: DateInput(label: 'Từ', value: iso(r['from']), onChanged: (x) => set({...r, 'from': x ?? ''})),
              ),
              const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Text('→')),
              Expanded(
                child: DateInput(label: 'Đến', value: iso(r['to']), onChanged: (x) => set({...r, 'to': x ?? ''})),
              ),
            ],
          ),
        );
      case 'select':
        final opts = [for (final o in (f['options'] as List? ?? const [])) '$o'];
        return DropdownButtonFormField<String>(
          initialValue: opts.contains('$v') ? '$v' : '',
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: [
            const DropdownMenuItem(value: '', child: Text('— Chọn —')),
            for (final o in opts) DropdownMenuItem(value: o, child: Text(o)),
          ],
          onChanged: (x) => set(x ?? ''),
        );
      case 'checkbox':
        return CheckboxListTile(
          value: v == true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(label),
          onChanged: (x) => set(x == true),
        );
      case 'user':
        return PickField(
          label: label,
          items: [
            const PickItem('', '— Chọn nhân viên —'),
            for (final u in selectableUsers(users, [v])) PickItem('${u['id']}', userLabel(u), sub: u['email'] as String?),
          ],
          value: '${v ?? ''}',
          onChanged: set,
        );
      case 'file':
        return InputDecorator(
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          child: Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final file in files) InputChip(label: Text(file.name), onDeleted: () => onFiles([...files]..remove(file))),
              ActionChip(
                avatar: const Icon(Icons.attach_file, size: 18),
                label: const Text('Chọn tệp'),
                onPressed: () async {
                  final r = await FilePicker.pickFiles();
                  if (r.isNotEmpty) onFiles([...files, ...r]);
                },
              ),
            ],
          ),
        );
      case 'table':
        return _TableField(
          label: label,
          columns: apTableColumns(f),
          rows: v is List ? [for (final e in v) Map<String, dynamic>.from(e as Map)] : [],
          onChanged: set,
        );
      default:
        return TextFormField(
          key: ValueKey('ap-$key'),
          initialValue: '${v ?? ''}',
          decoration: InputDecoration(labelText: label),
          onChanged: set,
        );
    }
  }
}

/// Trường "Bảng": mỗi dòng là 1 thẻ có ô nhập theo cột admin định nghĩa + nút xóa dòng.
class _TableField extends StatefulWidget {
  const _TableField({required this.label, required this.columns, required this.rows, required this.onChanged});
  final String label;
  final List<Json> columns;
  final List<Json> rows;
  final ValueChanged<List<Json>> onChanged;

  @override
  State<_TableField> createState() => _TableFieldState();
}

class _TableFieldState extends State<_TableField> {
  // Khóa ổn định cho từng dòng để xóa dòng giữa không làm lệch ô đang nhập.
  late final List<int> _keys = List.generate(widget.rows.length, (i) => i);
  late int _next = widget.rows.length;

  void _emit(List<Json> rows) => widget.onChanged(rows);

  @override
  Widget build(BuildContext context) {
    final rows = widget.rows;
    while (_keys.length < rows.length) {
      _keys.add(_next++);
    }
    if (widget.columns.isEmpty) {
      return InputDecorator(
        decoration: InputDecoration(labelText: widget.label),
        child: const Text('Bảng chưa được cấu hình cột.'),
      );
    }
    return InputDecorator(
      decoration: InputDecoration(labelText: widget.label, border: const OutlineInputBorder()),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rows.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 6), child: Text('Chưa có dòng nào.')),
          for (final (ri, row) in rows.indexed)
            Card(
              key: ValueKey('row-${_keys[ri]}'),
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 4, 4, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text('Dòng ${ri + 1}', style: Theme.of(context).textTheme.labelLarge),
                        const Spacer(),
                        IconButton(
                          tooltip: 'Xóa dòng',
                          icon: const Icon(Icons.close, size: 18),
                          onPressed: () {
                            _keys.removeAt(ri);
                            _emit([...rows]..removeAt(ri));
                          },
                        ),
                      ],
                    ),
                    for (final c in widget.columns)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, right: 6),
                        child: _cell(
                          c,
                          row,
                          (val) => _emit([
                            for (final (i, r) in rows.indexed) i == ri ? {...r, '${c['key']}': val} : r,
                          ]),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => _emit([...rows, <String, dynamic>{}]),
              icon: const Icon(Icons.add),
              label: const Text('Thêm dòng'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cell(Json c, Json row, ValueChanged<Object?> set) {
    final key = '${c['key']}';
    final label = '${c['label']}';
    final v = row[key];
    return switch (c['type']) {
      'money' => MoneyInput(label: '$label (${c['currency'] ?? 'VND'})', value: v, integer: '${c['currency'] ?? 'VND'}' == 'VND', onChanged: set),
      'date' => DateInput(label: label, value: v is String && v.isNotEmpty ? v : null, onChanged: (x) => set(x ?? '')),
      'number' => TextFormField(
        initialValue: '${v ?? ''}',
        keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
        decoration: InputDecoration(labelText: label, isDense: true),
        onChanged: set,
      ),
      _ => TextFormField(
        initialValue: '${v ?? ''}',
        decoration: InputDecoration(labelText: label, isDense: true),
        onChanged: set,
      ),
    };
  }
}
