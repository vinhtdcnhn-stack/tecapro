import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/files/documents_browser.dart';
import '../../core/format/formatters.dart';
import '../../core/router/app_router.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'td_checklist.dart';
import 'td_data.dart';
import 'td_form.dart';
import 'td_item_form.dart' show tdRun;
import 'td_lots.dart';
import 'td_review.dart';

/// Tab chi tiết gói — id khớp `?tab=` của link thông báo (`tenderLink(id, 'review')`).
const tdTabs = {
  'info': 'Thông tin chung',
  'invitation': 'Hồ sơ mời thầu',
  'checklist': 'Checklist công việc',
  'review': 'Review & Comment',
  'activity': 'Lịch sử',
  'bidders': 'Kết quả dự thầu',
};

/// Chi tiết gói thầu (bản app của `TenderDetailPage`): đầu trang + 6 tab vuốt ngang.
class TenderDetailPage extends ConsumerWidget {
  const TenderDetailPage({super.key, required this.id, this.tab});
  final String id;
  final String? tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.can('module.tender.view')) return const ErrorView(error: 'Bạn chưa được cấp quyền vào module Kế hoạch đấu thầu.');
    final user = ref.watch(authControllerProvider).user;
    final head = isTenderHead(user, ref.watch(tenderMembersProvider).value ?? const []);
    return AsyncView<Json>(
      value: ref.watch(tenderProvider(id)),
      onRetry: () => ref.invalidate(tenderProvider(id)),
      data: (t) {
        final canEdit = tdCanEdit(t, user?.id, head);
        final keys = tdTabs.keys.toList();
        return DefaultTabController(
          length: keys.length,
          initialIndex: keys.contains(tab) ? keys.indexOf(tab!) : 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 4, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${t['package_name'] ?? ''}',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Sao chép thông tin',
                      icon: const Icon(Icons.copy_all_outlined),
                      onPressed: () => showCopyMenu(context, ref, title: '${t['package_name']}', text: tdCopyText(t), link: '$tdBase/goi/$id'),
                    ),
                  ],
                ),
              ),
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [for (final k in keys) Tab(text: tdTabs[k])],
              ),
              const Divider(height: 1),
              Expanded(
                child: TabBarView(
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _InfoTab(t: t, head: head, canEdit: canEdit),
                    DocumentsBrowser(
                      resource: 'tenders/$id',
                      canEdit: canEdit,
                      allowRootUpload: true,
                      copyLink: '$tdBase/goi/$id?tab=invitation',
                      copyPrefix: 'Gói ${t['package_name']} › ',
                    ),
                    TenderChecklistTab(tender: t, canEdit: canEdit),
                    TenderReviewTab(tenderId: id, head: head),
                    _ActivityTab(id: id),
                    TenderLotsTab(tender: t, canEdit: canEdit),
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

class _InfoTab extends ConsumerStatefulWidget {
  const _InfoTab({required this.t, required this.head, required this.canEdit});
  final Json t;
  final bool head;
  final bool canEdit;

  @override
  ConsumerState<_InfoTab> createState() => _InfoTabState();
}

class _InfoTabState extends ConsumerState<_InfoTab> {
  bool _busy = false;

  Future<void> _patch(Json body) async {
    setState(() => _busy = true);
    await tdRun(context, () async {
      await ref.read(apiProvider).put<dynamic>('/tender/${widget.t['id']}/status', data: body);
      tdInvalidate(ref, widget.t['id']);
    });
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t;
    final ccy = t['currency_code'];
    final vnd = tdVnd(t['estimate'], ccy, t['exchange_rate']);
    final rows = <(String, String)>[
      ('Tên gói thầu', '${t['package_name'] ?? ''}'),
      ('Mã gói thầu', '${t['package_code'] ?? ''}'),
      ('Chủ đầu tư', '${t['investor'] ?? ''}'),
      ('Dự toán', '${tdAmount(t['estimate'], ccy)}${vnd.isEmpty ? '' : ' ($vnd)'}'),
      ('Ngày nộp', fmtDate(t['submit_date'])),
      ('Lĩnh vực', '${t['field'] ?? ''}'),
      ('Bảo lãnh', '${t['guarantee'] ?? ''}'),
      ('Số PAKD', '${t['pakd_no'] ?? ''}'),
      ('Số UQ', '${t['uq_no'] ?? ''}'),
      ('QĐ giao nhiệm vụ', '${t['assign_decision'] ?? ''}'),
      ('Người làm thầu', '${t['bid_maker_name'] ?? ''}'),
      ('AM phụ trách', '${t['am_name'] ?? ''}'),
      ('Ghi chú', '${t['note'] ?? ''}'),
    ];
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final rc = tdResultColor(t['result']);
    return RefreshIndicator(
      onRefresh: () async => tdInvalidate(ref, t['id']),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              CinPill('${t['workflow_status'] ?? ''}', tenderStatusColor('${t['workflow_status']}')),
              if ('${t['bid_status'] ?? ''}'.isNotEmpty) CinPill('${t['bid_status']}', tdBidStatusColor('${t['bid_status']}')),
              if (rc != null) CinPill('${t['result']}', rc),
              if (tdDueSoon(t)) CinPill('Còn ${tdDaysUntil(t['submit_date'])} ngày tới hạn nộp', (const Color(0xFFFEE2E2), const Color(0xFFB91C1C))),
            ],
          ),
          if (widget.canEdit) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('wf-${t['workflow_status']}'),
                    initialValue: tdWorkflow.contains(t['workflow_status']) ? '${t['workflow_status']}' : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Cập nhật tình trạng', isDense: true),
                    items: [for (final s in tdWorkflow) DropdownMenuItem(value: s, child: Text(s))],
                    onChanged: _busy ? null : (v) => v == null || v == t['workflow_status'] ? null : _patch({'workflow_status': v}),
                  ),
                ),
                SizedBox(
                  width: 180,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('rs-${t['result']}'),
                    initialValue: '${t['result'] ?? ''}',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Kết quả', isDense: true),
                    items: [
                      const DropdownMenuItem(value: '', child: Text('— Chưa có —')),
                      for (final r in tdResults) DropdownMenuItem(value: r, child: Text(r)),
                    ],
                    onChanged: _busy ? null : (v) => (v ?? '') == '${t['result'] ?? ''}' ? null : _patch({'result': v ?? ''}),
                  ),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Sửa thông tin'),
                  onPressed: () async {
                    final members = ref.read(tenderMembersProvider).value ?? const <Json>[];
                    await openTenderForm(context, tender: t, head: widget.head, members: members);
                  },
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  for (final (label, value) in rows)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            width: 140,
                            child: Text(label, style: TextStyle(color: muted)),
                          ),
                          Expanded(child: SelectableText(value.trim().isEmpty ? '—' : value)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _actionLabels = {'create': 'Tạo gói', 'assign': 'Phân công', 'status': 'Đổi trạng thái', 'update': 'Cập nhật', 'delete': 'Xoá'};

/// Tab "Lịch sử": nhật ký thao tác trên gói (mới nhất trước).
class _ActivityTab extends ConsumerWidget {
  const _ActivityTab({required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView<List<Json>>(
    value: ref.watch(tenderActivityProvider(id)),
    onRetry: () => ref.invalidate(tenderActivityProvider(id)),
    data: (rows) => RefreshIndicator(
      onRefresh: () async => ref.invalidate(tenderActivityProvider(id)),
      child: rows.isEmpty
          ? ListView(
              children: const [
                Padding(
                  padding: EdgeInsets.all(32),
                  child: EmptyView(message: 'Chưa có hoạt động nào.'),
                ),
              ],
            )
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 32),
              itemCount: rows.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final r = rows[i];
                return ListTile(
                  dense: true,
                  title: Text('${_actionLabels[r['action']] ?? r['action']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${r['detail'] ?? ''}\n${r['user_name'] ?? '—'} · ${fmtDateTime(r['created_at'])}'),
                  isThreeLine: true,
                );
              },
            ),
    ),
  );
}
