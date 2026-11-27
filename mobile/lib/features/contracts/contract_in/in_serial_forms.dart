import 'package:material_ui/material_ui.dart';

import '../../../core/ui/date_input.dart';
import '../../../core/ui/pickers.dart';
import '../warranty/warranty_logic.dart' show serialStatuses;
import 'cin_data.dart';
import 'delivery_data.dart' show itemLabel;
import 'in_scan_forms.dart' show ScanField;

/// Máy chính để gắn linh kiện: serial độc lập (không thuộc máy khác).
List<PickItem> parentPickItems(List<Json> serials, {String? exceptId}) => [
  const PickItem('', '— Không gắn / là máy độc lập —'),
  for (final x in serials)
    if (x['parent_serial_id'] == null && '${x['id']}' != exceptId) PickItem('${x['id']}', '${x['serial_no']}', sub: x['item_name'] as String?),
];

/// Sửa 1 serial phía nhập → body `PUT /delivery-serials/:id`.
class InSerialEditForm extends StatefulWidget {
  const InSerialEditForm({super.key, required this.row, required this.all});
  final Json row;
  final List<Json> all;
  @override
  State<InSerialEditForm> createState() => _InSerialEditFormState();
}

class _InSerialEditFormState extends State<InSerialEditForm> {
  late final _sn = TextEditingController(text: '${widget.row['serial_no'] ?? ''}');
  late final _note = TextEditingController(text: '${widget.row['note'] ?? ''}');
  late String _status = '${widget.row['status'] ?? 'Đang hoạt động'}';
  late String _parent = '${widget.row['parent_serial_id'] ?? ''}';

  @override
  void dispose() {
    _sn.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = {...serialStatuses, _status}.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(itemLabel(widget.row), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        ScanField(controller: _sn, label: 'Số serial'),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Tình trạng'),
          items: [for (final s in st) DropdownMenuItem(value: s, child: Text(s))],
          onChanged: (v) => setState(() => _status = v ?? _status),
        ),
        const SizedBox(height: 12),
        PickField(
          label: 'Thuộc máy',
          items: parentPickItems(widget.all, exceptId: '${widget.row['id']}'),
          value: _parent,
          onChanged: (v) => setState(() => _parent = v),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop<Json>(context, {
            'serial_no': _sn.text.trim(),
            'status': _status,
            'note': _note.text,
            'parent_serial_id': _parent.isEmpty ? null : _parent,
          }),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

/// Thêm linh kiện / serial vào 1 chủng loại (đợt chưa khóa) → `(itemId, body)` cho
/// `POST /delivery-items/:itemId/serials`.
class AddInComponentForm extends StatefulWidget {
  const AddInComponentForm({super.key, required this.items, required this.serials});
  final List<Json> items;
  final List<Json> serials;
  @override
  State<AddInComponentForm> createState() => _AddInComponentFormState();
}

class _AddInComponentFormState extends State<AddInComponentForm> {
  late String _item = widget.items.isEmpty ? '' : '${widget.items.first['id']}';
  final _sn = TextEditingController();
  final _note = TextEditingController();
  String _parent = '';
  String _status = 'Đang hoạt động';

  @override
  void dispose() {
    _sn.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const Text('Chưa có hàng nhận nào ở đợt chưa khóa.');
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickField(
          label: 'Chủng loại hàng *',
          items: [for (final it in widget.items) PickItem('${it['id']}', itemLabel(it))],
          value: _item,
          onChanged: (v) => setState(() => _item = v),
        ),
        gap,
        ScanField(controller: _sn, label: 'Số serial *', onChanged: () => setState(() {})),
        gap,
        PickField(
          label: 'Thuộc máy (tùy chọn)',
          items: parentPickItems(widget.serials),
          value: _parent,
          onChanged: (v) => setState(() => _parent = v),
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Tình trạng'),
          items: [for (final s in serialStatuses) DropdownMenuItem(value: s, child: Text(s))],
          onChanged: (v) => setState(() => _status = v ?? _status),
        ),
        gap,
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _item.isEmpty || _sn.text.trim().isEmpty
              ? null
              : () => Navigator.pop<(String, Json)>(context, (
                  _item,
                  {'serial_no': _sn.text.trim(), 'parent_serial_id': _parent.isEmpty ? null : _parent, 'status': _status, 'note': _note.text},
                )),
          child: const Text('Thêm'),
        ),
      ],
    );
  }
}

/// Thay thế serial phía nhập → body `POST /delivery-serials/:id/replace`.
class ReplaceInSerialForm extends StatefulWidget {
  const ReplaceInSerialForm({super.key, required this.serial});
  final Json serial;
  @override
  State<ReplaceInSerialForm> createState() => _ReplaceInSerialFormState();
}

class _ReplaceInSerialFormState extends State<ReplaceInSerialForm> {
  final _sn = TextEditingController();
  String? _date;

  @override
  void dispose() {
    _sn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Serial cũ "${widget.serial['serial_no']}" sẽ chuyển sang "Đã thay thế".'),
      const SizedBox(height: 12),
      ScanField(controller: _sn, label: 'Serial mới *', onChanged: () => setState(() {})),
      const SizedBox(height: 12),
      DateInput(label: 'Ngày thay thế (mặc định hôm nay)', value: _date, onChanged: (v) => setState(() => _date = v)),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _sn.text.trim().isEmpty ? null : () => Navigator.pop<Json>(context, {'new_serial_no': _sn.text.trim(), 'replaced_at': _date}),
        child: const Text('Thay thế'),
      ),
    ],
  );
}
