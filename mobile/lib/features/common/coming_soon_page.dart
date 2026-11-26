import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/config/server_config.dart';

/// Màn chưa chuyển lên app (trong lúc phát triển). Nút mở đúng trang đó trên trình duyệt.
/// Sẽ không còn trước khi phát hành — xem docs/mobile-parity.md.
class ComingSoonPage extends ConsumerWidget {
  const ComingSoonPage({super.key, required this.title, required this.webPath});
  final String title;
  final String webPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final base = ref.watch(serverConfigProvider) ?? '';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.construction, size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            const Text('Màn hình này đang được chuyển lên ứng dụng.', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              icon: const Icon(Icons.open_in_browser),
              label: const Text('Mở trên web'),
              onPressed: () => launchUrl(Uri.parse('$base$webPath'), mode: LaunchMode.externalApplication),
            ),
          ],
        ),
      ),
    );
  }
}
