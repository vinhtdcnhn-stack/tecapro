import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/router/app_router.dart';
import 'adm_audit.dart';
import 'adm_backup.dart';
import 'adm_catalog.dart';
import 'adm_data.dart';
import 'adm_feedback.dart';
import 'adm_perf.dart';
import 'adm_perm.dart';
import 'adm_telegram_log.dart';
import 'adm_users.dart';

/// Module Hệ thống `/quantri/:section` (bản app của `QuantriPage`): chip thay sidebar; chỉ
/// hiện mục có quyền xem; mục không hợp lệ / thiếu quyền → mục xem được đầu tiên.
class AdminPage extends ConsumerWidget {
  const AdminPage({super.key, this.section});
  final String? section;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.can('module.system.view')) {
      return const Center(child: Text('Bạn chưa được cấp quyền vào module Hệ thống.'));
    }
    final visible = [
      for (final s in admSections)
        if (s.viewPerm == null || ref.can(s.viewPerm!)) s,
    ];
    final cur = visible.where((s) => s.key == section).firstOrNull ?? visible.first;
    final canManage = cur.managePerm != null && ref.can(cur.managePerm!);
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
                  child: ChoiceChip(
                    avatar: Icon(s.icon, size: 18),
                    label: Text(s.label),
                    selected: s.key == cur.key,
                    onSelected: (_) => context.replace('/quantri/${s.key}'),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: KeyedSubtree(
            key: ValueKey(cur.key),
            child: switch (cur.key) {
              'users' => AdmUsersView(canManage: canManage),
              'departments' => AdmCatalogView(catalog: admDepartments, canManage: canManage),
              'positions' => AdmCatalogView(catalog: admPositions, canManage: canManage),
              'bb-types' => AdmCatalogView(catalog: admBbTypes, canManage: canManage),
              'customers' => AdmPartnerView(partner: admCustomers, canManage: canManage),
              'suppliers' => AdmPartnerView(partner: admSuppliers, canManage: canManage),
              'telegram-log' => const AdmTelegramLogView(),
              'feedback' => const AdmFeedbackView(),
              'backup' => const AdmBackupView(),
              'nhat-ky-thay-doi' => const AdmAuditView(),
              'chan-doan-hieu-nang' => const AdmPerfView(),
              _ => const AdmPermView(),
            },
          ),
        ),
      ],
    );
  }
}
