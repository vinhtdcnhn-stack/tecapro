import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/money_input.dart';
import '../boq/boq_logic.dart' show BienBan, calcAmounts, normMonths, rowWarranty;
import 'cin_data.dart';

String stripNum(Object? v) {
  final n = num.tryParse('${v ?? ''}');
  if (n == null) return '';
  return n == n.roundToDouble() ? '${n.toInt()}' : '$n';
}

/// Tên hàng trùng dòng khác trong bảng giá mua (cắt khoảng trắng, không phân biệt hoa thường).
bool purchaseNameDup(List<Json> rows, String name, String? selfId) {
  final n = name.trim().toLowerCase();
  if (n.isEmpty) return false;
  return rows.any((r) => '${r['id']}' != selfId && '${r['item_name'] ?? ''}'.trim().toLowerCase() == n);
}

/// Sheet thêm / sửa 1 dòng bảng giá mua (`POST /contract-ins/:id/boq[/after/:ref]`,
/// `PUT /purchase-boq/:id`). Trả true khi đã lưu / xóa.
class PurchaseBoqForm extends ConsumerStatefulWidget {
  const PurchaseBoqForm({
    super.key,
    required this.scope,
    required this.rows,
    required this.bbList,
    required this.warrantyDefault,
    this.row,
    this.afterId,
  });
  final CinScope scope;
  final List<Json> rows;
  final List<BienBan> bbList;
  final ({String? bbId, int? months}) warrantyDefault;
  final Json? row;
  final String? afterId;

  @override
  ConsumerState<PurchaseBoqForm> createState() => _PurchaseBoqFormState();
}

class _PurchaseBoqFormState extends ConsumerState<PurchaseBoqForm> {
  late final Json _r = {...?widget.row};
  late final _name = TextEditingController(text: '${_r['item_name'] ?? ''}');
  late final _unit = TextEditingController(text: '${_r['unit'] ?? ''}');
  late final _qty = TextEditingController(text: stripNum(_r['quantity']));
  late final _vat = TextEditingController(text: stripNum(_r['vat_rate']));
  late final _months = TextEditingController(text: _r['warranty_months'] == null ? '' : '${_r['warranty_months']}');
  late final _note = TextEditingController(text: '${_r['warranty_period'] ?? ''}');
  late String _price = stripNum(_r['unit_price']);
  late String? _bb = _r['warranty_bb_id']?.toString();
  String? _nameErr;
  bool _busy = false;

  String? get _id => widget.row?['id']?.toString();
  String get _cur => widget.scope.currency;
  bool get _showPrice => widget.scope.canSection('ci.pricing.unit_price');

  @override
  void dispose() {
    for (final c in [_name, _unit, _qty, _vat, _months, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (purchaseNameDup(widget.rows, _name.text, _id)) {
      return setState(() => _nameErr = 'Trùng tên hàng hóa với dòng khác trong bảng giá mua');
    }
    final amt = calcAmounts(_qty.text, _price, _vat.text, _cur);
    final body = <String, dynamic>{
      'item_name': _name.text.trim(),
      'unit': _unit.text.trim(),
      'quantity': _qty.text.trim().replaceAll(',', '.'),
      'unit_price': _price,
      'amount_before_vat': amt.before,
      'vat_rate': _vat.text.trim().replaceAll(',', '.'),
      'amount_after_vat': amt.after,
      'warranty_period': _note.text,
      'warranty_bb_id': _bb == null ? null : int.tryParse(_bb!),
      'warranty_months': normMonths(_months.text),
      if (_id != null && _r['updated_at'] != null) '_updatedAt': _r['updated_at'],
    };
    setState(() => _busy = true);
    final cid = widget.scope.id;
    try {
      final api = ref.read(apiProvider);
      if (_id != null) {
        await api.put<dynamic>('/purchase-boq/$_id', data: body);
      } else if (widget.afterId != null) {
        await api.post<dynamic>('/contract-ins/$cid/boq/after/${widget.afterId}', data: body);
      } else {
        await api.post<dynamic>('/contract-ins/$cid/boq', data: body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
      if (e is ApiException && e.stale) Navigator.pop(context, true);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Xóa dòng "${_name.text.isEmpty ? '(trống)' : _name.text}"?', ok: 'Xóa', danger: true)) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).delete<dynamic>('/purchase-boq/$_id');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    InputDecoration dec(String l, {String? hint, String? err}) =>
        InputDecoration(labelText: l, hintText: hint, errorText: err, border: const OutlineInputBorder(), isDense: true);
    final amt = calcAmounts(_qty.text, _price, _vat.text, _cur);
    final defBB = widget.bbList.where((b) => b.id == widget.warrantyDefault.bbId).firstOrNull;
    final w = rowWarranty({'warranty_bb_id': _bb, 'warranty_months': _months.text}, widget.warrantyDefault, {for (final b in widget.bbList) b.id: b});
    final validBB = _bb == null || widget.bbList.any((b) => b.id == _bb);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          maxLines: null,
          decoration: dec('Danh mục hàng hóa', err: _nameErr),
          onChanged: (_) => setState(() => _nameErr = null),
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _unit,
                decoration: dec('Đơn vị tính', hint: 'Bộ'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _qty,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: dec('Số lượng'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        gap,
        Row(
          children: [
            Expanded(
              flex: 2,
              child: _showPrice
                  ? MoneyInput(value: _price, label: 'Đơn giá ($_cur)', integer: _cur == 'VND', onChanged: (v) => setState(() => _price = v))
                  : const InputDecorator(
                      decoration: InputDecoration(labelText: 'Đơn giá', border: OutlineInputBorder(), isDense: true),
                      child: Text('•••'),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _vat,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: dec('VAT (%)', hint: '10'),
                onChanged: (_) => setState(() {}),
              ),
            ),
          ],
        ),
        if (_showPrice)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Trước VAT: ${fmtMoney(amt.before, currency: _cur)} · Sau VAT: ${fmtMoney(amt.after, currency: _cur)}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        const SizedBox(height: 20),
        Text('Bảo hành nhà cung cấp', style: Theme.of(context).textTheme.titleSmall),
        gap,
        DropdownButtonFormField<String?>(
          initialValue: validBB ? _bb : null,
          isExpanded: true,
          decoration: dec('Mốc bắt đầu BH (biên bản HĐ nhập)'),
          items: [
            DropdownMenuItem(value: null, child: Text(defBB != null ? '↳ mặc định: ${defBB.name}' : '— chưa chọn biên bản —')),
            for (final b in widget.bbList)
              DropdownMenuItem(
                value: b.id,
                child: Text(b.label, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() => _bb = v),
        ),
        gap,
        TextField(
          controller: _months,
          keyboardType: TextInputType.number,
          decoration: dec(
            'Thời hạn bảo hành (tháng)',
            hint: widget.warrantyDefault.months != null ? '${widget.warrantyDefault.months} (mặc định)' : '0',
          ),
          onChanged: (_) => setState(() {}),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            w.to.isNotEmpty ? 'Hiệu lực BH: ${fmtDate(w.from)} → ${fmtDate(w.to)}${w.usesDefault ? ' (theo mặc định)' : ''}' : w.missingHint,
            style: TextStyle(color: w.to.isNotEmpty ? null : Theme.of(context).colorScheme.outline),
          ),
        ),
        gap,
        TextField(
          controller: _note,
          decoration: dec('Ghi chú bảo hành', hint: 'VD: bảo hành tại chỗ'),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            if (_id != null)
              TextButton.icon(
                onPressed: _busy ? null : _delete,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Xóa'),
                style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
              ),
            const Spacer(),
            FilledButton.icon(
              onPressed: _busy ? null : _save,
              icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
              label: const Text('Lưu'),
            ),
          ],
        ),
      ],
    );
  }
}
