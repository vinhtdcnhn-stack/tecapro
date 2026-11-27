import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/money_input.dart';

typedef Json = Map<String, dynamic>;

const guaranteeTypesOut = ['Bảo lãnh dự thầu', 'Bảo lãnh thực hiện hợp đồng', 'Bảo lãnh tạm ứng', 'Bảo lãnh bảo hành', 'Bảo lãnh thanh toán', 'Khác'];
const guaranteeTypesIn = ['Bảo lãnh thanh toán', 'Bảo lãnh thực hiện hợp đồng', 'Bảo lãnh tạm ứng', 'Bảo lãnh bảo hành', 'Khác'];
const guaranteeStatuses = ['Còn hiệu lực', 'Sắp hết hạn', 'Đã hết hạn', 'Đã hoàn trả'];

/// Trạng thái hiển thị: "Đã hoàn trả" giữ nguyên; còn lại tự tính từ ngày hết hạn
/// (< 0 ngày → hết hạn, ≤ 30 → sắp hết hạn) — khớp `autoStatus` web.
String guaranteeAutoStatus(Object? expiry, Object? manual, {int? daysLeft}) {
  final m = '${manual ?? ''}';
  if (m == 'Đã hoàn trả') return m;
  final e = '${expiry ?? ''}';
  if (e.isEmpty) return m;
  final d = daysLeft ?? daysUntil(e) ?? 0;
  if (d < 0) return 'Đã hết hạn';
  if (d <= 30) return 'Sắp hết hạn';
  return 'Còn hiệu lực';
}

(Color, Color) guaranteeColor(String s) => switch (s) {
  'Còn hiệu lực' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  'Sắp hết hạn' => (const Color(0xFFFEF3C7), const Color(0xFFB45309)),
  'Đã hết hạn' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
};

final guaranteesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, listPath) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>(listPath, conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Tab "Bảo lãnh" dùng chung HĐ bán (`/contracts/:id/guarantees`, `/guarantees/:id`) và HĐ nhập
/// (`/contract-ins/:id/guarantees`, `/contract-in-guarantees/:id`). Giá trị cùng đồng tiền HĐ;
/// "% so với GTHĐ" tính trên giá trị HĐ sau VAT.
class GuaranteeView extends ConsumerWidget {
  const GuaranteeView({
    super.key,
    required this.listPath,
    required this.itemPath,
    required this.types,
    required this.currency,
    required this.contractValue,
    required this.canManage,
    required this.showAmounts,
  });
  final String listPath;
  final String Function(String id) itemPath;
  final List<String> types;
  final String currency;
  final double contractValue;
  final bool canManage, showAmounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void reload() => ref.invalidate(guaranteesProvider(listPath));
    return AsyncView<List<Json>>(
      value: ref.watch(guaranteesProvider(listPath)),
      onRetry: reload,
      data: (rows) {
        int count(String st) => rows.where((r) => guaranteeAutoStatus(r['expiry_date'], r['status']) == st).length;
        final total = rows.fold<double>(0, (s, r) => s + toNum(r['amount']));
        String money(Object? v) => showAmounts ? '${fmtMoney(v, currency: currency)} $currency' : '•••';
        Future<void> open([Json? row]) async {
          final ok = await showRecordSheet<bool>(
            context,
            title: row == null ? 'Thêm bảo lãnh' : (canManage ? 'Sửa bảo lãnh' : 'Bảo lãnh'),
            builder: (_) => _GuaranteeForm(view: this, row: row),
          );
          if (ok == true) reload();
        }

        final stats = [
          ('Còn hiệu lực', count('Còn hiệu lực'), const Color(0xFF15803D)),
          ('Sắp hết hạn (≤30 ngày)', count('Sắp hết hạn'), const Color(0xFFB45309)),
          ('Đã hết hạn', count('Đã hết hạn'), const Color(0xFFB91C1C)),
        ];
        return Stack(
          children: [
            AdaptiveTable<Json>(
              rows: rows,
              onRefresh: () async => reload(),
              onTap: canManage || showAmounts ? (r) => open(r) : null,
              titleLabel: 'Loại bảo lãnh',
              trailingLabel: 'Trạng thái',
              title: (r) => '${r['guarantee_type'] ?? ''}'.isEmpty ? '(chưa chọn loại)' : '${r['guarantee_type']}',
              trailing: (r) {
                final st = guaranteeAutoStatus(r['expiry_date'], r['status']);
                final (bg, fg) = guaranteeColor(st);
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
                  child: Text(
                    st,
                    style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                );
              },
              header: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Card(
                      margin: EdgeInsets.zero,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text('Tổng giá trị bảo lãnh (${rows.length})')),
                                Text(
                                  money(total),
                                  style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF1D4ED8)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 12,
                              children: [
                                for (final (l, n, c) in stats)
                                  Text(
                                    '$l: $n',
                                    style: TextStyle(color: c, fontWeight: FontWeight.w600, fontSize: 13),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 24),
                        child: EmptyView(message: 'Chưa có bảo lãnh nào.'),
                      ),
                  ],
                ),
              ),
              columns: [
                TableCol('Giá trị', (r) {
                  final pct = contractValue > 0 && toNum(r['amount']) != 0 ? toNum(r['amount']) / contractValue * 100 : null;
                  return Text('${money(r['amount'])}${pct != null && showAmounts ? ' (${pct.toStringAsFixed(2)}%)' : ''}');
                }, flex: 3),
                TableCol('Ngày phát hành', (r) => Text(fmtDate(r['issue_date'])), flex: 2),
                TableCol('Ngày hết hạn', (r) => Text(fmtDate(r['expiry_date'])), flex: 2),
                TableCol('Ghi chú', (r) => Text('${r['note'] ?? ''}'), flex: 3, inCard: false),
              ],
            ),
            if (canManage)
              Positioned(
                right: 16,
                bottom: 16,
                child: FloatingActionButton.extended(
                  heroTag: 'guar-add',
                  onPressed: () => open(),
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm bảo lãnh'),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _GuaranteeForm extends ConsumerStatefulWidget {
  const _GuaranteeForm({required this.view, this.row});
  final GuaranteeView view;
  final Json? row;
  @override
  ConsumerState<_GuaranteeForm> createState() => _GuaranteeFormState();
}

class _GuaranteeFormState extends ConsumerState<_GuaranteeForm> {
  GuaranteeView get v => widget.view;
  bool get _isNew => widget.row == null;
  late String _type = '${widget.row?['guarantee_type'] ?? ''}';
  late Object? _amount = widget.row?['amount'];
  late String? _issue = _d10(widget.row?['issue_date']);
  late String? _expiry = _d10(widget.row?['expiry_date']);
  late String _status = '${widget.row?['status'] ?? 'Còn hiệu lực'}';
  late final _note = TextEditingController(text: '${widget.row?['note'] ?? ''}');
  late final _pct = TextEditingController(text: _pctText(_amount));
  int _amtGen = 0;
  bool _busy = false;

  static String? _d10(Object? x) => '${x ?? ''}'.length >= 10 ? '$x'.substring(0, 10) : null;

  String _pctText(Object? amount) {
    if (v.contractValue <= 0 || '${amount ?? ''}'.isEmpty) return '';
    var s = (toNum(amount) / v.contractValue * 100).toStringAsFixed(4);
    return s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '');
  }

  @override
  void dispose() {
    _note.dispose();
    _pct.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final body = {'guarantee_type': _type, 'amount': _amount, 'issue_date': _issue, 'expiry_date': _expiry, 'status': _status, 'note': _note.text};
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      if (_isNew) {
        await api.post<dynamic>(v.listPath, data: body);
      } else {
        await api.put<dynamic>(v.itemPath('${widget.row!['id']}'), data: body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  Future<void> _delete() async {
    if (!await confirm(context, 'Xóa bảo lãnh "${_type.isEmpty ? '(chưa đặt tên)' : _type}"?', ok: 'Xóa', danger: true)) return;
    try {
      await ref.read(apiProvider).delete<dynamic>(v.itemPath('${widget.row!['id']}'));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ro = !v.canManage;
    const gap = SizedBox(height: 12);
    final types = {...v.types, if (_type.isNotEmpty) _type}.toList();
    final auto = guaranteeAutoStatus(_expiry, _status);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: _type,
            decoration: const InputDecoration(labelText: 'Loại bảo lãnh'),
            items: [
              const DropdownMenuItem(value: '', child: Text('— Chọn loại —')),
              for (final t in types) DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged: ro ? null : (x) => setState(() => _type = x ?? ''),
          ),
          if (v.showAmounts) ...[
            gap,
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextField(
                    controller: _pct,
                    enabled: !ro && v.contractValue > 0,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: '% so với GTHĐ', suffixText: '%'),
                    onChanged: (x) => setState(() {
                      _amount = double.parse((v.contractValue * toNum(x.replaceAll(',', '.')) / 100).toStringAsFixed(2));
                      _amtGen++;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: MoneyInput(
                    key: ValueKey('g$_amtGen'),
                    value: _amount,
                    enabled: !ro,
                    integer: v.currency == 'VND',
                    label: 'Giá trị',
                    suffix: v.currency,
                    onChanged: (x) => setState(() {
                      _amount = x;
                      _pct.text = _pctText(x);
                    }),
                  ),
                ),
              ],
            ),
          ],
          gap,
          Row(
            children: [
              Expanded(
                child: DateInput(label: 'Ngày phát hành', enabled: !ro, value: _issue, onChanged: (x) => setState(() => _issue = x)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DateInput(label: 'Ngày hết hạn', enabled: !ro, value: _expiry, onChanged: (x) => setState(() => _expiry = x)),
              ),
            ],
          ),
          gap,
          DropdownButtonFormField<String>(
            initialValue: guaranteeStatuses.contains(_status) ? _status : guaranteeStatuses.first,
            decoration: InputDecoration(labelText: 'Trạng thái', helperText: auto != _status ? 'Hiển thị theo ngày hết hạn: $auto' : null),
            items: [for (final s in guaranteeStatuses) DropdownMenuItem(value: s, child: Text(s))],
            onChanged: ro ? null : (x) => setState(() => _status = x ?? _status),
          ),
          gap,
          TextField(
            controller: _note,
            enabled: !ro,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Ghi chú'),
          ),
          if (!ro) ...[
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
        ],
      ),
    );
  }
}
