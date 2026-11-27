import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/files/documents_browser.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/responsive.dart';
import '../../common/coming_soon_page.dart';
import '../contract_data.dart';
import '../boq/boq_tab.dart';
import '../supply/supply_tab.dart';
import '../progress/progress_view.dart';
import '../receivable/receivable_tab.dart';
import '../invoice/invoice_tab.dart';
import '../guarantee/guarantee_view.dart';
import '../tasks/tasks_tab.dart';
import '../warranty/warranty_tab.dart';
import '../contract_in/cin_list_tab.dart';
import '../../../core/format/formatters.dart' show toNum;
import '../boq/boq_data.dart' show bienBanProvider;
import 'completion.dart';
import '../../help/help_data.dart' show helpScreenHint;
import 'contract_info_tab.dart';

/// Một tab chi tiết HĐ bán: id khớp `?tab=` của web (deep link / thông báo đẩy dùng chung).
class ContractTab {
  const ContractTab(this.id, this.label, this.icon, {this.perm, this.category = 1});
  final String id;
  final String label;
  final IconData icon;

  /// Quyền lớp B `.view` cần để THẤY tab (thiếu = luôn hiện) — như `PERM_BY_ID` web.
  final String? perm;

  /// 1 = "I. Hợp đồng bán", 2 = "II. Hợp đồng nhập".
  final int category;
}

const contractTabs = [
  ContractTab('contract-info', 'Thông tin hợp đồng', Icons.info_outline, perm: 'co.info.view'),
  ContractTab('contract-documents', 'Tài liệu hợp đồng', Icons.folder_outlined, perm: 'co.documents.view'),
  ContractTab('contract-pricing', 'Bảng giá', Icons.request_quote_outlined, perm: 'co.boq.view'),
  ContractTab('contract-supply', 'Theo dõi nhập hàng', Icons.local_shipping_outlined, perm: 'co.supply.view'),
  ContractTab('contract-progress', 'Tiến độ theo biên bản', Icons.timeline, perm: 'co.progress.view'),
  ContractTab('contract-debt', 'Công nợ', Icons.account_balance_wallet_outlined, perm: 'co.receivable.view'),
  ContractTab('contract-invoice', 'Quản lý hóa đơn', Icons.receipt_long_outlined, perm: 'co.invoice.view'),
  ContractTab('contract-warranty', 'Bảo hành', Icons.verified_user_outlined, perm: 'co.warranty.view'),
  ContractTab('contract-guarantee', 'Bảo lãnh', Icons.shield_outlined, perm: 'co.guarantee.view'),
  ContractTab('contract-tasks', 'Công việc triển khai', Icons.task_alt, perm: 'co.tasks.view'),
  ContractTab('purchase-contract-info', 'Hợp đồng nhập', Icons.call_received, perm: 'co.contractin.view', category: 2),
];

/// Tham số deep link vào tab con (HĐ nhập / công việc) — giữ cho các tab GĐ3–GĐ4.
class ContractLinkArgs {
  const ContractLinkArgs({this.inId, this.inTab, this.taskId});
  final String? inId, inTab, taskId;
}

/// Chi tiết HĐ bán — bản app của `ContractManagementPage.jsx`. Điện thoại: đầu trang gọn +
/// thanh tab cuộn ngang; tablet: danh mục tab dọc bên trái như sidebar web.
class ContractDetailPage extends ConsumerStatefulWidget {
  const ContractDetailPage({super.key, required this.id, this.tab, this.args = const ContractLinkArgs()});
  final String id;
  final String? tab;
  final ContractLinkArgs args;
  @override
  ConsumerState<ContractDetailPage> createState() => _ContractDetailPageState();
}

class _ContractDetailPageState extends ConsumerState<ContractDetailPage> {
  late String _tab = widget.tab ?? 'contract-info';

  @override
  void didUpdateWidget(ContractDetailPage old) {
    super.didUpdateWidget(old);
    if (widget.tab != null && widget.tab != old.tab) _tab = widget.tab!;
  }

  @override
  void dispose() {
    helpScreenHint.value = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scope = ref.watch(contractScopeProvider(widget.id));
    return AsyncView(
      value: scope,
      onRetry: () => invalidateContract(ref, widget.id),
      data: (s) {
        final tabs = contractTabs.where((t) => t.perm == null || s.canView(t.perm!)).toList();
        if (tabs.isEmpty) return const ErrorView(error: 'Bạn không có quyền xem mục nào của hợp đồng này.');
        final cur = tabs.firstWhere((t) => t.id == _tab, orElse: () => tabs.first);
        helpScreenHint.value = cur.id;
        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CompletedBanner(scope: s),
            Expanded(
              child: KeyedSubtree(key: ValueKey(cur.id), child: _content(cur, s)),
            ),
          ],
        );
        if (isTablet(context)) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Header(s),
              const Divider(height: 1),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 240,
                      child: _SideMenu(tabs: tabs, current: cur.id, onPick: (id) => setState(() => _tab = id)),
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
            _Header(s),
            DefaultTabController(
              key: ValueKey(tabs.map((t) => t.id).join(',')),
              length: tabs.length,
              initialIndex: tabs.indexOf(cur),
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                onTap: (i) => setState(() => _tab = tabs[i].id),
                tabs: [for (final t in tabs) Tab(text: t.label)],
              ),
            ),
            Expanded(child: content),
          ],
        );
      },
    );
  }

  Widget _content(ContractTab t, ContractScope s) => switch (t.id) {
    'contract-info' => ContractInfoTab(scope: s),
    'contract-pricing' => BoqTab(scope: s),
    'contract-supply' => SupplyTab(scope: s),
    'contract-debt' => ReceivableTab(scope: s),
    'contract-invoice' => InvoiceTab(scope: s),
    'contract-guarantee' => GuaranteeView(
      listPath: '/contracts/${s.id}/guarantees',
      itemPath: (id) => '/guarantees/$id',
      types: guaranteeTypesOut,
      currency: s.currency,
      contractValue: toNum(s.contract['amount_after_vat']),
      canManage: s.canManage('co.guarantee.manage'),
      showAmounts: s.canSection('co.guarantee.amounts'),
    ),
    'contract-progress' => ProgressView(
      listPath: '/contracts/${s.id}/progress',
      itemPath: (id) => '/progress/$id',
      contractDate: '${s.contract['contract_date'] ?? ''}',
      canManage: s.canManage('co.progress.manage'),
      onChanged: () => ref.invalidate(bienBanProvider(('out', s.id))),
    ),
    'contract-documents' => DocumentsBrowser(
      resource: 'contracts/${s.id}',
      canEdit: s.canEdit,
      copyLink: '/qlda/${s.id}?tab=contract-documents',
      copyPrefix: 'HĐ ${s.contractNo} › Tài liệu › ',
    ),
    'contract-tasks' => TasksTab(scope: s, initialTaskId: widget.args.taskId),
    'contract-warranty' => WarrantyTab(scope: s),
    'purchase-contract-info' => ContractInListTab(scope: s, initialInId: widget.args.inId, initialInTab: widget.args.inTab),
    _ => ComingSoonPage(title: t.label, webPath: '/qlda/${widget.id}?tab=${t.id}'),
  };
}

class _Header extends StatelessWidget {
  const _Header(this.s);
  final ContractScope s;
  @override
  Widget build(BuildContext context) {
    final c = s.contract;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('HĐ ${s.contractNo}', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              if (c['is_joint_venture'] == true) const JointVentureTag(),
              StatusBadge(c['status']),
            ],
          ),
          if ('${c['project_name'] ?? ''}'.isNotEmpty)
            Text(
              '${c['project_name']}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
        ],
      ),
    );
  }
}

class _SideMenu extends StatelessWidget {
  const _SideMenu({required this.tabs, required this.current, required this.onPick});
  final List<ContractTab> tabs;
  final String current;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (final cat in [1, 2]) {
      final items = tabs.where((t) => t.category == cat).toList();
      if (items.isEmpty) continue;
      children.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(
            cat == 1 ? 'I. Hợp đồng bán' : 'II. Hợp đồng nhập',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      );
      for (final t in items) {
        children.add(
          ListTile(
            dense: true,
            leading: Icon(t.icon, size: 20),
            title: Text(t.label),
            selected: t.id == current,
            selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
            onTap: () => onPick(t.id),
          ),
        );
      }
    }
    return ListView(children: children);
  }
}
