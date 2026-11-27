import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'acc_data.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../../core/ui/date_input.dart';

/// Hàng công cụ phía trên báo cáo (lọc / tìm / tổng), xuống dòng khi hẹp.
class AccToolbar extends StatelessWidget {
  const AccToolbar({super.key, required this.children, this.total});
  final List<Widget> children;
  final String? total;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: children),
        if (total != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(total!, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
      ],
    ),
  );
}

/// Ô tìm kiếm của báo cáo (lọc tại máy, bỏ dấu).
class AccSearchField extends StatelessWidget {
  const AccSearchField({super.key, required this.onChanged, this.hint = 'Tìm theo số HĐ, khách hàng...'});
  final ValueChanged<String> onChanged;
  final String hint;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 280,
    child: TextField(
      decoration: InputDecoration(labelText: hint, isDense: true, prefixIcon: const Icon(Icons.search)),
      onChanged: onChanged,
    ),
  );
}

/// "Theo tiến độ thực" / "Theo kế hoạch gốc".
class AccBasisToggle extends StatelessWidget {
  const AccBasisToggle({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<String>(
    showSelectedIcon: false,
    segments: const [
      ButtonSegment(value: 'actual', label: Text('Theo tiến độ thực')),
      ButtonSegment(value: 'plan', label: Text('Theo kế hoạch gốc')),
    ],
    selected: {value},
    onSelectionChanged: (s) => onChanged(s.first),
  );
}

/// "Kỳ báo cáo đến ngày" (phải thu / phải trả): chặn ngày tương lai; ngày < hôm nay → nhãn
/// "đang xem lại quá khứ" (số liệu cắt theo ngày đó, giá trị dùng dữ liệu hiện tại).
class AccPeriodField extends StatefulWidget {
  const AccPeriodField({super.key, required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<AccPeriodField> createState() => _AccPeriodFieldState();
}

class _AccPeriodFieldState extends State<AccPeriodField> {
  String? _warn;

  @override
  Widget build(BuildContext context) {
    final today = todayIso();
    final past = widget.value.compareTo(today) < 0;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 200,
          child: DateInput(
            key: ValueKey(widget.value),
            label: 'Kỳ báo cáo đến ngày',
            value: widget.value,
            onChanged: (v) {
              if (v == null || v.isEmpty) return;
              if (v.compareTo(today) > 0) return setState(() => _warn = 'Không thể chọn ngày sau hôm nay.');
              setState(() => _warn = null);
              widget.onChanged(v);
            },
          ),
        ),
        if (_warn != null) Text('⚠ $_warn', style: const TextStyle(color: Color(0xFFDC2626))),
        if (past)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
            child: Text('🕘 Đang xem lại quá khứ — số liệu tại ngày ${fmtDate(widget.value)}', style: const TextStyle(color: Color(0xFF92400E))),
          ),
      ],
    );
  }
}

/// Bảng báo cáo: tablet = bảng, điện thoại = thẻ; chạm mở đúng tab HĐ ([link]), ấn giữ
/// "Sao chép thông tin". Rỗng → [header] + thông báo [empty].
Widget accTable(
  BuildContext context, {
  required List<Json> rows,
  required List<TableCol<Json>> cols,
  required String Function(Json) title,
  String? Function(Json)? subtitle,
  Widget? Function(Json)? trailing,
  String? titleLabel,
  String trailingLabel = '',
  Widget? header,
  String? Function(Json)? link,
  required String Function(Json) copy,
  required String empty,
  Future<void> Function()? onRefresh,
}) {
  // Luôn dùng AdaptiveTable (kể cả rỗng) để ô tìm kiếm trong [header] không bị dựng lại
  // (mất chữ đang gõ) khi kết quả lọc về 0.
  return AdaptiveTable<Json>(
    rows: rows,
    columns: cols,
    title: title,
    subtitle: subtitle,
    trailing: trailing,
    titleLabel: titleLabel,
    trailingLabel: trailingLabel,
    header: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ?header,
        if (rows.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: EmptyView(message: empty),
          ),
      ],
    ),
    onRefresh: onRefresh,
    onTap: link == null
        ? null
        : (r) {
            final l = link(r);
            if (l != null) context.push(l);
          },
    wrap: (r, child) => CopyMenu(title: title(r), text: () => copy(r), link: link?.call(r), child: child),
  );
}

/// Bố cục báo cáo: thanh công cụ cố định ở trên + nội dung (AsyncView) bên dưới — đổi bộ lọc
/// không dựng lại thanh công cụ.
class AccReportFrame extends StatelessWidget {
  const AccReportFrame({super.key, required this.toolbar, required this.body});
  final Widget toolbar;
  final Widget body;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      toolbar,
      Expanded(child: body),
    ],
  );
}

/// Ô một dòng (ngày / số tiền): không xuống dòng giữa số, thu nhỏ chữ khi cột hẹp.
Widget accCell(String s, {TextStyle? style}) => FittedBox(
  fit: BoxFit.scaleDown,
  alignment: Alignment.centerLeft,
  child: Text(s, style: style, maxLines: 1, softWrap: false),
);
