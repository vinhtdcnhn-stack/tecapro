import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/ui/async_view.dart';
import 'td_data.dart';
import 'td_item_form.dart';

/// Mẫu checklist dùng chung (bản app của `TenderChecklistTemplate`): Trưởng ban thêm / sửa /
/// xóa đầu việc mẫu (có việc con); người làm thầu bấm "Áp dụng mẫu" ở tab Checklist của gói.
class TenderTemplateView extends ConsumerWidget {
  const TenderTemplateView({super.key, required this.canEdit});
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> edit({Json? item, String? parentId}) async {
      if (await openTenderItemForm(context, item: item, parentId: parentId)) ref.invalidate(tenderTemplateProvider);
    }

    return AsyncView<List<Json>>(
      value: ref.watch(tenderTemplateProvider),
      onRetry: () => ref.invalidate(tenderTemplateProvider),
      data: (items) {
        final tree = tdTree(items);
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: canEdit
              ? FloatingActionButton.extended(heroTag: 'td-tpl-add', onPressed: edit, icon: const Icon(Icons.add), label: const Text('Thêm đầu việc'))
              : null,
          body: RefreshIndicator(
            onRefresh: () async => ref.invalidate(tenderTemplateProvider),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Bộ đầu việc chuẩn dùng chung (${items.length} đầu việc). Khi mở một gói thầu, bấm "Áp dụng mẫu" ở tab Checklist '
                    'để đổ toàn bộ vào gói, sau đó thêm/bớt và giao người phụ trách.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                if (tree.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: EmptyView(message: 'Mẫu đang trống. Thêm các đầu việc thường gặp để tái dùng cho mọi gói thầu.'),
                  ),
                for (final (it, level) in tree)
                  ListTile(
                    contentPadding: EdgeInsets.only(left: 16 + level * 20.0, right: 4),
                    leading: Icon(level == 0 ? Icons.checklist : Icons.subdirectory_arrow_right, size: 20),
                    title: Text('${it['title'] ?? ''}'),
                    subtitle: Text(
                      [
                        if ('${it['department_name'] ?? ''}'.isNotEmpty) '${it['department_name']}',
                        if ('${it['description'] ?? ''}'.isNotEmpty) '${it['description']}',
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: canEdit
                        ? PopupMenuButton<String>(
                            onSelected: (v) async {
                              switch (v) {
                                case 'child':
                                  await edit(parentId: '${it['id']}');
                                case 'edit':
                                  await edit(item: it);
                                case 'delete':
                                  final ok = await confirm(context, 'Xoá đầu việc mẫu "${it['title']}" (và các việc con)?', ok: 'Xóa', danger: true);
                                  if (!ok || !context.mounted) return;
                                  if (await tdRun(context, () => ref.read(apiProvider).delete<dynamic>('/tender/checklist-template/${it['id']}'))) {
                                    ref.invalidate(tenderTemplateProvider);
                                  }
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'child', child: Text('Thêm việc con')),
                              PopupMenuItem(value: 'edit', child: Text('Sửa')),
                              PopupMenuItem(value: 'delete', child: Text('Xóa')),
                            ],
                          )
                        : null,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
