import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import 'dw_board.dart';
import 'dw_capacity.dart';
import 'dw_data.dart';
import 'dw_logs.dart';

/// Trang module Công việc phòng (bản app của `DeptWorkPage`): 3 mục Bảng công việc / Nhật ký /
/// Năng lực chọn qua thanh phân đoạn; [taskId] (`?task=`) từ thông báo mở thẳng chi tiết việc.
class DeptWorkPage extends ConsumerWidget {
  const DeptWorkPage({super.key, this.section, this.taskId});
  final String? section;
  final String? taskId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.can('module.deptwork.view')) {
      return const Center(child: Text('Bạn chưa được cấp quyền vào module Công việc.'));
    }
    final sec = dwSections.containsKey(section) ? section! : 'board';
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: SizedBox(
            width: double.infinity,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [for (final e in dwSections.entries) ButtonSegment(value: e.key, label: Text(e.value))],
              selected: {sec},
              onSelectionChanged: (v) => context.go('$dwBase/${v.first}'),
            ),
          ),
        ),
        Expanded(
          child: switch (sec) {
            'logs' => const WorkLogView(),
            'capacity' => const CapacityView(),
            _ => DeptTaskBoard(initialTaskId: taskId),
          },
        ),
      ],
    );
  }
}
