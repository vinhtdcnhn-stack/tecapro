import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/pickers.dart';
import 'task_logic.dart';

/// Công việc của một HĐ bán (`GET /contracts/:id/tasks`, có unread_count/attachments/dependencies).
final contractTasksProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, cid) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contracts/$cid/tasks');
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Dòng thời gian trao đổi của một việc (GET tự ghi mốc đã đọc ở server).
final taskEntriesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, taskId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/tasks/$taskId/entries');
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Nhật ký giao/chuyển việc.
final taskAssignLogProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, taskId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/tasks/$taskId/assignment-log');
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Gọi một thao tác ghi; lỗi → snackbar. Trả true khi thành công.
Future<bool> runTaskAction(BuildContext context, WidgetRef ref, Future<void> Function(Api api) fn) async {
  try {
    await fn(ref.read(apiProvider));
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}

/// Đổi trạng thái (người được giao chọn "Hoàn thành" → server gắn cờ chờ xác nhận).
Future<bool> changeTaskStatus(BuildContext context, WidgetRef ref, Json t, String status) =>
    runTaskAction(context, ref, (api) => api.patch<dynamic>('/tasks/${t['id']}/status', data: {'status': status}));

Future<bool> confirmTaskDone(BuildContext context, WidgetRef ref, Json t) async {
  if (!await confirm(context, 'Xác nhận công việc "${t['title']}" đã hoàn thành?', ok: 'Xác nhận')) return false;
  if (!context.mounted) return false;
  return runTaskAction(context, ref, (api) => api.post<dynamic>('/tasks/${t['id']}/completion/confirm'));
}

/// "Chưa đạt": bắt nhập lý do (vào dòng thời gian), việc về "Đang thực hiện".
Future<bool> rejectTaskDone(BuildContext context, WidgetRef ref, Json t) async {
  final ctl = TextEditingController();
  final reason = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Trả lại — chưa đạt'),
      content: TextField(
        controller: ctl,
        autofocus: true,
        maxLines: 4,
        decoration: InputDecoration(labelText: 'Lý do chưa đạt', hintText: 'Nêu rõ cần làm lại gì cho "${t['title']}"'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
        FilledButton(onPressed: () => Navigator.pop(ctx, ctl.text.trim()), child: const Text('Trả lại')),
      ],
    ),
  );
  if (reason == null || !context.mounted) return false;
  if (reason.isEmpty) {
    showApiError(context, 'Vui lòng nhập lý do chưa đạt.');
    return false;
  }
  return runTaskAction(context, ref, (api) => api.post<dynamic>('/tasks/${t['id']}/completion/reject', data: {'reason': reason}));
}

Future<bool> deleteTask(BuildContext context, WidgetRef ref, Json t) async {
  if (!await confirm(context, 'Xóa công việc "${t['title']}"?', ok: 'Xóa', danger: true)) return false;
  if (!context.mounted) return false;
  return runTaskAction(context, ref, (api) => api.delete<dynamic>('/tasks/${t['id']}'));
}

/// Chọn trạng thái mới cho một việc.
Future<String?> pickTaskStatus(BuildContext context, Json t) => showModalBottomSheet<String>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  builder: (ctx) => SafeArea(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in taskStatuses)
          ListTile(
            leading: Icon(s == t['status'] ? Icons.radio_button_checked : Icons.radio_button_off, color: taskStatusColor(s).$2),
            title: Text(s),
            onTap: () => Navigator.pop(ctx, s),
          ),
      ],
    ),
  ),
);

(Color, Color) taskStatusColor(Object? s) => switch ('$s') {
  'Chờ xử lý' => (const Color(0xFFF3F4F6), const Color(0xFF6B7280)),
  'Đang thực hiện' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  'Hoàn thành' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  _ => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
};

Color taskPriorityColor(Object? p) => switch ('$p') {
  'Thấp' => const Color(0xFF6B7280),
  'Bình thường' => const Color(0xFF2563EB),
  'Cao' => const Color(0xFFD97706),
  _ => const Color(0xFFDC2626),
};

/// Hộp "Chuyển việc": chọn phòng ban (lọc) + người nhận + lý do → PUT /tasks/:id/transfer.
/// Trả true khi đã chuyển (nếu server tự thêm người nhận vào Kỹ thuật HĐ thì [onTechAdded]).
Future<bool> transferTask(BuildContext context, WidgetRef ref, Json t, {VoidCallback? onTechAdded}) async {
  final users = await ref.read(usersProvider.future);
  final depts = await ref.read(departmentsProvider.future);
  if (!context.mounted) return false;
  final uid = ref.read(userIdProvider);
  final res = await showDialog<({String? dept, String to, String note})>(
    context: context,
    builder: (ctx) => _TransferDialog(task: t, users: users, depts: depts, uid: uid),
  );
  if (res == null || !context.mounted) return false;
  var techAdded = false;
  final ok = await runTaskAction(context, ref, (api) async {
    final r = await api.put<dynamic>('/tasks/${t['id']}/transfer', data: {'assigned_to': res.to, 'department_id': res.dept, 'note': res.note});
    techAdded = r is Map && r['added_to_technical'] == true;
  });
  if (ok && techAdded) onTechAdded?.call();
  return ok;
}

class _TransferDialog extends StatefulWidget {
  const _TransferDialog({required this.task, required this.users, required this.depts, required this.uid});
  final Json task;
  final List<Json> users, depts;
  final int? uid;
  @override
  State<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends State<_TransferDialog> {
  late String? _dept = widget.task['department_id'] == null ? null : '${widget.task['department_id']}';
  String? _to;
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cands = [
      for (final u in widget.users)
        if ('${u['id']}' != '${widget.uid}' &&
            '${u['id']}' != '${widget.task['assigned_to']}' &&
            isUserActive(u) &&
            (_dept == null || '${u['department_id']}' == _dept))
          u,
    ];
    return AlertDialog(
      title: const Text('Chuyển việc'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('"${widget.task['title']}" — đang giao: ${widget.task['assigned_to_name'] ?? 'Chưa giao'}', style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 12),
            PickField(
              label: 'Phòng ban (lọc người nhận)',
              items: [const PickItem('', 'Tất cả phòng ban'), for (final d in widget.depts) PickItem('${d['id']}', '${d['name']}')],
              value: _dept ?? '',
              onChanged: (v) => setState(() {
                _dept = v.isEmpty ? null : v;
                _to = null;
              }),
            ),
            const SizedBox(height: 12),
            PickField(
              label: 'Người nhận',
              items: [for (final u in cands) PickItem('${u['id']}', userLabel(u))],
              value: _to,
              onChanged: (v) => setState(() => _to = v),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Lý do / ghi chú (tùy chọn)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        FilledButton(
          onPressed: _to == null ? null : () => Navigator.pop(context, (dept: _dept, to: _to!, note: _note.text.trim())),
          child: const Text('Chuyển'),
        ),
      ],
    );
  }
}
