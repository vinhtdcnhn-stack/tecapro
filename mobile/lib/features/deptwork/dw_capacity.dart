import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'dw_data.dart';
import 'dw_logs.dart' show DwRangeBar, firstOfMonthIso;

/// Báo cáo năng lực theo giờ công (bản app của `CapacityReport`): quản lý thấy cả phòng + lọc
/// Presale/Postsale; nhân viên chỉ thấy chính mình (server lọc).
class CapacityView extends ConsumerStatefulWidget {
  const CapacityView({super.key});

  @override
  ConsumerState<CapacityView> createState() => _CapacityViewState();
}

class _CapacityViewState extends ConsumerState<CapacityView> {
  String _from = firstOfMonthIso(), _to = todayIso(), _seg = '';

  static String _copy(Json r) =>
      '📌 Năng lực ${r['full_name'] ?? ''}${'${r['team_name'] ?? ''}'.isEmpty ? '' : ' (${r['team_name']})'} — '
      'Tổng ${toNum(r['total_hours']).toStringAsFixed(1)}h, ${r['days_logged']} ngày ghi, ${r['avg_hours_per_day']}h TB/ngày, '
      '${r['tasks_touched']} việc chạm, ${r['completed_tasks']} hoàn thành, ${r['utilization']}% sử dụng';

  @override
  Widget build(BuildContext context) {
    final manage = canManageDeptWork(ref.watch(authControllerProvider).user);
    final key = (_from, _to, _seg);
    return AsyncView<Json>(
      value: ref.watch(dwCapacityProvider(key)),
      onRetry: () => ref.invalidate(dwCapacityProvider(key)),
      data: (d) {
        final rows = [for (final e in (d['rows'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
        return AdaptiveTable<Json>(
          rows: rows,
          titleLabel: 'Người',
          titleFlex: 4,
          trailingLabel: '% sử dụng',
          onRefresh: () async => ref.invalidate(dwCapacityProvider(key)),
          header: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DwRangeBar(
                  from: _from,
                  to: _to,
                  onFrom: (v) => setState(() => _from = v),
                  onTo: (v) => setState(() => _to = v),
                  extra: [
                    if (manage)
                      SizedBox(
                        width: 180,
                        child: DropdownButtonFormField<String>(
                          initialValue: _seg,
                          decoration: const InputDecoration(labelText: 'Nhóm', isDense: true),
                          items: const [
                            DropdownMenuItem(value: '', child: Text('— Tất cả —')),
                            DropdownMenuItem(value: 'PRESALE', child: Text('Presale')),
                            DropdownMenuItem(value: 'POSTSALE', child: Text('Postsale')),
                          ],
                          onChanged: (v) => setState(() => _seg = v ?? ''),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Số ngày công: ${d['working_days'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w600)),
                if (rows.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 24),
                    child: EmptyView(message: 'Chưa có dữ liệu năng lực trong khoảng này.'),
                  ),
              ],
            ),
          ),
          title: (r) => '${r['full_name'] ?? ''}',
          subtitle: (r) => [
            if ('${r['team_name'] ?? ''}'.isNotEmpty) '${r['team_name']}',
            '${toNum(r['total_hours']).toStringAsFixed(1)} giờ · ${r['days_logged'] ?? 0} ngày ghi · TB ${r['avg_hours_per_day'] ?? 0}h/ngày',
            '${r['tasks_touched'] ?? 0} việc chạm · ${r['completed_tasks'] ?? 0} hoàn thành',
          ].join('\n'),
          trailing: (r) {
            final c = dwUtilColor(r['utilization']);
            return CinPill('${r['utilization']}%', (c.withValues(alpha: 0.12), c));
          },
          wrap: (r, child) => CopyMenu(title: '${r['full_name'] ?? ''}', text: () => _copy(r), child: child),
          columns: [
            TableCol('Tổng giờ', (r) => Text(toNum(r['total_hours']).toStringAsFixed(1)), numeric: true, inCard: false),
            TableCol('Ngày ghi', (r) => Text('${r['days_logged'] ?? 0}'), numeric: true, inCard: false),
            TableCol('Giờ TB/ngày', (r) => Text('${r['avg_hours_per_day'] ?? 0}'), numeric: true, inCard: false),
            TableCol('Việc chạm', (r) => Text('${r['tasks_touched'] ?? 0}'), numeric: true, inCard: false),
            TableCol('Hoàn thành', (r) => Text('${r['completed_tasks'] ?? 0}'), numeric: true, inCard: false),
          ],
        );
      },
    );
  }
}
