import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../../../core/live/live_counts.dart';
import '../widgets/stat_card.dart';
import 'tracking_item.dart';
import 'tracking_list.dart';
import 'tracking_provider.dart';

/// "Tiến độ dự án" (PMDashboard): ô tổng quan + mốc thời hạn trong 30 ngày tới.
/// Bấm ô "Quá hạn" / "Sắp đến hạn" → lọc danh sách bên dưới.
class PmDashboard extends ConsumerStatefulWidget {
  const PmDashboard({super.key});
  @override
  ConsumerState<PmDashboard> createState() => _PmDashboardState();
}

class _PmDashboardState extends ConsumerState<PmDashboard> {
  DueFilter? _due;

  @override
  Widget build(BuildContext context) {
    final data = ref.watch(trackingProvider(TrackingSource.pm)).value;
    final s = data?.summary ?? const {};
    var overdue = 0, upcoming = 0;
    for (final it in data?.items ?? const <TrackingItem>[]) {
      final d = it.daysLeft;
      if (d == null) continue;
      if (d < 0) {
        overdue++;
      } else if (d <= 7) {
        upcoming++;
      }
    }
    void pick(DueFilter f) => setState(() => _due = _due == f ? null : f);
    return TrackingList(
      source: TrackingSource.pm,
      title: 'Mốc thời hạn cần theo dõi',
      windowDays: 30,
      emptyMessage: 'Chưa có mốc thời hạn nào cần theo dõi.',
      due: _due,
      onClearDue: () => setState(() => _due = null),
      header: StatGrid(
        children: [
          StatCard(label: 'Hợp đồng của tôi', value: '${s['contractCount'] ?? 0}', color: Theme.of(context).colorScheme.primary, icon: '📋'),
          StatCard(label: 'Tổng giá trị (VNĐ)', value: '${fmtMoney(s['totalVnd'] ?? 0)} đ', color: const Color(0xFF2563EB), icon: '💰'),
          StatCard(
            label: 'Tổng giá trị (USD)',
            value: '${fmtMoney(s['totalUsd'] ?? 0, currency: 'USD')} \$',
            color: const Color(0xFF7C3AED),
            icon: '💵',
          ),
          StatCard(
            label: 'Mốc quá hạn',
            value: '$overdue',
            color: const Color(0xFFDC2626),
            icon: '⚠️',
            active: _due == DueFilter.overdue,
            onTap: () => pick(DueFilter.overdue),
          ),
          StatCard(
            label: 'Mốc sắp đến hạn (≤7 ngày)',
            value: '$upcoming',
            color: const Color(0xFFD97706),
            icon: '⏰',
            active: _due == DueFilter.upcoming,
            onTap: () => pick(DueFilter.upcoming),
          ),
        ],
      ),
    );
  }
}

/// "Việc của tôi" (AssigneeDashboard): mọi việc được giao, không giới hạn 30 ngày.
class AssigneeDashboard extends StatelessWidget {
  const AssigneeDashboard({super.key});
  @override
  Widget build(BuildContext context) =>
      const TrackingList(source: TrackingSource.assignee, title: 'Công việc được giao', emptyMessage: 'Bạn chưa có công việc được phân công.');
}

/// "Chưa đọc" (UnreadDashboard): mọi việc có trao đổi chưa đọc. Tự tải lại khi số chưa
/// đọc (long-poll) đổi — đọc xong quay lại là việc rời danh sách.
class UnreadDashboard extends ConsumerWidget {
  const UnreadDashboard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen(liveCountsProvider.select((c) => c.unread), (a, b) {
      if (a != b) ref.invalidate(trackingProvider(TrackingSource.unread));
    });
    return const TrackingList(
      source: TrackingSource.unread,
      title: 'Việc có nội dung chưa đọc',
      emptyMessage: 'Bạn đã đọc hết — không còn nội dung nào chưa xem. 🎉',
    );
  }
}

/// "Việc của phòng" (DeptWorkDashboard, Trưởng/Phó phòng): mọi việc phân cho nhân sự phòng.
class DeptWorkDashboard extends ConsumerWidget {
  const DeptWorkDashboard({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(trackingProvider(TrackingSource.dept)).value?.summary ?? const {};
    return TrackingList(
      source: TrackingSource.dept,
      title: 'Công việc phân công cho phòng',
      emptyMessage: 'Phòng chưa có công việc nào được phân công.',
      header: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Text(
          '${s['taskCount'] ?? 0} việc · ${s['memberCount'] ?? 0} nhân sự · ${s['upcomingCount'] ?? 0} đến hạn trong 7 ngày',
          style: TextStyle(color: Theme.of(context).colorScheme.outline),
        ),
      ),
    );
  }
}
