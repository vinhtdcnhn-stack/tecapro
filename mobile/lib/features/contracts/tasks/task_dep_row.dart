import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ui/pickers.dart';
import 'task_logic.dart';

/// Một "bước trước" trong form công việc: loại (việc / mốc biên bản) + cộng thêm ngày + chọn
/// việc/biên bản. Sửa trực tiếp map [d]; [onChanged] bọc setState của form.
class TaskDepRow extends StatelessWidget {
  const TaskDepRow({
    super.key,
    required this.d,
    required this.others,
    required this.milestones,
    required this.msLabel,
    required this.onChanged,
    required this.onRemove,
  });
  final Json d;
  final List<Json> others, milestones;
  final String Function(Json m) msLabel;
  final void Function(VoidCallback fn) onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final isTask = d['dep_type'] == 'task';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
      decoration: BoxDecoration(
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: isTask ? 'task' : 'milestone',
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Loại bước trước'),
                  items: const [
                    DropdownMenuItem(value: 'task', child: Text('Công việc')),
                    DropdownMenuItem(value: 'milestone', child: Text('Mốc biên bản')),
                  ],
                  onChanged: (v) => onChanged(() {
                    d['dep_type'] = v;
                    d['dep_task_id'] = null;
                    d['dep_progress_id'] = null;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 110,
                child: TextFormField(
                  initialValue: '${d['offset_days'] ?? 0}',
                  keyboardType: const TextInputType.numberWithOptions(signed: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'-?\d*'))],
                  decoration: const InputDecoration(labelText: 'Cộng ngày'),
                  onChanged: (v) => onChanged(() => d['offset_days'] = int.tryParse(v) ?? 0),
                ),
              ),
              IconButton(tooltip: 'Bỏ bước này', onPressed: () => onRemove(), icon: const Icon(Icons.close)),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: PickField(
              label: isTask ? 'Sau khi xong công việc' : 'Sau ngày biên bản',
              items: isTask
                  ? [for (final x in others) PickItem('${x['id']}', '${x['title']}')]
                  : [for (final m in milestones) PickItem('${m['id']}', msLabel(m))],
              value: isTask
                  ? (d['dep_task_id'] == null ? null : '${d['dep_task_id']}')
                  : (d['dep_progress_id'] == null ? null : '${d['dep_progress_id']}'),
              onChanged: (v) => onChanged(() => d[isTask ? 'dep_task_id' : 'dep_progress_id'] = v),
            ),
          ),
        ],
      ),
    );
  }
}
