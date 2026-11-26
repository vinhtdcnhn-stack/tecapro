import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../../core/ui/password_prompt.dart';
import '../../../core/ui/responsive.dart';
import '../contract_data.dart' show ContractScope;
import '../tasks/task_open.dart';
import 'invoice_batch_sheet.dart';
import 'invoice_logic.dart';

final invoicesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, cid) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$cid/invoices', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

final invoiceSummaryProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, cid) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$cid/invoice-summary', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Tab "Quản lý hóa đơn" HĐ bán: 3 số tổng (Tổng HĐ / Đã xuất / Tồn chưa xuất — sau VAT),
/// các đợt xuất hóa đơn (mở rộng xem dòng; sửa/xóa theo `co.invoice.manage`; khóa/mở khóa
/// theo quy tắc kế toán dự án), và bảng tồn chưa xuất theo bảng giá.
class InvoiceTab extends ConsumerStatefulWidget {
  const InvoiceTab({super.key, required this.scope});
  final ContractScope scope;
  @override
  ConsumerState<InvoiceTab> createState() => _InvoiceTabState();
}

class _InvoiceTabState extends ConsumerState<InvoiceTab> {
  final _open = <String>{};
  bool _hideZero = false;

  ContractScope get s => widget.scope;

  void _reload() {
    ref.invalidate(invoicesProvider(s.id));
    ref.invalidate(invoiceSummaryProvider(s.id));
  }

  Future<void> _edit(List<Json> summary, List<Json> invoices, [Json? inv]) async {
    final ok = await showInvoiceBatchSheet(context, contractId: s.id, contract: s.contract, summary: summary, invoices: invoices, initial: inv);
    if (ok == true) _reload();
  }

  Future<void> _delete(Json inv) async {
    final msg = 'Xóa đợt xuất hóa đơn ${inv['invoice_no'] ?? ''} ngày ${fmtDate(inv['invoice_date'])}?';
    if (!await confirm(context, msg, ok: 'Xóa', danger: true)) return;
    try {
      await ref.read(apiProvider).delete<dynamic>('/invoices/${inv['id']}');
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _toggleLock(Json inv) async {
    final locked = inv['locked'] == true;
    String? pw;
    if (locked) {
      pw = await askPassword(context, title: 'Mở khóa đợt xuất hóa đơn', message: 'Nhập mật khẩu của bạn để mở khóa đợt này.');
      if (pw == null) return;
    } else if (!mounted || !await confirm(context, 'Khóa đợt này? Khi khóa, đợt không sửa/xóa được tới khi mở khóa.', ok: 'Khóa')) {
      return;
    }
    try {
      await ref.read(apiProvider).patch<dynamic>('/invoices/${inv['id']}/lock', data: {'locked': !locked, 'password': ?pw});
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  /// "Gửi lệnh xuất HĐ" (đợt nháp chưa có ngày): mở form thêm công việc điền sẵn thông tin đợt.
  Future<void> _sendOrder(Json inv, bool show) async {
    final link = absLink(ref, '/qlda/${s.id}?tab=contract-invoice');
    final saved = await openTaskForm(
      context,
      ref,
      s,
      defaults: (title: 'Gửi lệnh xuất hóa đơn — ${fmtDate(todayIso())}', description: '${_copyText(inv, show)}\n🔗 $link'),
    );
    if (saved != null && mounted) showOk(context, 'Đã tạo công việc gửi lệnh xuất hóa đơn');
  }

  String _copyText(Json inv, bool show) => [
    '📌 Đợt xuất hóa đơn — ${fmtDate(inv['invoice_date'])}',
    'Số HĐ: ${'${inv['invoice_no'] ?? ''}'.isEmpty ? '—' : inv['invoice_no']}',
    'Số dòng: ${itemsOf(inv).length}',
    'Giá trị (sau VAT): ${show ? '${fmtMoney(inv['total_after_vat'], currency: '${inv['currency_code']}')} ${inv['currency_code']}' : '•••'}',
    if ('${inv['note'] ?? ''}'.isNotEmpty) 'Ghi chú: ${inv['note']}',
    if (inv['locked'] == true) '🔒 Đã khóa${inv['locked_by_name'] != null ? ' bởi ${inv['locked_by_name']}' : ''}',
  ].join('\n');

  @override
  Widget build(BuildContext context) {
    final invV = ref.watch(invoicesProvider(s.id));
    final sumV = ref.watch(invoiceSummaryProvider(s.id));
    final user = ref.watch(authControllerProvider.select((a) => a.user));
    return AsyncView<List<Json>>(
      value: invV,
      onRetry: _reload,
      data: (invoices) {
        final summary = sumV.value ?? const <Json>[];
        final cur = s.currency;
        final show = s.canSection('co.invoice.amounts');
        final canManage = s.canManage('co.invoice.manage');
        final isAdmin = user?.isAdmin ?? false;
        final uid = '${user?.id ?? ''}';
        final isAccountant = (s.contract['accounting_member_ids'] as List? ?? const []).map((e) => '$e').contains(uid);
        final canLock = canLockInvoice(frozen: s.frozen, isAdmin: isAdmin, isAccountant: isAccountant);
        String money(Object? v, [String? c]) => show ? '${fmtMoney(v, currency: c ?? cur)} ${c ?? cur}' : '•••';
        final drafts = draftQtyByBoq(invoices);
        final summaryRows = [
          for (var i = 0; i < summary.length; i++)
            if (!_hideZero || toNum(summary[i]['qty_remaining']) > 0) (i + 1, summary[i]),
        ];
        final stats = [
          ('Tổng giá trị hợp đồng', money(s.contract['amount_after_vat']), null),
          ('Đã xuất hóa đơn', money(totalInvoiced(invoices)), const Color(0xFF2563EB)),
          ('Giá trị tồn chưa xuất', money(remainValue(summary, cur)), const Color(0xFFD97706)),
        ];

        return Stack(
          children: [
            RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 96),
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  Card(
                    margin: EdgeInsets.zero,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      child: isTablet(context)
                          ? Row(
                              children: [
                                for (final (l, v, c) in stats)
                                  Expanded(
                                    child: ListTile(
                                      title: Text(
                                        v,
                                        style: TextStyle(fontWeight: FontWeight.w700, color: c),
                                      ),
                                      subtitle: Text(l),
                                    ),
                                  ),
                              ],
                            )
                          : Column(
                              children: [
                                for (final (l, v, c) in stats)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(vertical: 4),
                                    child: Row(
                                      children: [
                                        Expanded(child: Text(l)),
                                        Text(
                                          v,
                                          style: TextStyle(fontWeight: FontWeight.w700, color: c),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text('Các đợt xuất hóa đơn', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  if (invoices.isEmpty) const EmptyView(message: 'Chưa có đợt xuất hóa đơn nào.'),
                  for (final inv in invoices)
                    _batchCard(
                      inv,
                      money: money,
                      show: show,
                      canManage: canManage,
                      canToggle: inv['locked'] == true ? canUnlockInvoice(inv, frozen: s.frozen, isAdmin: isAdmin, userId: uid) : canLock,
                      summary: summary,
                      invoices: invoices,
                    ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Tồn chưa xuất hóa đơn theo bảng giá',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      if (summary.isNotEmpty)
                        FilterChip(label: const Text('Ẩn đã xuất hết'), selected: _hideZero, onSelected: (v) => setState(() => _hideZero = v)),
                    ],
                  ),
                  if (drafts.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        'ℹ "Nháp" là SL đã đưa vào các đợt nháp (chưa đủ Số HĐ + Ngày xuất) — chưa trừ khỏi "Tồn", '
                        'nhưng phần "còn có thể xuất" khi thêm đợt mới đã trừ đi.',
                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
                      ),
                    ),
                  if (summary.isEmpty)
                    const EmptyView(message: 'Hợp đồng chưa có bảng giá.')
                  else if (summaryRows.isEmpty)
                    const EmptyView(message: 'Tất cả mặt hàng đã xuất hóa đơn hết.')
                  else
                    for (final (no, r) in summaryRows) _summaryTile(no, r, drafts['${r['boq_id']}'] ?? 0),
                ],
              ),
            ),
            if (canManage)
              Positioned(
                right: 16,
                bottom: 16,
                child: FloatingActionButton.extended(
                  heroTag: 'inv-add',
                  onPressed: () => _edit(summary, invoices),
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm đợt'),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _batchCard(
    Json inv, {
    required String Function(Object?, [String?]) money,
    required bool show,
    required bool canManage,
    required bool canToggle,
    required List<Json> summary,
    required List<Json> invoices,
  }) {
    final id = '${inv['id']}';
    final open = _open.contains(id);
    final locked = inv['locked'] == true;
    final items = itemsOf(inv);
    final issued = isIssued(inv);
    final muted = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline);
    return CopyMenu(
      text: () => _copyText(inv, show),
      title: 'Đợt HĐ ${inv['invoice_no'] ?? fmtDate(inv['invoice_date'])}',
      link: '/qlda/${s.id}?tab=contract-invoice',
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: () => setState(() => open ? _open.remove(id) : _open.add(id)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 4, 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(open ? Icons.expand_less : Icons.expand_more),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${'${inv['invoice_date'] ?? ''}'.isEmpty ? 'Chưa có ngày' : fmtDate(inv['invoice_date'])} · Số HĐ ${'${inv['invoice_no'] ?? ''}'.isEmpty ? '—' : inv['invoice_no']}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              if (!issued)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                  decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(999)),
                                  child: const Text(
                                    'Nháp',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF475569)),
                                  ),
                                ),
                            ],
                          ),
                          Text(
                            '${items.length} dòng · ${money(inv['total_after_vat'], '${inv['currency_code'] ?? s.currency}')}',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          if ('${inv['note'] ?? ''}'.isNotEmpty) Text('${inv['note']}', style: muted),
                          if (locked)
                            Text(
                              '🔒 Đã khóa${inv['locked_by_name'] != null ? ' · ${inv['locked_by_name']}' : ''}'
                              '${inv['locked_at'] != null ? ' lúc ${fmtDateTime(inv['locked_at'])}' : ''}',
                              style: const TextStyle(fontSize: 12, color: Color(0xFFB45309), fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ),
                    if (canToggle || canManage)
                      PopupMenuButton<String>(
                        onSelected: (v) => switch (v) {
                          'lock' => _toggleLock(inv),
                          'edit' => _edit(summary, invoices, inv),
                          'order' => _sendOrder(inv, show),
                          _ => _delete(inv),
                        },
                        itemBuilder: (_) => [
                          if (canToggle) PopupMenuItem(value: 'lock', child: Text(locked ? '🔓 Mở khóa' : '🔒 Khóa đợt')),
                          if (canManage && !locked) const PopupMenuItem(value: 'edit', child: Text('Sửa')),
                          if (canManage && !locked) const PopupMenuItem(value: 'delete', child: Text('Xóa')),
                          if (canManage && '${inv['invoice_date'] ?? ''}'.isEmpty)
                            const PopupMenuItem(value: 'order', child: Text('📨 Gửi lệnh xuất HĐ')),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            if (open)
              for (final it in items)
                ListTile(
                  dense: true,
                  title: Text('${it['item_name'] ?? ''}'),
                  subtitle: Text(
                    '${fmtQty(it['quantity'])} ${it['unit'] ?? ''} · Đơn giá ${show ? fmtMoney(it['unit_price'], currency: '${inv['currency_code']}') : '•••'} · VAT ${fmtQty(it['vat_rate'])}%',
                  ),
                  trailing: Text(show ? fmtMoney(it['amount_after_vat'], currency: '${inv['currency_code']}') : '•••'),
                ),
          ],
        ),
      ),
    );
  }

  Widget _summaryTile(int no, Json r, double draft) {
    final remain = toNum(r['qty_remaining']);
    final path = '${r['group_path'] ?? ''}';
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      dense: true,
      title: Text('$no. ${r['item_name'] ?? ''}'),
      subtitle: Text(
        [
          if (path.isNotEmpty) path,
          'HĐ ${fmtQty(r['qty_contract'])} · Đã xuất ${fmtQty(r['qty_invoiced'])}${draft > 0 ? ' · Nháp ${fmtQty(draft)}' : ''} ${r['unit'] ?? ''}',
        ].join('\n'),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Text('Tồn', style: TextStyle(fontSize: 11)),
          Text(
            fmtQty(remain),
            style: TextStyle(fontWeight: FontWeight.w700, color: remain > 0 ? const Color(0xFFD97706) : const Color(0xFF15803D)),
          ),
        ],
      ),
    );
  }
}
