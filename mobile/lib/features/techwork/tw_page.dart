import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/router/app_router.dart';
import 'tw_board.dart';
import 'tw_capacity.dart';
import 'tw_data.dart';
import 'tw_logs.dart';
import 'tw_stats.dart';

/// Trang module Công việc phòng (bản app của `TechWorkPage`): Bảng công việc / Nhật ký / Năng lực
/// (quản lý có thêm Thống kê) chọn qua thanh phân đoạn; [taskId] (`?task=`) từ thông báo mở thẳng chi tiết việc.
class TechWorkPage extends ConsumerWidget {
  const TechWorkPage({super.key, this.section, this.taskId});
  final String? section;
  final String? taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.can('module.techwork.view')) {
      return const Center(child: Text('Bạn chưa được cấp quyền vào module Công việc.'));
    }
    final manage = canManageTechWork(ref.watch(authControllerProvider).user);
    final sections = {
      for (final e in twSections.entries)
        if (manage || !twManageSections.contains(e.key)) e.key: e.value,
    };
    final sec = sections.containsKey(section) ? section! : 'board';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                for (final e in sections.entries)
                  ButtonSegment(
                    value: e.key,
                    label: Text(e.value, maxLines: 2, textAlign: TextAlign.center),
                  ),
              ],
              selected: {sec},
              onSelectionChanged: (v) => context.go('$twBase/${v.first}'),
            ),
          ),
        ),
        Expanded(
          child: switch (sec) {
            'logs' => const WorkLogView(),
            'capacity' => const CapacityView(),
            'stats' => const TechStatsView(),
            _ => TechTaskBoard(initialTaskId: taskId),
          },
        ),
      ],
    );
  }
}
