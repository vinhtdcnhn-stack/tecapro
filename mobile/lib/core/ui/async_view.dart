import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/api_exception.dart';

/// Hiển thị một [AsyncValue] theo 3 trạng thái thống nhất toàn app: đang tải / lỗi (kèm nút
/// Thử lại, phân biệt "không có quyền" với lỗi mạng) / có dữ liệu. Khi đang tải lại mà đã có
/// dữ liệu cũ thì vẫn hiện dữ liệu cũ (không nháy trắng).
class AsyncView<T> extends StatelessWidget {
  const AsyncView({super.key, required this.value, required this.data, this.onRetry});

  final AsyncValue<T> value;
  final Widget Function(T data) data;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    if (value.hasValue) return data(value.requireValue);
    if (value.hasError) return ErrorView(error: value.error!, onRetry: onRetry);
    return const Center(child: CircularProgressIndicator());
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final forbidden = error is ApiException && (error as ApiException).isForbidden;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(forbidden ? Icons.lock_outline : Icons.cloud_off_outlined, size: 48, color: Theme.of(context).colorScheme.outline),
            const SizedBox(height: 12),
            Text(forbidden ? 'Bạn không có quyền xem mục này.' : errorText(error), textAlign: TextAlign.center),
            if (onRetry != null && !forbidden) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: onRetry, icon: const Icon(Icons.refresh), label: const Text('Thử lại')),
            ],
          ],
        ),
      ),
    );
  }
}

class EmptyView extends StatelessWidget {
  const EmptyView({super.key, this.message = 'Chưa có dữ liệu', this.icon = Icons.inbox_outlined});
  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: Theme.of(context).colorScheme.outline),
          const SizedBox(height: 8),
          Text(message, style: TextStyle(color: Theme.of(context).colorScheme.outline)),
        ],
      ),
    ),
  );
}

String errorText(Object e) => e is ApiException
    ? e.message
    : e is String
    ? e
    : 'Đã có lỗi xảy ra: $e';

/// Báo lỗi thao tác ghi bằng SnackBar. 409 (người khác vừa sửa) gợi ý tải lại; 423 (đang khóa).
void showApiError(BuildContext context, Object e, {VoidCallback? onReload}) {
  final conflict = e is ApiException && e.isConflict;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(errorText(e)),
      duration: Duration(seconds: conflict ? 8 : 4),
      action: conflict && onReload != null ? SnackBarAction(label: 'Tải lại', onPressed: onReload) : null,
    ),
  );
}

void showOk(BuildContext context, String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

/// Hộp thoại xác nhận (xóa, khóa…). Trả true khi người dùng đồng ý.
Future<bool> confirm(BuildContext context, String message, {String ok = 'Đồng ý', bool danger = false}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
        FilledButton(
          style: danger ? FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error) : null,
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(ok),
        ),
      ],
    ),
  );
  return r ?? false;
}
