import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/auth_controller.dart';
import '../../core/ui/async_view.dart';

/// Kiểm tra form đổi mật khẩu như web `ChangePasswordModal`; null = hợp lệ.
String? validatePasswordChange(String cur, String next, String confirm) {
  if (cur.isEmpty || next.isEmpty || confirm.isEmpty) return 'Vui lòng nhập đầy đủ thông tin.';
  if (next.length < 8) return 'Mật khẩu mới phải có ít nhất 8 ký tự.';
  if (next != confirm) return 'Mật khẩu xác nhận không khớp.';
  return null;
}

/// "Tài khoản của tôi" (bản app của `ChangePasswordModal`): đổi mật khẩu + Telegram Chat ID.
class AccountSection extends ConsumerWidget {
  const AccountSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    child: Column(
      children: [
        ListTile(
          leading: const Icon(Icons.lock_reset),
          title: const Text('Đổi mật khẩu'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _sheet(context, const _PasswordForm()),
        ),
        ListTile(
          leading: const Icon(Icons.send_outlined),
          title: const Text('Telegram nhận thông báo'),
          subtitle: Text('${ref.watch(authControllerProvider).user?.raw['telegram_chat_id'] ?? 'Chưa cài đặt'}'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _sheet(context, const _TelegramForm()),
        ),
      ],
    ),
  );

  void _sheet(BuildContext context, Widget child) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom), child: child),
  );
}

class _PasswordForm extends ConsumerStatefulWidget {
  const _PasswordForm();
  @override
  ConsumerState<_PasswordForm> createState() => _PasswordFormState();
}

class _PasswordFormState extends ConsumerState<_PasswordForm> {
  final _cur = TextEditingController(), _new = TextEditingController(), _cf = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _cur.dispose();
    _new.dispose();
    _cf.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final err = validatePasswordChange(_cur.text, _new.text, _cf.text);
    setState(() => _error = err);
    if (err != null) return;
    final uid = ref.read(authControllerProvider).user?.id;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).put<dynamic>('/users/$uid/change-password', data: {'current_password': _cur.text, 'new_password': _new.text});
      if (!mounted) return;
      Navigator.pop(context);
      showOk(context, 'Đổi mật khẩu thành công!');
    } catch (e) {
      if (mounted) setState(() => _error = '$e'.replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _field(String label, TextEditingController c, {bool autofocus = false}) => TextField(
    controller: c,
    obscureText: true,
    autofocus: autofocus,
    decoration: InputDecoration(labelText: label),
  );

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Text('Đổi mật khẩu', style: Theme.of(context).textTheme.titleMedium),
      if (_error != null) Text(_error!, style: const TextStyle(color: Color(0xFFB91C1C))),
      _field('Mật khẩu hiện tại', _cur, autofocus: true),
      _field('Mật khẩu mới (ít nhất 8 ký tự)', _new),
      _field('Xác nhận mật khẩu mới', _cf),
      FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu...' : 'Lưu')),
    ],
  );
}

class _TelegramForm extends ConsumerStatefulWidget {
  const _TelegramForm();
  @override
  ConsumerState<_TelegramForm> createState() => _TelegramFormState();
}

class _TelegramFormState extends ConsumerState<_TelegramForm> {
  late final _ctl = TextEditingController(text: '${ref.read(authControllerProvider).user?.raw['telegram_chat_id'] ?? ''}');
  bool _saving = false, _testing = false;
  (bool, String)? _result;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  String _err(Object e) => '$e'.replaceFirst('Exception: ', '');

  Future<void> _test() async {
    final id = _ctl.text.trim();
    if (id.isEmpty) return setState(() => _result = (false, 'Vui lòng nhập Telegram Chat ID trước.'));
    final user = ref.read(authControllerProvider).user;
    setState(() {
      _testing = true;
      _result = null;
    });
    try {
      await ref.read(apiProvider).post<dynamic>('/users/${user?.id}/test-telegram', data: {'telegram_chat_id': id, 'full_name': user?.fullName});
      if (mounted) setState(() => _result = (true, 'Đã gửi tin nhắn thử. Kiểm tra Telegram nhé!'));
    } catch (e) {
      if (mounted) setState(() => _result = (false, _err(e)));
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Future<void> _save() async {
    final uid = ref.read(authControllerProvider).user?.id;
    setState(() {
      _saving = true;
      _result = null;
    });
    try {
      await ref.read(apiProvider).put<dynamic>('/users/$uid/telegram', data: {'telegram_chat_id': _ctl.text.trim()});
      await ref.read(authControllerProvider.notifier).refreshMe();
      if (mounted) setState(() => _result = (true, 'Đã lưu Telegram Chat ID.'));
    } catch (e) {
      if (mounted) setState(() => _result = (false, _err(e)));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Text('Telegram nhận thông báo', style: Theme.of(context).textTheme.titleMedium),
      const Text(
        'Nhập Telegram Chat ID của bạn để nhận thông báo công việc qua Telegram. Bấm "Gửi thử" để kiểm tra trước khi lưu. Để trống rồi lưu = ngừng nhận.',
        style: TextStyle(color: Colors.grey),
      ),
      TextField(
        controller: _ctl,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(labelText: 'Telegram Chat ID'),
      ),
      if (_result != null) Text(_result!.$2, style: TextStyle(color: _result!.$1 ? const Color(0xFF15803D) : const Color(0xFFB91C1C))),
      Row(
        spacing: 8,
        children: [
          OutlinedButton(onPressed: _testing ? null : _test, child: Text(_testing ? 'Đang gửi...' : 'Gửi thử')),
          Expanded(
            child: FilledButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Đang lưu...' : 'Lưu')),
          ),
        ],
      ),
    ],
  );
}
