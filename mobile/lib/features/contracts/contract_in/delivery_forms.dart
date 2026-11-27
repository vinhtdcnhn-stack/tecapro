import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/pickers.dart';
import 'cin_data.dart';
import 'delivery_data.dart';
import 'purchase_boq_sheet.dart' show stripNum;

String? _d10(Object? x) => '${x ?? ''}'.length >= 10 ? '$x'.substring(0, 10) : null;

/// Form thêm / sửa đợt nhận hàng — trả body cho `POST /contract-ins/:id/deliveries` / `PUT /deliveries/:id`.
class DeliveryBatchForm extends StatefulWidget {
  const DeliveryBatchForm({super.key, this.batch});
  final Json? batch;
  @override
  State<DeliveryBatchForm> createState() => _DeliveryBatchFormState();
}

class _DeliveryBatchFormState extends State<DeliveryBatchForm> {
  Json get _b => widget.batch ?? const {};
  late final _name = TextEditingController(text: '${_b['batch_name'] ?? ''}');
  late final _wh = TextEditingController(text: '${_b['warehouse'] ?? ''}');
  late final _note = TextEditingController(text: '${_b['note'] ?? ''}');
  late String? _date = _d10(_b['receive_date']);
  late String _status = '${_b['status'] ?? 'Chờ nhận'}';

  @override
  void dispose() {
    for (final c in [_name, _wh, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Tên đợt nhận', hintText: 'VD: Đợt 1, Đợt giao hàng tháng 3...'),
        ),
        gap,
        DateInput(label: 'Ngày nhận', value: _date, onChanged: (v) => setState(() => _date = v)),
        gap,
        TextField(
          controller: _wh,
          decoration: const InputDecoration(labelText: 'Kho nhận hàng', hintText: 'VD: Kho Hà Nội...'),
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: deliveryStatuses.contains(_status) ? _status : deliveryStatuses.first,
          decoration: const InputDecoration(labelText: 'Trạng thái'),
          items: [for (final s in deliveryStatuses) DropdownMenuItem(value: s, child: Text(s))],
          onChanged: (v) => setState(() => _status = v ?? _status),
        ),
        gap,
        TextField(
          controller: _note,
          maxLines: null,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop<Json>(context, {
            'batch_name': _name.text.trim(),
            'receive_date': _date ?? '',
            'warehouse': _wh.text.trim(),
            'status': _status,
            'note': _note.text,
          }),
          child: Text(widget.batch == null ? 'Tạo đợt nhận' : 'Cập nhật'),
        ),
      ],
    );
  }
}

/// Form thêm / sửa hàng hóa trong đợt nhận. Thêm: chọn từ bảng giá mua (tự điền tên, ĐVT, SL đặt)
/// hoặc nhập tự do; mỗi chủng loại chỉ một dòng / đợt.
class DeliveryItemForm extends StatefulWidget {
  const DeliveryItemForm({super.key, this.item, this.boqItems = const [], this.existingNames = const []});
  final Json? item;
  final List<Json> boqItems;
  final List<String> existingNames;
  @override
  State<DeliveryItemForm> createState() => _DeliveryItemFormState();
}

class _DeliveryItemFormState extends State<DeliveryItemForm> {
  Json get _i => widget.item ?? const {};
  late String _boq = '${_i['boq_item_id'] ?? ''}';
  late final _name = TextEditingController(text: '${_i['item_name'] ?? ''}');
  late final _unit = TextEditingController(text: '${_i['unit'] ?? ''}');
  late final _ordered = TextEditingController(text: stripNum(_i['ordered_quantity']));
  late final _received = TextEditingController(text: stripNum(_i['received_quantity']));
  late final _note = TextEditingController(text: '${_i['note'] ?? ''}');
  String? _err;

  bool get _isNew => widget.item == null;
  Set<String> get _used => {for (final n in widget.existingNames) n.trim().toLowerCase()};

  @override
  void dispose() {
    for (final c in [_name, _unit, _ordered, _received, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) return setState(() => _err = 'Vui lòng nhập tên hàng hóa');
    if (_used.contains(name.toLowerCase())) {
      return setState(() => _err = 'Chủng loại này đã có trong đợt nhận. Mỗi chủng loại chỉ thêm một dòng.');
    }
    Navigator.pop<Json>(context, {
      ..._i,
      'boq_item_id': _boq.isEmpty ? null : _boq,
      'item_name': name,
      'unit': _unit.text.trim(),
      'ordered_quantity': _ordered.text.trim().replaceAll(',', '.'),
      'received_quantity': _received.text.trim().replaceAll(',', '.'),
      'note': _note.text,
    });
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    TextField num(TextEditingController c, String l) => TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: l),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isNew) ...[
          PickField(
            label: 'Chọn từ bảng giá mua',
            items: [
              const PickItem('', '— Chọn hoặc nhập tự do —'),
              for (final b in widget.boqItems)
                if (!_used.contains('${b['item_name'] ?? ''}'.trim().toLowerCase())) PickItem('${b['id']}', '${b['item_name']}'),
            ],
            value: _boq,
            onChanged: (v) => setState(() {
              _boq = v;
              final b = widget.boqItems.where((x) => '${x['id']}' == v).firstOrNull;
              if (b != null) {
                _name.text = '${b['item_name'] ?? ''}';
                _unit.text = '${b['unit'] ?? ''}';
                _ordered.text = stripNum(b['quantity']);
              }
            }),
          ),
          gap,
        ],
        TextField(
          controller: _name,
          enabled: _isNew,
          decoration: InputDecoration(labelText: 'Tên hàng *', errorText: _err),
          onChanged: (_) => setState(() => _err = null),
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _unit,
                enabled: _isNew,
                decoration: const InputDecoration(labelText: 'ĐVT', hintText: 'Bộ'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: num(_ordered, 'SL đặt')),
          ],
        ),
        gap,
        num(_received, 'SL nhận thực tế'),
        gap,
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _submit, child: Text(_isNew ? 'Thêm hàng' : 'Lưu')),
      ],
    );
  }
}

/// "Gửi lệnh nhập serial" cho Kỹ thuật — tạo công việc ở HĐ bán + báo Telegram người nhận.
class SerialOrderForm extends ConsumerStatefulWidget {
  const SerialOrderForm({super.key, required this.inId});
  final String inId;
  @override
  ConsumerState<SerialOrderForm> createState() => _SerialOrderFormState();
}

class _SerialOrderFormState extends ConsumerState<SerialOrderForm> {
  late final Future<List<dynamic>> _people = ref.read(apiProvider).get<List<dynamic>>('/serial-order-candidates');
  String _user = '';
  String? _due = DateTime.now().add(const Duration(days: 3)).toIso8601String().substring(0, 10);
  final _note = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(apiProvider)
          .post<dynamic>('/contract-ins/${widget.inId}/serial-order', data: {'assigned_to': _user, 'due_date': _due, 'note': _note.text});
      if (!mounted) return;
      Navigator.pop(context);
      showOk(context, 'Đã gửi lệnh nhập serial. Việc mới nằm ở tab "Công việc triển khai" của hợp đồng bán.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<dynamic>>(
      future: _people,
      builder: (context, snap) {
        if (snap.hasError) return Text(errorText(snap.error!));
        if (!snap.hasData) return const Center(child: CircularProgressIndicator());
        final people = [for (final p in snap.data!) Map<String, dynamic>.from(p as Map)];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Người nhận được giao một công việc ở tab "Công việc triển khai" của hợp đồng bán và được thêm vào '
              'danh sách Kỹ thuật (nếu chưa có) để nhập được serial.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            PickField(
              label: 'Người nhận lệnh (Kỹ thuật)',
              items: [
                const PickItem('', '— Chọn người —'),
                for (final p in people) PickItem('${p['id']}', '${p['full_name'] ?? ''}', sub: p['department_name'] as String?),
              ],
              value: _user,
              onChanged: (v) => setState(() => _user = v),
            ),
            if (people.isEmpty) const Text('Chưa có nhân sự kỹ thuật nào đang làm việc.', style: TextStyle(color: Color(0xFFB45309))),
            const SizedBox(height: 12),
            DateInput(label: 'Hạn hoàn thành', value: _due, onChanged: (v) => setState(() => _due = v)),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: null,
              decoration: const InputDecoration(labelText: 'Ghi chú thêm (tùy chọn)', hintText: 'VD: nhập cả serial linh kiện rời…'),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _user.isEmpty || _busy ? null : _send,
              icon: const Icon(Icons.send),
              label: Text(_busy ? 'Đang gửi…' : 'Gửi lệnh'),
            ),
          ],
        );
      },
    );
  }
}
