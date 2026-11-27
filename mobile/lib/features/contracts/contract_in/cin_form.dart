import 'package:material_ui/material_ui.dart';

import '../../../core/ui/date_input.dart';
import '../../../core/ui/pickers.dart';
import 'cin_data.dart';

/// Form tạo / sửa HĐ nhập — trả body cho `POST /contracts/:id/contract-ins` hoặc
/// `PUT /contract-ins/:id`. Giá trị HĐ tự tính từ bảng giá mua nên không nhập ở đây.
class ContractInForm extends StatefulWidget {
  const ContractInForm({super.key, this.item, required this.suppliers, this.amountText});
  final Json? item;
  final List<Json> suppliers;

  /// Giá trị HĐ đã định dạng (chỉ hiện khi sửa, null = ẩn vì thiếu quyền xem số tiền).
  final String? amountText;

  @override
  State<ContractInForm> createState() => _ContractInFormState();
}

class _ContractInFormState extends State<ContractInForm> {
  Json get _i => widget.item ?? const {};
  late final _no = TextEditingController(text: '${_i['contract_no'] ?? ''}');
  late final _goods = TextEditingController(text: '${_i['goods_type'] ?? ''}');
  late final _rate = TextEditingController(text: '${_i['exchange_rate'] ?? ''}');
  late final _note = TextEditingController(text: '${_i['note'] ?? ''}');
  late String? _date = '${_i['contract_date'] ?? ''}'.length >= 10 ? '${_i['contract_date']}'.substring(0, 10) : null;
  late String _supplier = '${_i['supplier_id'] ?? ''}';
  late String _currency = '${_i['currency_code'] ?? 'VND'}';
  late String _ptype = '${_i['purchase_type'] ?? 'Trong nước'}';
  late String _status = '${_i['status'] ?? 'Active'}';

  @override
  void dispose() {
    for (final c in [_no, _goods, _rate, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() => Navigator.pop<Json>(context, {
    'contract_no': _no.text.trim(),
    'goods_type': _goods.text.trim(),
    'contract_date': _date ?? '',
    'supplier_id': _supplier,
    'currency_code': _currency,
    'exchange_rate': _rate.text.trim().replaceAll(',', '.'),
    'purchase_type': _ptype,
    'status': _status,
    'note': _note.text,
    if (widget.item != null) 'amount': _i['amount'],
  });

  Widget _drop(String label, String value, List<(String, String)> items, ValueChanged<String> on) => DropdownButtonFormField<String>(
    isExpanded: true,
    initialValue: items.any((x) => x.$1 == value) ? value : items.first.$1,
    decoration: InputDecoration(labelText: label),
    items: [for (final (v, l) in items) DropdownMenuItem(value: v, child: Text(l))],
    onChanged: (x) => setState(() => on(x ?? value)),
  );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _no,
            decoration: const InputDecoration(labelText: 'Số hợp đồng nhập', hintText: 'VD: HD-NCC-2026-001'),
          ),
          gap,
          DateInput(label: 'Ngày hợp đồng', value: _date, onChanged: (x) => setState(() => _date = x)),
          gap,
          TextField(
            controller: _goods,
            decoration: const InputDecoration(labelText: 'Loại hàng hóa', hintText: 'VD: Thiết bị điện, Phần mềm bản quyền...'),
          ),
          gap,
          PickField(
            label: 'Nhà cung cấp',
            items: [
              const PickItem('', '— Chọn nhà cung cấp —'),
              for (final s in widget.suppliers) PickItem('${s['id']}', '${s['name']}', sub: (s['code'] ?? '') == '' ? null : '${s['code']}'),
            ],
            value: _supplier,
            onChanged: (v) => setState(() => _supplier = v),
          ),
          if (widget.amountText != null) ...[
            gap,
            InputDecorator(
              decoration: const InputDecoration(labelText: 'Giá trị hợp đồng (tự động từ bảng giá mua)', enabled: false),
              child: Text(widget.amountText!, style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          ],
          gap,
          Row(
            children: [
              Expanded(child: _drop('Tiền tệ', _currency, [for (final c in cinCurrencies) (c, c)], (v) => _currency = v)),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _rate,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(labelText: 'Tỷ giá', hintText: _currency == 'VND' ? '1' : 'Nhập tỷ giá'),
                ),
              ),
            ],
          ),
          gap,
          Row(
            children: [
              Expanded(child: _drop('Loại mua hàng', _ptype, [for (final t in cinPurchaseTypes) (t, t)], (v) => _ptype = v)),
              const SizedBox(width: 12),
              Expanded(child: _drop('Trạng thái', _status, [for (final s in cinStatuses) (s, cinStatusLabel(s))], (v) => _status = v)),
            ],
          ),
          gap,
          TextField(
            controller: _note,
            minLines: 2,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Ghi chú'),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _submit, child: const Text('Lưu')),
        ],
      ),
    );
  }
}
