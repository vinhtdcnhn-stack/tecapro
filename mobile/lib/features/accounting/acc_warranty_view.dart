import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import '../home/widgets/stat_card.dart';
import 'acc_data.dart';

/// Báo cáo tình trạng bảo hành: thẻ tổng, top sản phẩm lỗi, chi tiết theo HĐ (chạm bung
/// thiết bị), danh sách yêu cầu bảo hành. Chạm thiết bị / phiếu mở tab Bảo hành của HĐ.
class AccWarrantyView extends ConsumerStatefulWidget {
  const AccWarrantyView({super.key});
  @override
  ConsumerState<AccWarrantyView> createState() => _AccWarrantyViewState();
}

class _AccWarrantyViewState extends ConsumerState<AccWarrantyView> {
  String? _open;

  Widget _title(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
    child: Text(t, style: const TextStyle(fontWeight: FontWeight.w600)),
  );

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5);
    return AsyncView<Json>(
      value: ref.watch(accWarrantyProvider),
      onRetry: () => ref.invalidate(accWarrantyProvider),
      data: (d) {
        final s = Map<String, dynamic>.from(d['summary'] as Map? ?? const {});
        final top = accRows(d, 'top_products');
        final contracts = accRows(d, 'contracts');
        final cases = accRows(d, 'cases');
        String link(Json c) => accContractLink(c, 'contract-warranty');
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(accWarrantyProvider),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              StatGrid(
                children: [
                  StatCard(label: 'HĐ có bảo hành', value: '${s['contracts_with_warranty'] ?? 0}', color: Theme.of(context).colorScheme.primary),
                  StatCard(label: 'HĐ còn bảo hành', value: '${s['still_valid'] ?? 0}', color: const Color(0xFF16A34A)),
                  StatCard(label: 'HĐ sắp hết (≤30 ngày)', value: '${s['expiring_30d'] ?? 0}', color: const Color(0xFFD97706)),
                  StatCard(label: 'HĐ hết bảo hành', value: '${s['expired'] ?? 0}', color: const Color(0xFFDC2626)),
                  StatCard(label: 'Tổng yêu cầu BH', value: '${s['total_cases'] ?? 0}', color: const Color(0xFF2563EB)),
                  StatCard(
                    label: 'Đã xử lý / Đang xử lý',
                    value: '${s['resolved_cases'] ?? 0} / ${s['processing_cases'] ?? 0}',
                    color: const Color(0xFF0891B2),
                  ),
                  StatCard(label: 'Tỷ lệ đã xử lý', value: accPct(s['resolved_ratio']), color: const Color(0xFF7C3AED)),
                  StatCard(label: 'Số lần BH TB/HĐ', value: toNum(s['avg_cases_per_contract']).toStringAsFixed(2), color: const Color(0xFF6B7280)),
                ],
              ),
              if (top.isNotEmpty) ...[
                _title('Top sản phẩm/dịch vụ phát sinh lỗi nhiều nhất'),
                for (final t in top)
                  ListTile(
                    dense: true,
                    title: Text(accDash(t['name'])),
                    trailing: CinPill('${t['n']} lần', const (Color(0xFFFED7AA), Color(0xFF9A3412))),
                  ),
              ],
              _title('Chi tiết bảo hành theo hợp đồng — chạm để xem thiết bị'),
              if (contracts.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: EmptyView(message: 'Chưa có thiết bị nào có ngày bảo hành.'),
                ),
              for (final c in contracts)
                Card(
                  margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      CopyMenu(
                        title: '${c['contract_no'] ?? 'Hợp đồng'}',
                        text: () => accWarrantyContractCopy(c),
                        link: link(c),
                        child: ListTile(
                          leading: Icon(_open == '${c['contract_out_id']}' ? Icons.expand_more : Icons.chevron_right),
                          title: Text(accDash(c['contract_no']), style: const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            [
                              if (c['customer_name'] != null) '${c['customer_name']}',
                              '${c['device_count']} TB (còn hạn ${c['valid_count']}, hết hạn ${c['expired_count']})',
                              'Hết BH ${accDate(c['earliest_expiry'])} → ${accDate(c['latest_expiry'])}',
                            ].join(' · '),
                          ),
                          trailing: CinPill('${c['status'] ?? ''}', accStatusColor(c['status'])),
                          onTap: () => setState(() => _open = _open == '${c['contract_out_id']}' ? null : '${c['contract_out_id']}'),
                        ),
                      ),
                      if (_open == '${c['contract_out_id']}')
                        for (final dv in accRows(c, 'devices'))
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.only(left: 56, right: 16),
                            title: Text(accDash(dv['name'])),
                            subtitle: Text('Bảo hành: ${accDate(dv['warranty_from'])} → ${accDate(dv['warranty_to'])}', style: muted),
                            trailing: CinPill('${dv['status'] ?? ''}', accStatusColor(dv['status'])),
                            onTap: () => context.push(link(c)),
                          ),
                    ],
                  ),
                ),
              _title('Danh sách yêu cầu bảo hành'),
              if (cases.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: EmptyView(message: 'Chưa có yêu cầu bảo hành.'),
                ),
              for (final c in cases)
                CopyMenu(
                  title: '${c['title'] ?? c['case_no'] ?? 'Yêu cầu BH'}',
                  text: () => accWarrantyCaseCopy(c),
                  link: link(c),
                  child: ListTile(
                    title: Text('${c['case_no'] ?? c['id']} · ${c['title'] ?? ''}'),
                    subtitle: Text(
                      [
                        if (c['contract_no'] != null) 'HĐ ${c['contract_no']}',
                        if (c['reported_by'] != null) 'Báo bởi ${c['reported_by']}',
                        'Tiếp nhận ${accDate(c['reported_date'])}',
                        if (c['resolved_date'] != null) 'Hoàn thành ${accDate(c['resolved_date'])}',
                      ].join(' · '),
                      style: muted,
                    ),
                    trailing: CinPill('${c['status'] ?? ''}', c['resolved'] == true ? accPaidColor : accOpenColor),
                    onTap: () => context.push(link(c)),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
