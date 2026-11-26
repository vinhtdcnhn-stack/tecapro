import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../supply/supply_data.dart' show supplyStatusMeta;
import 'boq_logic.dart';

const _kindColor = {BoqKind.zone: Color(0xFF7C3AED), BoqKind.group: Color(0xFF0F766E)};

/// Hàng tiêu đề bảng giá trên tablet.
class BoqTableHead extends StatelessWidget {
  const BoqTableHead({super.key, required this.showPrice});
  final bool showPrice;
  @override
  Widget build(BuildContext context) {
    final st = Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600);
    Widget c(String t, int f, {bool right = false}) => Expanded(
      flex: f,
      child: Text(t, style: st, textAlign: right ? TextAlign.right : null),
    );
    return Container(
      margin: const EdgeInsets.only(top: 8),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.fromLTRB(16, 10, 56, 10),
      child: Row(
        children: [
          c('Danh mục hàng hóa', 8),
          c('ĐVT', 2),
          c('SL', 2, right: true),
          c('Đơn giá', 3, right: true),
          c('VAT', 1, right: true),
          c('Thành tiền sau VAT', 4, right: true),
          c('Hiệu lực BH', 4, right: true),
        ],
      ),
    );
  }
}

/// Một dòng bảng giá: thẻ (điện thoại) hoặc hàng nhiều cột (tablet), thụt lề theo cấp.
class BoqRowTile extends StatelessWidget {
  const BoqRowTile({
    super.key,
    required this.node,
    required this.currency,
    required this.roll,
    required this.warranty,
    required this.showPrice,
    required this.tablet,
    required this.selecting,
    required this.selected,
    required this.onSelect,
    this.onTap,
    this.onAction,
    this.coverage,
    this.onToggleNoImport,
  });

  final BoqNode node;
  final String currency;
  final ({double before, double after, double unitAfter})? roll;
  final RowWarranty? warranty;
  final bool showPrice, tablet, selecting, selected;
  final ValueChanged<bool> onSelect;
  final VoidCallback? onTap;
  final ValueChanged<String>? onAction;

  /// Độ phủ nhập của dòng (none/partial/full) — null = không theo dõi.
  final String? coverage;
  final VoidCallback? onToggleNoImport;

  Json get r => node.row;
  BoqKind get kind => boqKind(r);

  String get _amount {
    if (kind == BoqKind.group && r['hide_amount'] == true) return '(ẩn)';
    if (!showPrice) return '•••';
    return fmtMoney(roll?.after ?? 0, currency: currency);
  }

  Widget _title(BuildContext context) => Wrap(
    spacing: 6,
    runSpacing: 2,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (kind != BoqKind.leaf)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
          decoration: BoxDecoration(color: _kindColor[kind]!.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
          child: Text(
            kind == BoqKind.zone ? 'PHẦN' : 'Hệ thống',
            style: TextStyle(color: _kindColor[kind], fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
      if (kind == BoqKind.leaf && r['no_import_needed'] == true)
        const Tooltip(
          message: 'Không cần nhập',
          child: Text(
            '∅',
            style: TextStyle(color: Color(0xFF94A3B8), fontWeight: FontWeight.w700),
          ),
        )
      else if (kind == BoqKind.leaf && coverage != null)
        Tooltip(
          message: 'Nhập hàng: ${supplyStatusMeta(coverage).label}',
          child: CircleAvatar(radius: 5, backgroundColor: supplyStatusMeta(coverage).color),
        ),
      Text(
        '${node.no.isEmpty ? '' : '${node.no}. '}${'${r['item_name'] ?? ''}'.isEmpty ? '(chưa đặt tên)' : r['item_name']}',
        style: TextStyle(fontWeight: kind == BoqKind.leaf ? FontWeight.w500 : FontWeight.w700),
      ),
      if (kind == BoqKind.group && r['multiply_qty'] == true)
        Text(
          '✓ ×SL ${fmtQty(r['quantity'])}',
          style: const TextStyle(color: Color(0xFF0F766E), fontSize: 12, fontWeight: FontWeight.w600),
        ),
    ],
  );

  String get _warrantyText {
    final w = warranty;
    if (w == null) return '';
    return w.to.isNotEmpty ? '${fmtDate(w.from)} → ${fmtDate(w.to)}' : w.missingHint;
  }

  Color? _warrantyColor(BuildContext context) {
    final w = warranty;
    if (w == null || w.to.isEmpty) return Theme.of(context).colorScheme.outline;
    final d = daysUntil(w.to) ?? 0;
    if (d < 0) return const Color(0xFFDC2626);
    if (d <= 30) return const Color(0xFFD97706);
    return const Color(0xFF16A34A);
  }

  Widget? _menu() {
    if ((onAction == null && onToggleNoImport == null) || selecting) return null;
    final container = kind != BoqKind.leaf;
    final full = onAction != null;
    return PopupMenuButton<String>(
      onSelected: (v) => v == 'noimport' ? onToggleNoImport?.call() : onAction?.call(v),
      itemBuilder: (_) => [
        if (onToggleNoImport != null)
          CheckedPopupMenuItem(value: 'noimport', checked: r['no_import_needed'] == true, child: const Text('Không cần nhập')),
        if (onToggleNoImport != null && full) const PopupMenuDivider(),
        if (full) ...[
          const PopupMenuItem(value: 'after', child: Text('Chèn dòng cùng cấp phía sau')),
          if (container) const PopupMenuItem(value: 'child-group', child: Text('+ Thêm hệ thống con')),
          if (container) const PopupMenuItem(value: 'child-leaf', child: Text('+ Thêm dòng con')),
          if (kind == BoqKind.group)
            PopupMenuItem(value: 'multiply', child: Text(r['multiply_qty'] == true ? 'Tắt nhân theo SL' : '× Nhân tổng con theo SL hệ thống')),
          if (kind == BoqKind.group) PopupMenuItem(value: 'hide', child: Text(r['hide_amount'] == true ? '👁 Hiện tiền' : '🚫 Ẩn tiền')),
          const PopupMenuDivider(),
          const PopupMenuItem(value: 'up', child: Text('↑ Lên trên')),
          const PopupMenuItem(value: 'down', child: Text('↓ Xuống dưới')),
          const PopupMenuItem(value: 'move', child: Text('Chuyển vào phần / hệ thống…')),
          const PopupMenuDivider(),
          const PopupMenuItem(value: 'delete', child: Text('Xóa')),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final indent = (tablet ? 20.0 : 12.0) * (node.depth > 5 ? 5 : node.depth);
    final bg = switch (kind) {
      BoqKind.zone => const Color(0xFFF5F3FF),
      BoqKind.group => const Color(0xFFF0FDFA),
      BoqKind.leaf => null,
    };
    final lead = selecting ? Checkbox(value: selected, onChanged: (v) => onSelect(v ?? false)) : null;
    final tap = selecting ? () => onSelect(!selected) : onTap;

    if (tablet) {
      final muted = TextStyle(color: Theme.of(context).colorScheme.outline);
      Widget c(String t, int f, {bool right = false, TextStyle? style}) => Expanded(
        flex: f,
        child: Text(t, textAlign: right ? TextAlign.right : null, style: style),
      );
      final leaf = kind == BoqKind.leaf;
      return Material(
        color: bg ?? Colors.transparent,
        child: InkWell(
          onTap: tap,
          child: Container(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
            ),
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
            child: Row(
              children: [
                ?lead,
                Expanded(
                  flex: 8,
                  child: Padding(
                    padding: EdgeInsets.only(left: indent),
                    child: _title(context),
                  ),
                ),
                c('${r['unit'] ?? ''}', 2),
                c(kind == BoqKind.zone ? '' : fmtQty(r['quantity']), 2, right: true),
                c(leaf ? (showPrice ? fmtMoney(r['unit_price'], currency: currency) : '•••') : '', 3, right: true),
                c(leaf ? '${fmtQty(r['vat_rate'])}%' : '', 1, right: true),
                c(_amount, 4, right: true, style: const TextStyle(fontWeight: FontWeight.w600)),
                Expanded(
                  flex: 4,
                  child: Text(
                    _warrantyText,
                    textAlign: TextAlign.right,
                    style: muted.copyWith(color: _warrantyColor(context), fontSize: 12),
                  ),
                ),
                SizedBox(width: 48, child: _menu()),
              ],
            ),
          ),
        ),
      );
    }

    final meta = kind == BoqKind.leaf
        ? [
            'SL: ${fmtQty(r['quantity'])} ${r['unit'] ?? ''}',
            'Đơn giá: ${showPrice ? fmtMoney(r['unit_price'], currency: currency) : '•••'}',
            'VAT ${fmtQty(r['vat_rate'])}%',
            r['item_type'] == 'di_thang' ? 'Đi thẳng' : 'Trong nước',
          ].join(' · ')
        : kind == BoqKind.group && '${r['quantity'] ?? ''}'.isNotEmpty
        ? 'SL: ${fmtQty(r['quantity'])} ${r['unit'] ?? ''}${r['multiply_qty'] == true && showPrice ? ' · 1 bộ: ${fmtMoney(roll?.unitAfter ?? 0, currency: currency)}' : ''}'
        : null;
    return Padding(
      padding: EdgeInsets.only(left: 12 + indent, right: 12, top: 3, bottom: 3),
      child: Card(
        margin: EdgeInsets.zero,
        color: bg,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 0, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ?lead,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _title(context),
                      const SizedBox(height: 2),
                      Text(_amount, style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (meta != null) Text(meta, style: const TextStyle(fontSize: 12)),
                      if (warranty != null) Text('BH: $_warrantyText', style: TextStyle(fontSize: 12, color: _warrantyColor(context))),
                    ],
                  ),
                ),
                _menu() ?? const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
