import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'acc_data.dart';
import 'acc_debt_views.dart';
import 'acc_invoice_view.dart';
import 'acc_summary_views.dart';
import 'acc_warranty_view.dart';

/// Màn báo cáo kế toán `/ke-toan/:report` (bên web là các tab của bảng Kế toán ở trang
/// chủ). Chuyển báo cáo qua thanh chip; quyền do server kiểm (403 → AsyncView báo lỗi).
class AccountingReportPage extends StatelessWidget {
  const AccountingReportPage({super.key, required this.report});
  final String report;

  @override
  Widget build(BuildContext context) {
    final keys = [for (final (k, _, _) in accReports) k];
    final cur = keys.contains(report) ? report : 'invoice';
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            children: [
              for (final (k, label, icon) in accReports)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    avatar: Icon(icon, size: 18),
                    label: Text(label),
                    selected: k == cur,
                    onSelected: (_) => context.replace('/ke-toan/$k'),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (cur) {
            'overdue' => const AccOverdueView(),
            'receivables' => const AccReceivablesView(),
            'payables' => const AccPayablesView(),
            'progress' => const AccProgressView(),
            'debt' => const AccDebtSummaryView(),
            'warranty' => const AccWarrantyView(),
            _ => const AccInvoiceView(),
          },
        ),
      ],
    );
  }
}
