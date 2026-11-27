import 'package:material_ui/material_ui.dart';

import 'responsive.dart';

/// Một cột của [AdaptiveTable].
class TableCol<T> {
  const TableCol(this.label, this.cell, {this.numeric = false, this.flex = 1, this.inCard = true, this.cardIf});
  final String label;
  final Widget Function(T row) cell;
  final bool numeric;
  final int flex;

  /// false → chỉ hiện ở bảng tablet, ẩn khỏi thẻ điện thoại (cột phụ).
  final bool inCard;

  /// Chỉ hiện dòng này trong THẺ khi trả true (vd ẩn dòng trống) — bảng tablet luôn hiện cột.
  final bool Function(T row)? cardIf;
}

/// Danh sách bản ghi dùng chung: **tablet = bảng** nhiều cột, **điện thoại = thẻ** (mẫu
/// "thẻ + sheet" của web — chạm thẻ mở sheet sửa/xem một bản ghi qua [onTap]).
///
/// Thẻ: [title] in đậm, [subtitle] dòng phụ, rồi các cột `inCard` dạng "nhãn: giá trị".
/// [wrap] bọc từng dòng (dùng cho `CopyMenu` ấn giữ). [rowColor] tô nền (vd chưa đọc = hổ phách).
class AdaptiveTable<T> extends StatelessWidget {
  const AdaptiveTable({
    super.key,
    required this.rows,
    required this.columns,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.wrap,
    this.rowColor,
    this.onRefresh,
    this.header,
    this.footer,
    this.titleLabel,
    this.titleFlex = 3,
    this.trailingLabel = '',
  });

  final List<T> rows;
  final List<TableCol<T>> columns;
  final String Function(T row) title;
  final String? Function(T row)? subtitle;
  final Widget? Function(T row)? trailing;
  final void Function(T row)? onTap;
  final Widget Function(T row, Widget child)? wrap;
  final Color? Function(T row)? rowColor;
  final Future<void> Function()? onRefresh;

  /// Nội dung đặt trên danh sách (ô tìm kiếm, bộ lọc, thẻ tổng…), cuộn cùng danh sách.
  final Widget? header;

  /// Nội dung đặt dưới cùng danh sách (vd nút "Tải thêm").
  final Widget? footer;

  /// Đặt nhãn → bảng tablet có thêm cột đầu [title] + [subtitle] và cột cuối [trailing]
  /// (nhãn [trailingLabel]). Bỏ trống khi màn đã tự khai cột tiêu đề trong [columns].
  final String? titleLabel;
  final int titleFlex;
  final String trailingLabel;

  List<TableCol<T>> get _tableCols {
    final lbl = titleLabel;
    if (lbl == null) return columns;
    return [
      TableCol<T>(lbl, (r) {
        final sub = subtitle?.call(r);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title(r), style: const TextStyle(fontWeight: FontWeight.w600)),
            if (sub != null && sub.isNotEmpty) Text(sub, style: const TextStyle(fontSize: 12.5, color: Colors.grey)),
          ],
        );
      }, flex: titleFlex),
      ...columns,
      if (trailing != null) TableCol<T>(trailingLabel, (r) => trailing!(r) ?? const SizedBox.shrink()),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final tablet = isTablet(context);
    // Danh sách rỗng: không vẽ hàng tiêu đề bảng trơ trọi dưới thông báo trống.
    final headRow = tablet && rows.isNotEmpty;
    final count = rows.length + (header == null ? 0 : 1) + (headRow ? 1 : 0) + (footer == null ? 0 : 1);
    Widget list = ListView.builder(
      padding: const EdgeInsets.only(bottom: 88),
      physics: const AlwaysScrollableScrollPhysics(),
      itemCount: count,
      itemBuilder: (context, i) {
        if (header != null) {
          if (i == 0) return header!;
          i--;
        }
        if (headRow) {
          if (i == 0) return _headerRow(context);
          i--;
        }
        if (i == rows.length) return footer!;
        final r = rows[i];
        final child = tablet ? _tableRow(context, r) : _card(context, r);
        return wrap == null ? child : wrap!(r, child);
      },
    );
    if (onRefresh != null) list = RefreshIndicator(onRefresh: onRefresh!, child: list);
    return list;
  }

  /// Khoảng cách giữa các ô — tránh cột số (căn phải) dính chữ vào cột kế bên.
  static const _cellPad = EdgeInsets.symmetric(horizontal: 6);

  Widget _headerRow(BuildContext context) {
    final style = Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600);
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      child: Row(
        children: [
          for (final c in _tableCols)
            Expanded(
              flex: c.flex,
              child: Padding(
                padding: _cellPad,
                child: Text(c.label, style: style, textAlign: c.numeric ? TextAlign.right : TextAlign.left),
              ),
            ),
        ],
      ),
    );
  }

  Widget _tableRow(BuildContext context, T r) => Material(
    color: rowColor?.call(r) ?? Colors.transparent,
    child: InkWell(
      onTap: onTap == null ? null : () => onTap!(r),
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Row(
          children: [
            for (final c in _tableCols)
              Expanded(
                flex: c.flex,
                child: Padding(
                  padding: _cellPad,
                  child: Align(alignment: c.numeric ? Alignment.centerRight : Alignment.centerLeft, child: c.cell(r)),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _card(BuildContext context, T r) {
    final sub = subtitle?.call(r);
    final muted = Theme.of(context).colorScheme.outline;
    return Card(
      color: rowColor?.call(r),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap == null ? null : () => onTap!(r),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(title(r), style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  ?trailing?.call(r),
                ],
              ),
              if (sub != null && sub.isNotEmpty) Text(sub, style: TextStyle(color: muted, fontSize: 13)),
              for (final c in columns.where((c) => c.inCard && (c.cardIf?.call(r) ?? true)))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 110,
                        child: Text(c.label, style: TextStyle(color: muted, fontSize: 13)),
                      ),
                      Expanded(
                        child: DefaultTextStyle.merge(style: const TextStyle(fontSize: 13), child: c.cell(r)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Mở sheet sửa/xem một bản ghi (nửa dưới màn hình ở điện thoại, hộp thoại giữa ở tablet).
Future<R?> showRecordSheet<R>(BuildContext context, {required String title, required Widget Function(BuildContext) builder}) {
  if (isTablet(context)) {
    return showDialog<R>(
      context: context,
      builder: (ctx) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640, maxHeight: 720),
          child: _SheetBody(title: title, child: builder(ctx)),
        ),
      ),
    );
  }
  return showModalBottomSheet<R>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: _SheetBody(title: title, child: builder(ctx)),
    ),
  );
}

class _SheetBody extends StatelessWidget {
  const _SheetBody({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
        child: Row(
          children: [
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleMedium)),
            IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(context)),
          ],
        ),
      ),
      Flexible(
        child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 20), child: child),
      ),
    ],
  );
}
