import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../home/widgets/stat_card.dart';
import '../contract_data.dart' show ContractScope;
import 'case_detail_page.dart';
import 'case_forms.dart';
import 'warranty_data.dart';
import 'warranty_logic.dart';
import 'wty_widgets.dart';

/// Tab con "Case bảo hành": thẻ tổng + danh sách case; chạm → trang chi tiết.
/// Tạo case gửi Telegram/push cho PM (server) — case & nhật ký vẫn ghi được khi HĐ đã Hoàn thành.
class CasesView extends ConsumerWidget {
  const CasesView({super.key, required this.scope, required this.cases});
  final ContractScope scope;
  final List<Json> cases;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final canManage = s.canManage('co.warranty.cases.manage');
    final open = cases.where(caseOpen).length;
    final done = cases.where((c) => c['status'] == 'Hoàn thành').length;
    final urgent = cases.where((c) => c['priority'] == 'Khẩn' && c['status'] != 'Đóng').length;

    Future<void> create() async {
      final v = await showRecordSheet<Json>(
        context,
        title: 'Tạo case bảo hành mới',
        builder: (_) => CaseForm(defaultCaseNo: nextCaseNo(cases.length)),
      );
      if (v == null) return;
      try {
        await ref.read(apiProvider).post<dynamic>('/contracts/${s.id}/warranty-cases', data: v);
        reloadCases(ref, s.id);
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> delete(Json c) async {
      if (!await confirm(context, 'Xóa case "${c['case_no'] ?? c['title']}"? Tất cả nhật ký liên quan sẽ bị xóa.', ok: 'Xóa', danger: true)) return;
      try {
        await ref.read(apiProvider).delete<dynamic>('/warranty-cases/${c['id']}');
        reloadCases(ref, s.id);
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: canManage
          ? FloatingActionButton.extended(onPressed: create, icon: const Icon(Icons.add), label: const Text('Tạo case'))
          : null,
      body: AdaptiveTable<Json>(
        rows: cases,
        onRefresh: () async => reloadCases(ref, s.id),
        header: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StatGrid(
              children: [
                StatCard(label: 'Tổng case', value: '${cases.length}', sub: 'bảo hành', color: Colors.purple),
                StatCard(label: 'Đang mở', value: '$open', sub: 'cần xử lý', color: Colors.blue),
                StatCard(label: 'Hoàn thành', value: '$done', sub: 'case', color: Colors.green),
                StatCard(label: 'Khẩn cấp', value: '$urgent', sub: 'cần ưu tiên', color: Colors.red, danger: urgent > 0),
              ],
            ),
            if (cases.isEmpty)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Text('Chưa có case bảo hành nào.', textAlign: TextAlign.center),
              ),
            const SizedBox(height: 8),
          ],
        ),
        titleLabel: 'Case',
        titleFlex: 4,
        trailingLabel: 'Trạng thái',
        title: (c) => '${c['case_no'] ?? '—'} · ${c['title']}',
        subtitle: (c) => [if ((c['reported_by'] ?? '') != '') 'Báo bởi: ${c['reported_by']}', fmtDate(c['reported_date'])].join(' · '),
        trailing: (c) => Pill('${c['status']}', caseStatusColor(c['status'])),
        onTap: (c) => openCaseDetail(context, s, '${c['id']}'),
        wrap: (c, child) => CopyMenu(
          title: '${c['case_no'] ?? c['title']}',
          text: () => [
            '🛠 Case ${c['case_no'] ?? ''}: ${c['title']}',
            'HĐ: ${s.contractNo}',
            'Trạng thái: ${c['status']} · Ưu tiên: ${c['priority']}',
            'Ngày báo: ${fmtDate(c['reported_date'])}${(c['reported_by'] ?? '') != '' ? ' · Báo bởi: ${c['reported_by']}' : ''}',
            if ((c['description'] ?? '') != '') 'Mô tả: ${c['description']}',
          ].join('\n'),
          link: absLink(ref, '/qlda/${s.id}?tab=contract-warranty'),
          extra: [if (canManage) CopyMenuAction(Icons.delete_outline, 'Xóa case', () => delete(c))],
          child: child,
        ),
        columns: [
          TableCol(
            'Ưu tiên',
            (c) => Text(
              '${c['priority']}',
              style: TextStyle(color: casePriorityColor(c['priority']), fontWeight: FontWeight.w600),
            ),
          ),
          TableCol('TB liên quan', (c) => Text('${c['equipment_count'] ?? 0}'), numeric: true),
          TableCol('Nhật ký', (c) => Text('${c['activity_count'] ?? 0}'), numeric: true, inCard: false),
        ],
      ),
    );
  }
}

/// Tab con "Nhật ký xử lý": mọi nhật ký của mọi case (chỉ đọc), mới nhất lên đầu.
class ActivitiesView extends ConsumerWidget {
  const ActivitiesView({super.key, required this.scope, required this.activities, required this.caseCount});
  final ContractScope scope;
  final List<Json> activities;
  final int caseCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) => RefreshIndicator(
    onRefresh: () async => reloadCases(ref, scope.id),
    child: ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
      children: [
        Text('Tổng cộng ${activities.length} nhật ký từ $caseCount case bảo hành.'),
        const SizedBox(height: 8),
        if (activities.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Chưa có nhật ký xử lý nào.', textAlign: TextAlign.center),
          ),
        for (final a in activities) ActivityTile(a, showCase: true),
      ],
    ),
  );
}

class ActivityTile extends StatelessWidget {
  const ActivityTile(this.a, {super.key, this.showCase = false, this.onDelete});
  final Json a;
  final bool showCase;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Text(activityIcon(a['activity_type']), style: const TextStyle(fontSize: 20)),
      title: Text.rich(
        TextSpan(
          children: [
            if (showCase)
              TextSpan(
                text: '${a['case_no'] ?? 'Case'}  ',
                style: TextStyle(color: t.colorScheme.primary, fontWeight: FontWeight.w700),
              ),
            TextSpan(
              text: '[${a['activity_type'] ?? 'Cập nhật'}] ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            TextSpan(text: '${a['description'] ?? ''}'),
          ],
        ),
      ),
      subtitle: Text(
        [
          if (showCase && a['case_title'] != null) a['case_title'],
          if ((a['performed_by'] ?? '') != '') a['performed_by'],
          fmtDateTime(a['performed_at']),
        ].join(' — '),
      ),
      trailing: onDelete == null ? null : IconButton(icon: const Icon(Icons.delete_outline), onPressed: onDelete),
    );
  }
}
