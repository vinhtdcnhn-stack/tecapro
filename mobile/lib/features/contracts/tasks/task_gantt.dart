import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../progress/progress_logic.dart' show dateDiff, addDaysIso;
import 'task_data.dart' show taskStatusColor;
import 'task_logic.dart';

/// Gantt tối giản: mỗi dòng = một việc (đã làm phẳng theo cây), thanh từ ngày bắt đầu hiệu lực
/// tới hạn; cột tên cố định bên trái, phần lịch cuộn ngang; vạch đỏ = hôm nay.
class TaskGantt extends StatelessWidget {
  const TaskGantt({super.key, required this.rows, required this.byId, required this.onTap});
  final List<({Json task, int depth, bool hasChildren})> rows;
  final Map<String, Json> byId;
  final void Function(Json t) onTap;

  static const _rowH = 36.0, _dayW = 8.0, _nameW = 150.0, _headH = 28.0;

  @override
  Widget build(BuildContext context) {
    final spans = <String, (String, String)>{};
    for (final r in rows) {
      final due = dayPart(r.task['due_date']);
      final start = resolveTaskStart(r.task, byId, const {}) ?? due;
      if (start == null || due == null) continue;
      spans['${r.task['id']}'] = start.compareTo(due) <= 0 ? (start, due) : (due, start);
    }
    if (spans.isEmpty) return const Center(child: Text('Chưa có công việc nào có ngày để vẽ Gantt.'));
    final today = todayIso();
    // Mở sẵn tại việc CHƯA XONG bắt đầu sớm nhất (nếu sớm hơn hôm nay), không thì tại hôm nay.
    var focus = today;
    for (final r in rows) {
      final sp = spans['${r.task['id']}'];
      if (sp != null && r.task['status'] != 'Hoàn thành' && r.task['status'] != 'Hủy' && sp.$1.compareTo(focus) < 0) focus = sp.$1;
    }
    var from = spans.values.map((e) => e.$1).reduce((a, b) => a.compareTo(b) < 0 ? a : b);
    var to = spans.values.map((e) => e.$2).reduce((a, b) => a.compareTo(b) > 0 ? a : b);
    if (today.compareTo(from) < 0) from = today;
    if (today.compareTo(to) > 0) to = today;
    from = addDaysIso(from, -3);
    to = addDaysIso(to, 3);
    final days = dateDiff(from, to)! + 1;
    final width = days * _dayW;
    final outline = Theme.of(context).colorScheme.outlineVariant;

    // Mốc đầu tháng cho dòng tiêu đề.
    final months = <(double, String)>[];
    for (var i = 0; i < days; i++) {
      final d = addDaysIso(from, i);
      if ((i == 0 && int.parse(d.substring(8)) <= 20) || d.endsWith('-01')) months.add((i * _dayW, '${d.substring(5, 7)}/${d.substring(0, 4)}'));
    }

    final names = Column(
      children: [
        const SizedBox(height: _headH),
        for (final r in rows)
          InkWell(
            onTap: () => onTap(r.task),
            child: Container(
              height: _rowH,
              width: _nameW,
              padding: EdgeInsets.only(left: 6.0 + r.depth * 10, right: 4),
              alignment: Alignment.centerLeft,
              decoration: BoxDecoration(
                border: Border(bottom: BorderSide(color: outline, width: .5)),
              ),
              child: Text('${r.task['title']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
            ),
          ),
      ],
    );

    final chart = SizedBox(
      width: width,
      child: Stack(
        children: [
          Column(
            children: [
              SizedBox(
                height: _headH,
                child: Stack(
                  children: [
                    for (final m in months)
                      Positioned(
                        left: m.$1 + 2,
                        top: 6,
                        child: Text(m.$2, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
              ),
              for (final r in rows) _bar(r.task, spans['${r.task['id']}'], from, outline),
            ],
          ),
          for (final m in months)
            Positioned(
              left: m.$1,
              top: 0,
              bottom: 0,
              child: Container(width: .5, color: outline),
            ),
          Positioned(
            left: dateDiff(from, today)! * _dayW + _dayW / 2,
            top: 0,
            bottom: 0,
            child: Container(width: 1.5, color: Colors.red),
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 80),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          names,
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              controller: ScrollController(initialScrollOffset: (dateDiff(from, focus)! * _dayW - 24).clamp(0, double.infinity)),
              child: chart,
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(Json t, (String, String)? span, String from, Color outline) {
    final (bg, fg) = taskStatusColor(t['status']);
    final overdue = taskOverdue(t);
    return Container(
      height: _rowH,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: outline, width: .5)),
      ),
      child: span == null
          ? null
          : Stack(
              children: [
                Positioned(
                  left: dateDiff(from, span.$1)! * _dayW,
                  width: (dateDiff(span.$1, span.$2)! + 1) * _dayW,
                  top: 9,
                  height: _rowH - 18,
                  child: Tooltip(
                    message: '${t['title']}\n${fmtDate(span.$1)} → ${fmtDate(span.$2)}',
                    child: InkWell(
                      onTap: () => onTap(t),
                      child: Container(
                        decoration: BoxDecoration(
                          color: overdue ? Colors.red.shade200 : bg,
                          border: Border.all(color: overdue ? Colors.red : fg),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
