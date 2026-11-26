import 'package:material_ui/material_ui.dart';

import '../../../core/ui/responsive.dart';

/// Ô thống kê / thẻ KPI trên dashboard. [onTap] → bấm được (lọc / mở chi tiết);
/// [active] tô viền khi đang lọc theo ô này.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    this.icon,
    this.sub,
    this.onTap,
    this.active = false,
    this.danger = false,
  });

  final String label;
  final String value;
  final Color color;
  final String? icon;
  final String? sub;
  final VoidCallback? onTap;
  final bool active;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: danger ? const Color(0xFFFEF2F2) : null,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: active ? color : t.dividerColor, width: active ? 2 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: color, width: 3)),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (icon != null) Text(icon!, style: const TextStyle(fontSize: 18)),
                  const Spacer(),
                  if (onTap != null) Icon(Icons.chevron_right, size: 18, color: t.colorScheme.outline),
                ],
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: danger ? const Color(0xFFDC2626) : null),
                ),
              ),
              Text(label, style: t.textTheme.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (sub != null)
                Text(
                  sub!,
                  style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.outline),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lưới ô thống kê: điện thoại 2 cột, tablet 4 cột (giống lưới 4×N bên web).
class StatGrid extends StatelessWidget {
  const StatGrid({super.key, required this.children, this.padding = const EdgeInsets.fromLTRB(12, 12, 12, 4)});
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final cols = isTablet(context) ? 4 : 2;
    return Padding(
      padding: padding,
      child: LayoutBuilder(
        builder: (context, c) {
          const gap = 8.0;
          final w = (c.maxWidth - gap * (cols - 1)) / cols;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [for (final ch in children) SizedBox(width: w, child: ch)],
          );
        },
      ),
    );
  }
}
