import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/data/common_providers.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/date_input.dart';
import '../../core/ui/money_input.dart';
import '../../core/ui/pickers.dart';
import 'td_data.dart';

/// Mở form thêm / sửa gói thầu (bản app của `TenderModal`). Trưởng ban ([head]) phân công
/// người làm thầu & AM ngay trong form. Trả id gói khi lưu xong.
Future<Object?> openTenderForm(BuildContext context, {Json? tender, required bool head, required List<Json> members}) => showRecordSheet<Object?>(
  context,
  title: tender == null ? 'Thêm gói thầu' : 'Sửa gói thầu',
  builder: (_) => TenderForm(tender: tender, head: head, members: members),
);

class TenderForm extends ConsumerStatefulWidget {
  const TenderForm({super.key, this.tender, required this.head, required this.members});
  final Json? tender;
  final bool head;
  final List<Json> members;

  @override
  ConsumerState<TenderForm> createState() => _TenderFormState();
}

class _TenderFormState extends ConsumerState<TenderForm> {
  Json get _t => widget.tender ?? const {};
  late final _ctl = {
    for (final k in ['package_name', 'package_code', 'guarantee', 'pakd_no', 'uq_no', 'assign_decision', 'note'])
      k: TextEditingController(text: '${_t[k] ?? ''}'),
  };
  late String _customer = '${_t['customer_id'] ?? ''}';
  late String _ccy = '${_t['currency_code'] ?? 'VND'}';
  late Object? _estimate = _t['estimate'];
  late Object? _rate = _t['exchange_rate'];
  late String? _submit = '${_t['submit_date'] ?? ''}'.length >= 10 ? '${_t['submit_date']}'.substring(0, 10) : null;
  late String _field = '${_t['field'] ?? ''}';
  late String _bidStatus = tdBidStatuses.contains(_t['bid_status']) ? '${_t['bid_status']}' : 'Đang làm thầu';
  late String _result = '${_t['result'] ?? ''}';
  late String _bidMaker = '${_t['bid_maker_id'] ?? ''}';
  late String _am = '${_t['am_id'] ?? ''}';
  String? _err;
  bool _saving = false;

  bool get _foreign => _ccy != 'VND';

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_ctl['package_name']!.text.trim().isEmpty) return setState(() => _err = 'Tên gói thầu không được để trống.');
    if (_foreign && (num.tryParse('${_rate ?? ''}') ?? 0) <= 0) return setState(() => _err = 'Nhập tỷ giá VNĐ/$_ccy cho gói thầu ngoại tệ.');
    setState(() {
      _saving = true;
      _err = null;
    });
    final body = {
      for (final e in _ctl.entries) e.key: e.value.text,
      'customer_id': _customer,
      'investor': _t['investor'],
      'currency_code': _ccy,
      'estimate': '${_estimate ?? ''}',
      'exchange_rate': _foreign ? '$_rate' : 1,
      'submit_date': _submit ?? '',
      'field': _field,
      'bid_status': _bidStatus,
      'result': _result,
      if (widget.head) ...{'bid_maker_id': _bidMaker.isEmpty ? null : _bidMaker, 'am_id': _am.isEmpty ? null : _am},
    };
    try {
      final api = ref.read(apiProvider);
      final id = widget.tender == null ? (await api.post<Map>('/tender', data: body))['id'] : _t['id'];
      if (widget.tender != null) await api.put<dynamic>('/tender/${_t['id']}', data: body);
      tdInvalidate(ref, id);
      if (mounted) Navigator.pop(context, id);
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _text(String key, String label, {int lines = 1}) => TextField(
    controller: _ctl[key],
    minLines: lines,
    maxLines: lines == 1 ? 1 : null,
    decoration: InputDecoration(labelText: label),
  );

  Widget _drop(String label, String value, List<String> opts, ValueChanged<String> on, {String empty = '—'}) => DropdownButtonFormField<String>(
    isExpanded: true,
    initialValue: value.isEmpty || opts.contains(value) ? value : '',
    decoration: InputDecoration(labelText: label),
    items: [
      if (empty.isNotEmpty) DropdownMenuItem(value: '', child: Text(empty)),
      for (final o in opts) DropdownMenuItem(value: o, child: Text(o)),
    ],
    onChanged: (v) => setState(() => on(v ?? '')),
  );

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customersProvider).value ?? const [];
    final users = ref.watch(usersProvider).value ?? const [];
    // Người làm thầu: ưu tiên thành viên Ban Đấu thầu; AM: mọi người.
    final memberIds = {for (final m in widget.members) '${m['user_id']}'};
    final bidOpts = users.where((u) => memberIds.contains('${u['id']}')).toList();
    List<PickItem> userItems(List<Json> list, String keep, String none) => [
      PickItem('', none),
      for (final u in selectableUsers(list, [keep])) PickItem('${u['id']}', userLabel(u), sub: u['department_name'] as String?),
    ];
    const gap = SizedBox(height: 12);
    Widget pair(Widget a, Widget b) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: a),
        const SizedBox(width: 12),
        Expanded(child: b),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_err != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        _text('package_name', 'Tên gói thầu *', lines: 2),
        gap,
        _text('package_code', 'Mã gói thầu'),
        gap,
        PickField(
          label: 'Chủ đầu tư',
          items: [
            const PickItem('', '— Chưa chọn —'),
            for (final c in customers) PickItem('${c['id']}', '${c['name'] ?? ''}', sub: '${c['code'] ?? ''}'.isEmpty ? null : '${c['code']}'),
          ],
          value: _customer,
          onChanged: (v) => setState(() => _customer = v),
        ),
        if (_customer.isEmpty && '${_t['investor'] ?? ''}'.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Đang ghi: ${_t['investor']}', style: Theme.of(context).textTheme.bodySmall),
          ),
        gap,
        pair(
          _drop('Tiền tệ', _ccy, tdCurrencies, (v) => _ccy = v, empty: ''),
          MoneyInput(key: ValueKey('est-$_ccy'), label: 'Dự toán ($_ccy)', value: _estimate, integer: !_foreign, onChanged: (v) => _estimate = v),
        ),
        if (_foreign) ...[gap, MoneyInput(label: 'Tỷ giá (VNĐ/$_ccy) *', value: _rate, onChanged: (v) => _rate = v)],
        gap,
        pair(
          DateInput(label: 'Ngày nộp', value: _submit, onChanged: (v) => setState(() => _submit = v)),
          _drop('Lĩnh vực', _field, tdFields, (v) => _field = v),
        ),
        gap,
        pair(_text('guarantee', 'Bảo lãnh'), _text('pakd_no', 'Số PAKD')),
        gap,
        pair(_text('uq_no', 'Số UQ'), _text('assign_decision', 'QĐ giao nhiệm vụ')),
        if (widget.head) ...[
          gap,
          PickField(
            label: 'Người làm thầu',
            items: userItems(bidOpts.isEmpty ? users : bidOpts, _bidMaker, '— Chưa giao —'),
            value: _bidMaker,
            onChanged: (v) => setState(() => _bidMaker = v),
          ),
          gap,
          PickField(label: 'AM phụ trách', items: userItems(users, _am, '— Không —'), value: _am, onChanged: (v) => setState(() => _am = v)),
        ],
        gap,
        pair(
          _drop('Trạng thái', _bidStatus, tdBidStatuses, (v) => _bidStatus = v, empty: ''),
          _drop('Kết quả', _result, tdResults, (v) => _result = v),
        ),
        gap,
        _text('note', 'Ghi chú', lines: 2),
        const SizedBox(height: 16),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Đang lưu…' : 'Lưu')),
      ],
    );
  }
}
