import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../../../core/ui/responsive.dart';
import '../contract_data.dart';
import 'completion.dart';

/// Tab "Thông tin hợp đồng" — thông tin chung + nhân sự; nút sửa (PM/admin, HĐ chưa khóa) và
/// chốt Hoàn thành. Giá trị trước/sau VAT che "•••" khi thiếu `co.info.amounts`.
class ContractInfoTab extends ConsumerWidget {
  const ContractInfoTab({super.key, required this.scope});
  final ContractScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = scope.contract;
    final amounts = scope.canSection('co.info.amounts');
    final cur = scope.currency;
    String money(Object? v) => amounts ? (v == null ? '—' : fmtMoney(v, currency: cur)) : '•••';

    final info = <(String, String)>[
      ('Số hợp đồng', scope.contractNo),
      ('Ngày ký', fmtDate(c['contract_date'])),
      ('Tên dự án', '${c['project_name'] ?? ''}'),
      ('Chủ đầu tư', '${c['customer_name'] ?? ''}'),
      ('Tên gói thầu', '${c['tender_name'] ?? ''}'),
      ('Trước VAT', money(c['amount_before_vat'])),
      ('Sau VAT', money(c['amount_after_vat'])),
      ('Đơn vị tiền tệ', cur),
      ('Tỷ giá', c['exchange_rate'] == null ? '—' : fmtQty(c['exchange_rate'])),
      ('Phân loại', 'Hợp đồng bán'),
      ('Liên danh', c['is_joint_venture'] == true ? 'Có – Hợp đồng liên danh' : 'Không'),
    ];
    final staff = <(String, String)>[
      ('Nhân viên kinh doanh', 'sale_members'),
      ('PM chính', 'pm_members'),
      ('Presale', 'presale_members'),
      ('Kỹ thuật triển khai', 'technical_members'),
      ('Xuất nhập khẩu', 'import_export_members'),
      ('Kế toán', 'accounting_members'),
      ('Người theo dõi', 'follower_members'),
    ];

    final actions = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (scope.canEdit)
          FilledButton.tonalIcon(
            icon: const Icon(Icons.edit_outlined),
            label: const Text('Cập nhật thông tin'),
            onPressed: () => context.push('/qlda/${scope.id}/sua'),
          ),
        if (scope.canToggleCompletion && !scope.frozen)
          OutlinedButton.icon(
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Chuyển sang Hoàn thành'),
            onPressed: () => toggleCompletion(context, ref, scope, 'Completed'),
          ),
      ],
    );

    final infoCard = _Section(
      title: 'Thông tin hợp đồng',
      children: [
        for (final (l, v) in info) _Field(l, v.isEmpty ? '—' : v, highlight: l == 'Liên danh' && c['is_joint_venture'] == true),
        _FieldWidget('Trạng thái', StatusBadge(c['status'])),
        _Field('Điều khoản', '${c['terms'] ?? ''}'.isEmpty ? 'Chưa có điều khoản' : '${c['terms']}'),
      ],
    );
    final staffCard = _Section(
      title: 'Thông tin nhân sự',
      children: [
        for (final (l, k) in staff)
          _FieldWidget(
            l,
            (c[k] as List? ?? const []).isEmpty
                ? const Text('—')
                : Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final m in c[k] as List)
                        Chip(label: Text('$m'), visualDensity: VisualDensity.compact, materialTapTargetSize: MaterialTapTargetSize.shrinkWrap),
                    ],
                  ),
          ),
      ],
    );

    return RefreshIndicator(
      onRefresh: () async => invalidateContract(ref, scope.id),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 32),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          actions,
          const SizedBox(height: 8),
          if (isTablet(context))
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: infoCard),
                const SizedBox(width: 12),
                Expanded(flex: 2, child: staffCard),
              ],
            )
          else ...[
            infoCard,
            const SizedBox(height: 12),
            staffCard,
          ],
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}

class _FieldWidget extends StatelessWidget {
  const _FieldWidget(this.label, this.child);
  final String label;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 12)),
        const SizedBox(height: 2),
        child,
      ],
    ),
  );
}

class _Field extends StatelessWidget {
  const _Field(this.label, this.value, {this.highlight = false});
  final String label, value;
  final bool highlight;
  @override
  Widget build(BuildContext context) => _FieldWidget(
    label,
    SelectableText(
      value,
      style: highlight ? const TextStyle(color: Color(0xFFC2410C), fontWeight: FontWeight.w600) : null,
    ),
  );
}
