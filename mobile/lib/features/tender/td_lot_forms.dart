import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/money_input.dart';
import 'td_data.dart';

/// Form thêm / sửa LÔ ([lot] null = thêm vào gói [tenderId]). Lô "Toàn gói" ẩn tên/mã.
Future<bool> openLotForm(BuildContext context, {required String tenderId, required String ccy, Json? lot}) async =>
    await showRecordSheet<bool>(
      context,
      title: lot == null ? 'Thêm lô' : 'Sửa lô',
      builder: (_) => _LotForm(tenderId: tenderId, ccy: ccy, lot: lot),
    ) ==
    true;

/// Form thêm / sửa NHÀ THẦU trong lô [lotId] ([bidder] null = thêm). Có nút xóa khi sửa.
Future<bool> openBidderForm(BuildContext context, {required String lotId, required String ccy, Json? bidder}) async =>
    await showRecordSheet<bool>(
      context,
      title: bidder == null ? 'Thêm nhà thầu' : '${bidder['bidder_name'] ?? 'Nhà thầu'}',
      builder: (_) => _BidderForm(lotId: lotId, ccy: ccy, bidder: bidder),
    ) ==
    true;

mixin _Saving<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool saving = false;

  Future<void> save(Future<void> Function(Api api) f) async {
    setState(() => saving = true);
    try {
      await f(ref.read(apiProvider));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
}

Widget _resultDrop(String value, ValueChanged<String> on, {String label = 'Kết quả', List<String> opts = tdResults}) =>
    DropdownButtonFormField<String>(
      initialValue: opts.contains(value) ? value : '',
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        const DropdownMenuItem(value: '', child: Text('— Chưa có —')),
        for (final r in opts) DropdownMenuItem(value: r, child: Text(r)),
      ],
      onChanged: (v) => on(v ?? ''),
    );

class _LotForm extends ConsumerStatefulWidget {
  const _LotForm({required this.tenderId, required this.ccy, this.lot});
  final String tenderId;
  final String ccy;
  final Json? lot;

  @override
  ConsumerState<_LotForm> createState() => _LotFormState();
}

class _LotFormState extends ConsumerState<_LotForm> with _Saving {
  Json get _l => widget.lot ?? const {};
  bool get _whole => _l['lot_name'] == 'Toàn gói';
  late final _name = TextEditingController(text: '${_l['lot_name'] ?? ''}');
  late final _code = TextEditingController(text: '${_l['lot_code'] ?? ''}');
  late final _note = TextEditingController(text: '${_l['note'] ?? ''}');
  late Object? _estimate = _l['estimate'];
  late String _result = '${_l['result'] ?? ''}';

  @override
  void dispose() {
    for (final c in [_name, _code, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final name = _name.text.trim();
    if (name.isEmpty) return showOk(context, 'Nhập tên lô.');
    final body = {
      'lot_name': name,
      'lot_code': _code.text,
      'estimate': '${_estimate ?? ''}',
      'result': _result.isEmpty ? null : _result,
      'note': _note.text,
    };
    save((api) async {
      if (widget.lot == null) {
        await api.post<dynamic>('/tender/${widget.tenderId}/lots', data: body);
      } else {
        await api.put<dynamic>('/tender/lots/${_l['id']}', data: body);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_whole) ...[
          TextField(
            controller: _name,
            autofocus: widget.lot == null,
            decoration: const InputDecoration(labelText: 'Tên lô *'),
          ),
          gap,
          TextField(
            controller: _code,
            decoration: const InputDecoration(labelText: 'Mã lô'),
          ),
          gap,
        ],
        MoneyInput(label: 'Dự toán (${tdCcySuffix(widget.ccy)})', value: _estimate, onChanged: (v) => _estimate = v),
        gap,
        _resultDrop(_result, (v) => setState(() => _result = v)),
        gap,
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: saving ? null : _submit, child: Text(saving ? 'Đang lưu…' : (widget.lot == null ? 'Thêm lô' : 'Lưu lô'))),
      ],
    );
  }
}

class _BidderForm extends ConsumerStatefulWidget {
  const _BidderForm({required this.lotId, required this.ccy, this.bidder});
  final String lotId;
  final String ccy;
  final Json? bidder;

  @override
  ConsumerState<_BidderForm> createState() => _BidderFormState();
}

class _BidderFormState extends ConsumerState<_BidderForm> with _Saving {
  Json get _b => widget.bidder ?? const {};
  late final _name = TextEditingController(text: '${_b['bidder_name'] ?? ''}');
  late final _note = TextEditingController(text: '${_b['note'] ?? ''}');
  late Object? _price = _b['bid_price'];
  late bool _self = _b['is_self'] == true;
  late String _tech = '${_b['tech_result'] ?? ''}';

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    if (_name.text.trim().isEmpty) return showOk(context, 'Nhập tên đơn vị trước khi lưu.');
    final body = {
      'bidder_name': _name.text.trim(),
      'bid_price': '${_price ?? ''}',
      'is_self': _self,
      'tech_result': _tech.isEmpty ? null : _tech,
      'note': _note.text,
    };
    save((api) async {
      if (widget.bidder == null) {
        await api.post<dynamic>('/tender/lots/${widget.lotId}/bidders', data: body);
      } else {
        await api.put<dynamic>('/tender/bidders/${_b['id']}', data: body);
      }
    });
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Xoá nhà thầu "${_b['bidder_name'] ?? '(chưa đặt tên)'}"?', ok: 'Xóa', danger: true)) return;
    save((api) => api.delete<dynamic>('/tender/bidders/${_b['id']}'));
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          autofocus: widget.bidder == null,
          decoration: const InputDecoration(labelText: 'Tên đơn vị *'),
        ),
        gap,
        MoneyInput(label: 'Giá dự thầu (${tdCcySuffix(widget.ccy)})', value: _price, integer: widget.ccy == 'VND', onChanged: (v) => _price = v),
        CheckboxListTile(
          value: _self,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Đây là công ty của tôi'),
          subtitle: const Text('Mỗi lô chỉ 1 đơn vị — đánh dấu ở đây sẽ bỏ đánh dấu đơn vị khác.'),
          onChanged: (v) => setState(() => _self = v == true),
        ),
        _resultDrop(_tech, (v) => setState(() => _tech = v), label: 'Kết quả kỹ thuật', opts: tdTechResults),
        gap,
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            if (widget.bidder != null)
              TextButton(
                onPressed: saving ? null : _delete,
                child: const Text('Xóa', style: TextStyle(color: Color(0xFFDC2626))),
              ),
            const Spacer(),
            FilledButton(onPressed: saving ? null : _submit, child: Text(saving ? 'Đang lưu…' : 'Lưu')),
          ],
        ),
      ],
    );
  }
}
