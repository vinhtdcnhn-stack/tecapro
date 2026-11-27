import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import 'ap_admin_forms.dart';
import 'ap_data.dart';
import 'ap_detail.dart';
import 'ap_list.dart';

/// Trang module Đề xuất / Phê duyệt (bản app của `ApprovalPage`): thanh chọn mục (giống sidebar
/// web), mục quản trị chỉ hiện khi có `approvals.forms.manage`. [reqId] (`?req=`, từ thông báo)
/// mở thẳng chi tiết đơn.
class ApprovalPage extends ConsumerStatefulWidget {
  const ApprovalPage({super.key, this.section, this.reqId});
  final String? section;
  final String? reqId;

  @override
  ConsumerState<ApprovalPage> createState() => _ApprovalPageState();
}

class _ApprovalPageState extends ConsumerState<ApprovalPage> {
  String? _openedReq;

  void _maybeOpen() {
    final id = widget.reqId;
    if (id == null || id.isEmpty || id == _openedReq) return;
    _openedReq = id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) openApprovalRequest(context, id);
    });
  }

  @override
  Widget build(BuildContext context) {
    final manage = canManageApprovals(ref.watch(authControllerProvider).user);
    final visible = [
      for (final e in apSections.entries)
        if (!e.value.admin || manage) e.key,
    ];
    final sec = visible.contains(widget.section) ? widget.section! : 'my';
    _maybeOpen();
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
                  child: ChoiceChip(label: Text(apSections[s]!.label), selected: s == sec, onSelected: (_) => context.go('$apBase/$s')),
                ),
            ],
          ),
        ),
        Expanded(child: sec == 'forms' ? const ApFormList() : ApRequestList(section: sec)),
      ],
    );
  }
}
