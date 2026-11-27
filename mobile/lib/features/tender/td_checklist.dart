import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'td_data.dart';
import 'td_item_form.dart';
import 'td_item_page.dart';

/// Tab "Checklist công việc" (bản app của `TenderChecklistTab`): thanh tiến độ, cây đầu việc;
/// người làm thầu / Trưởng ban áp mẫu, thêm đầu việc. Chạm đầu việc mở trang chi tiết (trạng
/// thái, tệp sản phẩm + curate review, dòng thời gian trao đổi).
class TenderChecklistTab extends ConsumerWidget {
  const TenderChecklistTab({super.key, required this.tender, required this.canEdit});
  final Json tender;
  final bool canEdit;

  String get _id => '${tender['id']}';

  Future<void> _applyTemplate(BuildContext context, WidgetRef ref, bool hasItems) async {
    final msg = hasItems
        ? 'Checklist đã có đầu việc. Áp mẫu sẽ THÊM toàn bộ đầu việc mẫu vào cuối danh sách. Tiếp tục?'
        : 'Đổ toàn bộ đầu việc từ mẫu chuẩn vào checklist?';
    if (!await confirm(context, msg, ok: 'Áp dụng') || !context.mounted) return;
    if (await tdRun(context, () => ref.read(apiProvider).post<dynamic>('/tender/$_id/checklist/apply-template'))) tdInvalidate(ref, _id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AsyncView<List<Json>>(
      value: ref.watch(tenderChecklistProvider(_id)),
      onRetry: () => ref.invalidate(tenderChecklistProvider(_id)),
      data: (items) {
        final tree = tdTree(items);
        final pct = tdProgress(items);
        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(tenderChecklistProvider(_id)),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: LinearProgressIndicator(value: pct / 100, minHeight: 10, color: const Color(0xFF16A34A)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('$pct% hoàn thành', style: const TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              if (canEdit)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.playlist_add),
                        label: const Text('Áp dụng mẫu'),
                        onPressed: () => _applyTemplate(context, ref, items.isNotEmpty),
                      ),
                      FilledButton.tonalIcon(
                        icon: const Icon(Icons.add),
                        label: const Text('Thêm đầu việc'),
                        onPressed: () async {
                          if (await openTenderItemForm(context, tenderId: _id)) tdInvalidate(ref, _id);
                        },
                      ),
                    ],
                  ),
                ),
              if (tree.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: EmptyView(message: 'Chưa có đầu việc nào.'),
                ),
              for (final (it, level) in tree) _ItemTile(item: it, level: level, tender: tender, canEdit: canEdit),
            ],
          ),
        );
      },
    );
  }
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.level, required this.tender, required this.canEdit});
  final Json item;
  final int level;
  final Json tender;
  final bool canEdit;

  @override
  Widget build(BuildContext context) {
    final it = item;
    final rb = tdReviewBadge(it['review_status']);
    final locked = it['review_status'] == 'approved';
    final meta = [
      if ('${it['department_name'] ?? ''}'.isNotEmpty) '${it['department_name']}',
      '${it['assignee_name'] ?? 'Chưa giao'}',
      if (it['due_date'] != null) 'Hạn ${fmtDate(it['due_date'])}',
      if (toNum(it['rework_count']) > 0) '🔁 Sửa lần ${toNum(it['rework_count']).toInt()}',
      if (toNum(it['attachment_count']) > 0) '📎 ${toNum(it['attachment_count']).toInt()}',
    ];
    return CopyMenu(
      title: '${it['title'] ?? ''}',
      text: () => tdItemCopyText(it, '${tender['package_name'] ?? ''}'),
      link: '/viec-dau-thau/${it['id']}',
      child: ListTile(
        contentPadding: EdgeInsets.only(left: 16 + level * 20.0, right: 12),
        tileColor: locked ? const Color(0x1416A34A) : null,
        leading: Icon(level == 0 ? Icons.checklist : Icons.subdirectory_arrow_right, size: 20),
        title: Text('${locked ? '🔒 ' : ''}${it['title'] ?? ''}'),
        subtitle: Text(meta.join(' · ')),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            CinPill('${it['status'] ?? ''}', tdItemStatusColor(it['status'])),
            if (rb != null) ...[const SizedBox(height: 3), CinPill(rb.$1, rb.$2)],
          ],
        ),
        onTap: () => openTenderItem(context, '${it['id']}', tender: tender, canEditTender: canEdit),
      ),
    );
  }
}
