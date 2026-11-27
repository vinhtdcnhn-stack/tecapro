import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/common_providers.dart';
import '../../core/ui/pickers.dart';
import 'ap_builder_fields.dart' show ApMoveButtons;
import 'ap_data.dart';

const apStepRules = {'any': 'Một người duyệt là đủ', 'all': 'Cần tất cả cùng duyệt'};
const apApproverSources = {
  'fixed': 'Cố định (chọn sẵn người)',
  'direct_manager': 'Quản lý trực tiếp người gửi',
  'requester_pick': 'Người gửi tự chọn',
};
const apConditionModes = {'always': 'Luôn áp dụng', 'include': 'Chỉ các chức danh…', 'exclude': 'Trừ các chức danh…'};

/// Ô chọn nhiều mục (chức danh / phòng ban) dạng chip + nút thêm, mở sheet tìm.
class ApMultiPick extends StatelessWidget {
  const ApMultiPick({super.key, required this.label, required this.items, required this.ids, required this.onChanged});
  final String label;
  final List<PickItem> items;
  final List<String> ids;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final i in items) i.id: i.label};
    return InputDecorator(
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 4)),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final id in ids)
            InputChip(label: Text(byId[id] ?? '#$id'), visualDensity: VisualDensity.compact, onDeleted: () => onChanged([...ids]..remove(id))),
          ActionChip(
            avatar: const Icon(Icons.add, size: 18),
            label: Text(ids.isEmpty ? 'Chọn' : 'Thêm'),
            onPressed: () async {
              final r = await showSearchPicker(context, title: label, items: items, selected: ids, multi: true);
              if (r != null) onChanged(r);
            },
          ),
        ],
      ),
    );
  }
}

/// 1 bước duyệt (map [step] sửa TẠI CHỖ): tên, nguồn người duyệt, quy tắc, người duyệt cố định,
/// điều kiện áp dụng theo chức danh người gửi.
class ApStepCard extends ConsumerStatefulWidget {
  const ApStepCard({super.key, required this.index, required this.step, required this.onChanged, required this.move});
  final int index;
  final Json step;
  final VoidCallback onChanged;
  final ApMoveButtons move;

  @override
  ConsumerState<ApStepCard> createState() => _ApStepCardState();
}

class _ApStepCardState extends ConsumerState<ApStepCard> {
  Json get _s => widget.step;
  late final _name = TextEditingController(text: '${_s['name'] ?? ''}');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _set(String k, Object? v) => setState(() {
    _s[k] = v;
    widget.onChanged();
  });

  @override
  Widget build(BuildContext context) {
    final src = '${_s['approver_source'] ?? 'fixed'}';
    final mode = '${_s['condition_mode'] ?? 'always'}';
    final positions = ref.watch(positionsProvider).value ?? const [];
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text('Bước ${widget.index + 1}', style: Theme.of(context).textTheme.labelLarge),
                const Spacer(),
                widget.move,
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Tên bước', hintText: 'vd: Trưởng phòng', isDense: true),
                    onChanged: (v) {
                      _s['name'] = v;
                      widget.onChanged();
                    },
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: apApproverSources.containsKey(src) ? src : 'fixed',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Nguồn người duyệt', isDense: true),
                    items: [for (final e in apApproverSources.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: (v) => _set('approver_source', v),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: apStepRules.containsKey(_s['rule']) ? '${_s['rule']}' : 'any',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Quy tắc khi nhiều người duyệt', isDense: true),
                    items: [for (final e in apStepRules.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: (v) => _set('rule', v),
                  ),
                  const SizedBox(height: 8),
                  if (src == 'fixed')
                    UserMultiField(
                      label: 'Người duyệt',
                      ids: [for (final a in (_s['approvers'] as List? ?? const [])) '${(a as Map)['approver_ref']}'],
                      onChanged: (ids) => _set('approvers', [
                        for (final id in ids) {'approver_type': 'user', 'approver_ref': id},
                      ]),
                    ),
                  if (src == 'direct_manager') Text('⤷ Hệ thống tự lấy quản lý trực tiếp của người gửi khi đơn được gửi.', style: muted),
                  if (src == 'requester_pick') Text('⤷ Người gửi sẽ chọn người duyệt ở bước này khi lập đề xuất.', style: muted),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: apConditionModes.containsKey(mode) ? mode : 'always',
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Áp dụng bước theo chức danh người gửi', isDense: true),
                    items: [for (final e in apConditionModes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: (v) => setState(() {
                      _s['condition_mode'] = v;
                      if (v == 'always') _s['condition_positions'] = <String>[];
                      widget.onChanged();
                    }),
                  ),
                  if (mode != 'always') ...[
                    const SizedBox(height: 8),
                    ApMultiPick(
                      label: 'Chức danh',
                      items: [for (final p in positions) PickItem('${p['id']}', '${p['name'] ?? '#${p['id']}'}')],
                      ids: [for (final p in (_s['condition_positions'] as List? ?? const [])) '$p'],
                      onChanged: (ids) => _set('condition_positions', ids),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      mode == 'include'
                          ? 'Bước này CHỈ áp dụng khi người gửi có một trong các chức danh trên (ngược lại bỏ bước).'
                          : 'Bước này KHÔNG áp dụng khi người gửi có một trong các chức danh trên (sẽ bỏ bước).',
                      style: muted,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
