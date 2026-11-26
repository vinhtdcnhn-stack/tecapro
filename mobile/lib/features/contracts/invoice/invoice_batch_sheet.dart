import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/money_input.dart';
import 'invoice_logic.dart';

const invoiceCurrencies = ['VND', 'USD', 'EUR', 'JPY', 'SGD', 'CNY'];

/// Sheet tạo/sửa một ĐỢT xuất hóa đơn (bản app của `InvoiceBatchModal`, không có Excel).
/// Trả true khi đã lưu.
Future<bool?> showInvoiceBatchSheet(
  BuildContext context, {
  required String contractId,
  required Json contract,
  required List<Json> summary,
  required List<Json> invoices,
  Json? initial,
}) => showRecordSheet<bool>(
  context,
  title: initial == null ? 'Thêm đợt xuất hóa đơn' : 'Sửa đợt xuất hóa đơn',
  builder: (_) => _BatchForm(contractId: contractId, contract: contract, summary: summary, invoices: invoices, initial: initial),
);

class _BatchForm extends ConsumerStatefulWidget {
  const _BatchForm({required this.contractId, required this.contract, required this.summary, required this.invoices, this.initial});
  final String contractId;
  final Json contract;
  final List<Json> summary, invoices;
  final Json? initial;
  @override
  ConsumerState<_BatchForm> createState() => _BatchFormState();
}

class _BatchFormState extends ConsumerState<_BatchForm> {
  late final Map<String, Json> _boq = {for (final s in widget.summary) '${s['boq_id']}': s};
  late final Map<String, double> _remain = remainByBoq(widget.summary, widget.invoices, widget.initial == null ? null : '${widget.initial!['id']}');
  late final _no = TextEditingController(text: '${widget.initial?['invoice_no'] ?? ''}');
  late final _note = TextEditingController(text: '${widget.initial?['note'] ?? ''}');
  late String? _date = '${widget.initial?['invoice_date'] ?? ''}'.length >= 10 ? '${widget.initial!['invoice_date']}'.substring(0, 10) : null;
  late String _cur = '${widget.initial?['currency_code'] ?? widget.contract['currency_code'] ?? 'VND'}';
  late Object? _rate = widget.initial?['exchange_rate'] ?? widget.contract['exchange_rate'] ?? 1;
  late final List<Json> _rows = [
    for (final it in itemsOf(widget.initial ?? const {}))
      // chốt cứng theo bảng giá hiện tại (kể cả dòng cũ)
      _fromBoq(_boq['${it['boq_id']}'], it['quantity']) ?? it,
  ];
  String? _error;
  bool _busy = false;

  Json? _fromBoq(Json? b, Object? qty) => b == null
      ? null
      : {
          'boq_id': b['boq_id'],
          'item_name': b['item_name'],
          'unit': b['unit'],
          'unit_price': b['unit_price'],
          'vat_rate': b['vat_rate'],
          'quantity': qty,
        };

  String _label(Json b) {
    final p = '${b['group_path'] ?? ''}';
    return p.isEmpty ? '${b['item_name']}' : '${b['item_name']} — $p';
  }

  @override
  void dispose() {
    _no.dispose();
    _note.dispose();
    super.dispose();
  }

  /// Chọn các mặt hàng còn tồn (chưa có trong đợt) — SL mặc định = phần còn có thể xuất.
  Future<void> _pick() async {
    final have = {for (final r in _rows) '${r['boq_id']}'};
    final cands = [
      for (final b in widget.summary)
        if ((_remain['${b['boq_id']}'] ?? 0) > 1e-6 && !have.contains('${b['boq_id']}')) b,
    ];
    if (cands.isEmpty) {
      showOk(context, 'Không còn mặt hàng tồn chưa xuất để thêm.');
      return;
    }
    final picked = await showModalBottomSheet<Set<String>>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => _PickList(items: cands, remain: _remain, label: _label),
    );
    if (picked == null || picked.isEmpty) return;
    setState(() {
      for (final b in cands) {
        final id = '${b['boq_id']}';
        if (picked.contains(id)) _rows.add(_fromBoq(b, (_remain[id] ?? 0) < 0 ? 0 : _remain[id])!);
      }
    });
  }

  Future<void> _save() async {
    final items = _rows.where((r) => toNum(r['quantity']) > 0).toList();
    if (items.isEmpty) {
      setState(() => _error = 'Cần ít nhất 1 dòng đã chọn mặt hàng và có số lượng.');
      return;
    }
    final err = validateInvoiceItems(items, _remain, {for (final b in widget.summary) '${b['boq_id']}': '${b['item_name']}'});
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final body = {
      'invoice_no': _no.text,
      'invoice_date': _date,
      'currency_code': _cur,
      'exchange_rate': toNum(_rate) == 0 ? 1 : toNum(_rate),
      'note': _note.text,
      'items': [
        for (final r in items)
          {
            'boq_id': r['boq_id'],
            'item_name': r['item_name'],
            'unit': r['unit'],
            'quantity': toNum(r['quantity']),
            'unit_price': toNum(r['unit_price']),
            'vat_rate': toNum(r['vat_rate']),
          },
      ],
    };
    try {
      final api = ref.read(apiProvider);
      if (widget.initial == null) {
        await api.post<dynamic>('/contracts/${widget.contractId}/invoices', data: body);
      } else {
        await api.put<dynamic>('/invoices/${widget.initial!['id']}', data: body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _busy = false);
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = invoiceTotals(_rows);
    final muted = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _no,
                  decoration: const InputDecoration(labelText: 'Số hóa đơn', hintText: 'Số HĐ GTGT'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DateInput(label: 'Ngày xuất', value: _date, onChanged: (v) => setState(() => _date = v)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('Thiếu Số HĐ hoặc Ngày xuất → đợt là NHÁP (chưa tính vào "Đã xuất").', style: muted),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: invoiceCurrencies.contains(_cur) ? _cur : 'VND',
                  decoration: const InputDecoration(labelText: 'Tiền tệ'),
                  items: [for (final c in invoiceCurrencies) DropdownMenuItem(value: c, child: Text(c))],
                  onChanged: (v) => setState(() => _cur = v ?? 'VND'),
                ),
              ),
              if (_cur != 'VND') ...[
                const SizedBox(width: 12),
                Expanded(
                  child: MoneyInput(value: _rate, integer: true, label: 'Tỷ giá', onChanged: (v) => _rate = v),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Ghi chú'),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text('Hàng trong đợt (${_rows.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              TextButton.icon(onPressed: _pick, icon: const Icon(Icons.playlist_add), label: const Text('Thêm hàng tồn')),
            ],
          ),
          for (var i = 0; i < _rows.length; i++) _itemRow(i, muted),
          const Divider(),
          Text('Trước VAT: ${fmtMoney(t.before, currency: _cur)} $_cur', textAlign: TextAlign.right),
          Text(
            'Sau VAT: ${fmtMoney(t.after, currency: _cur)} $_cur',
            textAlign: TextAlign.right,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (_error != null) ...[const SizedBox(height: 8), Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))],
          const SizedBox(height: 16),
          FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : 'Lưu')),
        ],
      ),
    );
  }

  Widget _itemRow(int i, TextStyle muted) {
    final r = _rows[i];
    final id = '${r['boq_id']}';
    final b = _boq[id];
    final rem = _remain[id];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b == null ? '${r['item_name']} (không có trong bảng giá)' : _label(b), style: const TextStyle(fontWeight: FontWeight.w500)),
                Text(
                  'Đơn giá ${fmtMoney(r['unit_price'], currency: _cur)} · VAT ${fmtQty(r['vat_rate'])}%'
                  '${rem == null ? '' : ' · còn có thể xuất ${fmtQty(rem < 0 ? 0 : rem)}'}',
                  style: muted,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 110,
            child: MoneyInput(
              key: ValueKey('q$id'),
              value: r['quantity'],
              label: 'SL ${r['unit'] ?? ''}',
              onChanged: (v) => setState(() => r['quantity'] = v),
            ),
          ),
          IconButton(onPressed: () => setState(() => _rows.removeAt(i)), icon: const Icon(Icons.close)),
        ],
      ),
    );
  }
}

class _PickList extends StatefulWidget {
  const _PickList({required this.items, required this.remain, required this.label});
  final List<Json> items;
  final Map<String, double> remain;
  final String Function(Json) label;
  @override
  State<_PickList> createState() => _PickListState();
}

class _PickListState extends State<_PickList> {
  final _sel = <String>{};
  @override
  Widget build(BuildContext context) {
    final all = widget.items.every((b) => _sel.contains('${b['boq_id']}'));
    return Column(
      children: [
        CheckboxListTile(
          value: all,
          title: const Text('Chọn tất cả hàng còn tồn', style: TextStyle(fontWeight: FontWeight.w600)),
          onChanged: (v) => setState(() => v == true ? _sel.addAll(widget.items.map((b) => '${b['boq_id']}')) : _sel.clear()),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            children: [
              for (final b in widget.items)
                CheckboxListTile(
                  value: _sel.contains('${b['boq_id']}'),
                  title: Text(widget.label(b)),
                  subtitle: Text('Còn có thể xuất: ${fmtQty(widget.remain['${b['boq_id']}'])} ${b['unit'] ?? ''}'),
                  onChanged: (v) => setState(() => v == true ? _sel.add('${b['boq_id']}') : _sel.remove('${b['boq_id']}')),
                ),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: () => Navigator.pop(context, _sel), child: Text('Thêm ${_sel.length} mặt hàng')),
            ),
          ),
        ),
      ],
    );
  }
}
