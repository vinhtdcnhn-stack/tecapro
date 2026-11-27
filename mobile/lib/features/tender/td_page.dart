import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/router/app_router.dart';
import 'td_data.dart';
import 'td_list.dart';
import 'td_reports.dart';
import 'td_template.dart';

/// Trang module Kế hoạch đấu thầu (bản app của `TenderPage`): Danh sách gói / Việc của tôi /
/// Mẫu checklist (chỉ Trưởng ban) / Báo cáo — chọn qua thanh chip (thay sidebar web).
class TenderPage extends ConsumerWidget {
  const TenderPage({super.key, this.section});
  final String? section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.can('module.tender.view')) {
      return const Center(child: Text('Bạn chưa được cấp quyền vào module Kế hoạch đấu thầu.'));
    }
    final head = isTenderHead(ref.watch(authControllerProvider).user, ref.watch(tenderMembersProvider).value ?? const []);
    final visible = [
      for (final k in tdSections.keys)
        if (k != 'template' || head) k,
    ];
    final sec = visible.contains(section) ? section! : 'list';
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            children: [
              for (final s in visible)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(label: Text(tdSections[s]!), selected: s == sec, onSelected: (_) => context.go('$tdBase/$s')),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (sec) {
            'my' => const TenderList(key: ValueKey('td-my'), mode: 'my'),
            'template' => TenderTemplateView(canEdit: head),
            'reports' => const TenderReportsView(),
            _ => const TenderList(key: ValueKey('td-all'), mode: 'all'),
          },
        ),
      ],
    );
  }
}
