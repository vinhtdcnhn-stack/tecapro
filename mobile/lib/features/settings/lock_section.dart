import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/app_lock.dart';

/// Công tắc "Khóa app bằng vân tay / khuôn mặt" trong Cài đặt.
class LockSection extends ConsumerWidget {
  const LockSection({super.key});

  Future<void> _toggle(BuildContext context, WidgetRef ref, bool on) async {
    final ctrl = ref.read(appLockProvider.notifier);
    if (!on) {
      await ctrl.disable();
      if (context.mounted) _snack(context, 'Đã tắt khóa ứng dụng.');
      return;
    }
    final r = await ctrl.enable();
    if (!context.mounted) return;
    _snack(context, switch (r) {
      AppLockResult.ok => 'Đã bật khóa. Mở app hoặc quay lại app sau hơn 1 phút sẽ phải mở khóa.',
      AppLockResult.notEnrolled => 'Máy chưa cài vân tay / khuôn mặt / mã khóa màn hình. Hãy cài trong Cài đặt của máy trước.',
      AppLockResult.unsupported => 'Máy này không hỗ trợ khóa bằng vân tay / khuôn mặt.',
      AppLockResult.failed => 'Chưa xác nhận được nên chưa bật khóa.',
    });
  }

  void _snack(BuildContext context, String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final enabled = ref.watch(appLockProvider.select((s) => s.enabled));
    return Card(
      child: SwitchListTile(
        secondary: const Icon(Icons.fingerprint),
        title: const Text('Khóa app bằng vân tay / khuôn mặt'),
        subtitle: const Text('Mở app, hoặc quay lại sau hơn 1 phút, phải mở khóa (dùng được cả mã PIN / hình vẽ của máy).'),
        isThreeLine: true,
        value: enabled,
        onChanged: (v) => _toggle(context, ref, v),
      ),
    );
  }
}
