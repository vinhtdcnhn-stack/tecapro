import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/ui/async_view.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'adm_data.dart';
import 'adm_perm_data.dart';
import 'adm_perm_members.dart';
import 'adm_perm_override.dart';

/// Dữ liệu trang Phân quyền: catalog + 3 ma trận (vị trí / phòng ban / vai trò HĐ).
final admPermProvider = FutureProvider.autoDispose<Json>((ref) async {
  final api = ref.watch(apiProvider);
  final r = await Future.wait([
    api.get<Map>('/permissions/catalog'),
    api.get<Map>('/permissions/global-matrix'),
    api.get<Map>('/permissions/department-matrix'),
    api.get<Map>('/permissions/contract-matrix'),
  ]);
  return {'catalog': r[0], 'global': r[1], 'department': r[2], 'contract': r[3]};
});

List<Json> admList(Object? v) => [for (final e in v as List? ?? const []) Map<String, dynamic>.from(e as Map)];

/// Phân quyền (bản app của `PermissionAdminPanel`). Ma trận rộng của web được đổi thành:
/// chọn MỘT cột (vị trí / phòng ban / vai trò HĐ) → danh sách quyền theo nhóm có ô tick.
/// Mỗi lần tick lưu ngay; tự bật tiền đề / gỡ quyền phụ thuộc như web.
class AdmPermView extends ConsumerStatefulWidget {
  const AdmPermView({super.key});
  @override
  ConsumerState<AdmPermView> createState() => _State();
}

class _State extends ConsumerState<AdmPermView> {
  String _tab = 'global';

  @override
  Widget build(BuildContext context) {
    return AsyncView<Json>(
      value: ref.watch(admPermProvider),
      onRetry: () => ref.invalidate(admPermProvider),
      data: (d) {
        final perms = admList((d['catalog'] as Map)['permissions']);
        final globalPerms = perms.where((p) => p['scope'] == 'global').toList();
        final contractPerms = perms.where((p) => p['scope'] == 'contract').toList();
        final g = Map<String, dynamic>.from(d['global'] as Map);
        final dep = Map<String, dynamic>.from(d['department'] as Map);
        final ct = Map<String, dynamic>.from(d['contract'] as Map);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
              child: Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(6)),
                child: const Text(
                  'ⓘ Kế thừa trưởng/phó phòng: Trưởng ban (TP) và Phó ban (PP) tự động có HỢP mọi quyền (toàn cục) mà thành viên cùng phòng được cấp — không cần tick riêng.',
                  style: TextStyle(color: Color(0xFF92400E), fontSize: 12.5),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SegmentedButton<String>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: 'global', label: Text('Theo vị trí')),
                  ButtonSegment(value: 'department', label: Text('Theo phòng ban')),
                  ButtonSegment(value: 'contract', label: Text('Theo vai trò HĐ')),
                  ButtonSegment(value: 'user', label: Text('Ghi đè người dùng')),
                ],
                selected: {_tab},
                onSelectionChanged: (s) => setState(() => _tab = s.first),
              ),
            ),
            Expanded(
              child: KeyedSubtree(
                key: ValueKey(_tab),
                child: switch (_tab) {
                  'global' => PermGrantEditor(
                    subjectLabel: 'Vị trí',
                    subjects: [for (final p in admList(g['positions'])) ('${p['id']}', '${p['code'] ?? p['name']}', '${p['name'] ?? ''}')],
                    grants: g['grants'] as Map? ?? const {},
                    rowPerms: [...globalPerms, ...contractPerms],
                    allPerms: perms,
                    save: (id, keys) => _put('/permissions/global-matrix', {'position_id': int.tryParse(id) ?? id, 'perm_keys': keys}),
                    onSaved: (id, keys) => (g['grants'] as Map)[id] = keys,
                    extra: (id, name) => TextButton.icon(
                      onPressed: () => showPositionMembers(context, id, name),
                      icon: const Icon(Icons.group_outlined, size: 18),
                      label: const Text('Thành viên'),
                    ),
                  ),
                  'department' => PermGrantEditor(
                    subjectLabel: 'Phòng ban',
                    subjects: [for (final p in admList(dep['departments'])) ('${p['id']}', '${p['name']}', '')],
                    grants: dep['grants'] as Map? ?? const {},
                    rowPerms: [...globalPerms, ...contractPerms],
                    allPerms: perms,
                    save: (id, keys) => _put('/permissions/department-matrix', {'department_id': int.tryParse(id) ?? id, 'perm_keys': keys}),
                    onSaved: (id, keys) => (dep['grants'] as Map)[id] = keys,
                  ),
                  'contract' => PermGrantEditor(
                    subjectLabel: 'Vai trò trong HĐ',
                    subjects: [for (final r in admList(ct['memberRoles'])) ('${r['role']}', '${r['role']}', '${r['label'] ?? ''}')],
                    grants: ct['grants'] as Map? ?? const {},
                    rowPerms: contractPerms,
                    allPerms: perms,
                    save: (id, keys) => _put('/permissions/contract-matrix', {'member_role': id, 'perm_keys': keys}),
                    onSaved: (id, keys) => (ct['grants'] as Map)[id] = keys,
                  ),
                  _ => PermUserOverride(perms: [...globalPerms, ...contractPerms]),
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Future<List<String>> _put(String path, Map<String, dynamic> body) async {
    final r = await ref.read(apiProvider).put<Map>(path, data: body);
    return [for (final k in r['perm_keys'] as List? ?? const []) '$k'];
  }
}

/// Bộ sửa grant cho một "cột": chọn đối tượng (id, nhãn ngắn, tên đầy đủ) rồi tick quyền.
class PermGrantEditor extends StatefulWidget {
  const PermGrantEditor({
    super.key,
    required this.subjectLabel,
    required this.subjects,
    required this.grants,
    required this.rowPerms,
    required this.allPerms,
    required this.save,
    required this.onSaved,
    this.extra,
  });
  final String subjectLabel;
  final List<(String, String, String)> subjects;
  final Map grants;
  final List<Json> rowPerms, allPerms;
  final Future<List<String>> Function(String id, List<String> keys) save;
  final void Function(String id, List<String> keys) onSaved;
  final Widget Function(String id, String name)? extra;

  @override
  State<PermGrantEditor> createState() => _PermGrantEditorState();
}

class _PermGrantEditorState extends State<PermGrantEditor> {
  String? _id;
  bool _saving = false;
  late final _graph = PermGraph(widget.allPerms);
  late final _groups = permGroups(widget.rowPerms);

  String _label(String k) => '${widget.allPerms.where((p) => p['key'] == k).firstOrNull?['label'] ?? k}';

  Set<String> _cur(String id) => {for (final k in (widget.grants[id] ?? widget.grants[int.tryParse(id)]) as List? ?? const []) '$k'};

  Future<void> _toggle(String key, bool checked) async {
    final id = _id!;
    final r = permToggle(_graph, _cur(id), key, checked);
    if (r.removed.isNotEmpty) {
      final ok = await confirm(
        context,
        '«${_label(key)}» đang được cần bởi: ${r.removed.map(_label).join(', ')}.\nBỏ sẽ gỡ luôn các quyền đó. Tiếp tục?',
        ok: 'Tiếp tục',
        danger: true,
      );
      if (!ok) return;
    }
    setState(() => _saving = true);
    try {
      final keys = await widget.save(id, r.next.toList());
      widget.onSaved(id, keys);
      if (mounted && r.added.isNotEmpty) showOk(context, 'Đã tự bật kèm: ${r.added.map(_label).join(', ')} (vì «${_label(key)}» cần).');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = _id;
    final cur = id == null ? const <String>{} : _cur(id);
    final sel = widget.subjects.where((s) => s.$1 == id).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 32),
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: id,
                isExpanded: true,
                decoration: InputDecoration(labelText: widget.subjectLabel),
                items: [
                  for (final (sid, short, full) in widget.subjects)
                    DropdownMenuItem(
                      value: sid,
                      child: Text(full.isNotEmpty && full != short ? '$short — $full' : short, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: _saving ? null : (v) => setState(() => _id = v),
              ),
            ),
            if (sel != null && widget.extra != null) widget.extra!(sel.$1, sel.$2),
          ],
        ),
        if (_saving) const LinearProgressIndicator(),
        if (id == null)
          Padding(
            padding: const EdgeInsets.all(24),
            child: EmptyView(message: 'Chọn ${widget.subjectLabel.toLowerCase()} để xem và tick quyền.'),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Đang cấp ${cur.length} quyền. Tick là lưu ngay.', style: const TextStyle(color: Colors.grey)),
          ),
          for (final (group, perms) in _groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 14, bottom: 2),
              child: Text(
                group,
                style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF3730A3)),
              ),
            ),
            for (final p in perms)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: cur.contains('${p['key']}'),
                onChanged: _saving ? null : (v) => _toggle('${p['key']}', v ?? false),
                title: PermLabel(p),
              ),
          ],
        ],
      ],
    );
  }
}

/// Nhãn quyền + thẻ "phần" (xem một phần) / "admin" (mặc định chỉ admin).
class PermLabel extends StatelessWidget {
  const PermLabel(this.p, {super.key});
  final Json p;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text('${p['label']}'),
      if (p['kind'] == 'section') const CinPill('phần', (Color(0xFFE0F2FE), Color(0xFF0369A1))),
      if (p['adminOnly'] == true) const CinPill('admin', (Color(0xFFFEE2E2), Color(0xFF991B1B))),
    ],
  );
}
