import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/pickers.dart';
import 'cin_data.dart';
import 'cin_form.dart';

/// HĐ bán mà HĐ nhập này "nhập cho" (`GET /contract-ins/:id/targets` → {items, can_manage}).
final cinTargetsProvider = FutureProvider.autoDispose.family<({List<Json> items, bool canManage}), String>((ref, inId) async {
  ref.watch(userIdProvider);
  final r = await ref.watch(apiProvider).get<Map<String, dynamic>>('/contract-ins/$inId/targets');
  return (items: [for (final e in (r['items'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)], canManage: r['can_manage'] == true);
});

/// Tab "Thông tin" HĐ nhập: xem thông tin, Sửa / Xóa (chủ HĐ nhập), và khối
/// "HĐ bán được cung cấp (Nhập cho)" — bản app của `ContractInInfoTab` + `ContractInTargets`.
class ContractInInfoTab extends ConsumerWidget {
  const ContractInInfoTab({super.key, required this.scope});
  final CinScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final c = s.item;
    final showAmounts = s.canSection('ci.info.amounts');
    final t = Theme.of(context);

    Future<void> edit() async {
      final suppliers = await ref.read(suppliersProvider.future);
      if (!context.mounted) return;
      final body = await showRecordSheet<Json>(
        context,
        title: 'Sửa hợp đồng nhập',
        builder: (_) =>
            ContractInForm(item: c, suppliers: suppliers, amountText: showAmounts ? '${cinMoney(c['amount'], s.currency)} ${s.currency}' : null),
      );
      if (body == null) return;
      try {
        await ref.read(apiProvider).put<dynamic>('/contract-ins/${s.id}', data: body);
        ref.invalidate(contractInsProvider(s.parent.id));
        if (context.mounted) showOk(context, 'Đã cập nhật hợp đồng nhập.');
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> delete() async {
      if (!await confirm(context, 'Xóa hợp đồng nhập "${s.contractNo.isEmpty ? '(chưa có số)' : s.contractNo}"?', ok: 'Xóa', danger: true)) {
        return;
      }
      try {
        await ref.read(apiProvider).delete<dynamic>('/contract-ins/${s.id}');
        ref.invalidate(contractInsProvider(s.parent.id));
        if (context.mounted) Navigator.of(context).pop();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Widget kv(String k, String v) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(k, style: TextStyle(color: t.colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: Text(v.isEmpty ? '—' : v)),
        ],
      ),
    );

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(contractInsProvider(s.parent.id));
        ref.invalidate(cinTargetsProvider(s.id));
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  kv('Số HĐ nhập', s.contractNo),
                  kv('Ngày hợp đồng', fmtDate(c['contract_date'])),
                  kv('Loại hàng hóa', '${c['goods_type'] ?? ''}'),
                  kv('Nhà cung cấp', '${c['supplier_name'] ?? ''}'),
                  kv('Giá trị HĐ', showAmounts ? '${cinMoney(c['amount'], s.currency)} ${s.currency}' : '•••'),
                  kv('Tỷ giá', s.currency == 'VND' ? '—' : fmtMoney(c['exchange_rate'], currency: 'USD')),
                  kv('Loại mua hàng', '${c['purchase_type'] ?? ''}'),
                  kv('Trạng thái', cinStatusLabel(c['status'])),
                  kv('Ghi chú', '${c['note'] ?? ''}'),
                  if (s.canEdit) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        FilledButton.icon(onPressed: edit, icon: const Icon(Icons.edit_outlined), label: const Text('Sửa')),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: t.colorScheme.error),
                          onPressed: delete,
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Xóa HĐ nhập'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          _Targets(scope: s),
        ],
      ),
    );
  }
}

class _Targets extends ConsumerWidget {
  const _Targets({required this.scope});
  final CinScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    final t = Theme.of(context);
    final api = ref.read(apiProvider);
    void reload() {
      ref.invalidate(cinTargetsProvider(s.id));
      ref.invalidate(contractInsProvider(s.parent.id));
    }

    Future<void> add(Set<String> linked) async {
      List<Json> cands;
      try {
        final list = await api.get<List<dynamic>>('/contract-ins/${s.id}/target-candidates');
        cands = [for (final e in list) Map<String, dynamic>.from(e as Map)];
      } catch (e) {
        if (context.mounted) showApiError(context, e);
        return;
      }
      if (!context.mounted) return;
      final picked = await showSearchPicker(
        context,
        title: 'Thêm HĐ bán được cung cấp',
        items: [
          for (final c in cands)
            if (!linked.contains('${c['id']}'))
              PickItem(
                '${c['id']}',
                '${c['contract_no'] ?? '(chưa có số)'}',
                sub: [c['project_name'], c['customer_name']].where((x) => (x ?? '') != '').join(' · '),
              ),
        ],
      );
      if (picked == null || picked.isEmpty) return;
      try {
        await api.post<dynamic>('/contract-ins/${s.id}/targets', data: {'contract_out_id': picked.first});
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> remove(Json x) async {
      if (!await confirm(
        context,
        'Bỏ liên kết HĐ bán "${x['contract_no'] ?? x['contract_out_id']}" khỏi hợp đồng nhập này?',
        ok: 'Bỏ liên kết',
        danger: true,
      )) {
        return;
      }
      try {
        await api.delete<dynamic>('/contract-ins/${s.id}/targets/${x['contract_out_id']}');
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    return AsyncView<({List<Json> items, bool canManage})>(
      value: ref.watch(cinTargetsProvider(s.id)),
      onRetry: reload,
      data: (d) {
        final can = d.canManage && !s.frozen;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('HĐ bán được cung cấp (Nhập cho)', style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              'Hợp đồng nhập này cung cấp hàng cho các HĐ bán dưới đây. Cột "Nhập cho" ở tab Bảng giá mua '
              'chọn được hàng bán của mọi HĐ bán trong danh sách.',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            if (d.items.isEmpty) const Text('Chưa có HĐ bán nào.'),
            for (final x in d.items)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Row(
                    children: [
                      Flexible(
                        child: Text('${x['contract_no'] ?? '(chưa có số)'}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      if (x['is_home'] == true) ...[const SizedBox(width: 6), const CinPill('HĐ gốc', (Color(0xFFDBEAFE), Color(0xFF1D4ED8)))],
                    ],
                  ),
                  subtitle: (x['project_name'] ?? '') == '' ? null : Text('${x['project_name']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: !can || x['is_home'] == true
                      ? null
                      : x['has_links'] == true
                      ? const Tooltip(
                          message: 'Đã có hàng gắn vào Theo dõi nhập hàng — bỏ ghép ở tab Bảng giá mua trước',
                          child: Icon(Icons.link, size: 20),
                        )
                      : IconButton(
                          icon: Icon(Icons.close, color: t.colorScheme.error),
                          tooltip: 'Bỏ liên kết',
                          onPressed: () => remove(x),
                        ),
                ),
              ),
            if (can)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  onPressed: () => add({for (final x in d.items) '${x['contract_out_id']}'}),
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm HĐ bán'),
                ),
              ),
          ],
        );
      },
    );
  }
}
