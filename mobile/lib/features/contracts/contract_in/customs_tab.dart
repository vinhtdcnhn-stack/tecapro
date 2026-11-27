import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/money_input.dart';
import '../../home/widgets/stat_card.dart';
import 'cin_data.dart';

const shipmentTypes = ['Nhập khẩu', 'Xuất khẩu'];
const customsStatuses = ['Chưa khai báo', 'Đang làm thủ tục', 'Đã thông quan', 'Bị tạm giữ'];

(Color, Color) customsStatusColor(Object? s) => switch ('$s') {
  'Đã thông quan' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  'Đang làm thủ tục' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  'Bị tạm giữ' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  _ => (const Color(0xFFF3F4F6), const Color(0xFF6B7280)),
};

/// Tổng chi phí logistics một lô = vận chuyển + thuế + phí khác (VNĐ).
double customsTotalCost(Json r) => toNum(r['shipping_cost']) + toNum(r['tax_amount']) + toNum(r['other_fees']);

final customsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, inId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contract-ins/$inId/customs', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Tab "Xuất nhập khẩu" HĐ nhập — bản app của `ContractInCustomsTab`: lô hàng (tờ khai, vận đơn,
/// ETD/ETA, cảng, trạng thái thông quan, chi phí). Chi phí che "•••" khi thiếu `ci.customs.amounts`.
class CustomsTab extends ConsumerWidget {
  const CustomsTab({super.key, required this.scope});
  final CinScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final show = s.canSection('ci.customs.amounts');
    void reload() => ref.invalidate(customsProvider(s.id));

    Future<void> form([Json? r]) async {
      final body = await showRecordSheet<Json>(
        context,
        title: r == null ? 'Thêm lô hàng xuất nhập khẩu' : 'Cập nhật lô hàng',
        builder: (_) => _CustomsForm(row: r, showAmounts: show),
      );
      if (body == null) return;
      try {
        final api = ref.read(apiProvider);
        if (r == null) {
          await api.post<dynamic>('/contract-ins/${s.id}/customs', data: body);
        } else {
          await api.put<dynamic>('/contract-in-customs/${r['id']}', data: body);
        }
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> delete(Json r) async {
      if (!await confirm(context, 'Xóa lô hàng "${r['bl_awb_no'] ?? r['declaration_no'] ?? '#${r['id']}'}"?', ok: 'Xóa', danger: true)) return;
      try {
        await ref.read(apiProvider).delete<dynamic>('/contract-in-customs/${r['id']}');
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    return AsyncView<List<Json>>(
      value: ref.watch(customsProvider(s.id)),
      onRetry: reload,
      data: (rows) {
        int count(String st) => rows.where((r) => r['customs_status'] == st).length;
        final total = rows.fold<double>(0, (a, r) => a + customsTotalCost(r));
        final muted = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline);
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: s.canEdit
              ? FloatingActionButton.extended(heroTag: 'cus-add', onPressed: form, icon: const Icon(Icons.add), label: const Text('Lô hàng'))
              : null,
          body: RefreshIndicator(
            onRefresh: () async => reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (rows.isNotEmpty)
                  StatGrid(
                    children: [
                      StatCard(label: 'Tổng lô hàng', value: '${rows.length}', color: const Color(0xFF3B82F6)),
                      StatCard(label: 'Đã thông quan', value: '${count('Đã thông quan')}', color: const Color(0xFF16A34A)),
                      StatCard(label: 'Đang làm thủ tục', value: '${count('Đang làm thủ tục')}', color: const Color(0xFF2563EB)),
                      StatCard(label: 'Bị tạm giữ', value: '${count('Bị tạm giữ')}', color: const Color(0xFFDC2626)),
                      StatCard(label: 'Tổng chi phí (VNĐ)', value: show ? fmtMoney(total) : '•••', color: const Color(0xFFD97706)),
                    ],
                  ),
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: EmptyView(message: 'Chưa có lô hàng xuất nhập khẩu nào.'),
                  ),
                for (final (i, r) in rows.indexed)
                  CopyMenu(
                    title: '${r['bl_awb_no'] ?? r['declaration_no'] ?? 'Lô hàng'}',
                    text: () => [
                      '🚢 Lô hàng ${r['shipment_type'] ?? ''}: ${r['bl_awb_no'] ?? '—'}',
                      'Tờ khai: ${r['declaration_no'] ?? '—'} (${fmtDate(r['declaration_date'])}) · ${r['customs_status'] ?? ''}',
                      ?cinRange(r['etd'], r['eta'], la: 'ETD ', lb: 'ETA '),
                      if ('${r['port_of_loading'] ?? ''}${r['port_of_discharge'] ?? ''}'.isNotEmpty)
                        'Cảng: ${r['port_of_loading'] ?? '—'} → ${r['port_of_discharge'] ?? '—'}',
                      'HĐ nhập: ${s.contractNo}',
                    ].join('\n'),
                    link: absLink(ref, s.link('customs')),
                    extra: [if (s.canEdit) CopyMenuAction(Icons.delete_outline, 'Xóa lô hàng', () => delete(r))],
                    child: Card(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      child: ListTile(
                        onTap: s.canEdit ? () => form(r) : null,
                        title: Row(
                          children: [
                            Expanded(
                              child: Text(
                                '${i + 1}. ${'${r['bl_awb_no'] ?? ''}'.isEmpty ? (r['declaration_no'] ?? '(chưa có vận đơn)') : r['bl_awb_no']}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                            ),
                            CinPill('${r['customs_status'] ?? ''}', customsStatusColor(r['customs_status'])),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              [
                                '${r['shipment_type'] ?? ''}',
                                if ('${r['declaration_no'] ?? ''}'.isNotEmpty) 'TK ${r['declaration_no']} (${fmtDate(r['declaration_date'])})',
                                ?cinRange(r['etd'], r['eta'], la: 'ETD ', lb: 'ETA '),
                              ].join(' · '),
                              style: muted,
                            ),
                            if ('${r['port_of_loading'] ?? ''}${r['port_of_discharge'] ?? ''}'.isNotEmpty)
                              Text('${r['port_of_loading'] ?? '—'} → ${r['port_of_discharge'] ?? '—'}', style: muted),
                            if (customsTotalCost(r) > 0)
                              Text(
                                'Chi phí: ${show ? '${fmtMoney(customsTotalCost(r))} đ' : '•••'}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CustomsForm extends StatefulWidget {
  const _CustomsForm({this.row, required this.showAmounts});
  final Json? row;
  final bool showAmounts;
  @override
  State<_CustomsForm> createState() => _CustomsFormState();
}

class _CustomsFormState extends State<_CustomsForm> {
  late final Json _r = {
    'shipment_type': widget.row?['shipment_type'] ?? 'Nhập khẩu',
    'customs_status': widget.row?['customs_status'] ?? 'Chưa khai báo',
    for (final k in ['declaration_date', 'etd', 'eta']) k: _d10(widget.row?[k]),
    for (final k in ['shipping_cost', 'tax_amount', 'other_fees']) k: widget.row?[k],
  };
  late final _ctl = {
    for (final k in ['declaration_no', 'bl_awb_no', 'port_of_loading', 'port_of_discharge', 'note'])
      k: TextEditingController(text: widget.row?[k] == null ? '' : '${widget.row![k]}'),
  };

  static String? _d10(Object? v) => '${v ?? ''}'.length >= 10 ? '$v'.substring(0, 10) : null;

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _text(String key, String label, [String? hint]) => TextField(
    controller: _ctl[key],
    decoration: InputDecoration(labelText: label, hintText: hint),
  );

  Widget _date(String key, String label) => DateInput(label: label, value: _r[key] as String?, onChanged: (v) => setState(() => _r[key] = v));

  Widget _pair(Widget a, Widget b) => Row(
    children: [
      Expanded(child: a),
      const SizedBox(width: 12),
      Expanded(child: b),
    ],
  );

  Widget _section(String t) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(t.toUpperCase(), style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700)),
  );

  Widget _drop(String key, String label, List<String> opts) => DropdownButtonFormField<String>(
    isExpanded: true,
    initialValue: opts.contains(_r[key]) ? _r[key] as String : opts.first,
    decoration: InputDecoration(labelText: label),
    items: [for (final o in opts) DropdownMenuItem(value: o, child: Text(o))],
    onChanged: (v) => setState(() => _r[key] = v),
  );

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    final total = customsTotalCost(_r);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section('Thông tin lô hàng'),
        _pair(_drop('shipment_type', 'Loại', shipmentTypes), _text('bl_awb_no', 'Số B/L / AWB')),
        gap,
        _pair(_date('etd', 'ETD (đi)'), _date('eta', 'ETA (đến)')),
        gap,
        _pair(_text('port_of_loading', 'Cảng đi (POL)'), _text('port_of_discharge', 'Cảng đến (POD)')),
        _section('Tờ khai hải quan'),
        _pair(_text('declaration_no', 'Số tờ khai'), _date('declaration_date', 'Ngày tờ khai')),
        gap,
        _drop('customs_status', 'Trạng thái thông quan', customsStatuses),
        _section('Chi phí logistics (VNĐ)'),
        if (widget.showAmounts) ...[
          for (final (k, l) in [('shipping_cost', 'Chi phí vận chuyển'), ('tax_amount', 'Thuế nhập/xuất khẩu'), ('other_fees', 'Phí khác')]) ...[
            MoneyInput(value: _r[k], integer: true, label: l, suffix: 'đ', onChanged: (v) => setState(() => _r[k] = v)),
            gap,
          ],
          if (total > 0)
            Text(
              'Tổng chi phí logistics: ${fmtMoney(total)} đ',
              style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF15803D)),
            ),
        ] else
          const Text('••• (không có quyền xem chi phí)'),
        gap,
        TextField(
          controller: _ctl['note'],
          maxLines: null,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop<Json>(context, {
            ..._r,
            for (final e in _ctl.entries) e.key: e.value.text,
            for (final k in ['shipping_cost', 'tax_amount', 'other_fees']) k: '${_r[k] ?? ''}',
          }),
          child: Text(widget.row == null ? 'Thêm lô hàng' : 'Cập nhật'),
        ),
      ],
    );
  }
}
