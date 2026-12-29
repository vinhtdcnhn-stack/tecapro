import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/router/app_router.dart';
import 'dw_board.dart';
import 'dw_capacity.dart';
import 'dw_data.dart';
import 'dw_logs.dart';
import 'dw_stats.dart';

/// Trang module Công việc phòng (bản app của `DeptWorkPage`): Bảng công việc / Nhật ký / Năng lực
/// (quản lý có thêm Thống kê) chọn qua thanh phân đoạn; [taskId] (`?task=`) từ thông báo mở thẳng chi tiết việc.
class DeptWorkPage extends ConsumerWidget {
  const DeptWorkPage({super.key, this.section, this.taskId});
  final String? section;
  final String? taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.can('module.deptwork.view')) {
      return const Center(child: Text('Bạn chưa được cấp quyền vào module Công việc.'));
    }
    final manage = canManageDeptWork(ref.watch(authControllerProvider).user);
    final sections = {
      for (final e in dwSections.entries)
        if (manage || !dwManageSections.contains(e.key)) e.key: e.value,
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
              onSelectionChanged: (v) => context.go('$dwBase/${v.first}'),
            ),
          ),
        ),
        Expanded(
          child: switch (sec) {
            'logs' => const WorkLogView(),
            'capacity' => const CapacityView(),
            'stats' => const DeptStatsView(),
            _ => DeptTaskBoard(initialTaskId: taskId),
          },
        ),
      ],
    );
  }
}
