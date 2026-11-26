import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/app_user.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/config/server_config.dart';
import '../../core/data/common_providers.dart';
import '../../core/live/live_counts.dart';
import 'exec/exec_dashboard.dart';
import 'other_dashboards.dart';
import 'tracking/tracking_dashboards.dart';

/// Các bảng điều khiển trang chủ (khớp `useHomeDashboards.js`).
enum HomeDash {
  pm('Tiến độ dự án'),
  director('Tổng quan hệ thống'),
  accounting('Kế toán'),
  tender('Kế hoạch đấu thầu'),
  dept('Việc của phòng'),
  assignee('Việc của tôi'),
  unread('Chưa đọc');

  const HomeDash(this.label);
  final String label;
}

/// Bảng nào hiện ra do RBAC (`dashboard.*.view`, admin thấy hết). "Tiến độ dự án" giữ
/// fallback: ai là thành viên ≥1 HĐ vẫn thấy dù vị trí chưa được cấp quyền.
List<HomeDash> availableDashboards(AppUser u, {required bool hasContracts}) => [
  if (u.has('dashboard.pm.view') || hasContracts) HomeDash.pm,
  if (u.has('dashboard.director.view')) HomeDash.director,
  if (u.has('dashboard.accounting.view')) HomeDash.accounting,
  if (u.has('dashboard.tender.view')) HomeDash.tender,
  if (u.has('dashboard.dept.view')) HomeDash.dept,
  if (u.has('dashboard.assignee.view')) HomeDash.assignee,
  if (u.has('dashboard.unread.view')) HomeDash.unread,
];

/// Mặc định theo thứ tự ưu tiên của web; nhớ lựa chọn (cùng khóa `home_dashboard`).
HomeDash pickDashboard(List<HomeDash> available, String? stored) {
  for (final d in available) {
    if (d.name == stored) return d;
  }
  for (final d in const [HomeDash.pm, HomeDash.director, HomeDash.accounting, HomeDash.tender, HomeDash.assignee]) {
    if (available.contains(d)) return d;
  }
  return available.first;
}

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});
  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  static const _key = 'home_dashboard';

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    if (user == null) return const SizedBox.shrink();
    final contracts = ref.watch(contractsProvider);
    // Chờ /contracts lần đầu (để biết có tham gia dự án không) — thường có ngay nhờ ETag.
    if (!contracts.hasValue && !contracts.hasError) return const Center(child: CircularProgressIndicator());
    final available = availableDashboards(user, hasContracts: (contracts.value ?? const []).isNotEmpty);
    if (available.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Xin chào, ${user.fullName}.\nBạn chưa được cấp bảng điều khiển nào — dùng các mục ở thanh điều hướng.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final prefs = ref.watch(prefsProvider);
    final active = pickDashboard(available, prefs.getString(_key));
    final unread = ref.watch(liveCountsProvider.select((c) => c.unread));

    return Column(
      children: [
        if (available.length > 1)
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              children: [
                for (final d in available)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(d == HomeDash.unread && unread > 0 ? '${d.label} ($unread)' : d.label),
                      selected: d == active,
                      onSelected: (_) {
                        prefs.setString(_key, d.name);
                        setState(() {});
                      },
                    ),
                  ),
              ],
            ),
          ),
        Expanded(
          child: switch (active) {
            HomeDash.pm => const PmDashboard(),
            HomeDash.director => const ExecDashboard(),
            HomeDash.accounting => const AccountingDashboard(),
            HomeDash.tender => const TenderDashboard(),
            HomeDash.dept => const DeptWorkDashboard(),
            HomeDash.assignee => const AssigneeDashboard(),
            HomeDash.unread => const UnreadDashboard(),
          },
        ),
      ],
    );
  }
}
