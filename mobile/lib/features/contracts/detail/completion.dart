import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/ui/async_view.dart';
import '../contract_data.dart';

/// Chốt "Hoàn thành" / mở lại "Đang thực hiện" (`PATCH /contracts/:id/status`) — chỉ TP/PP
/// Ban Triển khai Dự án + admin (`canToggleCompletion`, server kiểm tra lại). HĐ Hoàn thành
/// bị khóa mọi ghi (trigger mig 108) trừ phiếu/nhật ký bảo hành.
Future<void> toggleCompletion(BuildContext context, WidgetRef ref, ContractScope s, String target) async {
  final msg = target == 'Completed'
      ? 'Chuyển hợp đồng ${s.contractNo} sang "Hoàn thành"?\n\nSau khi chuyển, KHÔNG AI sửa được bất kỳ nội dung nào '
            'của hợp đồng (bảng giá, tiến độ, công nợ, công việc, tài liệu, HĐ nhập...) — chỉ còn ghi được phiếu bảo hành. '
            'Muốn sửa phải chuyển về "Đang thực hiện".'
      : 'Mở lại hợp đồng ${s.contractNo} về "Đang thực hiện"?\n\nMọi người có quyền sẽ sửa được nội dung hợp đồng trở lại.';
  if (!await confirm(context, msg, ok: target == 'Completed' ? 'Chuyển sang Hoàn thành' : 'Mở lại')) return;
  try {
    await ref.read(apiProvider).patch<dynamic>('/contracts/${s.id}/status', data: {'status': target});
    invalidateContract(ref, s.id);
  } catch (e) {
    if (context.mounted) showApiError(context, e);
  }
}

/// Dải báo khóa hiện trên MỌI tab khi HĐ đã Hoàn thành (+ nút mở lại cho người có quyền).
class CompletedBanner extends ConsumerWidget {
  const CompletedBanner({super.key, required this.scope});
  final ContractScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!scope.frozen) return const SizedBox.shrink();
    return Container(
      color: const Color(0xFFFEF3C7),
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        children: [
          const Expanded(
            child: Text(
              '🔒 Hợp đồng đã Hoàn thành — mọi nội dung đã bị khóa (trừ phiếu bảo hành).',
              style: TextStyle(color: Color(0xFF92400E), fontSize: 13),
            ),
          ),
          if (scope.canToggleCompletion) TextButton(onPressed: () => toggleCompletion(context, ref, scope, 'Active'), child: const Text('↩ Mở lại')),
        ],
      ),
    );
  }
}
