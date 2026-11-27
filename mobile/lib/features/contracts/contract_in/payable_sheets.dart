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
import '../receivable/receivable_logic.dart' show amountFromRatio, calcVnd, ratioOf;
import 'cin_data.dart' show Json;
import 'payable_logic.dart';

String _raw(Object? v) => v == null ? '' : '$v';
String? _d10(Object? v) => _raw(v).length >= 10 ? _raw(v).substring(0, 10) : null;
String _fmtRatio(double? v) => v == null ? '' : v.toStringAsFixed(4).replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');

/// Hàng nút Xóa (khi sửa) + Lưu dùng chung cho 2 form.
Widget _actions(BuildContext context, {required bool busy, required bool canDelete, required VoidCallback onSave, VoidCallback? onDelete}) => Row(
  children: [
    if (canDelete)
      TextButton.icon(
        onPressed: busy ? null : onDelete,
        icon: const Icon(Icons.delete_outline),
        label: const Text('Xóa'),
        style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
      ),
    const Spacer(),
    FilledButton(onPressed: busy ? null : onSave, child: Text(busy ? 'Đang lưu…' : 'Lưu')),
  ],
);

/// Thêm/sửa một khoản phải trả theo ĐKTT. Trả true khi đã lưu/xóa (hoặc xung đột cần tải lại).
Future<bool?> showPayableSheet(
  BuildContext context, {
  required String inId,
  required String currency,
  required double rate,
  required double refTotal,
  required bool showAmounts,
  int linkedCount = 0,
  Json? row,
}) => showRecordSheet<bool>(
  context,
  title: row == null ? 'Thêm khoản phải trả' : 'Sửa khoản phải trả',
  builder: (_) =>
      _PayableForm(inId: inId, currency: currency, rate: rate, refTotal: refTotal, showAmounts: showAmounts, linkedCount: linkedCount, row: row),
);

class _PayableForm extends ConsumerStatefulWidget {
  const _PayableForm({
    required this.inId,
    required this.currency,
    required this.rate,
    required this.refTotal,
    required this.showAmounts,
    required this.linkedCount,
    this.row,
  });
  final String inId, currency;
  final double rate, refTotal;
  final bool showAmounts;
  final int linkedCount;
  final Json? row;
  @override
  ConsumerState<_PayableForm> createState() => _PayableFormState();
}

class _PayableFormState extends ConsumerState<_PayableForm> {
  bool get _isNew => widget.row == null;
  late final Json _r = widget.row == null
      ? <String, dynamic>{
          'payment_method': 'TT',
          'currency_code': widget.currency,
          'amount': '',
          'exchange_rate': widget.currency == 'VND' ? 1 : widget.rate,
          'due_date': null,
        }
      : {...widget.row!};
  late final _desc = TextEditingController(text: _raw(_r['description']));
  late final _reason = TextEditingController(text: _raw(_r['delay_reason']));
  late final _ratio = TextEditingController(text: _raw(_r['amount']).isEmpty ? '' : _fmtRatio(ratioOf(_r['amount'], widget.refTotal)));
  int _amountGen = 0;
  bool _busy = false;

  String get _cur => _raw(_r['currency_code']).isEmpty ? 'VND' : _raw(_r['currency_code']);

  @override
  void dispose() {
    for (final x in [_desc, _reason, _ratio]) {
      x.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final body = <String, dynamic>{
      'description': _desc.text,
      'payment_method': _r['payment_method'] ?? 'TT',
      'currency_code': _cur,
      'amount': _r['amount'],
      'exchange_rate': _cur == 'VND' ? 1 : _r['exchange_rate'],
      'due_date': _d10(_r['due_date']),
      'delay_reason': _reason.text,
      if (!_isNew && _raw(widget.row!['updated_at']).isNotEmpty) '_updatedAt': widget.row!['updated_at'],
    };
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      if (_isNew) {
        await api.post<dynamic>('/contract-ins/${widget.inId}/payables', data: body);
      } else {
        await api.put<dynamic>('/payables/${_r['id']}', data: body);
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
    final n = widget.linkedCount;
    final warn = n > 0 ? '\n\n$n đợt thanh toán đang gắn vào khoản này sẽ KHÔNG bị xóa, chúng chuyển xuống mục "Đợt thanh toán chưa gắn khoản".' : '';
    if (!await confirm(context, 'Xóa khoản phải trả "${_desc.text.isEmpty ? '(trống)' : _desc.text}"?$warn', ok: 'Xóa', danger: true)) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).delete<dynamic>('/payables/${_r['id']}');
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
    final ref0 = widget.refTotal;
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
          gap,
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: payMethods.contains(_r['payment_method']) ? _r['payment_method'] as String : 'TT',
                  decoration: const InputDecoration(labelText: 'Phương thức'),
                  items: [for (final m in payMethods) DropdownMenuItem(value: m, child: Text(m))],
                  onChanged: (v) => setState(() => _r['payment_method'] = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: payCurrencies.contains(_cur) ? _cur : 'VND',
                  decoration: const InputDecoration(labelText: 'Đồng tiền'),
                  items: [for (final c in payCurrencies) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) => setState(() {
                    _r['currency_code'] = v ?? 'VND';
                    if (v == 'VND') _r['exchange_rate'] = 1;
                  }),
                ),
              ),
            ],
          ),
          if (widget.showAmounts) ...[
            gap,
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _ratio,
                    enabled: ref0 > 0,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                    decoration: InputDecoration(labelText: '% giá trị', suffixText: '%', helperText: ref0 > 0 ? null : 'Chưa có bảng giá mua'),
                    onChanged: (v) => setState(() {
                      final a = amountFromRatio(v.replaceAll(',', '.'), ref0);
                      _r['amount'] = vnd ? a.roundToDouble() : a;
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
                      _ratio.text = _fmtRatio(ratioOf(v, ref0));
                    }),
                  ),
                ),
              ],
            ),
            if (!vnd) ...[
              gap,
              MoneyInput(value: _r['exchange_rate'], label: 'Tỷ giá (VNĐ/$_cur)', onChanged: (v) => setState(() => _r['exchange_rate'] = v)),
              const SizedBox(height: 6),
              Text('Quy đổi VNĐ: ${fmtMoney(calcVnd(_r['amount'], _r['exchange_rate'], _cur))} đ', style: muted),
            ],
          ],
          gap,
          DateInput(label: 'Thời hạn trả', value: _d10(_r['due_date']), onChanged: (v) => setState(() => _r['due_date'] = v)),
          gap,
          TextField(
            controller: _reason,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Nguyên nhân trượt', hintText: '(nếu có)'),
          ),
          const SizedBox(height: 16),
          _actions(context, busy: _busy, canDelete: !_isNew, onSave: _save, onDelete: _delete),
        ],
      ),
    );
  }
}

/// Thêm/sửa một đợt thanh toán. Đợt mới gắn sẵn vào [payable] và kế thừa đồng tiền + tỷ giá của
/// khoản; khi sửa có thể đổi khoản gắn vào ([payables]) — dùng để "cứu" đợt chưa gắn khoản.
Future<bool?> showInPaymentSheet(
  BuildContext context, {
  required String inId,
  required List<Json> payables,
  Json? payable,
  Json? pay,
  required bool showAmounts,
}) => showRecordSheet<bool>(
  context,
  title: pay == null ? 'Thêm đợt thanh toán' : 'Sửa đợt thanh toán',
  builder: (_) => _PaymentForm(inId: inId, payables: payables, payable: payable, pay: pay, showAmounts: showAmounts),
);

class _PaymentForm extends ConsumerStatefulWidget {
  const _PaymentForm({required this.inId, required this.payables, this.payable, this.pay, required this.showAmounts});
  final String inId;
  final List<Json> payables;
  final Json? payable, pay;
  final bool showAmounts;
  @override
  ConsumerState<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<_PaymentForm> {
  bool get _isNew => widget.pay == null;
  late String? _date = _isNew ? todayIso() : _d10(widget.pay!['payment_date']);
  late Object? _amount = widget.pay?['amount'];
  late String _payableId = _raw(widget.pay?['payable_id'] ?? widget.payable?['id']);
  late final _note = TextEditingController(text: _raw(widget.pay?['note']));
  bool _busy = false;

  Json? get _src => _isNew ? widget.payable : widget.pay;
  String get _cur => _raw(_src?['currency_code']).isEmpty ? 'VND' : _raw(_src?['currency_code']);
  Object? get _rate => _cur == 'VND' ? 1 : (_src?['exchange_rate'] ?? 1);
  Json? get _linked => widget.payables.where((p) => '${p['id']}' == _payableId).firstOrNull;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final body = <String, dynamic>{
      'payment_date': _date,
      'currency_code': _cur,
      'amount': _amount,
      'exchange_rate': _rate,
      'payment_ratio': paymentRatio(_amount, _linked?['amount']),
      'note': _note.text,
      'payable_id': _payableId.isEmpty ? null : _payableId,
      if (!_isNew && _raw(widget.pay!['updated_at']).isNotEmpty) '_updatedAt': widget.pay!['updated_at'],
    };
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      if (_isNew) {
        await api.post<dynamic>('/contract-ins/${widget.inId}/payments', data: body);
      } else {
        await api.put<dynamic>('/payments/${widget.pay!['id']}', data: body);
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
    if (!await confirm(context, 'Xóa đợt thanh toán này?', ok: 'Xóa', danger: true)) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).delete<dynamic>('/payments/${widget.pay!['id']}');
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
    const gap = SizedBox(height: 12);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_isNew)
            Text('Khoản: ${_raw(widget.payable?['description']).isEmpty ? '(trống)' : widget.payable!['description']}', style: muted)
          else
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: widget.payables.any((p) => '${p['id']}' == _payableId) ? _payableId : '',
              decoration: const InputDecoration(labelText: 'Gắn vào khoản'),
              items: [
                const DropdownMenuItem(value: '', child: Text('— Chưa gắn —')),
                for (final p in widget.payables)
                  DropdownMenuItem(
                    value: '${p['id']}',
                    child: Text(_raw(p['description']).isEmpty ? 'Khoản #${p['id']}' : '${p['description']}', overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _payableId = v ?? ''),
            ),
          gap,
          DateInput(label: 'Ngày thanh toán', value: _date, onChanged: (v) => setState(() => _date = v)),
          if (widget.showAmounts) ...[
            gap,
            MoneyInput(value: _amount, integer: _cur == 'VND', label: 'Giá trị', suffix: _cur, onChanged: (v) => setState(() => _amount = v)),
            if (_cur != 'VND') ...[
              const SizedBox(height: 6),
              Text('Quy đổi VNĐ (tỷ giá ${fmtQty(_rate)}): ${fmtMoney(calcVnd(_amount, _rate, _cur))} đ', style: muted),
            ],
          ],
          gap,
          TextField(
            controller: _note,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Ghi chú'),
          ),
          const SizedBox(height: 16),
          _actions(context, busy: _busy, canDelete: !_isNew, onSave: _save, onDelete: _delete),
        ],
      ),
    );
  }
}
