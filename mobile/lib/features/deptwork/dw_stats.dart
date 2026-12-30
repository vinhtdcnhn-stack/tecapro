import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import 'dw_data.dart';
import 'dw_task_detail.dart';

const _cols = {'total': 'Tổng', 'done': 'Đã xong', 'doing': 'Đang làm', 'waiting': 'Chờ xử lý', 'overdue': 'Quá hạn'};

/// Thống kê số việc theo năm (bản app của `StatsView`, chỉ quản lý): tổng của ban + từng nhân
/// viên; chạm vào số để xem danh sách việc, chạm việc để mở chi tiết.
class DeptStatsView extends ConsumerStatefulWidget {
  const DeptStatsView({super.key});

  @override
  ConsumerState<DeptStatsView> createState() => _DeptStatsViewState();
}

class _DeptStatsViewState extends ConsumerState<DeptStatsView> {
  int? _year; // null = năm nay (server quyết định)

  /// [userId] null = cả ban; 'none' = việc chưa giao ai.
  void _open(Json d, String who, Object? userId, String col) {
    final tasks = dwStatTasks(d, userId, col);
    showRecordSheet<void>(
      context,
      title: '$who — ${_cols[col]} năm ${d['year']} (${tasks.length})',
      builder: (_) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final t in tasks)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(dwTitle(t)),
              subtitle: Text(
                [
                  'Bắt đầu ${fmtDate(t['start_date'])}',
                  if (t['due_date'] != null) 'hạn ${fmtDate(t['due_date'])}${t['overdue'] == true ? ' (quá hạn)' : ''}',
                  if (t['completed_on'] != null) 'xong ${fmtDate(t['completed_on'])}',
                ].join(' · '),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => openDeptTask(context, '${t['id']}'),
            ),
        ],
      ),
    );
  }

  Widget _num(Json d, Json r, String who, Object? userId, String col, {double size = 14}) {
    final n = toNum(r[col]).toInt();
    final scheme = Theme.of(context).colorScheme;
    final text = Text(
      '$n',
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: n == 0
            ? scheme.outline
            : col == 'overdue'
            ? Colors.red.shade700
            : scheme.primary,
      ),
    );
    if (n == 0) return text;
    return InkWell(
      onTap: () => _open(d, who, userId, col),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: text),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<Json>(
      value: ref.watch(dwStatsProvider(_year)),
      onRetry: () => ref.invalidate(dwStatsProvider(_year)),
      data: (d) {
        final total = Map<String, dynamic>.from(d['total'] as Map);
        final none = Map<String, dynamic>.from(d['unassigned'] as Map);
        final rows = [
          for (final e in d['rows'] as List) Map<String, dynamic>.from(e as Map),
          if (toNum(none['total']) > 0) {...none, 'user_id': 'none', 'full_name': 'Chưa giao ai'},
        ];
        final first = toNum(d['first_year']).toInt(), last = toNum(d['this_year']).toInt();
        final note = TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.outline);
        return AdaptiveTable<Json>(
          rows: rows,
          titleLabel: 'Nhân viên',
          onRefresh: () async => ref.invalidate(dwStatsProvider(_year)),
          header: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 140,
                  child: DropdownButtonFormField<int>(
                    initialValue: toNum(d['year']).toInt(),
                    decoration: const InputDecoration(labelText: 'Năm', isDense: true),
                    items: [for (var y = last; y >= first; y--) DropdownMenuItem(value: y, child: Text('$y'))],
                    onChanged: (v) => setState(() => _year = v),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final c in _cols.entries)
                      Card(
                        margin: EdgeInsets.zero,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          child: Column(
                            children: [
                              Text(c.key == 'total' ? 'Tổng của ban' : c.value, style: const TextStyle(fontSize: 12.5)),
                              _num(d, total, 'Cả ban', null, c.key, size: 20),
                              if (c.key == 'total' && toNum(total['subtasks']) > 0)
                                Text('gồm ${total['subtasks']} việc con', style: const TextStyle(fontSize: 11.5)),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          footer: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Một việc giao nhiều người được tính cho từng người, còn tổng của ban chỉ đếm một lần, nên cộng các nhân viên có thể lớn hơn tổng.\n'
              'Việc cha và mỗi việc con đều đếm là một việc, tính cho người nhận của chính việc đó.\n'
              'Việc kéo dài qua nhiều năm được tính ở mỗi năm có làm; không tính việc Hủy. Năm đã qua tính theo tình trạng cuối năm đó.\n'
              'Quá hạn nằm trong Đang làm và Chờ xử lý, không phải nhóm riêng.',
              style: note,
            ),
          ),
          title: (r) => '${r['full_name'] ?? ''}',
          wrap: (r, child) => CopyMenu(
            title: '${r['full_name'] ?? ''}',
            text: () =>
                '📌 Công việc năm ${d['year']} — ${r['full_name']}: '
                '${_cols.entries.map((c) => '${c.value.toLowerCase()} ${r[c.key]}').join(', ')}',
            child: child,
          ),
          columns: [for (final c in _cols.entries) TableCol(c.value, (r) => _num(d, r, '${r['full_name']}', r['user_id'], c.key), numeric: true)],
        );
      },
    );
  }
}
