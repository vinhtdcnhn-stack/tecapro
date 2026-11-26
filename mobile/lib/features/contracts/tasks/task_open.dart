import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../contract_data.dart' show ContractScope;
import '../progress/progress_view.dart' show bbTypesProvider, progressRowsProvider;
import 'task_data.dart';
import 'task_form_sheet.dart';
import 'task_logic.dart';

/// Nạp đủ ngữ cảnh (danh sách việc, mốc biên bản, loại BB) rồi mở form thêm/sửa việc HĐ.
/// Lưu xong → làm mới danh sách việc; trả việc đã lưu (null nếu hủy).
Future<Json?> openTaskForm(
  BuildContext context,
  WidgetRef ref,
  ContractScope s, {
  Json? task,
  Json? parent,
  ({String title, String description})? defaults,
}) async {
  final List<Json> tasks, milestones, bbTypes;
  try {
    tasks = await ref.read(contractTasksProvider(s.id).future);
    milestones = await ref.read(progressRowsProvider('/contracts/${s.id}/progress').future);
    bbTypes = await ref.read(bbTypesProvider.future);
  } catch (_) {
    return null;
  }
  if (!context.mounted) return null;
  final saved = await showTaskForm(
    context,
    contractId: s.id,
    tasks: tasks,
    milestones: milestones,
    bbTypes: bbTypes,
    task: task,
    parent: parent,
    defaults: defaults,
    canAttach: s.canEdit, // server: tải/xóa đính kèm việc chỉ PM/admin
  );
  if (saved != null) ref.invalidate(contractTasksProvider(s.id));
  return saved;
}
