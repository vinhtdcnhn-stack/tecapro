import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../help/help_panel.dart' show HelpButton;

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../contract_data.dart' show ContractScope;
import 'case_forms.dart';
import 'cases_view.dart' show ActivityTile;
import 'warranty_data.dart';
import 'warranty_logic.dart';
import 'wty_widgets.dart';

/// Trang chi tiết một case bảo hành (toàn màn hình, trên navigator gốc): thông tin case,
/// thiết bị liên quan, nhật ký xử lý.
Future<void> openCaseDetail(BuildContext context, ContractScope s, String caseId) => Navigator.of(context, rootNavigator: true).push(
  MaterialPageRoute<void>(
    builder: (_) => CaseDetailPage(scope: s, caseId: caseId),
  ),
);

class CaseDetailPage extends ConsumerWidget {
  const CaseDetailPage({super.key, required this.scope, required this.caseId});
  final ContractScope scope;
  final String caseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final casesV = ref.watch(warrantyCasesProvider(s.id));
    final c = casesV.value?.where((x) => '${x['id']}' == caseId).firstOrNull;
    final canCase = s.canManage('co.warranty.cases.manage');
    final canAct = s.canManage('co.warranty.activities.manage');
    final api = ref.read(apiProvider);

    void reloadAll() {
      reloadCases(ref, s.id);
      ref.invalidate(caseEquipmentProvider(caseId));
      ref.invalidate(caseActivitiesProvider(caseId));
    }

    Future<void> run(Future<void> Function() fn) async {
      try {
        await fn();
        reloadAll();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    if (c == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Case bảo hành')),
        body: casesV.isLoading ? const Center(child: CircularProgressIndicator()) : const Center(child: Text('Case không còn tồn tại.')),
      );
    }

    Future<void> edit() async {
      final v = await showRecordSheet<Json>(
        context,
        title: 'Cập nhật case',
        builder: (_) => CaseForm(data: c, defaultCaseNo: '${c['case_no'] ?? ''}'),
      );
      if (v != null) await run(() => api.put<dynamic>('/warranty-cases/$caseId', data: v));
    }

    Future<void> link() async {
      final eq = await ref.read(equipmentProvider(s.id).future);
      if (!context.mounted) return;
      final r = await showRecordSheet<(String, List<String?>)>(
        context,
        title: 'Liên kết thiết bị',
        builder: (_) => LinkEquipmentForm(equipment: eq),
      );
      if (r == null) return;
      await run(() async {
        for (final sid in r.$2) {
          await api.post<dynamic>('/warranty-cases/$caseId/equipment', data: {'equipment_id': r.$1, 'serial_id': sid});
        }
      });
    }

    Future<void> addActivity(List<Json> acts) async {
      final v = await showRecordSheet<Json>(
        context,
        title: 'Ghi nhật ký xử lý',
        builder: (_) => ActivityForm(lastBy: acts.isEmpty ? '' : '${acts.first['performed_by'] ?? ''}'),
      );
      if (v != null) await run(() => api.post<dynamic>('/warranty-cases/$caseId/activities', data: v));
    }

    final t = Theme.of(context);
    final links = ref.watch(caseEquipmentProvider(caseId));
    final acts = ref.watch(caseActivitiesProvider(caseId));

    return Scaffold(
      appBar: AppBar(
        title: Text('${c['case_no'] ?? 'Case'}'),
        actions: [
          const HelpButton(pageId: 'contract-warranty'),
          if (canCase) IconButton(icon: const Icon(Icons.edit_outlined), tooltip: 'Sửa', onPressed: edit),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async => reloadAll(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
          children: [
            Text('${c['title']}', style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                Pill('${c['status']}', caseStatusColor(c['status'])),
                Pill('Ưu tiên: ${c['priority']}', (casePriorityColor(c['priority']).withValues(alpha: .12), casePriorityColor(c['priority']))),
              ],
            ),
            const SizedBox(height: 12),
            _kv(context, 'Ngày báo', fmtDate(c['reported_date'])),
            _kv(context, 'Người báo', '${c['reported_by'] ?? ''}'),
            if (c['status'] == 'Hoàn thành') _kv(context, 'Hoàn thành', fmtDate(c['resolved_date'])),
            if ((c['description'] ?? '') != '') ...[const SizedBox(height: 8), Text('${c['description']}')],
            const Divider(height: 32),
            Row(
              children: [
                Expanded(
                  child: Text('Thiết bị liên quan (${links.value?.length ?? 0})', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (canCase) TextButton.icon(onPressed: link, icon: const Icon(Icons.link), label: const Text('Liên kết')),
              ],
            ),
            AsyncView(
              value: links,
              onRetry: () => ref.invalidate(caseEquipmentProvider(caseId)),
              data: (l) => l.isEmpty
                  ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Chưa có thiết bị nào được liên kết.'))
                  : Column(
                      children: [
                        for (final x in l)
                          ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.devices_other_outlined),
                            title: Text('${x['name']}'),
                            subtitle: Text(x['serial_no'] == null ? 'Cả thiết bị' : 'Serial: ${x['serial_no']}'),
                            trailing: canCase
                                ? IconButton(
                                    icon: const Icon(Icons.link_off),
                                    tooltip: 'Bỏ liên kết',
                                    onPressed: () async {
                                      if (!await confirm(context, 'Xóa liên kết thiết bị này?', ok: 'Xóa', danger: true)) return;
                                      await run(() => api.delete<dynamic>('/warranty-case-equipment/${x['link_id']}'));
                                    },
                                  )
                                : null,
                          ),
                      ],
                    ),
            ),
            const Divider(height: 32),
            Row(
              children: [
                Expanded(
                  child: Text('Nhật ký xử lý (${acts.value?.length ?? 0})', style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
                if (canAct)
                  TextButton.icon(
                    onPressed: () => addActivity(acts.value ?? const []),
                    icon: const Icon(Icons.add),
                    label: const Text('Ghi nhật ký'),
                  ),
              ],
            ),
            AsyncView(
              value: acts,
              onRetry: () => ref.invalidate(caseActivitiesProvider(caseId)),
              data: (l) => Column(
                children: [
                  if (l.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Chưa có nhật ký xử lý nào.')),
                  for (final a in l)
                    ActivityTile(
                      a,
                      onDelete: canAct
                          ? () async {
                              if (!await confirm(context, 'Xóa nhật ký này?', ok: 'Xóa', danger: true)) return;
                              await run(() => api.delete<dynamic>('/warranty-activities/${a['id']}'));
                            }
                          : null,
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kv(BuildContext context, String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        SizedBox(
          width: 100,
          child: Text(k, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
        Expanded(child: Text(v.isEmpty ? '—' : v)),
      ],
    ),
  );
}
