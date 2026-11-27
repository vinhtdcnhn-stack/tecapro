import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/data/common_providers.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/pickers.dart';
import 'adm_data.dart';
import 'adm_perm.dart' show PermLabel;
import 'adm_perm_data.dart';

/// Ghi đè quyền theo người dùng (bản app của `UserOverrideEditor`): Cho phép (thêm) /
/// Thu hồi (thắng cho phép); không tick = theo vị trí/phòng ban. Bấm "Lưu ghi đè" mới lưu.
class PermUserOverride extends ConsumerStatefulWidget {
  const PermUserOverride({super.key, required this.perms});
  final List<Json> perms;
  @override
  ConsumerState<PermUserOverride> createState() => _State();
}

class _State extends ConsumerState<PermUserOverride> {
  String? _userId;
  Set<String> _allow = {}, _deny = {};
  bool _loading = false, _saving = false, _dirty = false;
  late final _groups = permGroups(widget.perms);

  Set<String> _keys(Object? v) => {for (final k in v as List? ?? const []) '$k'};

  Future<void> _pick(String? id) async {
    setState(() {
      _userId = id;
      _allow = {};
      _deny = {};
      _dirty = false;
    });
    if (id == null) return;
    setState(() => _loading = true);
    try {
      final r = await ref.read(apiProvider).get<Map>('/permissions/user-overrides', query: {'user_id': id});
      if (mounted) {
        setState(() {
          _allow = _keys(r['allow']);
          _deny = _keys(r['deny']);
        });
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final r = await ref
          .read(apiProvider)
          .put<Map>(
            '/permissions/user-overrides',
            data: {'user_id': int.tryParse(_userId!) ?? _userId, 'allow': _allow.toList(), 'deny': _deny.toList()},
          );
      if (!mounted) return;
      setState(() {
        _allow = _keys(r['allow']);
        _deny = _keys(r['deny']);
        _dirty = false;
      });
      showOk(context, 'Đã lưu.');
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _set(String key, String effect) => setState(() {
    final (a, d) = permSetEffect(_allow, _deny, key, effect);
    _allow = a;
    _deny = d;
    _dirty = true;
  });

  @override
  Widget build(BuildContext context) {
    final users = ref.watch(usersProvider).value ?? const [];
    final opts = selectableUsers(users, [_userId]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 32),
      children: [
        PickField(
          label: 'Người dùng',
          items: [for (final u in opts) PickItem('${u['id']}', userLabel(u), sub: '${u['email'] ?? ''}')],
          value: _userId,
          onChanged: _pick,
        ),
        if (_userId == null)
          const Padding(
            padding: EdgeInsets.all(24),
            child: EmptyView(message: 'Chọn người dùng để xem/đặt ghi đè. Để trống = theo vị trí.'),
          ),
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        if (_userId != null && !_loading) ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'Lưu ý: quyền nhóm HĐ bán / HĐ nhập ghi đè ở đây áp toàn cục cho MỌI hợp đồng của người dùng (không phụ thuộc vai trò trong từng HĐ).',
              style: TextStyle(color: Colors.grey, fontSize: 12.5),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _saving || !_dirty ? null : _save,
              icon: const Icon(Icons.save_outlined),
              label: Text(_saving ? 'Đang lưu…' : 'Lưu ghi đè'),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Row(
              children: [
                Expanded(
                  child: Text('Quyền', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
                SizedBox(
                  width: 72,
                  child: Text(
                    'Cho phép',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                SizedBox(
                  width: 72,
                  child: Text(
                    'Thu hồi',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
          for (final (group, perms) in _groups) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 2),
              child: Text(
                group,
                style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF3730A3)),
              ),
            ),
            for (final p in perms)
              Row(
                children: [
                  Expanded(child: PermLabel(p)),
                  SizedBox(
                    width: 72,
                    child: Checkbox(value: _allow.contains('${p['key']}'), onChanged: (_) => _set('${p['key']}', 'allow')),
                  ),
                  SizedBox(
                    width: 72,
                    child: Checkbox(value: _deny.contains('${p['key']}'), activeColor: Colors.red, onChanged: (_) => _set('${p['key']}', 'deny')),
                  ),
                ],
              ),
          ],
        ],
      ],
    );
  }
}
