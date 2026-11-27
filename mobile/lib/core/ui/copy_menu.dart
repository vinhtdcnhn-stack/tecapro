import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../config/server_config.dart';

/// Menu "Sao chép thông tin" khi ẤN GIỮ một bản ghi — bản app của `useCopyMenu` web.
/// [text] là đoạn mô tả gọn (đường dẫn HĐ + số liệu chính) để dán vào chat; [link] là
/// path nội bộ (vd `/qlda/12?tab=contract-tasks&taskId=5`) → nối dòng `🔗 <server><path>`,
/// người nhận mở trên web hoặc app đều nhảy đúng chỗ. [extra] thêm mục riêng của màn.
///
/// Mọi danh sách bản ghi trong app phải bọc từng dòng/thẻ bằng widget này.
class CopyMenu extends ConsumerWidget {
  const CopyMenu({super.key, required this.child, required this.title, required this.text, this.link, this.extra = const []});

  final Widget child;
  final String title;
  final String Function() text;
  final String? link;
  final List<CopyMenuAction> extra;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPress: () {
        HapticFeedback.mediumImpact();
        showCopyMenu(context, ref, title: title, text: text(), link: link, extra: extra);
      },
      child: child,
    );
  }
}

class CopyMenuAction {
  const CopyMenuAction(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
}

/// URL tuyệt đối tới [path] trên server hiện tại (web và app dùng chung đường dẫn).
/// [path] đã tuyệt đối (http…) thì giữ nguyên — [showCopyMenu] gọi lại hàm này cho `link`.
String absLink(WidgetRef ref, String path) => path.startsWith(RegExp('https?://')) ? path : '${ref.read(serverConfigProvider)}$path';

Future<void> showCopyMenu(
  BuildContext context,
  WidgetRef ref, {
  required String title,
  required String text,
  String? link,
  List<CopyMenuAction> extra = const [],
}) {
  final full = link == null ? text : '$text\n🔗 ${absLink(ref, link)}';
  return showModalBottomSheet<void>(
    useRootNavigator: true,
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(ctx).textTheme.titleSmall),
          ),
          ListTile(
            leading: const Icon(Icons.copy_all_outlined),
            title: const Text('Sao chép thông tin'),
            onTap: () async {
              await Clipboard.setData(ClipboardData(text: full));
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép')));
            },
          ),
          if (link != null)
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('Sao chép đường dẫn'),
              onTap: () async {
                await Clipboard.setData(ClipboardData(text: absLink(ref, link)));
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Đã sao chép đường dẫn')));
              },
            ),
          for (final a in extra)
            ListTile(
              leading: Icon(a.icon),
              title: Text(a.label),
              onTap: () {
                Navigator.pop(ctx);
                a.onTap();
              },
            ),
        ],
      ),
    ),
  );
}

/// Trích path nội bộ từ văn bản đã chép / URL dán vào (giống `parseDeepLink` web):
/// ưu tiên dòng `🔗`, rồi URL tuyệt đối, rồi path `/qlda/<id>` hoặc `/cong-viec/dau-thau/goi/<id>`.
String? parseDeepLink(String? text) {
  final t = text ?? '';
  var raw = RegExp(r'🔗\s*(\S+)').firstMatch(t)?.group(1);
  raw ??=
      RegExp(r'https?://\S+').firstMatch(t)?.group(0) ??
      RegExp(r'/qlda/\d+(?:\?\S*)?').firstMatch(t)?.group(0) ??
      RegExp(r'/cong-viec/dau-thau/goi/\d+(?:\?\S*)?').firstMatch(t)?.group(0);
  if (raw == null) return null;
  if (RegExp(r'^https?://', caseSensitive: false).hasMatch(raw)) {
    final u = Uri.tryParse(raw);
    if (u == null) return null;
    return u.hasQuery ? '${u.path}?${u.query}' : u.path;
  }
  return raw.startsWith('/') ? raw : null;
}
