import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/brand/brand.dart';
import '../../core/security/app_lock.dart';

/// Màn che toàn bộ app khi đang khóa. Đặt chồng lên router (không thay thế) để mở khóa
/// xong người dùng quay lại đúng màn đang xem.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  String? _message;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    // Hiện hộp thoại vân tay ngay khi màn khóa xuất hiện.
    WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
  }

  Future<void> _unlock() async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final r = await ref.read(appLockProvider.notifier).unlock();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = switch (r) {
        AppLockResult.ok => null,
        AppLockResult.notEnrolled =>
          'Máy chưa cài vân tay / khuôn mặt / mã khóa màn hình. Hãy cài trong Cài đặt của máy, hoặc đăng xuất rồi đăng nhập lại bằng mật khẩu.',
        AppLockResult.unsupported => 'Máy không hỗ trợ mở khóa sinh trắc học. Đăng xuất rồi đăng nhập lại bằng mật khẩu.',
        AppLockResult.failed => 'Chưa mở khóa được. Bấm "Mở khóa" để thử lại.',
      };
    });
  }

  Future<void> _logout() async {
    await ref.read(authControllerProvider.notifier).logout();
    await ref.read(appLockProvider.notifier).disable();
  }

  @override
  Widget build(BuildContext context) {
    final brand = ref.watch(brandProvider).value ?? Brand.fallback;
    final user = ref.watch(authControllerProvider).user;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 64, color: Theme.of(context).colorScheme.primary),
                const SizedBox(height: 16),
                Text(brand.name, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
                if (user != null) ...[
                  const SizedBox(height: 4),
                  Text(user.fullName, style: Theme.of(context).textTheme.bodyMedium),
                ],
                const SizedBox(height: 8),
                const Text('Ứng dụng đang khóa', textAlign: TextAlign.center),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _busy ? null : _unlock,
                  icon: const Icon(Icons.fingerprint),
                  label: const Text('Mở khóa'),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 16),
                  Text(_message!, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                const SizedBox(height: 24),
                TextButton(onPressed: _busy ? null : _logout, child: const Text('Đăng xuất')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
