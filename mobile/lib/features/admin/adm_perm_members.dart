import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import 'adm_data.dart';

/// Thêm/gỡ người giữ MỘT vị trí (bản app của `PositionMembersModal`) — áp dụng ngay.
Future<void> showPositionMembers(BuildContext context, String positionId, String name) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => FractionallySizedBox(
    heightFactor: .85,
    child: _Members(positionId: positionId, name: name),
  ),
);

class _Members extends ConsumerStatefulWidget {
  const _Members({required this.positionId, required this.name});
  final String positionId, name;
  @override
  ConsumerState<_Members> createState() => _MembersState();
}

class _MembersState extends ConsumerState<_Members> {
  List<Json> _members = [], _candidates = [];
  bool _loading = true, _busy = false;
  Object? _error;
  String _q = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final r = await ref.read(apiProvider).get<Map>('/permissions/position-members', query: {'position_id': widget.positionId});
      if (!mounted) return;
      setState(() {
        _members = [for (final e in r['members'] as List? ?? const []) Map<String, dynamic>.from(e as Map)];
        _candidates = [for (final e in r['candidates'] as List? ?? const []) Map<String, dynamic>.from(e as Map)];
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _send(bool add, Object userId) async {
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      final body = {'position_id': int.tryParse(widget.positionId) ?? widget.positionId, 'user_id': userId};
      add
          ? await api.post<dynamic>('/permissions/position-members', data: body)
          : await api.delete<dynamic>('/permissions/position-members', data: body);
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _tile(Json u, bool member) => ListTile(
    dense: true,
    title: Text('${u['full_name'] ?? ''}'),
    subtitle: u['department_name'] == null ? null : Text('${u['department_name']}'),
    trailing: member
        ? IconButton(
            tooltip: 'Gỡ khỏi vị trí',
            onPressed: _busy ? null : () => _send(false, u['id']),
            icon: const Icon(Icons.close, color: Colors.red),
          )
        : TextButton(onPressed: _busy ? null : () => _send(true, u['id']), child: const Text('+ Thêm')),
  );

  @override
  Widget build(BuildContext context) {
    final kw = foldVi(_q.trim());
    final cands = kw.isEmpty
        ? _candidates
        : _candidates.where((c) => foldVi('${c['full_name'] ?? ''} ${c['department_name'] ?? ''}').contains(kw)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          title: Text('Thành viên vị trí — ${widget.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('Thêm/gỡ áp dụng ngay. Quyền theo vị trí ảnh hưởng mọi người liên quan.'),
          trailing: IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close)),
        ),
        if (_busy) const LinearProgressIndicator(),
        Expanded(
          child: _loading && _members.isEmpty && _candidates.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? ErrorView(error: _error!, onRetry: _load)
              : ListView(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Text('Đang giữ vị trí (${_members.length})', style: Theme.of(context).textTheme.titleSmall),
                    ),
                    if (_members.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Chưa có ai.', style: TextStyle(color: Colors.grey)),
                      ),
                    for (final m in _members) _tile(m, true),
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: TextField(
                        decoration: const InputDecoration(labelText: 'Tìm theo tên / phòng ban…', prefixIcon: Icon(Icons.search), isDense: true),
                        onChanged: (v) => setState(() => _q = v),
                      ),
                    ),
                    if (cands.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Không có ứng viên phù hợp.', style: TextStyle(color: Colors.grey)),
                      ),
                    for (final c in cands) _tile(c, false),
                  ],
                ),
        ),
      ],
    );
  }
}
