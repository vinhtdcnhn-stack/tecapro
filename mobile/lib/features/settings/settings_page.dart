import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/config/server_config.dart';
import '../../core/push/push_service.dart';
import 'account_section.dart';
import 'cert_section.dart';
import 'lock_section.dart';

final _appVersionProvider = FutureProvider<String>((ref) async {
  final i = await PackageInfo.fromPlatform();
  return '${i.version} (${i.buildNumber})';
});

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất?'),
        content: const Text('Máy này sẽ ngừng nhận thông báo cho tới khi bạn đăng nhập lại.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Đăng xuất')),
        ],
      ),
    );
    if (ok == true) await ref.read(authControllerProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final server = ref.watch(serverConfigProvider);
    final pushOn = ref.watch(firebaseReadyProvider);
    final version = ref.watch(_appVersionProvider).value ?? '';
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(user?.fullName ?? ''),
            subtitle: Text([user?.email, user?.positionName].whereType<String>().join('\n')),
            isThreeLine: user?.positionName != null,
          ),
        ),
        const AccountSection(),
        const LockSection(),
        Card(
          child: Column(
            children: [
              ListTile(leading: const Icon(Icons.dns_outlined), title: const Text('Máy chủ'), subtitle: Text(server)),
              ListTile(
                leading: Icon(pushOn ? Icons.notifications_active_outlined : Icons.notifications_off_outlined),
                title: const Text('Thông báo đẩy'),
                subtitle: Text(pushOn ? 'Đang bật' : 'Chưa cấu hình trên bản app này'),
              ),
              ListTile(leading: const Icon(Icons.info_outline), title: const Text('Phiên bản'), subtitle: Text(version)),
            ],
          ),
        ),
        const CertSection(),
        const SizedBox(height: 16),
        OutlinedButton.icon(onPressed: () => _logout(context, ref), icon: const Icon(Icons.logout), label: const Text('Đăng xuất')),
      ],
    );
  }
}
