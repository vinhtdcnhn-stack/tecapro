import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/money_input.dart';
import 'receivable_logic.dart';

/// Bối cảnh chung cho 2 sheet: đồng tiền/tỷ giá HĐ, tổng tham chiếu, mốc biên bản.
class RecvCtx {
  const RecvCtx({
    required this.contractId,
    required this.currency,
    required this.exRate,
    required this.refTotal,
    required this.bbDates,
    required this.baseOptions,
    required this.contractDate,
    required this.showAmounts,
  });
  final String contractId, currency;
  final double exRate, refTotal;
  final Map<String, String> bbDates;
  final List<(String, String)> baseOptions;
  final String? contractDate;
  final bool showAmounts;
}

String _unit(String cur) => cur == 'VND' ? 'đ' : cur;
String _raw(Object? v) => v == null ? '' : '$v';

/// Thêm/sửa một khoản phải thu theo ĐKTT. Trả true khi đã lưu/xóa (hoặc xung đột cần tải lại).
Future<bool?> showScheduleSheet(BuildContext context, RecvCtx ctx, {Json? row}) => showRecordSheet<bool>(
  context,
  title: row == null ? 'Thêm khoản phải thu' : 'Sửa khoản phải thu',
  builder: (_) => _ScheduleForm(ctx: ctx, row: row),
);

class _ScheduleForm extends ConsumerStatefulWidget {
  const _ScheduleForm({required this.ctx, this.row});
  final RecvCtx ctx;
  final Json? row;
  @override
  ConsumerState<_ScheduleForm> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends ConsumerState<_ScheduleForm> {
  RecvCtx get c => widget.ctx;
  bool get _isNew => widget.row == null;
  late final Json _r = widget.row == null
      ? <String, dynamic>{
          'description': '',
          'currency_code': c.currency,
          'amount': '',
          'exchange_rate': c.currency == 'VND' ? 1 : c.exRate,
          'due_date': '',
          'delay_reason': '',
          'due_offset_days': '',
          'due_base_bb_type_id': '',
          'due_base_anchor': '',
        }
      : {...widget.row!};
  late final _desc = TextEditingController(text: _raw(_r['description']));
  late final _offset = TextEditingController(text: _raw(_r['due_offset_days']));
  late final _reason = TextEditingController(text: _raw(_r['delay_reason']));
  late final _ratio = TextEditingController(text: _fmtRatio(ratioOf(_r['amount'], c.refTotal)));
  int _amountGen = 0; // đổi khóa ô Giá trị khi % tự tính lại giá trị
  bool _busy = false;

  String get _cur => '${_r['currency_code'] ?? c.currency}';

  static String _fmtRatio(double? v) {
    if (v == null) return '';
    var s = v.toStringAsFixed(4);
    s = s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
    return s;
  }

  @override
  void dispose() {
    for (final x in [_desc, _offset, _reason, _ratio]) {
      x.dispose();
    }
    super.dispose();
  }

  String get _baseVal => _r['due_base_anchor'] == 'contract' ? 'contract' : _raw(_r['due_base_bb_type_id']);

  String? get _due => resolveDueDate(_r, c.bbDates, c.contractDate);

  Future<void> _save() async {
    _r['description'] = _desc.text;
    _r['due_offset_days'] = _offset.text.trim();
    _r['delay_reason'] = _reason.text;
    if (needsRate(_cur, _r['exchange_rate'])) {
      showApiError(context, 'Vui lòng nhập tỷ giá quy đổi VNĐ cho đồng tiền $_cur.');
      return;
    }
    final body = <String, dynamic>{
      'description': _r['description'],
      'currency_code': _cur,
      'amount': _r['amount'],
      'exchange_rate': _cur == 'VND' ? 1 : _r['exchange_rate'],
      'due_date': _due, // lưu thời hạn đã giải để nơi khác đọc mốc thực
      'delay_reason': _r['delay_reason'],
      'due_offset_days': _r['due_offset_days'],
      'due_base_bb_type_id': _raw(_r['due_base_bb_type_id']).isEmpty ? null : _r['due_base_bb_type_id'],
      'due_base_anchor': _raw(_r['due_base_anchor']).isEmpty ? null : _r['due_base_anchor'],
      if (!_isNew && _raw(widget.row!['updated_at']).isNotEmpty) '_updatedAt': widget.row!['updated_at'],
    };
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      if (_isNew) {
        await api.post<dynamic>('/contracts/${c.contractId}/receivable', data: body);
      } else {
        await api.put<dynamic>('/receivable/${_r['id']}', data: body);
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
    if (!await confirm(context, 'Xóa khoản phải thu "${_desc.text.isEmpty ? '(trống)' : _desc.text}"?', ok: 'Xóa', danger: true)) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).delete<dynamic>('/receivable/${_r['id']}');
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
    final muted = TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 13);
    final vnd = _cur == 'VND';
    final baseItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem(value: '', child: Text('Nhập ngày')),
      const DropdownMenuItem(value: 'contract', child: Text('Ngày ký HĐ')),
      for (final (id, code) in c.baseOptions)
        DropdownMenuItem(
          value: id,
          child: Text(code, overflow: TextOverflow.ellipsis),
        ),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _desc,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Mô tả điều kiện thanh toán', hintText: 'VD: 30% đặt cọc khi ký HĐ...'),
          ),
          if (c.showAmounts) ...[
            gap,
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _ratio,
                    enabled: c.refTotal > 0,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    decoration: InputDecoration(labelText: '% theo HĐ', suffixText: '%', helperText: c.refTotal > 0 ? null : 'Chưa có bảng giá'),
                    onChanged: (v) => setState(() {
                      _r['amount'] = amountFromRatio(v.replaceAll(',', '.'), c.refTotal);
                      _amountGen++;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: MoneyInput(
                    key: ValueKey('amt$_amountGen'),
                    value: _r['amount'],
                    integer: vnd,
                    label: 'Giá trị',
                    suffix: _cur,
                    onChanged: (v) => setState(() {
                      _r['amount'] = v;
                      _ratio.text = _fmtRatio(ratioOf(v, c.refTotal));
                    }),
                  ),
                ),
              ],
            ),
            if (!vnd) ...[
              gap,
              MoneyInput(value: _r['exchange_rate'], label: 'Tỷ giá (VNĐ/$_cur)', onChanged: (v) => setState(() => _r['exchange_rate'] = v)),
              const SizedBox(height: 6),
              Text('Quy đổi VNĐ (chỉ hiển thị): ${fmtMoney(calcVnd(_r['amount'], _r['exchange_rate'], _cur))} đ', style: muted),
            ],
          ],
          gap,
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: baseItems.any((i) => i.value == _baseVal) ? _baseVal : '',
            decoration: const InputDecoration(labelText: 'Thời hạn thu — mốc gốc'),
            items: baseItems,
            onChanged: (v) => setState(() {
              final val = v ?? '';
              _r['due_base_anchor'] = val == 'contract' ? 'contract' : '';
              _r['due_base_bb_type_id'] = val == 'contract' || val.isEmpty ? '' : val;
            }),
          ),
          gap,
          if (_baseVal.isNotEmpty) ...[
            TextField(
              controller: _offset,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Số ngày từ mốc gốc', hintText: '30'),
              onChanged: (v) => setState(() => _r['due_offset_days'] = v.trim()),
            ),
            const SizedBox(height: 6),
            Text('Thời hạn thu (tự tính): ${fmtDate(_due)}', style: muted),
          ] else
            DateInput(
              label: 'Thời hạn thu',
              value: _raw(_r['due_date']).length >= 10 ? _raw(_r['due_date']).substring(0, 10) : null,
              onChanged: (v) => setState(() => _r['due_date'] = v ?? ''),
            ),
          gap,
          TextField(
            controller: _reason,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Nguyên nhân trượt', hintText: '(nếu có)'),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (!_isNew)
                TextButton.icon(
                  onPressed: _busy ? null : _delete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Xóa'),
                  style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                ),
              const Spacer(),
              FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : 'Lưu')),
            ],
          ),
        ],
      ),
    );
  }
}

/// Thêm/sửa một đợt tiền về gắn vào [sched]. Đồng tiền + tỷ giá lấy theo khoản phải thu.
Future<bool?> showPaymentSheet(BuildContext context, RecvCtx ctx, {required Json sched, Json? pay}) => showRecordSheet<bool>(
  context,
  title: pay == null ? 'Thêm đợt tiền về' : 'Sửa đợt tiền về',
  builder: (_) => _PaymentForm(ctx: ctx, sched: sched, pay: pay),
);

class _PaymentForm extends ConsumerStatefulWidget {
  const _PaymentForm({required this.ctx, required this.sched, this.pay});
  final RecvCtx ctx;
  final Json sched;
  final Json? pay;
  @override
  ConsumerState<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<_PaymentForm> {
  bool get _isNew => widget.pay == null;
  late String? _date = _isNew
      ? todayIso()
      : (_raw(widget.pay!['payment_date']).length >= 10 ? _raw(widget.pay!['payment_date']).substring(0, 10) : null);
  late Object? _amount = widget.pay?['amount'];
  late final _note = TextEditingController(text: _raw(widget.pay?['note']));
  bool _busy = false;

  String get _cur => '${(_isNew ? widget.sched['currency_code'] : widget.pay!['currency_code']) ?? widget.ctx.currency}';
  Object? get _rate => _isNew ? (widget.sched['exchange_rate'] ?? 1) : widget.pay!['exchange_rate'];

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (needsRate(_cur, _rate)) {
      showApiError(context, 'Nhập tỷ giá cho $_cur ở khoản phải thu trước.');
      return;
    }
    final body = <String, dynamic>{
      'payment_date': _date,
      'currency_code': _cur,
      'amount': _amount,
      'exchange_rate': _rate,
      'amount_vnd': calcVnd(_amount, _rate, _cur),
      'note': _note.text,
      'schedule_id': widget.sched['id'],
      if (!_isNew && _raw(widget.pay!['updated_at']).isNotEmpty) '_updatedAt': widget.pay!['updated_at'],
    };
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      if (_isNew) {
        await api.post<dynamic>('/contracts/${widget.ctx.contractId}/receivable-payments', data: body);
      } else {
        await api.put<dynamic>('/receivable-payments/${widget.pay!['id']}', data: body);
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
    if (!await confirm(context, 'Xóa đợt tiền về này?', ok: 'Xóa', danger: true)) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).delete<dynamic>('/receivable-payments/${widget.pay!['id']}');
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 13);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Khoản: ${_raw(widget.sched['description']).isEmpty ? '(trống)' : widget.sched['description']}', style: muted),
          const SizedBox(height: 12),
          DateInput(label: 'Ngày nhận', value: _date, onChanged: (v) => setState(() => _date = v)),
          const SizedBox(height: 12),
          MoneyInput(value: _amount, integer: _cur == 'VND', label: 'Giá trị (${_unit(_cur)})', onChanged: (v) => setState(() => _amount = v)),
          if (_cur != 'VND') ...[
            const SizedBox(height: 6),
            Text('Quy đổi VNĐ (chỉ hiển thị, tỷ giá ${fmtQty(_rate)}): ${fmtMoney(calcVnd(_amount, _rate, _cur))} đ', style: muted),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Ghi chú'),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              if (!_isNew)
                TextButton.icon(
                  onPressed: _busy ? null : _delete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Xóa'),
                  style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                ),
              const Spacer(),
              FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : 'Lưu')),
            ],
          ),
        ],
      ),
    );
  }
}
