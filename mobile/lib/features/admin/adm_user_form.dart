import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/data/common_providers.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/pickers.dart';
import 'adm_data.dart';

/// Mở form thêm / sửa người dùng (bản app của `UserModal`). Trả 'ok' khi lưu xong.
Future<String?> openUserForm(BuildContext context, {Json? user}) => showRecordSheet<String>(
  context,
  title: user == null ? 'Thêm người dùng' : 'Sửa người dùng',
  builder: (_) => UserForm(user: user),
);

class UserForm extends ConsumerStatefulWidget {
  const UserForm({super.key, this.user});
  final Json? user;
  @override
  ConsumerState<UserForm> createState() => _UserFormState();
}

class _UserFormState extends ConsumerState<UserForm> {
  Json get _u => widget.user ?? const {};
  bool get _edit => widget.user != null;
  late final _c = {
    for (final k in ['username', 'email', 'full_name', 'employee_code', 'phone', 'telegram_chat_id'])
      k: TextEditingController(text: '${_u[k] ?? ''}'),
    'password': TextEditingController(),
  };
  late String _dept = '${_u['department_id'] ?? ''}';
  late String _manager = '${_u['manager_id'] ?? ''}';
  late String _role = '${_u['role'] ?? '2'}';
  late bool _active = _u['is_active'] != false;
  late List<String> _positions = [for (final p in (_u['positions'] as List? ?? const [])) '${(p as Map)['id']}'];
  late List<String> _extraDepts = [for (final d in (_u['extra_departments'] as List? ?? const [])) '${(d as Map)['id']}'];
  final _dup = <String, String?>{};
  String? _err, _tg;
  bool _saving = false, _tgSending = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Kiểm tra trùng khi rời ô — chỉ khi giá trị KHÁC giá trị cũ (sửa người dùng không tự báo trùng chính mình).
  Future<void> _check(String field, String path, String bodyKey, String msg) async {
    final v = _c[field]!.text.trim();
    if (v.isEmpty || v.toLowerCase() == '${_u[field] ?? ''}'.toLowerCase() || (field == 'email' && !v.contains('@'))) {
      return setState(() => _dup[field] = null);
    }
    try {
      final r = await ref.read(apiProvider).post<Map>(path, data: {bodyKey: v});
      if (mounted) setState(() => _dup[field] = r['exists'] == true ? msg : null);
    } catch (_) {}
  }

  Future<void> _testTelegram() async {
    final chat = _c['telegram_chat_id']!.text.trim();
    if (chat.isEmpty) return setState(() => _tg = 'Vui lòng nhập Telegram Chat ID trước.');
    setState(() {
      _tgSending = true;
      _tg = null;
    });
    try {
      await ref.read(apiProvider).post<dynamic>('/users/test-telegram', data: {'telegram_chat_id': chat, 'full_name': _c['full_name']!.text});
      if (mounted) setState(() => _tg = '✓ Đã gửi tin nhắn chào mừng. Kiểm tra Telegram nhé!');
    } catch (e) {
      if (mounted) setState(() => _tg = '✗ $e');
    } finally {
      if (mounted) setState(() => _tgSending = false);
    }
  }

  Future<void> _save() async {
    if (_dup.values.any((v) => v != null)) return setState(() => _err = 'Vui lòng sửa các lỗi trùng lặp trước khi lưu!');
    if (_c['username']!.text.trim().isEmpty) return setState(() => _err = 'Vui lòng nhập tên đăng nhập!');
    if (_c['email']!.text.trim().isEmpty) return setState(() => _err = 'Vui lòng nhập email!');
    if (!_edit && _c['password']!.text.isEmpty) return setState(() => _err = 'Vui lòng nhập mật khẩu!');
    if (_edit && _u['is_active'] != false && !_active) {
      final name = _c['full_name']!.text.trim().isEmpty ? _c['username']!.text : _c['full_name']!.text;
      final ok = await confirm(
        context,
        'Chuyển "$name" sang ĐÃ NGHỈ VIỆC?\n\n'
        '• Tài khoản sẽ bị đăng xuất ngay và không đăng nhập lại được.\n'
        '• Không còn hiện trong các ô chọn người để giao việc mới.\n'
        '• Dữ liệu cũ vẫn giữ nguyên — có thể bật lại bất cứ lúc nào.',
        ok: 'Chuyển',
        danger: true,
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _saving = true;
      _err = null;
    });
    final body = {
      for (final e in _c.entries) e.key: e.value.text.trim(),
      'department_id': _dept,
      'department_ids': _extraDepts,
      'position_ids': _positions,
      'manager_id': _manager,
      'role': _role,
      'is_active': _active,
    };
    try {
      final api = ref.read(apiProvider);
      if (_edit) {
        await api.put<dynamic>('/users/${_u['id']}', data: body);
      } else {
        await api.post<dynamic>('/users', data: body);
      }
      if (mounted) {
        showOk(context, _edit ? 'Cập nhật thành công!' : 'Thêm mới thành công!');
        Navigator.pop(context, 'ok');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _text(String k, String label, {String? check, String? bodyKey, String? msg, bool obscure = false, TextInputType? type}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Focus(
      onFocusChange: (f) {
        if (!f && check != null) _check(k, check, bodyKey ?? k, msg!);
      },
      child: TextField(
        controller: _c[k],
        obscureText: obscure,
        keyboardType: type,
        onChanged: (_) {
          if (_dup[k] != null) setState(() => _dup[k] = null);
        },
        decoration: InputDecoration(labelText: label, errorText: _dup[k]),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final depts = ref.watch(departmentsProvider).value ?? const [];
    final positions = ref.watch(positionsProvider).value ?? const [];
    final managers = ref.watch(managersProvider).value ?? const [];
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_err != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        _text('username', 'Tên đăng nhập *', check: '/users/check-username', msg: 'Tên đăng nhập này đã tồn tại.'),
        _text('email', 'Email *', check: '/users/check-email', msg: 'Email này đã tồn tại trong hệ thống.', type: TextInputType.emailAddress),
        _text('full_name', 'Họ tên'),
        _text('employee_code', 'Mã nhân viên', check: '/users/check-employee-code', msg: 'Mã nhân viên này đã tồn tại.'),
        PickField(
          label: 'Phòng ban (phòng chính)',
          items: [
            const PickItem('', '— Chưa chọn —'),
            for (final d in depts) PickItem('${d['id']}', '${d['name']}', sub: d['code'] as String?),
          ],
          value: _dept,
          onChanged: (v) => setState(() => _dept = v),
        ),
        const SizedBox(height: 12),
        PickField(
          label: 'Quản lý trực tiếp',
          items: [
            const PickItem('', '— Không —'),
            for (final m in selectableUsers(managers, [_manager]))
              if ('${m['id']}' != '${_u['id']}') PickItem('${m['id']}', userLabel(m)),
          ],
          value: _manager,
          onChanged: (v) => setState(() => _manager = v),
        ),
        const SizedBox(height: 12),
        _MultiPick(
          label: 'Vị trí (có thể chọn nhiều)',
          items: [for (final p in positions) PickItem('${p['id']}', '${p['name']}', sub: p['code'] as String?)],
          ids: _positions,
          onChanged: (v) => setState(() => _positions = v),
        ),
        const SizedBox(height: 12),
        _MultiPick(
          label: 'Ban kiêm nhiệm (chỉ để cấp quyền)',
          items: [
            for (final d in depts)
              if ('${d['id']}' != _dept) PickItem('${d['id']}', '${d['name']}'),
          ],
          ids: _extraDepts.where((id) => id != _dept).toList(),
          onChanged: (v) => setState(() => _extraDepts = v),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _role == '1' ? '1' : '2',
          decoration: const InputDecoration(labelText: 'Vai trò'),
          items: const [
            DropdownMenuItem(value: '2', child: Text('User')),
            DropdownMenuItem(value: '1', child: Text('Admin')),
          ],
          onChanged: (v) => setState(() => _role = v ?? '2'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<bool>(
          initialValue: _active,
          decoration: const InputDecoration(labelText: 'Trạng thái làm việc'),
          items: const [
            DropdownMenuItem(value: true, child: Text('Đang làm việc')),
            DropdownMenuItem(value: false, child: Text('Đã nghỉ việc (ngừng hoạt động)')),
          ],
          onChanged: (v) => setState(() => _active = v ?? true),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
          child: Text(
            'Nhân sự nghỉ việc hãy chuyển sang "Đã nghỉ việc" thay vì xóa tài khoản: người đó không đăng nhập được nữa, '
            'nhưng dữ liệu cũ vẫn còn nguyên.',
            style: muted,
          ),
        ),
        _text('phone', 'Số điện thoại', type: TextInputType.phone),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _text('telegram_chat_id', 'Telegram Chat ID (để nhận thông báo)')),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: OutlinedButton(onPressed: _tgSending ? null : _testTelegram, child: Text(_tgSending ? 'Đang gửi…' : 'Gửi thử')),
            ),
          ],
        ),
        if (_tg != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(_tg!, style: TextStyle(color: _tg!.startsWith('✓') ? const Color(0xFF15803D) : Theme.of(context).colorScheme.error)),
          ),
        _text('password', _edit ? 'Mật khẩu (để trống nếu không đổi)' : 'Mật khẩu *', obscure: true),
        const SizedBox(height: 4),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Đang lưu…' : (_edit ? 'Cập nhật' : 'Lưu'))),
      ],
    );
  }
}

/// Ô chọn NHIỀU mục (chip + nút Thêm) từ danh sách cố định.
class _MultiPick extends StatelessWidget {
  const _MultiPick({required this.label, required this.items, required this.ids, required this.onChanged});
  final String label;
  final List<PickItem> items;
  final List<String> ids;
  final ValueChanged<List<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    final byId = {for (final i in items) i.id: i};
    return InputDecorator(
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder(), contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 4)),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final id in ids)
            InputChip(label: Text(byId[id]?.label ?? '#$id'), onDeleted: () => onChanged([...ids]..remove(id)), visualDensity: VisualDensity.compact),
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
