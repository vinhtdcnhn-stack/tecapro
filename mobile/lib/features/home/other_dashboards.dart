import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../../core/data/common_providers.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import 'widgets/stat_card.dart';

typedef _Json = Map<String, dynamic>;

List<_Json> _list(Object? v) => [for (final e in (v as List? ?? const [])) Map<String, dynamic>.from(e as Map)];

/// Danh sách gói thầu: `all` = mọi gói, `my` = gói mình phụ trách (dùng chung GĐ5).
final tendersProvider = FutureProvider.family<List<_Json>, String>((ref, mode) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<List<dynamic>>(mode == 'my' ? '/tender/my' : '/tender', conditional: true));
});

/// Màu badge trạng thái gói thầu (khớp tenderUtils.js): (nền, chữ).
(Color, Color) tenderStatusColor(String s) => switch (s) {
  'Đã phân công' => (const Color(0xFFE0F2FE), const Color(0xFF0369A1)),
  'Lập checklist' => (const Color(0xFFEDE9FE), const Color(0xFF6D28D9)),
  'Đang thực hiện' => (const Color(0xFFFEF9C3), const Color(0xFFA16207)),
  'Chờ review' => (const Color(0xFFFFEDD5), const Color(0xFFC2410C)),
  'Đạt' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  'Chưa đạt' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  'Sẵn sàng in/ký' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  'Có kết quả' => (const Color(0xFFF3E8FF), const Color(0xFF7E22CE)),
  _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
};

/// "Kế hoạch đấu thầu" (TenderDashboard): 4 ô trạng thái + gói sắp đến hạn nộp + việc của tôi.
class TenderDashboard extends ConsumerWidget {
  const TenderDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(tendersProvider('all'));
    final mine = ref.watch(tendersProvider('my')).value ?? const [];
    return AsyncView(
      value: all,
      onRetry: () => ref.invalidate(tendersProvider('all')),
      data: (rows) {
        List<_Json> by(bool Function(String) f) => rows.where((t) => f('${t['workflow_status']}')).toList();
        final due = rows.where((t) {
          final d = daysUntil(t['submit_date']);
          return d != null && d >= 0 && d <= 7 && (t['result'] == null || '${t['result']}'.isEmpty);
        }).toList()..sort((a, b) => '${a['submit_date']}'.compareTo('${b['submit_date']}'));
        final tablet = MediaQuery.sizeOf(context).shortestSide >= 600;

        Widget tile(_Json t, {bool showStatus = false}) {
          final (bg, fg) = tenderStatusColor('${t['workflow_status']}');
          final d = daysUntil(t['submit_date']);
          final link = '/cong-viec/dau-thau/goi/${t['id']}';
          return CopyMenu(
            title: '${t['package_name']}',
            text: () => '📌 Gói thầu ${t['package_name']} — ${t['workflow_status'] ?? ''}, Ngày nộp: ${fmtDate(t['submit_date'])}',
            link: link,
            child: ListTile(
              title: Text('${t['package_name'] ?? '—'}'),
              subtitle: Text(showStatus ? '${fmtMoney(toNum(t['estimate']))} đ' : '${fmtDate(t['submit_date'])} · còn $d ngày'),
              trailing: showStatus
                  ? Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
                      child: Text('${t['workflow_status'] ?? ''}', style: TextStyle(color: fg, fontSize: 12)),
                    )
                  : const Icon(Icons.chevron_right),
              onTap: () => context.push(link),
            ),
          );
        }

        Widget section(String title, List<_Json> list, String empty, {bool status = false}) => Card(
          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(title, style: Theme.of(context).textTheme.titleSmall),
              ),
              if (list.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(empty)),
              for (final t in list) tile(t, showStatus: status),
            ],
          ),
        );

        final a = section('⚠ Sắp đến hạn nộp (7 ngày)', due, 'Không có gói nào sắp đến hạn.');
        final b = section('Việc của tôi', mine, 'Bạn chưa phụ trách gói nào.', status: true);
        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(tendersProvider('my'));
            ref.invalidate(tendersProvider('all'));
            await ref.read(tendersProvider('all').future).then((_) {}, onError: (_) {});
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              StatGrid(
                children: [
                  StatCard(
                    label: 'Đang thực hiện',
                    value: '${by((s) => s == 'Lập checklist' || s == 'Đang thực hiện').length}',
                    color: const Color(0xFFA16207),
                  ),
                  StatCard(label: 'Chờ review', value: '${by((s) => s == 'Chờ review').length}', color: const Color(0xFFC2410C)),
                  StatCard(label: 'Chờ sửa', value: '${by((s) => s == 'Chưa đạt').length}', color: const Color(0xFFB91C1C)),
                  StatCard(label: 'Sẵn sàng in/ký', value: '${by((s) => s == 'Sẵn sàng in/ký').length}', color: const Color(0xFF1D4ED8)),
                ],
              ),
              if (tablet)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: a),
                    Expanded(child: b),
                  ],
                )
              else ...[
                a,
                b,
              ],
            ],
          ),
        );
      },
    );
  }
}

final cashflowSummaryProvider = FutureProvider<_Json>((ref) {
  ref.watch(userIdProvider);
  return ref.watch(apiProvider).get<_Json>('/reports/cashflow-summary', conditional: true);
});

/// Báo cáo kế toán (tab của bảng Kế toán bên web). Màn chi tiết làm ở GĐ6.
const accountingReports = <(String, String, IconData)>[
  ('invoice', 'Xuất hóa đơn', Icons.receipt_long),
  ('overdue', 'Nợ quá hạn', Icons.warning_amber),
  ('receivables', 'Công nợ phải thu', Icons.call_received),
  ('payables', 'Công nợ phải trả', Icons.call_made),
  ('progress', 'Tiến độ thu', Icons.timeline),
  ('debt', 'Tổng hợp theo KH/HĐ', Icons.groups_outlined),
  ('warranty', 'Tình trạng bảo hành', Icons.verified_user_outlined),
];

/// "Kế toán" (AccountingDashboard): tổng quan dòng tiền + lối vào từng báo cáo.
/// 403 → nói rõ là thiếu quyền (không phải mất dữ liệu) như web.
class AccountingDashboard extends ConsumerWidget {
  const AccountingDashboard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(cashflowSummaryProvider);
    final err = v.error;
    if (err is ApiException && err.isForbidden) return const _NoAccountingPermission();
    String vnd(Object? n) => n == null ? '—' : '${fmtMoney(toNum(n))} đ';
    return RefreshIndicator(
      onRefresh: () => ref.refresh(cashflowSummaryProvider.future),
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          if (v.hasValue)
            Builder(
              builder: (context) {
                final s = v.requireValue;
                return StatGrid(
                  children: [
                    StatCard(
                      label: 'Doanh thu xuất hóa đơn ${s['year'] ?? ''}',
                      value: vnd(s['revenue_ytd']),
                      color: Theme.of(context).colorScheme.primary,
                      sub: 'Lũy kế từ đầu năm',
                    ),
                    StatCard(
                      label: 'Dự kiến THU trong tháng',
                      value: vnd(s['expected_receipt_month']),
                      color: const Color(0xFF2563EB),
                      sub: 'Phải thu tới hạn chưa thu',
                    ),
                    StatCard(
                      label: 'Dự kiến CHI trong tháng',
                      value: vnd(s['expected_payment_month']),
                      color: const Color(0xFFD97706),
                      sub: 'Phải trả NCC tới hạn chưa trả',
                    ),
                    StatCard(
                      label: 'Nợ quá hạn',
                      value: vnd(s['overdue_total_vnd']),
                      color: const Color(0xFFDC2626),
                      sub: '${s['overdue_count'] ?? 0} khoản đang quá hạn',
                      danger: true,
                      onTap: () => context.push('/ke-toan/overdue'),
                    ),
                  ],
                );
              },
            )
          else if (v.hasError)
            ErrorView(error: err!, onRetry: () => ref.invalidate(cashflowSummaryProvider))
          else
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('Báo cáo', style: TextStyle(fontWeight: FontWeight.w600)),
          ),
          for (final (key, label, icon) in accountingReports)
            ListTile(leading: Icon(icon), title: Text(label), trailing: const Icon(Icons.chevron_right), onTap: () => context.push('/ke-toan/$key')),
        ],
      ),
    );
  }
}

class _NoAccountingPermission extends StatelessWidget {
  const _NoAccountingPermission();
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(24),
    children: const [
      Icon(Icons.lock_outline, size: 48),
      SizedBox(height: 12),
      Text(
        'Bạn chưa có quyền xem báo cáo tài chính',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
      ),
      SizedBox(height: 12),
      Text(
        'Bảng điều khiển Kế toán mở được, nhưng số liệu tài chính bị chặn nên mọi báo cáo đều trống. '
        'Đây là hạn chế quyền, không phải mất dữ liệu.\n\n'
        'Nhờ quản trị hệ thống vào Hệ thống → Phân quyền và cấp quyền "Bảng điều khiển → Kế toán" '
        'cho chức danh hoặc phòng ban của bạn, rồi đăng nhập lại.',
        textAlign: TextAlign.center,
      ),
    ],
  );
}
