import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../auth/auth_controller.dart';

/// Bản app của `EditGuard` web: chỉ hiện nút/ô sửa khi người dùng có quyền ghi.
///
/// Quyền ghi lấy từ SERVER (vd `canEdit`/`permissions` trả kèm dữ liệu chi tiết HĐ) truyền
/// vào [allowed]; [perm] là quyền lớp A tùy chọn kiểm thêm phía client. Server vẫn là nơi
/// chặn thật (403/423) — widget này chỉ để không hiện nút vô dụng.
///
/// [locked] = HĐ đã Hoàn thành / bảng giá đã khóa → hiện mờ kèm [lockedReason] thay vì ẩn,
/// để người dùng biết vì sao không sửa được.
class EditGuard extends ConsumerWidget {
  const EditGuard({
    super.key,
    required this.child,
    this.allowed = true,
    this.perm,
    this.locked = false,
    this.lockedReason = 'Đang khóa, không sửa được',
  });

  final Widget child;
  final bool allowed;
  final String? perm;
  final bool locked;
  final String lockedReason;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final ok = allowed && (perm == null || (user?.has(perm!) ?? false));
    if (!ok) return const SizedBox.shrink();
    if (!locked) return child;
    return Tooltip(
      message: lockedReason,
      child: IgnorePointer(child: Opacity(opacity: 0.4, child: child)),
    );
  }
}
