import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../help/help_panel.dart' show HelpButton;

import '../../../core/files/documents_browser.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/responsive.dart';
import '../../common/coming_soon_page.dart';
import '../boq/boq_data.dart' show bienBanProvider;
import '../contract_data.dart' show ContractScope, contractScopeProvider, invalidateContract;
import '../guarantee/guarantee_view.dart' show GuaranteeView, guaranteeTypesIn;
import '../progress/progress_view.dart';
import 'cin_data.dart';
import 'cin_info_tab.dart';
import 'purchase_boq_tab.dart';
import 'delivery_tab.dart';
import 'in_serial_tab.dart';
import 'customs_tab.dart';
import 'logistics_tab.dart';
import 'payable_tab.dart';
import 'supplier_warranty_tab.dart';

/// Mở trang chi tiết một HĐ nhập (đè lên khung app — root navigator).
Future<void> openContractIn(BuildContext context, ContractScope parent, String inId, {String? tab}) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => ContractInDetailPage(contractId: parent.id, inId: inId, initialTab: tab),
      ),
    );

/// Chi tiết HĐ nhập — bản app của `ContractInDetail` web. Điện thoại: thanh tab cuộn ngang;
/// tablet: danh mục tab dọc. Tab hiện theo quyền `ci.<key>.view` (chủ HĐ nhập thấy hết).
class ContractInDetailPage extends ConsumerStatefulWidget {
  const ContractInDetailPage({super.key, required this.contractId, required this.inId, this.initialTab});
  final String contractId, inId;
  final String? initialTab;

  @override
  ConsumerState<ContractInDetailPage> createState() => _ContractInDetailPageState();
}

class _ContractInDetailPageState extends ConsumerState<ContractInDetailPage> {
  late String _tab = cinTabs.any((t) => t.$1 == widget.initialTab) ? widget.initialTab! : 'info';

  @override
  Widget build(BuildContext context) {
    final parentV = ref.watch(contractScopeProvider(widget.contractId));
    final listV = ref.watch(contractInsProvider(widget.contractId));
    return Scaffold(
      appBar: AppBar(
        title: Text(_title(listV.value)),
        actions: [HelpButton(pageId: 'cin-$_tab')],
      ),
      body: AsyncView<ContractScope>(
        value: parentV,
        onRetry: () => invalidateContract(ref, widget.contractId),
        data: (parent) => AsyncView<List<Json>>(
          value: listV,
          onRetry: () => ref.invalidate(contractInsProvider(widget.contractId)),
          data: (list) {
            final item = list.where((x) => '${x['id']}' == widget.inId).firstOrNull;
            if (item == null) return const ErrorView(error: 'Hợp đồng nhập không còn tồn tại hoặc bạn không có quyền xem.');
            return _body(CinScope(parent, item));
          },
        ),
      ),
    );
  }

  String _title(List<Json>? list) {
    final it = list?.where((x) => '${x['id']}' == widget.inId).firstOrNull;
    final no = '${it?['contract_no'] ?? ''}';
    return no.isEmpty ? 'Hợp đồng nhập' : 'HĐ nhập $no';
  }

  Widget _body(CinScope s) {
    final tabs = cinTabs.where((t) => s.canView('ci.${t.$1}.view')).toList();
    if (tabs.isEmpty) return const ErrorView(error: 'Bạn không có quyền xem mục nào của hợp đồng nhập này.');
    final cur = tabs.firstWhere((t) => t.$1 == _tab, orElse: () => tabs.first);
    final content = KeyedSubtree(key: ValueKey(cur.$1), child: _content(cur, s));
    final header = _Header(s);
    if (isTablet(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          header,
          const Divider(height: 1),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 220,
                  child: ListView(
                    children: [
                      for (final t in tabs)
                        ListTile(
                          dense: true,
                          leading: Icon(t.$3, size: 20),
                          title: Text(t.$2),
                          selected: t.$1 == cur.$1,
                          selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
                          onTap: () => setState(() => _tab = t.$1),
                        ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(child: content),
              ],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        DefaultTabController(
          key: ValueKey(tabs.map((t) => t.$1).join(',')),
          length: tabs.length,
          initialIndex: tabs.indexOf(cur),
          child: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            onTap: (i) => setState(() => _tab = tabs[i].$1),
            tabs: [for (final t in tabs) Tab(text: t.$2)],
          ),
        ),
        Expanded(child: content),
      ],
    );
  }

  Widget _content((String, String, IconData) t, CinScope s) => switch (t.$1) {
    'info' => ContractInInfoTab(scope: s),
    'pricing' => PurchaseBoqTab(scope: s),
    'delivery' => DeliveryTab(scope: s),
    'serials' => InSerialTab(scope: s),
    'documents' => DocumentsBrowser(
      resource: 'contract-ins/${s.id}',
      canEdit: s.canEdit,
      copyLink: s.link('documents'),
      copyPrefix: 'HĐ nhập ${s.contractNo} › Tài liệu › ',
    ),
    'progress' => ProgressView(
      listPath: '/contract-ins/${s.id}/progress',
      itemPath: (id) => '/progress-in/$id',
      contractDate: '${s.item['contract_date'] ?? ''}',
      canManage: s.canEdit,
      onChanged: () => ref.invalidate(bienBanProvider(('in', s.id))),
    ),
    // Bảo lãnh HĐ mua luôn tính bằng VNĐ; % so với giá trị HĐ nhập quy VNĐ.
    'guarantee' => GuaranteeView(
      listPath: '/contract-ins/${s.id}/guarantees',
      itemPath: (id) => '/contract-in-guarantees/$id',
      types: guaranteeTypesIn,
      currency: 'VND',
      contractValue: cinAmount(s) * (s.currency == 'VND' ? 1 : s.rate),
      canManage: s.canEdit,
      showAmounts: s.canSection('ci.guarantee.amounts'),
    ),
    'payment' => PayableTab(scope: s),
    'warranty' => SupplierWarrantyTab(scope: s),
    'customs' => CustomsTab(scope: s),
    'logistics' => LogisticsTab(scope: s),
    _ => ComingSoonPage(title: t.$2, webPath: s.link(t.$1)),
  };
}

class _Header extends StatelessWidget {
  const _Header(this.s);
  final CinScope s;
  @override
  Widget build(BuildContext context) {
    final c = s.item;
    final t = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if ('${c['goods_type'] ?? ''}'.isNotEmpty)
            Text(
              '${c['goods_type']}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CinPill(cinStatusLabel(c['status']), cinStatusColor(c['status'])),
              CinPill('${c['purchase_type'] ?? ''}', purchaseTypeColor(c['purchase_type'])),
              if (c['is_shared'] == true) SharedTag(others: c['other_contract_nos'] as List? ?? const []),
              if ('${c['supplier_name'] ?? ''}'.isNotEmpty) Text('🏢 ${c['supplier_name']}', style: t.textTheme.bodySmall),
              if (cinAmount(s) > 0)
                Text(
                  s.canSection('ci.info.amounts') ? '${cinMoney(c['amount'], s.currency)} ${s.currency}' : '•••',
                  style: t.textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
                ),
            ],
          ),
          if (s.frozen)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('🔒 HĐ bán đã Hoàn thành — chỉ xem.', style: TextStyle(color: t.colorScheme.error, fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
