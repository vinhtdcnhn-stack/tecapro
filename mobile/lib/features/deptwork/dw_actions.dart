import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/pickers.dart';
import 'dw_data.dart';

/// Gọi 1 thao tác ghi việc phòng; lỗi → snackbar; xong làm mới bảng + chi tiết [taskId].
Future<bool> dwPost(BuildContext context, WidgetRef ref, Object? taskId, Future<void> Function(Api api) fn) async {
  try {
    await fn(ref.read(apiProvider));
    dwInvalidate(ref, taskId);
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}

/// Hộp nhập văn bản (lý do / ghi chú). [required] = bắt buộc nhập. Trả null khi hủy.
Future<String?> dwPromptText(BuildContext context, {required String title, required String label, required String ok, bool required = false}) async {
  final ctl = TextEditingController();
  final r = await showDialog<String>(
    context: context,
    useRootNavigator: true,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctl,
        autofocus: true,
        maxLines: 4,
        decoration: InputDecoration(labelText: label),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: Text(ok)),
      ],
    ),
  );
  // Không dispose ctl ngay: TextField còn sống trong lúc hộp thoại chạy hiệu ứng đóng.
  if (r == null || !context.mounted) return null;
  if (required && r.isEmpty) {
    showApiError(context, 'Vui lòng nhập ${label.toLowerCase()}.');
    return null;
  }
  return r;
}

/// Chuyển việc cho đồng nghiệp (cần người đó chấp nhận) — loại người đang nhận việc.
Future<void> dwHandoff(BuildContext context, WidgetRef ref, Json task, Json myAssignment) async {
  final members = await ref.read(dwMembersProvider.future);
  if (!context.mounted) return;
  final exclude = {for (final a in dwAssignees(task)) '${a['assignee_id']}'};
  final picked = await showSearchPicker(
    context,
    title: 'Chuyển việc cho',
    items: [
      for (final m in members)
        if (m['is_active'] != false && !exclude.contains('${m['user_id']}')) PickItem('${m['user_id']}', '${m['full_name']}'),
    ],
  );
  if (picked == null || picked.isEmpty || !context.mounted) return;
  final note = await dwPromptText(context, title: 'Chuyển việc', label: 'Ghi chú cho người nhận', ok: 'Chuyển');
  if (note == null || !context.mounted) return;
  final ok = await dwPost(
    context,
    ref,
    task['id'],
    (api) => api.post<dynamic>(
      '/dept-work/assignments/${myAssignment['id']}/handoff',
      data: {'to_user_id': int.tryParse(picked.first) ?? picked.first, 'note': note.isEmpty ? null : note},
    ),
  );
  if (ok && context.mounted) showOk(context, 'Đã gửi yêu cầu chuyển việc');
}

Future<void> dwEscalate(BuildContext context, WidgetRef ref, Json task) async {
  final note = await dwPromptText(context, title: 'Đẩy việc lên cấp trên', label: 'Lý do / vướng mắc', ok: 'Đẩy lên');
  if (note == null || !context.mounted) return;
  await dwPost(
    context,
    ref,
    task['id'],
    (api) => api.post<dynamic>('/dept-work/tasks/${task['id']}/escalate', data: {'note': note.isEmpty ? null : note}),
  );
}

Future<void> dwConfirmDone(BuildContext context, WidgetRef ref, Json task) async {
  if (!await confirm(context, 'Xác nhận công việc "${task['title']}" đã hoàn thành?', ok: 'Xác nhận') || !context.mounted) return;
  await dwPost(context, ref, task['id'], (api) => api.post<dynamic>('/dept-work/tasks/${task['id']}/completion/confirm'));
}

/// "Chưa đạt": bắt nhập lý do (vào dòng thời gian), việc về "Đang thực hiện".
Future<void> dwRejectDone(BuildContext context, WidgetRef ref, Json task) async {
  final reason = await dwPromptText(context, title: 'Trả lại — chưa đạt', label: 'Lý do chưa đạt', ok: 'Trả lại', required: true);
  if (reason == null || !context.mounted) return;
  await dwPost(context, ref, task['id'], (api) => api.post<dynamic>('/dept-work/tasks/${task['id']}/completion/reject', data: {'reason': reason}));
}
