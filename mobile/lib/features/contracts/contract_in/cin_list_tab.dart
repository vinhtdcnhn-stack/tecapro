import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../home/widgets/stat_card.dart';
import '../contract_data.dart' show ContractScope;
import 'cin_data.dart';
import 'cin_detail_page.dart';
import 'cin_form.dart';

/// Tab "Hợp đồng nhập" trong chi tiết HĐ bán — bản app của `ContractInTab` web: thẻ tổng,
/// tìm kiếm, danh sách; chạm mở trang chi tiết HĐ nhập. [initialInId]/[initialInTab] từ deep link.
class ContractInListTab extends ConsumerStatefulWidget {
  const ContractInListTab({super.key, required this.scope, this.initialInId, this.initialInTab});
  final ContractScope scope;
  final String? initialInId, initialInTab;

  @override
  ConsumerState<ContractInListTab> createState() => _ContractInListTabState();
}

class _ContractInListTabState extends ConsumerState<ContractInListTab> {
  final _search = TextEditingController();
  bool _autoOpened = false;

  ContractScope get s => widget.scope;

  @override
  void didUpdateWidget(covariant ContractInListTab old) {
    super.didUpdateWidget(old);
    // Deep link mới (vd chạm thông báo) tới HĐ nhập khác khi đang ở đúng trang này → mở lại.
    if (widget.initialInId != old.initialInId || widget.initialInTab != old.initialInTab) _autoOpened = false;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _open(Json c, {String? tab}) => openContractIn(context, s, '${c['id']}', tab: tab);

  Future<void> _create() async {
    final suppliers = await ref.read(suppliersProvider.future);
    if (!mounted) return;
    final body = await showRecordSheet<Json>(
      context,
      title: 'Thêm hợp đồng nhập',
      builder: (_) => ContractInForm(suppliers: suppliers),
    );
    if (body == null) return;
    try {
      final created = await ref.read(apiProvider).post<Map<String, dynamic>>('/contracts/${s.id}/contract-ins', data: body);
      ref.invalidate(contractInsProvider(s.id));
      if (mounted) _open(Map<String, dynamic>.from(created));
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final showAmounts = s.canSection('ci.info.amounts');
    return AsyncView<List<Json>>(
      value: ref.watch(contractInsProvider(s.id)),
      onRetry: () => ref.invalidate(contractInsProvider(s.id)),
      data: (items) {
        if (!_autoOpened && widget.initialInId != null) {
          _autoOpened = true;
          final hit = items.where((c) => '${c['id']}' == widget.initialInId).firstOrNull;
          if (hit != null) WidgetsBinding.instance.addPostFrameCallback((_) => _open(hit, tab: widget.initialInTab));
        }
        final kw = foldVi(_search.text.trim());
        final rows = items
            .where((c) => kw.isEmpty || foldVi('${c['contract_no'] ?? ''} ${c['goods_type'] ?? ''} ${c['supplier_name'] ?? ''}').contains(kw))
            .toList();
        final total = items.fold<double>(0, (a, c) => a + toNum(c['amount']));
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: canCreateContractIn(s)
              ? FloatingActionButton.extended(heroTag: 'cin-add', onPressed: _create, icon: const Icon(Icons.add), label: const Text('Thêm HĐ nhập'))
              : null,
          body: AdaptiveTable<Json>(
            rows: rows,
            titleLabel: 'Số HĐ / hàng hóa',
            trailingLabel: 'Trạng thái',
            onRefresh: () async => ref.invalidate(contractInsProvider(s.id)),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StatGrid(
                    padding: EdgeInsets.zero,
                    children: [
                      StatCard(label: 'Tổng HĐ nhập', value: '${items.length}', color: const Color(0xFF334155)),
                      StatCard(
                        label: 'Đang thực hiện',
                        value: '${items.where((c) => c['status'] == 'Active').length}',
                        color: const Color(0xFF16A34A),
                      ),
                      StatCard(
                        label: 'Hoàn thành',
                        value: '${items.where((c) => c['status'] == 'Completed').length}',
                        color: const Color(0xFF2563EB),
                      ),
                      StatCard(label: 'Tổng giá trị', value: showAmounts ? fmtMoney(total) : '•••', color: const Color(0xFF7C3AED)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _search,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Tìm số HĐ, loại hàng hóa, nhà cung cấp...',
                      isDense: true,
                    ),
                  ),
                  if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.only(top: 24),
                      child: EmptyView(message: 'Chưa có hợp đồng nhập nào.'),
                    ),
                ],
              ),
            ),
            title: (c) => '${c['contract_no'] ?? ''}'.isEmpty ? '(chưa có số)' : '${c['contract_no']}',
            subtitle: (c) => '${c['goods_type'] ?? ''}'.isEmpty ? null : '${c['goods_type']}',
            trailing: (c) => CinPill(cinStatusLabel(c['status']), cinStatusColor(c['status'])),
            onTap: _open,
            wrap: (c, child) => CopyMenu(
              title: 'HĐ nhập ${c['contract_no'] ?? ''}',
              text: () => [
                '📥 HĐ nhập: ${c['contract_no'] ?? ''}',
                if ((c['goods_type'] ?? '') != '') 'Hàng hóa: ${c['goods_type']}',
                if ((c['supplier_name'] ?? '') != '') 'NCC: ${c['supplier_name']}',
                'Ngày HĐ: ${fmtDate(c['contract_date'])}',
                if (showAmounts) 'Giá trị: ${cinMoney(c['amount'], '${c['currency_code'] ?? 'VND'}')} ${c['currency_code'] ?? ''}',
                'Thuộc HĐ bán: ${s.contractNo}',
              ].join('\n'),
              link: absLink(ref, '/qlda/${s.id}?tab=purchase-contract-info&inId=${c['id']}'),
              child: child,
            ),
            columns: [
              TableCol('Nhà cung cấp', (c) => Text('${c['supplier_name'] ?? '—'}'), flex: 2),
              TableCol('Ngày HĐ', (c) => Text(fmtDate(c['contract_date']))),
              TableCol(
                'Giá trị',
                (c) => Text(
                  showAmounts ? '${cinMoney(c['amount'], '${c['currency_code'] ?? 'VND'}')} ${c['currency_code'] ?? ''}' : '•••',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                numeric: true,
                flex: 2,
              ),
              TableCol(
                'Loại mua',
                (c) => Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    CinPill('${c['purchase_type'] ?? ''}', purchaseTypeColor(c['purchase_type'])),
                    if (c['is_shared'] == true) SharedTag(others: c['other_contract_nos'] as List? ?? const []),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
