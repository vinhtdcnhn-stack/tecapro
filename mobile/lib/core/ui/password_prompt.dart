import 'package:material_ui/material_ui.dart';

/// Hộp nhập lại mật khẩu để xác nhận thao tác nhạy cảm (mở khóa bảng giá / đợt hóa đơn…) —
/// bản app của `usePasswordPrompt` web. Trả mật khẩu đã nhập, hoặc null nếu hủy.
Future<String?> askPassword(BuildContext context, {required String title, required String message, String ok = 'Mở khóa'}) {
  final ctl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message),
          const SizedBox(height: 12),
          TextField(
            controller: ctl,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Mật khẩu'),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text), child: Text(ok)),
      ],
    ),
  );
}
