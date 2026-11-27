import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import 'ap_data.dart';

const apFieldTypes = {
  'text': 'Văn bản ngắn',
  'textarea': 'Văn bản dài',
  'number': 'Số',
  'money': 'Số tiền',
  'date': 'Ngày',
  'date_range': 'Khoảng ngày',
  'select': 'Chọn một',
  'checkbox': 'Có / Không',
  'user': 'Nhân viên',
  'file': 'Tệp đính kèm',
  'table': 'Bảng (nhiều dòng)',
};
const apColumnTypes = {'text': 'Văn bản', 'number': 'Số', 'money': 'Số tiền', 'date': 'Ngày'};
const apCurrencies = ['VND', 'USD', 'EUR', 'JPY', 'CNY', 'SGD', 'GBP', 'THB', 'KRW', 'AUD'];

/// Nhãn → khóa trường (bỏ dấu, a-z0-9_) — giống `slugify` web.
String apSlug(String label) => foldVi(label).replaceAll(RegExp('[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');

/// Nút ↑ ↓ ✕ dùng chung cho dòng trường / bước duyệt.
class ApMoveButtons extends StatelessWidget {
  const ApMoveButtons({super.key, required this.onUp, required this.onDown, required this.onRemove});
  final VoidCallback? onUp, onDown;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      IconButton(visualDensity: VisualDensity.compact, tooltip: 'Lên', onPressed: onUp, icon: const Icon(Icons.arrow_upward, size: 18)),
      IconButton(visualDensity: VisualDensity.compact, tooltip: 'Xuống', onPressed: onDown, icon: const Icon(Icons.arrow_downward, size: 18)),
      IconButton(
        visualDensity: VisualDensity.compact,
        tooltip: 'Xóa',
        onPressed: onRemove,
        icon: Icon(Icons.close, size: 18, color: Colors.red.shade700),
      ),
    ],
  );
}

/// 1 trường của đơn (map [field] sửa TẠI CHỖ rồi gọi [onChanged]): nhãn (tự sinh khóa khi khóa
/// đang tự động), khóa, kiểu, bắt buộc + tùy chọn theo kiểu (lựa chọn / loại tiền / cột bảng).
class ApFieldCard extends StatefulWidget {
  const ApFieldCard({super.key, required this.index, required this.field, required this.onChanged, required this.move});
  final int index;
  final Json field;
  final VoidCallback onChanged;
  final ApMoveButtons move;

  @override
  State<ApFieldCard> createState() => _ApFieldCardState();
}

class _ApFieldCardState extends State<ApFieldCard> {
  Json get _f => widget.field;
  late final _label = TextEditingController(text: '${_f['label'] ?? ''}');
  late final _key = TextEditingController(text: '${_f['field_key'] ?? ''}');
  late final _opts = TextEditingController(text: [for (final o in (_f['options'] as List? ?? const [])) '$o'].join(', '));

  @override
  void dispose() {
    _label.dispose();
    _key.dispose();
    _opts.dispose();
    super.dispose();
  }

  void _set(String k, Object? v) {
    _f[k] = v;
    widget.onChanged();
  }

  Json get _config => _f['config'] is Map ? Map<String, dynamic>.from(_f['config'] as Map) : <String, dynamic>{};

  @override
  Widget build(BuildContext context) {
    final type = '${_f['field_type'] ?? 'text'}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('Trường ${widget.index + 1}', style: Theme.of(context).textTheme.labelLarge),
                const Spacer(),
                widget.move,
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _label,
                    decoration: const InputDecoration(labelText: 'Nhãn trường', hintText: 'vd: Lý do', isDense: true),
                    onChanged: (v) {
                      _f['label'] = v;
                      if ('${_f['field_key'] ?? ''}'.isEmpty || _f['_autoKey'] == true) {
                        _key.text = _f['field_key'] = apSlug(v);
                        _f['_autoKey'] = true;
                      }
                      widget.onChanged();
                    },
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _key,
                          decoration: const InputDecoration(labelText: 'Khóa', isDense: true),
                          onChanged: (v) {
                            _f['_autoKey'] = false;
                            _set('field_key', v);
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: apFieldTypes.containsKey(type) ? type : 'text',
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'Kiểu', isDense: true),
                          items: [for (final e in apFieldTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                          onChanged: (v) => setState(() => _set('field_type', v)),
                        ),
                      ),
                    ],
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text('Bắt buộc'),
                    value: _f['is_required'] == true,
                    onChanged: (v) => setState(() => _set('is_required', v == true)),
                  ),
                  if (type == 'select')
                    TextField(
                      controller: _opts,
                      decoration: const InputDecoration(
                        labelText: 'Các lựa chọn, phân tách bằng dấu phẩy',
                        hintText: 'vd: Có, Không, Tùy',
                        isDense: true,
                      ),
                      onChanged: (v) => _set('options', v.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList()),
                    ),
                  if (type == 'money')
                    DropdownButtonFormField<String>(
                      initialValue: apCurrency(_f['config']),
                      decoration: const InputDecoration(labelText: 'Loại tiền', isDense: true),
                      items: [for (final c in apCurrencies) DropdownMenuItem(value: c, child: Text(c))],
                      onChanged: (v) => _set('config', {..._config, 'currency': v}),
                    ),
                  if (type == 'table') _ColumnsEditor(field: _f, onChanged: () => setState(widget.onChanged)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Các cột của trường "Bảng" (lưu ở field.config.columns).
class _ColumnsEditor extends StatelessWidget {
  const _ColumnsEditor({required this.field, required this.onChanged});
  final Json field;
  final VoidCallback onChanged;

  List<Json> get _cols {
    final cfg = field['config'] is Map ? Map<String, dynamic>.from(field['config'] as Map) : <String, dynamic>{};
    final cols = [for (final c in (cfg['columns'] as List? ?? const [])) c is Json ? c : Map<String, dynamic>.from(c as Map)];
    field['config'] = {...cfg, 'columns': cols};
    return cols;
  }

  @override
  Widget build(BuildContext context) {
    final cols = _cols;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            Text('Các cột của bảng', style: Theme.of(context).textTheme.titleSmall),
            const Spacer(),
            TextButton.icon(
              onPressed: () {
                cols.add({'label': '', 'key': '', 'type': 'text', '_auto': true});
                onChanged();
              },
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Thêm cột'),
            ),
          ],
        ),
        if (cols.isEmpty) const Text('Chưa có cột nào — thêm cột để người đề xuất nhập theo dòng.'),
        for (final c in cols)
          _ColumnRow(
            key: ObjectKey(c),
            col: c,
            onChanged: onChanged,
            onRemove: () {
              cols.remove(c);
              onChanged();
            },
          ),
      ],
    );
  }
}

class _ColumnRow extends StatefulWidget {
  const _ColumnRow({super.key, required this.col, required this.onChanged, required this.onRemove});
  final Json col;
  final VoidCallback onChanged, onRemove;

  @override
  State<_ColumnRow> createState() => _ColumnRowState();
}

class _ColumnRowState extends State<_ColumnRow> {
  Json get _c => widget.col;
  late final _label = TextEditingController(text: '${_c['label'] ?? ''}');
  late final _key = TextEditingController(text: '${_c['key'] ?? ''}');

  @override
  void dispose() {
    _label.dispose();
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final type = '${_c['type'] ?? 'text'}';
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 170,
            child: TextField(
              controller: _label,
              decoration: const InputDecoration(labelText: 'Tên cột', isDense: true),
              onChanged: (v) {
                _c['label'] = v;
                if ('${_c['key'] ?? ''}'.isEmpty || _c['_auto'] == true) {
                  _key.text = _c['key'] = apSlug(v);
                  _c['_auto'] = true;
                }
                widget.onChanged();
              },
            ),
          ),
          SizedBox(
            width: 110,
            child: TextField(
              controller: _key,
              decoration: const InputDecoration(labelText: 'Khóa', isDense: true),
              onChanged: (v) {
                _c['key'] = v;
                _c['_auto'] = false;
                widget.onChanged();
              },
            ),
          ),
          SizedBox(
            width: 120,
            child: DropdownButtonFormField<String>(
              initialValue: apColumnTypes.containsKey(type) ? type : 'text',
              decoration: const InputDecoration(labelText: 'Kiểu', isDense: true),
              items: [for (final e in apColumnTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) {
                _c['type'] = v;
                widget.onChanged();
              },
            ),
          ),
          if (type == 'money')
            SizedBox(
              width: 100,
              child: DropdownButtonFormField<String>(
                initialValue: '${_c['currency'] ?? 'VND'}',
                decoration: const InputDecoration(labelText: 'Tiền', isDense: true),
                items: [for (final c in apCurrencies) DropdownMenuItem(value: c, child: Text(c))],
                onChanged: (v) {
                  _c['currency'] = v;
                  widget.onChanged();
                },
              ),
            ),
          IconButton(
            tooltip: 'Xóa cột',
            onPressed: widget.onRemove,
            icon: Icon(Icons.close, size: 18, color: Colors.red.shade700),
          ),
        ],
      ),
    );
  }
}
