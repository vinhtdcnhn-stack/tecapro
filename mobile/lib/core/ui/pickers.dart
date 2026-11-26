import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../data/common_providers.dart';
import '../format/formatters.dart';

/// Một lựa chọn trong [showSearchPicker].
class PickItem {
  const PickItem(this.id, this.label, {this.sub});
  final String id;
  final String label;
  final String? sub;
}

/// Sheet chọn có ô tìm (không dấu). [multi] = chọn nhiều (giữ THỨ TỰ chọn — vd người đầu
/// tiên là PM chính); trả danh sách id đã chọn, null khi hủy.
Future<List<String>?> showSearchPicker(
  BuildContext context, {
  required String title,
  required List<PickItem> items,
  List<String> selected = const [],
  bool multi = false,
}) {
  return showModalBottomSheet<List<String>>(
    useRootNavigator: true,
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => FractionallySizedBox(
      heightFactor: 0.85,
      child: _PickerSheet(title: title, items: items, selected: selected, multi: multi),
    ),
  );
}

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({required this.title, required this.items, required this.selected, required this.multi});
  final String title;
  final List<PickItem> items;
  final List<String> selected;
  final bool multi;
  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  late final List<String> _sel = [...widget.selected];
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = foldVi(_q.trim());
    final list = q.isEmpty ? widget.items : widget.items.where((i) => foldVi('${i.label} ${i.sub ?? ''}').contains(q)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
            child: Row(
              children: [
                Expanded(child: Text(widget.title, style: Theme.of(context).textTheme.titleMedium)),
                if (widget.multi) FilledButton(onPressed: () => Navigator.pop(context, _sel), child: Text('Xong (${_sel.length})')),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              autofocus: false,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Tìm…', isDense: true, border: OutlineInputBorder()),
              onChanged: (v) => setState(() => _q = v),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: list.isEmpty
                ? const Center(child: Text('Không tìm thấy.'))
                : ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, i) {
                      final it = list[i];
                      final idx = _sel.indexOf(it.id);
                      if (!widget.multi) {
                        return ListTile(
                          title: Text(it.label),
                          subtitle: it.sub == null ? null : Text(it.sub!),
                          trailing: idx >= 0 ? const Icon(Icons.check) : null,
                          onTap: () => Navigator.pop(context, [it.id]),
                        );
                      }
                      return CheckboxListTile(
                        value: idx >= 0,
                        title: Text(it.label),
                        subtitle: it.sub == null ? null : Text(it.sub!),
                        secondary: idx >= 0 ? CircleAvatar(radius: 12, child: Text('${idx + 1}', style: const TextStyle(fontSize: 11))) : null,
                        onChanged: (v) => setState(() => v == true ? _sel.add(it.id) : _sel.remove(it.id)),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// Ô chọn NHIỀU người (thành viên HĐ, người theo dõi…): chip xóa được + nút thêm. Danh sách
/// người lấy từ [usersProvider], lọc người đã nghỉ trừ người đang được gán sẵn. [firstLabel]
/// gắn nhãn cho người đầu tiên (vd "PM chính").
class UserMultiField extends ConsumerWidget {
  const UserMultiField({super.key, required this.label, required this.ids, required this.onChanged, this.firstLabel, this.enabled = true});
  final String label;
  final List<String> ids;
  final ValueChanged<List<String>> onChanged;
  final String? firstLabel;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(usersProvider).value ?? const [];
    final byId = {for (final u in users) '${u['id']}': u};
    return InputDecorator(
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 4)),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final (i, id) in ids.indexed)
            InputChip(
              label: Text('${userLabel(byId[id], fallback: '#$id')}${i == 0 && firstLabel != null ? ' · $firstLabel' : ''}'),
              onDeleted: enabled ? () => onChanged([...ids]..remove(id)) : null,
              visualDensity: VisualDensity.compact,
            ),
          if (enabled)
            ActionChip(
              avatar: const Icon(Icons.add, size: 18),
              label: Text(ids.isEmpty ? 'Chọn' : 'Thêm'),
              onPressed: () async {
                final picked = await showSearchPicker(
                  context,
                  title: label,
                  multi: true,
                  selected: ids,
                  items: [for (final u in selectableUsers(users, ids)) PickItem('${u['id']}', userLabel(u), sub: u['department_name'] as String?)],
                );
                if (picked != null) onChanged(picked);
              },
            ),
        ],
      ),
    );
  }
}

/// Ô chọn MỘT mục từ danh sách (chủ đầu tư, nhà cung cấp…) — hiện như ô nhập, chạm mở sheet tìm.
class PickField extends StatelessWidget {
  const PickField({
    super.key,
    required this.label,
    required this.items,
    required this.value,
    required this.onChanged,
    this.errorText,
    this.enabled = true,
  });
  final String label;
  final List<PickItem> items;
  final String? value;
  final ValueChanged<String> onChanged;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final cur = items.where((i) => i.id == value).firstOrNull;
    return InkWell(
      onTap: !enabled
          ? null
          : () async {
              final r = await showSearchPicker(context, title: label, items: items, selected: [?value]);
              if (r != null && r.isNotEmpty) onChanged(r.first);
            },
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          errorText: errorText,
          enabled: enabled,
          border: const OutlineInputBorder(),
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        isEmpty: cur == null,
        child: Text(cur?.label ?? ''),
      ),
    );
  }
}
