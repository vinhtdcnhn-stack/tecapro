import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/pickers.dart';
import '../boq/boq_logic.dart' show BienBan, addMonths, rowWarranty, normMonths;
import 'warranty_logic.dart';

/// Các form của tab Bảo hành (trả `Json` qua `Navigator.pop`; nơi gọi tự POST/PUT).

// ── Đợt giao hàng ──────────────────────────────────────────────────────────────
class BatchForm extends StatefulWidget {
  const BatchForm({super.key, this.batch});
  final Json? batch;
  @override
  State<BatchForm> createState() => _BatchFormState();
}

class _BatchFormState extends State<BatchForm> {
  late final _name = TextEditingController(text: '${widget.batch?['batch_name'] ?? ''}');
  late final _note = TextEditingController(text: '${widget.batch?['note'] ?? ''}');
  late String? _date = _d(widget.batch?['delivery_date']);

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      TextField(
        controller: _name,
        decoration: const InputDecoration(labelText: 'Tên đợt giao', hintText: 'VD: Đợt 1, Đợt giao tháng 3...'),
      ),
      const SizedBox(height: 12),
      DateInput(label: 'Ngày giao', value: _date, onChanged: (v) => _date = v),
      const SizedBox(height: 12),
      TextField(
        controller: _note,
        maxLines: 2,
        decoration: const InputDecoration(labelText: 'Ghi chú'),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () =>
            Navigator.pop(context, <String, dynamic>{'batch_name': _name.text.trim(), 'delivery_date': _date ?? '', 'note': _note.text.trim()}),
        child: Text(widget.batch == null ? 'Tạo đợt giao' : 'Cập nhật'),
      ),
    ],
  );
}

String? _d(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : null;
}

// ── Thiết bị bàn giao ───────────────────────────────────────────────────────────
/// Gắn DÒNG BẢNG GIÁ → tên + mốc BH (biên bản + số tháng) theo bảng giá; đổi mốc ở đây ghi ngược
/// về bảng giá (server chặn nếu bảng giá khóa / thiếu `co.boq.manage`). Không gắn → tự nhập.
class EquipmentForm extends StatefulWidget {
  const EquipmentForm({
    super.key,
    this.item,
    required this.leaves,
    required this.bbList,
    required this.defaults,
    required this.canWriteBoq,
    required this.boqLocked,
  });
  final Json? item;
  final List<Json> leaves;
  final List<BienBan> bbList;
  final ({String? bbId, int? months}) defaults;
  final bool canWriteBoq, boqLocked;

  @override
  State<EquipmentForm> createState() => _EquipmentFormState();
}

class _EquipmentFormState extends State<EquipmentForm> {
  Json get _it => widget.item ?? const {};
  late final _name = TextEditingController(text: '${_it['name'] ?? ''}');
  late final _brand = TextEditingController(text: '${_it['brand'] ?? ''}');
  late final _model = TextEditingController(text: '${_it['model'] ?? ''}');
  late final _qty = TextEditingController(text: qtyText(_it['quantity'] ?? 1));
  late final _loc = TextEditingController(text: '${_it['location'] ?? ''}');
  late final _note = TextEditingController(text: '${_it['note'] ?? ''}');
  late final _months = TextEditingController(text: _it['warranty_months'] == null ? '' : '${_it['warranty_months']}');
  late String? _from = _d(_it['warranty_from']);
  late String? _to = _d(_it['warranty_to']);
  late String? _boqId = _it['boq_id']?.toString();
  late String? _bbId = _it['warranty_bb_id']?.toString();
  late bool _monthsMode = _it['warranty_months'] != null;
  late bool _hasSerial = _it['has_serial'] == true;
  String? _err;

  bool get _linked => _boqId != null;
  Json? get _leaf => widget.leaves.where((r) => '${r['id']}' == _boqId).firstOrNull;
  bool get _wtyLocked => _linked && (widget.boqLocked || !widget.canWriteBoq);

  @override
  void dispose() {
    for (final c in [_name, _brand, _model, _qty, _loc, _note, _months]) {
      c.dispose();
    }
    super.dispose();
  }

  void _pickBoq(String id) {
    setState(() {
      if (id.isEmpty) {
        _boqId = null;
        return;
      }
      _boqId = id;
      final row = _leaf;
      final w = rowWarranty(row ?? const {}, widget.defaults, {for (final b in widget.bbList) b.id: b});
      _bbId = w.bbId;
      _months.text = w.months == null ? '' : '${w.months}';
      _monthsMode = true;
      _err = null;
      if (widget.item == null && row?['quantity'] != null) _qty.text = qtyText(row!['quantity']);
    });
  }

  String get _fromEff => _bbId != null ? (widget.bbList.where((b) => b.id == _bbId).firstOrNull?.date ?? '') : (_from ?? '');
  bool get _useMonths => _linked || _monthsMode;
  String get _toEff {
    if (!_useMonths) return _to ?? '';
    final m = normMonths(_months.text);
    return _fromEff.isNotEmpty && m != null ? addMonths(_fromEff, m) : '';
  }

  String get _nameEff => _linked ? '${_leaf?['item_name'] ?? _it['boq_item_name'] ?? _name.text}' : _name.text.trim();

  void _save() {
    if (!_linked && _name.text.trim().isEmpty) {
      setState(() => _err = 'Tên thiết bị không được để trống');
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      'name': _nameEff,
      'brand': _brand.text.trim(),
      'model': _model.text.trim(),
      'quantity': _qty.text.trim().replaceAll(',', '.'),
      'location': _loc.text.trim(),
      'note': _note.text.trim(),
      'has_serial': _hasSerial,
      'boq_id': _boqId,
      'warranty_from': _fromEff.isEmpty ? null : _fromEff,
      'warranty_to': _toEff.isEmpty ? null : _toEff,
      'warranty_bb_id': _bbId,
      'warranty_months': _useMonths ? normMonths(_months.text) : null,
    });
  }

  @override
  Widget build(BuildContext context) {
    final hint = Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickField(
          label: 'Lấy từ bảng giá',
          items: [
            const PickItem('', '— Không gắn: tự nhập tên và mốc BH —'),
            if (_linked && _leaf == null) PickItem(_boqId!, _nameEff.isEmpty ? 'Dòng bảng giá' : _nameEff),
            for (final r in widget.leaves) PickItem('${r['id']}', '${r['item_name'] ?? ''}${(r['unit'] ?? '') != '' ? ' (${r['unit']})' : ''}'),
          ],
          value: _boqId ?? '',
          onChanged: _pickBoq,
        ),
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: Text(
            _linked
                ? 'Tên và mốc bảo hành lấy theo dòng bảng giá; sửa mốc ở đây sẽ cập nhật lại dòng bảng giá đó.'
                : widget.leaves.isEmpty
                ? 'Bảng giá chưa có dòng hàng nào — nhập tay tên thiết bị.'
                : 'Chọn dòng bảng giá để tên và hạn BH luôn khớp với hợp đồng.',
            style: hint,
          ),
        ),
        if (_linked)
          InputDecorator(
            decoration: const InputDecoration(labelText: 'Tên thiết bị'),
            child: Text(_nameEff.isEmpty ? '(dòng bảng giá chưa có tên)' : _nameEff),
          )
        else
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: 'Tên thiết bị *', errorText: _err),
          ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _brand,
                decoration: const InputDecoration(labelText: 'Hãng'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _model,
                decoration: const InputDecoration(labelText: 'Model'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            SizedBox(
              width: 90,
              child: TextField(
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Số lượng'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _loc,
                decoration: const InputDecoration(labelText: 'Vị trí lắp đặt'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Bảo hành từ', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        PickField(
          label: 'Mốc bắt đầu',
          enabled: !_wtyLocked,
          items: [PickItem('', _linked ? '— Chưa chọn biên bản —' : 'Nhập ngày'), for (final b in widget.bbList) PickItem(b.id, 'BB: ${b.label}')],
          value: _bbId ?? '',
          onChanged: (v) => setState(() => _bbId = v.isEmpty ? null : v),
        ),
        const SizedBox(height: 8),
        if (_bbId != null || _linked)
          Text(
            '→ BH từ: ${_fromEff.isNotEmpty ? fmtDate(_fromEff) : (_bbId != null ? 'biên bản chưa có ngày thực tế' : 'chưa chọn biên bản')}',
            style: hint,
          )
        else
          DateInput(label: 'BH từ', value: _from, onChanged: (v) => setState(() => _from = v)),
        const SizedBox(height: 16),
        Text('Bảo hành đến', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        if (!_linked)
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('Nhập ngày')),
              ButtonSegment(value: true, label: Text('Theo số tháng')),
            ],
            selected: {_monthsMode},
            onSelectionChanged: (v) => setState(() => _monthsMode = v.first),
          ),
        const SizedBox(height: 8),
        if (_useMonths) ...[
          TextField(
            controller: _months,
            enabled: !_wtyLocked,
            keyboardType: TextInputType.number,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Số tháng kể từ BH từ'),
          ),
          const SizedBox(height: 4),
          Text('→ BH đến: ${_toEff.isNotEmpty ? fmtDate(_toEff) : (_fromEff.isNotEmpty ? 'nhập số tháng' : 'chưa có ngày BH từ')}', style: hint),
        ] else
          DateInput(label: 'BH đến', value: _to, onChanged: (v) => _to = v),
        if (_wtyLocked)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              widget.boqLocked
                  ? '🔒 Bảng giá đang khóa — mở khóa bảng giá mới sửa được mốc bảo hành.'
                  : '🔒 Bạn không có quyền sửa bảng giá nên không đổi được mốc bảo hành ở đây.',
              style: hint?.copyWith(color: Colors.orange.shade800),
            ),
          ),
        const SizedBox(height: 12),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Quản lý theo serial'),
          subtitle: Text(_hasSerial ? 'Có — nhập serial từng máy' : 'Không — chỉ quản lý số lượng'),
          value: _hasSerial,
          onChanged: (v) => setState(() => _hasSerial = v),
        ),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: Text(widget.item == null ? 'Thêm thiết bị' : 'Cập nhật')),
      ],
    );
  }
}

// ── Sửa bảo hành hàng loạt ──────────────────────────────────────────────────────
/// Trống trường nào thì giữ nguyên trường đó. Theo số tháng → server cộng từ BH từ của từng dòng.
class BulkWarrantyForm extends StatefulWidget {
  const BulkWarrantyForm({super.key, required this.count, required this.bbList});
  final int count;
  final List<BienBan> bbList;
  @override
  State<BulkWarrantyForm> createState() => _BulkWarrantyFormState();
}

class _BulkWarrantyFormState extends State<BulkWarrantyForm> {
  String? _from, _to, _bbId;
  bool _monthsMode = false;
  final _months = TextEditingController();
  String? _err;

  @override
  void dispose() {
    _months.dispose();
    super.dispose();
  }

  void _apply() {
    final m = normMonths(_months.text);
    final useMonths = _monthsMode && m != null;
    final from = _bbId != null ? widget.bbList.where((b) => b.id == _bbId).firstOrNull?.date : _from;
    if ((from ?? '').isEmpty && (_to ?? '').isEmpty && !useMonths) {
      setState(() => _err = 'Nhập ít nhất một trong: BH từ, BH đến, hoặc số tháng.');
      return;
    }
    Navigator.pop(context, <String, dynamic>{
      if ((from ?? '').isNotEmpty) ...{'warranty_from': from, 'warranty_bb_id': _bbId},
      if (useMonths) 'warranty_months': m else if ((_to ?? '').isNotEmpty) 'warranty_to': _to,
    });
  }

  @override
  Widget build(BuildContext context) {
    final bbDate = _bbId == null ? null : widget.bbList.where((b) => b.id == _bbId).firstOrNull?.date;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Áp dụng cho ${widget.count} dòng đã chọn. Để trống trường nào thì giữ nguyên trường đó.'),
        const SizedBox(height: 12),
        PickField(
          label: 'Bảo hành từ',
          items: [const PickItem('', 'Nhập ngày'), for (final b in widget.bbList) PickItem(b.id, 'BB: ${b.label}')],
          value: _bbId ?? '',
          onChanged: (v) => setState(() => _bbId = v.isEmpty ? null : v),
        ),
        const SizedBox(height: 8),
        if (_bbId != null)
          Text('→ ${(bbDate ?? '').isEmpty ? '—' : fmtDate(bbDate)}')
        else
          DateInput(label: 'BH từ', value: _from, onChanged: (v) => _from = v),
        const SizedBox(height: 16),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('BH đến: nhập ngày')),
            ButtonSegment(value: true, label: Text('Theo số tháng')),
          ],
          selected: {_monthsMode},
          onSelectionChanged: (v) => setState(() => _monthsMode = v.first),
        ),
        const SizedBox(height: 8),
        if (_monthsMode)
          TextField(
            controller: _months,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Số tháng kể từ BH từ của mỗi dòng'),
          )
        else
          DateInput(label: 'BH đến', value: _to, onChanged: (v) => _to = v),
        if (_err != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _apply, child: Text('Cập nhật ${widget.count} dòng')),
      ],
    );
  }
}
