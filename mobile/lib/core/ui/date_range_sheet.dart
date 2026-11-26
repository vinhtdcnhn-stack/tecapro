import 'package:material_ui/material_ui.dart';

import '../format/formatters.dart';
import 'date_input.dart';

/// Khoảng ngày `yyyy-mm-dd` ('' = không giới hạn đầu đó). Dùng cho lọc ngày ký HĐ (dashboard
/// điều hành, danh sách HĐ bán…).
class DateRange {
  const DateRange(this.from, this.to);
  final String from, to;

  bool get isEmpty => from.isEmpty && to.isEmpty;

  /// Chuỗi ngày [iso] (cột DATE) có nằm trong khoảng không. Rỗng + khoảng có giới hạn → false.
  bool contains(Object? iso) {
    if (isEmpty) return true;
    final s = '${iso ?? ''}';
    if (s.length < 10) return false;
    final d = s.substring(0, 10);
    return (from.isEmpty || d.compareTo(from) >= 0) && (to.isEmpty || d.compareTo(to) <= 0);
  }

  String get label {
    if (from.isNotEmpty && to.isNotEmpty) return '${fmtDate(from)} – ${fmtDate(to)}';
    if (from.isNotEmpty) return 'Từ ${fmtDate(from)}';
    if (to.isNotEmpty) return 'Đến ${fmtDate(to)}';
    return 'Toàn bộ thời gian';
  }

  Map<String, String> toJson() => {'from': from, 'to': to};

  static final _iso = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// Đọc từ JSON đã lưu; sai định dạng / ngược chiều → null.
  static DateRange? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final f = _iso.hasMatch('${raw['from']}') ? '${raw['from']}' : '';
    final t = _iso.hasMatch('${raw['to']}') ? '${raw['to']}' : '';
    if (f.isNotEmpty && t.isNotEmpty && f.compareTo(t) > 0) return null;
    return DateRange(f, t);
  }

  @override
  bool operator ==(Object other) => other is DateRange && other.from == from && other.to == to;
  @override
  int get hashCode => Object.hash(from, to);
}

/// Sheet chọn khoảng ngày: 2 ô ngày + chọn nhanh + nút về mặc định. Mỗi thay đổi gọi [onPick].
Future<void> showDateRangeSheet(
  BuildContext context, {
  required String title,
  required DateRange initial,
  required ValueChanged<DateRange> onPick,
  required DateRange defaultRange,
  required String defaultLabel,
}) {
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
      child: _RangeSheet(title: title, initial: initial, onPick: onPick, defaultRange: defaultRange, defaultLabel: defaultLabel),
    ),
  );
}

class _RangeSheet extends StatefulWidget {
  const _RangeSheet({required this.title, required this.initial, required this.onPick, required this.defaultRange, required this.defaultLabel});
  final String title;
  final DateRange initial;
  final ValueChanged<DateRange> onPick;
  final DateRange defaultRange;
  final String defaultLabel;
  @override
  State<_RangeSheet> createState() => _RangeSheetState();
}

class _RangeSheetState extends State<_RangeSheet> {
  late DateRange r = widget.initial;

  void _set(DateRange v) {
    setState(() => r = v);
    widget.onPick(v);
  }

  String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final y = now.year, q = (now.month - 1) ~/ 3;
    final presets = <(String, DateRange)>[
      ('Tháng này', DateRange(_iso(DateTime(y, now.month, 1)), _iso(DateTime(y, now.month + 1, 0)))),
      ('Quý này', DateRange(_iso(DateTime(y, q * 3 + 1, 1)), _iso(DateTime(y, q * 3 + 4, 0)))),
      ('Từ đầu năm', DateRange('$y-01-01', _iso(now))),
      ('Năm $y', DateRange('$y-01-01', '$y-12-31')),
      ('Năm ${y - 1}', DateRange('${y - 1}-01-01', '${y - 1}-12-31')),
      ('Toàn bộ', const DateRange('', '')),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 12),
        DateInput(
          label: 'Từ ngày',
          value: r.from.isEmpty ? null : r.from,
          onChanged: (v) {
            final f = v ?? '';
            _set(DateRange(f, r.to.isNotEmpty && f.isNotEmpty && f.compareTo(r.to) > 0 ? f : r.to));
          },
        ),
        const SizedBox(height: 8),
        DateInput(
          label: 'Đến ngày',
          value: r.to.isEmpty ? null : r.to,
          onChanged: (v) {
            final t = v ?? '';
            _set(DateRange(r.from.isNotEmpty && t.isNotEmpty && t.compareTo(r.from) < 0 ? t : r.from, t));
          },
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final (l, p) in presets) ChoiceChip(label: Text(l), selected: r == p, onSelected: (_) => _set(p))],
        ),
        const SizedBox(height: 8),
        TextButton(onPressed: () => _set(widget.defaultRange), child: Text(widget.defaultLabel)),
      ],
    );
  }
}
