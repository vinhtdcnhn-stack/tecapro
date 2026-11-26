import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/money_input.dart';
import 'boq_logic.dart';

/// Mở sheet thêm/sửa 1 dòng bảng giá. [row] null = thêm mới (loại [kind], cha [parentId],
/// chèn sau [afterId] nếu có). Trả true khi đã lưu/xóa (để màn gọi tải lại).
Future<bool?> showBoqEditSheet(
  BuildContext context, {
  required String contractId,
  required String currency,
  required List<Json> rows,
  required List<BienBan> bbList,
  required ({String? bbId, int? months}) warrantyDefault,
  required bool showPrice,
  Json? row,
  BoqKind kind = BoqKind.leaf,
  String? parentId,
  String? afterId,
}) {
  final k = row == null ? kind : boqKind(row);
  final title =
      '${row == null ? 'Thêm' : 'Sửa'} ${switch (k) {
        BoqKind.zone => 'phần',
        BoqKind.group => 'hệ thống',
        BoqKind.leaf => 'dòng hàng',
      }}';
  return showRecordSheet<bool>(
    context,
    title: title,
    builder: (_) => _BoqForm(
      contractId: contractId,
      currency: currency,
      rows: rows,
      bbList: bbList,
      warrantyDefault: warrantyDefault,
      showPrice: showPrice,
      row: row,
      kind: k,
      parentId: row == null ? parentId : (row['parent_id']?.toString()),
      afterId: afterId,
    ),
  );
}

class _BoqForm extends ConsumerStatefulWidget {
  const _BoqForm({
    required this.contractId,
    required this.currency,
    required this.rows,
    required this.bbList,
    required this.warrantyDefault,
    required this.showPrice,
    required this.row,
    required this.kind,
    required this.parentId,
    required this.afterId,
  });
  final String contractId, currency;
  final List<Json> rows;
  final List<BienBan> bbList;
  final ({String? bbId, int? months}) warrantyDefault;
  final bool showPrice;
  final Json? row;
  final BoqKind kind;
  final String? parentId, afterId;
  @override
  ConsumerState<_BoqForm> createState() => _BoqFormState();
}

class _BoqFormState extends ConsumerState<_BoqForm> {
  late final Json _r = {...?widget.row};
  late final _name = TextEditingController(text: '${_r['item_name'] ?? ''}');
  late final _hs = TextEditingController(text: '${_r['hs_code'] ?? ''}');
  late final _unit = TextEditingController(text: '${_r['unit'] ?? ''}');
  late final _qty = TextEditingController(text: _strip(_r['quantity']));
  late final _vat = TextEditingController(text: _strip(_r['vat_rate']));
  late final _months = TextEditingController(text: _r['warranty_months'] == null ? '' : '${_r['warranty_months']}');
  late final _note = TextEditingController(text: '${_r['warranty_period'] ?? ''}');
  late String _price = _strip(_r['unit_price']);
  late String? _bb = _r['warranty_bb_id']?.toString();
  late String _type = '${_r['item_type'] ?? 'trong_nuoc'}';
  String? _nameErr;
  bool _busy = false;

  static String _strip(Object? v) {
    final n = num.tryParse('${v ?? ''}');
    if (n == null) return '';
    return n == n.roundToDouble() ? '${n.toInt()}' : '$n';
  }

  bool get _leaf => widget.kind == BoqKind.leaf;
  String? get _id => widget.row?['id']?.toString();

  @override
  void dispose() {
    for (final c in [_name, _hs, _unit, _qty, _vat, _months, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final err = siblingNameError(widget.rows, name: _name.text, parentId: widget.parentId, selfId: _id);
    if (err != null) return setState(() => _nameErr = err);
    final amt = calcAmounts(_qty.text, _price, _vat.text, widget.currency);
    final body = <String, dynamic>{
      'parent_id': widget.parentId == null ? null : int.tryParse(widget.parentId!),
      'row_kind': widget.kind.name,
      'item_name': _name.text.trim(),
      'hs_code': _hs.text.trim(),
      'unit': _unit.text.trim(),
      'quantity': _qty.text.trim().replaceAll(',', '.'),
      'unit_price': _price,
      'amount_before_vat': amt.before,
      'vat_rate': _vat.text.trim().replaceAll(',', '.'),
      'amount_after_vat': amt.after,
      'warranty_period': _note.text,
      'warranty_bb_id': _bb == null ? null : int.tryParse(_bb!),
      'warranty_months': normMonths(_months.text),
      'item_type': _type,
      'multiply_qty': _r['multiply_qty'] == true,
      'hide_amount': _r['hide_amount'] == true,
      // Chống ghi đè: mốc updated_at lúc tải (server so với DB, 409 nếu có người lưu chen).
      if (_id != null && _r['updated_at'] != null) '_updatedAt': _r['updated_at'],
    };
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      if (_id != null) {
        await api.put<dynamic>('/boq/$_id', data: body);
      } else if (widget.afterId != null) {
        await api.post<dynamic>('/contracts/${widget.contractId}/boq/after/${widget.afterId}', data: body);
      } else {
        await api.post<dynamic>('/contracts/${widget.contractId}/boq', data: body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showApiError(context, e);
        // Người khác vừa sửa → đóng để màn tải lại bản mới nhất.
        if (e is ApiException && e.stale) Navigator.pop(context, true);
      }
    }
  }

  Future<void> _delete() async {
    final hasKids = widget.rows.any((r) => '${r['parent_id']}' == _id);
    final msg = 'Xóa "${_name.text.isEmpty ? '(trống)' : _name.text}"${hasKids ? ' cùng toàn bộ dòng con' : ''}?';
    if (!await confirm(context, msg, ok: 'Xóa', danger: true)) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).delete<dynamic>('/boq/$_id');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        showApiError(context, e);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    InputDecoration dec(String l, {String? hint, String? err}) =>
        InputDecoration(labelText: l, hintText: hint, errorText: err, border: const OutlineInputBorder(), isDense: true);
    final cur = widget.currency;
    final amt = calcAmounts(_qty.text, _price, _vat.text, cur);
    final defBB = widget.warrantyDefault.bbId == null ? null : widget.bbList.where((b) => b.id == widget.warrantyDefault.bbId).firstOrNull;
    final w = rowWarranty({'warranty_bb_id': _bb, 'warranty_months': _months.text}, widget.warrantyDefault, {for (final b in widget.bbList) b.id: b});
    final validBB = _bb == null || widget.bbList.any((b) => b.id == _bb);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          maxLines: null,
          decoration: dec(switch (widget.kind) {
            BoqKind.zone => 'Tên phần / phân khu',
            BoqKind.group => 'Tên nhóm / hệ thống',
            BoqKind.leaf => 'Danh mục hàng hóa',
          }, err: _nameErr),
          onChanged: (_) => setState(() => _nameErr = null),
        ),
        if (_leaf) ...[gap, TextField(controller: _hs, decoration: dec('HScode'))],
        if (widget.kind != BoqKind.zone) ...[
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
        ],
        if (_leaf) ...[
          gap,
          Row(
            children: [
              Expanded(
                flex: 2,
                child: widget.showPrice
                    ? MoneyInput(value: _price, label: 'Đơn giá ($cur)', integer: cur == 'VND', onChanged: (v) => setState(() => _price = v))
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
          if (widget.showPrice)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Trước VAT: ${fmtMoney(amt.before, currency: cur)} · Sau VAT: ${fmtMoney(amt.after, currency: cur)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          gap,
          DropdownButtonFormField<String>(
            initialValue: _type,
            decoration: dec('Loại hàng'),
            items: const [
              DropdownMenuItem(value: 'trong_nuoc', child: Text('Trong nước')),
              DropdownMenuItem(value: 'di_thang', child: Text('Đi thẳng')),
            ],
            onChanged: (v) => setState(() => _type = v ?? 'trong_nuoc'),
          ),
          const SizedBox(height: 20),
          Text('Bảo hành', style: Theme.of(context).textTheme.titleSmall),
          gap,
          DropdownButtonFormField<String?>(
            initialValue: validBB ? _bb : null,
            isExpanded: true,
            decoration: dec('Mốc bắt đầu BH (biên bản)'),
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
        ],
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
