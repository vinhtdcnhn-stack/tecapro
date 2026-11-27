import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/serial_scanner.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import '../contracts/contract_in/in_serial_forms.dart' show ReplaceInSerialForm;
import '../contracts/warranty/serial_sheets.dart' show ReplaceSerialForm;
import '../contracts/warranty/warranty_logic.dart' show warrantyStatus, wtyColor;

typedef Json = Map<String, dynamic>;

/// Tra cứu bảo hành theo serial (bản app của `WarrantyLookupPage`, route `/tracuu`):
/// nhập hoặc QUÉT mã → bảo hành cho khách (HĐ bán) + bảo hành NCC (HĐ nhập), chuỗi thay
/// thế thiết bị; "Thay thế serial" ngay tại đây (server kiểm quyền).
class WarrantyLookupPage extends ConsumerStatefulWidget {
  const WarrantyLookupPage({super.key});
  @override
  ConsumerState<WarrantyLookupPage> createState() => _WarrantyLookupPageState();
}

class _WarrantyLookupPageState extends ConsumerState<WarrantyLookupPage> {
  final _term = TextEditingController();
  Json? _result;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _term.dispose();
    super.dispose();
  }

  Future<void> _search([String? override]) async {
    final serial = (override ?? _term.text).trim();
    if (serial.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
      _result = null;
    });
    try {
      final r = await ref.read(apiProvider).get<Json>('/warranty-lookup', query: {'serial': serial});
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _scan() async {
    final codes = await scanSerials(context, multi: false);
    final code = (codes == null || codes.isEmpty) ? '' : codes.first.trim();
    if (code.isEmpty) return;
    _term.text = code;
    await _search(code);
  }

  Future<void> _replace(Json r, {required bool sale}) async {
    final v = await showRecordSheet<Json>(
      context,
      title: sale ? 'Thay thế serial sau bảo hành' : 'Thay thế serial',
      builder: (_) => sale ? ReplaceSerialForm(serial: r) : ReplaceInSerialForm(serial: r),
    );
    if (v == null || !mounted) return;
    try {
      await ref.read(apiProvider).post<dynamic>(sale ? '/serials/${r['serial_id']}/replace' : '/delivery-serials/${r['serial_id']}/replace', data: v);
      if (mounted) showOk(context, 'Đã thay thế serial.');
      await _search();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final res = _result;
    final sale = [for (final e in (res?['sale'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
    final imp = [for (final e in (res?['import'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
    final found = sale.isNotEmpty || imp.isNotEmpty;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Tra cứu bảo hành theo serial', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Nhập hoặc quét số serial của thiết bị để xem tình trạng bảo hành cho khách hàng (hợp đồng bán) '
                  'và bảo hành từ nhà cung cấp (hợp đồng nhập).',
                  style: muted,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _term,
                        textInputAction: TextInputAction.search,
                        decoration: const InputDecoration(labelText: 'Nhập số serial...', prefixIcon: Icon(Icons.search)),
                        onSubmitted: (_) => _search(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(onPressed: _loading ? null : () => _search(), child: Text(_loading ? 'Đang tra...' : 'Tra cứu')),
                    const SizedBox(width: 8),
                    IconButton.filledTonal(tooltip: 'Quét mã', icon: const Icon(Icons.qr_code_scanner), onPressed: _loading ? null : _scan),
                  ],
                ),
                const SizedBox(height: 16),
                if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                if (res != null && !found)
                  Padding(
                    padding: const EdgeInsets.all(24),
                    child: EmptyView(message: 'Không tìm thấy serial ${res['serial'] ?? ''} trong hệ thống.'),
                  ),
                if (res != null && found) ...[
                  Text.rich(
                    TextSpan(
                      text: 'Serial: ',
                      children: [
                        TextSpan(
                          text: '${res['serial'] ?? ''}',
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  _Section(
                    title: '🧾 Bảo hành cho khách hàng (Hợp đồng bán)',
                    empty: 'Serial này không gắn với hợp đồng bán nào.',
                    children: [for (final r in sale) _saleBlock(r)],
                  ),
                  _Section(
                    title: '📦 Bảo hành từ nhà cung cấp (Hợp đồng nhập)',
                    empty: 'Serial này không gắn với hợp đồng nhập nào.',
                    children: [for (final r in imp) _importBlock(r)],
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _badge(Object? to) {
    final s = warrantyStatus(to);
    return CinPill(s.label, wtyColor(s.kind));
  }

  Widget _saleBlock(Json r) {
    final from = r['warranty_from'] ?? r['eq_warranty_from'];
    final to = r['warranty_to'] ?? r['eq_warranty_to'];
    final eq =
        '${r['eq_name'] ?? ''}${'${r['brand'] ?? ''}'.isEmpty ? '' : ' — ${r['brand']}'}${'${r['model'] ?? ''}'.isEmpty ? '' : ' / ${r['model']}'}';
    return _Block(
      replaced: r,
      rows: [
        (
          'Số hợp đồng',
          InkWell(
            onTap: () => context.push('/qlda/${r['contract_out_id']}'),
            child: Text(
              '${r['contract_no'] ?? 'HĐ #${r['contract_out_id']}'}',
              style: TextStyle(color: Theme.of(context).colorScheme.primary, decoration: TextDecoration.underline),
            ),
          ),
        ),
        ('Dự án', Text(_d(r['project_name'] ?? r['tender_name']))),
        ('Khách hàng', Text(_d(r['customer_name']))),
        ('Thiết bị', Text(eq.isEmpty ? '—' : eq)),
        ('Tình trạng serial', Text(_d(r['status']))),
        (
          'Bảo hành cho khách',
          Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [Text('${_date(from)} → ${_date(to)}'), _badge(to)]),
        ),
      ],
      onReplace: r['replaced_by_serial_no'] == null ? () => _replace({...r, 'eqName': r['eq_name']}, sale: true) : null,
    );
  }

  Widget _importBlock(Json r) {
    final hasDates = r['warranty_start'] != null || r['warranty_end'] != null;
    return _Block(
      replaced: r,
      rows: [
        ('Số HĐ nhập', Text('${r['contract_no'] ?? 'HĐ nhập #${r['contract_in_id']}'}')),
        ('Nhà cung cấp', Text(_d(r['supplier_name']))),
        ('Loại hàng', Text(_d(r['item_name'] ?? r['goods_type']))),
        ('Đợt nhận', Text('${_d(r['batch_name'])}${r['receive_date'] != null ? ' (${fmtDate(r['receive_date'])})' : ''}')),
        ('Tình trạng serial', Text(_d(r['status']))),
        (
          'NCC bảo hành cho mình',
          hasDates
              ? Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [Text('${_date(r['warranty_start'])} → ${_date(r['warranty_end'])}'), _badge(r['warranty_end'])],
                )
              : Text('${r['warranty_period_text'] ?? '— chưa có thông tin —'}'),
        ),
      ],
      onReplace: r['replaced_by_serial_no'] == null ? () => _replace(r, sale: false) : null,
    );
  }
}

String _d(Object? v) => (v == null || '$v'.isEmpty) ? '—' : '$v';
String _date(Object? v) => v == null ? '—' : fmtDate(v);

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.empty, required this.children});
  final String title, empty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 12),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
          const SizedBox(height: 8),
          if (children.isEmpty) Text(empty, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ...children,
        ],
      ),
    ),
  );
}

/// Một kết quả: dòng "đã được thay bằng", chuỗi thay thế, các dòng nhãn–giá trị, nút thay thế.
class _Block extends StatelessWidget {
  const _Block({required this.replaced, required this.rows, this.onReplace});
  final Json replaced;
  final List<(String, Widget)> rows;
  final VoidCallback? onReplace;

  @override
  Widget build(BuildContext context) {
    final r = replaced;
    final chain = r['replacement'] as Map?;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Theme.of(context).dividerColor)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (r['replaced_by_serial_no'] != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                '↳ Serial này đã được thay bằng ${r['replaced_by_serial_no']}${r['replaced_at'] != null ? ' (ngày ${fmtDate(r['replaced_at'])})' : ''}.',
                style: const TextStyle(color: Color(0xFFB45309), fontWeight: FontWeight.w600),
              ),
            ),
          if (chain != null) _Chain(info: Map<String, dynamic>.from(chain)),
          for (final (label, value) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 170, child: Text(label, style: muted)),
                  Expanded(child: value),
                ],
              ),
            ),
          if (onReplace != null)
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(icon: const Icon(Icons.swap_horiz), label: const Text('Thay thế serial'), onPressed: onReplace),
            ),
        ],
      ),
    );
  }
}

/// Lịch sử thay thế: serial đang xem là đời thứ mấy của thiết bị gốc nào.
class _Chain extends StatelessWidget {
  const _Chain({required this.info});
  final Json info;

  @override
  Widget build(BuildContext context) {
    final idx = toNum(info['current_index']).toInt();
    final total = toNum(info['total']).toInt();
    final steps = [for (final e in (info['chain'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
    final summary = idx == 0
        ? 'Đây là thiết bị gốc, đã qua ${total - 1} lần thay thế.'
        : 'Đây là lần thay thế thứ $idx của thiết bị gốc ${info['root_serial_no']} (tổng cộng ${total - 1} lần thay).';
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('🔁 Lịch sử thay thế thiết bị', style: TextStyle(fontWeight: FontWeight.w600)),
          Text(summary),
          const SizedBox(height: 4),
          for (final s in steps)
            Text(
              '${toNum(s['generation']) == 0 ? 'Gốc' : 'Lần ${s['generation']}'}  ${s['serial_no']}'
              '${s['replaced_at'] != null && toNum(s['generation']).toInt() != steps.length - 1 ? '  · thay ngày ${fmtDate(s['replaced_at'])}' : ''}'
              '${s['is_current'] == true ? '  ← đang xem' : ''}',
              style: TextStyle(fontWeight: s['is_current'] == true ? FontWeight.w600 : null),
            ),
        ],
      ),
    );
  }
}
