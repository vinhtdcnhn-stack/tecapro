import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/data/common_providers.dart';
import '../../core/live/live_counts.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/timeline.dart';
import 'td_data.dart';

/// Dòng thời gian trao đổi của 1 đầu việc thầu (bản app của `TenderChecklistTimeline`): báo cáo ·
/// chỉ đạo · quyết định · trao đổi + ảnh, mới nhất lên đầu. [manage] = Trưởng ban / người làm
/// thầu của gói (được đăng chỉ đạo/quyết định); người được giao đăng báo cáo / trao đổi.
class TenderItemTimeline extends ConsumerWidget {
  const TenderItemTimeline({super.key, required this.item, required this.manage});
  final Json item;
  final bool manage;

  String get _id => '${item['id']}';

  Future<void> _post(WidgetRef ref, String type, String content, List<PlatformFile> files) async {
    final api = ref.read(apiProvider);
    final e = await api.post<Map>('/tender/checklist/$_id/entries', data: {'entry_type': type, 'content': content.isEmpty ? '📷 Hình ảnh' : content});
    for (final f in files) {
      await api.upload<dynamic>(
        '/tender/checklist-entries/${e['id']}/images',
        files: {
          'image': [(f.name, await f.readAsBytes())],
        },
      );
    }
    ref.invalidate(tenderEntriesProvider(_id));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final uid = ref.watch(userIdProvider);
    // GET đã ghi mốc đọc ở server → làm mới badge "chưa đọc" ngay, không chờ vòng long-poll.
    ref.listen(tenderEntriesProvider(_id), (_, next) {
      if (next case AsyncData()) ref.read(liveCountsProvider.notifier).refresh();
    });
    return AsyncView<List<Json>>(
      value: ref.watch(tenderEntriesProvider(_id)),
      onRetry: () => ref.invalidate(tenderEntriesProvider(_id)),
      data: (list) {
        return TimelineView(
          entries: [for (final j in list) TimelineEntry.fromJson(j)],
          allowedTypes: tdEntryTypes(item, uid, manage),
          onPost: (type, content, files) => _post(ref, type, content, files),
          onDelete: (e) async {
            if (!await confirm(context, 'Xóa nội dung này khỏi dòng thời gian?', ok: 'Xóa', danger: true)) return;
            try {
              await ref.read(apiProvider).delete<dynamic>('/tender/checklist-entries/${e.id}');
              ref.invalidate(tenderEntriesProvider(_id));
            } catch (err) {
              if (context.mounted) showApiError(context, err);
            }
          },
        );
      },
    );
  }
}
