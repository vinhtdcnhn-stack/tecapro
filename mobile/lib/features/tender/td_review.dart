import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/files/documents_browser.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'td_data.dart';
import 'td_item_form.dart';

/// Tab "Review & Comment" (bản app của `TenderReviewTab`): duyệt theo từng đầu việc đã gửi.
/// Xem bản gửi review (chỉ đọc, đã áp loại / thay thế), lịch sử kết luận; Trưởng ban kết luận
/// Đạt / Trả lại (bắt buộc lý do) hoặc thu hồi kết luận đã duyệt.
class TenderReviewTab extends ConsumerWidget {
  const TenderReviewTab({super.key, required this.tenderId, required this.head});
  final String tenderId;
  final bool head;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView<List<Json>>(
    value: ref.watch(tenderReviewProvider(tenderId)),
    onRetry: () => ref.invalidate(tenderReviewProvider(tenderId)),
    data: (items) => RefreshIndicator(
      onRefresh: () async => ref.invalidate(tenderReviewProvider(tenderId)),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: [
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: EmptyView(message: 'Chưa có đầu việc nào được gửi review.'),
            ),
          for (final it in items) _ReviewCard(tenderId: tenderId, item: it, head: head),
        ],
      ),
    ),
  );
}

class _ReviewCard extends ConsumerWidget {
  const _ReviewCard({required this.tenderId, required this.item, required this.head});
  final String tenderId;
  final Json item;
  final bool head;

  Future<void> _decide(BuildContext context, WidgetRef ref, bool pass) async {
    final comment = await tdAskText(
      context,
      pass ? 'Kết luận ĐẠT' : 'Trả lại đầu việc',
      label: pass ? 'Nhận xét (có thể bỏ trống)' : 'Lý do trả lại',
      required: !pass,
    );
    if (comment == null || !context.mounted) return;
    final ok = await tdRun(
      context,
      () => ref
          .read(apiProvider)
          .post<dynamic>('/tender/checklist/${item['id']}/review/decide', data: {'conclusion': pass ? 'pass' : 'fail', 'comment': comment}),
    );
    if (ok) tdInvalidate(ref, tenderId);
  }

  Future<void> _reopen(BuildContext context, WidgetRef ref) async {
    final comment = await tdAskText(context, 'Thu hồi kết luận đã duyệt', label: 'Lý do (lưu lịch sử, có thể bỏ trống)', required: false);
    if (comment == null || !context.mounted) return;
    final ok = await tdRun(
      context,
      () => ref.read(apiProvider).post<dynamic>('/tender/checklist/${item['id']}/review/reopen', data: {'comment': comment}),
    );
    if (ok) tdInvalidate(ref, tenderId);
  }

  void _openDocs(BuildContext context) => Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(
      builder: (_) => Scaffold(
        appBar: AppBar(title: Text('Bản review: ${item['title'] ?? ''}')),
        body: DocumentsBrowser(resource: 'tender/checklist/${item['id']}/docs', canEdit: false, allowRootUpload: true),
      ),
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final it = item;
    final rb = tdReviewBadge(it['review_status']) ?? tdReviewBadge('pending')!;
    final files = it['files'] as List? ?? const [];
    final reviews = [for (final r in (it['reviews'] as List? ?? const [])) Map<String, dynamic>.from(r as Map)];
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12.5);
    final meta = [
      if ('${it['department_name'] ?? ''}'.isNotEmpty) '${it['department_name']}',
      if ('${it['assignee_name'] ?? ''}'.isNotEmpty) '${it['assignee_name']}',
      if ('${it['submitted_by_name'] ?? ''}'.isNotEmpty) 'gửi: ${it['submitted_by_name']}',
      if (it['review_submitted_at'] != null) fmtDate(it['review_submitted_at']),
    ];
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${it['title'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                CinPill(rb.$1, rb.$2),
              ],
            ),
            const SizedBox(height: 2),
            Text(meta.join(' · '), style: muted),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                icon: const Icon(Icons.folder_open_outlined, size: 18),
                label: Text('Xem bản gửi review (${files.length} tệp)'),
                onPressed: () => _openDocs(context),
              ),
            ),
            for (final r in reviews)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    switch (r['conclusion']) {
                      'pass' => const CinPill('Đạt', (Color(0xFFDCFCE7), Color(0xFF15803D))),
                      'reopen' => const CinPill('Thu hồi duyệt', (Color(0xFFE0E7FF), Color(0xFF4338CA))),
                      _ => const CinPill('Trả lại', (Color(0xFFFEE2E2), Color(0xFFB91C1C))),
                    },
                    if ('${r['comment'] ?? ''}'.isNotEmpty) Text('${r['comment']}'),
                    Text('${r['reviewer_name'] ?? ''} · ${fmtDate(r['created_at'])}', style: muted),
                  ],
                ),
              ),
            if (head && it['review_status'] == 'pending')
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 8,
                  alignment: WrapAlignment.end,
                  children: [
                    OutlinedButton(onPressed: () => _decide(context, ref, false), child: const Text('Trả lại')),
                    FilledButton(onPressed: () => _decide(context, ref, true), child: const Text('Đạt')),
                  ],
                ),
              ),
            if (it['review_status'] == 'approved')
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text('✓ Đầu việc đã được duyệt Đạt.', style: TextStyle(color: Color(0xFF15803D))),
                    ),
                    if (head) TextButton(onPressed: () => _reopen(context, ref), child: const Text('↩ Thu hồi kết luận')),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
