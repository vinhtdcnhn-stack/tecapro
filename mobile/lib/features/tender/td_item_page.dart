import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../help/help_panel.dart' show HelpButton;

import '../../core/api/api_client.dart';
import '../../core/data/common_providers.dart';
import '../../core/files/doc_review.dart';
import '../../core/files/documents_browser.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'td_data.dart';
import 'td_item_form.dart';
import 'td_item_timeline.dart';

/// Mở chi tiết 1 đầu việc từ tab Checklist của gói (thay drawer + hàng mở rộng của web).
Future<void> openTenderItem(BuildContext context, String itemId, {required Json tender, required bool canEditTender}) =>
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => TenderItemPage(itemId: itemId, tender: tender, canEditTender: canEditTender),
      ),
    );

/// Chi tiết đầu việc thầu. Có [tender] = vào từ Checklist (thành viên Ban, dữ liệu lấy từ
/// checklist của gói); không có = trang "Việc đấu thầu của tôi" `/viec-dau-thau/:itemId` cho
/// người được giao (kể cả ngoài Ban) — thêm tab Hồ sơ mời thầu chỉ đọc. [openTimeline] (`?tl=1`
/// từ thông báo trao đổi) mở sẵn tab trao đổi.
class TenderItemPage extends ConsumerWidget {
  const TenderItemPage({super.key, required this.itemId, this.tender, this.canEditTender = false, this.openTimeline = false});
  final String itemId;
  final Json? tender;
  final bool canEditTender;
  final bool openTimeline;

  bool get _myTask => tender == null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<Json?> async = _myTask
        ? ref.watch(tenderMyTaskProvider(itemId))
        : ref.watch(tenderChecklistProvider('${tender!['id']}')).whenData((l) => l.where((i) => '${i['id']}' == itemId).firstOrNull);
    final body = AsyncView<Json?>(
      value: async,
      onRetry: () => _reload(ref),
      data: (it) => it == null ? const ErrorView(error: 'Không tìm thấy đầu việc (có thể đã bị xóa).') : _Body(page: this, item: it),
    );
    // Trang "Việc của tôi" là route trong shell (đã có AppBar); từ checklist thì tự dựng Scaffold.
    if (_myTask) return body;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chi tiết đầu việc'),
        actions: const [HelpButton(pageId: 'tender-my')],
      ),
      body: body,
    );
  }

  void _reload(WidgetRef ref) {
    if (_myTask) {
      ref.invalidate(tenderMyTaskProvider(itemId));
    } else {
      tdInvalidate(ref, tender!['id']);
    }
    ref.invalidate(tenderEntriesProvider(itemId));
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.page, required this.item});
  final TenderItemPage page;
  final Json item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final it = item;
    final uid = ref.watch(userIdProvider);
    final myTask = page._myTask;
    final manage = myTask ? it['can_manage'] == true : page.canEditTender;
    final locked = it['review_status'] == 'approved';
    final done = it['status'] == 'Hoàn thành';
    final assignee = it['assignee_id'] != null && '${it['assignee_id']}' == '$uid';
    // Đổi trạng thái: chưa khóa duyệt + (người làm thầu/Trưởng ban hoặc người được giao);
    // đã Hoàn thành thì chỉ người quản lý gói mở lại được (server cũng chặn).
    final canStatus = !locked && (manage || assignee) && (!done || manage);
    final canCurate = !myTask && page.canEditTender && done && (it['review_status'] == 'draft' || it['review_status'] == 'returned');
    final docsRes = myTask ? 'tender/my-task/${it['id']}/docs' : 'tender/checklist/${it['id']}/docs';
    final tabs = <(String, Widget)>[
      ('Thông tin & trao đổi', _InfoAndTimeline(page: page, item: it, manage: manage, canStatus: canStatus, canCurate: canCurate)),
      (
        'Tệp sản phẩm',
        DocumentsBrowser(
          resource: docsRes,
          canEdit: !locked && (manage || assignee) && !done,
          allowRootUpload: true,
          review: canCurate ? DocReview('${it['id']}') : null,
          copyLink: '/viec-dau-thau/${it['id']}',
          copyPrefix: '${it['title']} › ',
        ),
      ),
      if (myTask) ('Hồ sơ mời thầu', DocumentsBrowser(resource: 'tender/my-task/${it['id']}/invitation', canEdit: false, allowRootUpload: true)),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (myTask)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                '${it['package_name'] ?? ''}${'${it['package_code'] ?? ''}'.isEmpty ? '' : ' (${it['package_code']})'}',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final (l, _) in tabs) Tab(text: l)],
          ),
          const Divider(height: 1),
          Expanded(
            child: TabBarView(physics: const NeverScrollableScrollPhysics(), children: [for (final (_, w) in tabs) w]),
          ),
        ],
      ),
    );
  }
}

class _InfoAndTimeline extends ConsumerWidget {
  const _InfoAndTimeline({required this.page, required this.item, required this.manage, required this.canStatus, required this.canCurate});
  final TenderItemPage page;
  final Json item;
  final bool manage, canStatus, canCurate;

  Future<void> _status(BuildContext context, WidgetRef ref, String status) async {
    final it = item;
    if (status == it['status']) return;
    String? reason;
    if (it['status'] == 'Hoàn thành' && status == 'Đang thực hiện') {
      reason = await tdAskText(
        context,
        'Yêu cầu làm lại (lần ${toNum(it['rework_count']).toInt() + 1})',
        label: 'Lý do (sẽ hiển thị cho người nhận việc)',
      );
      if (reason == null) return;
    } else if (status == 'Hoàn thành' && page._myTask) {
      if (!await confirm(
        context,
        'Bạn có chắc chắn hoàn thành công việc này? Sau khi hoàn thành, bạn sẽ không thể tải lên hay thay đổi tệp sản phẩm.',
        ok: 'Hoàn thành',
      )) {
        return;
      }
    }
    if (!context.mounted) return;
    if (await tdRun(
      context,
      () => ref.read(apiProvider).put<dynamic>('/tender/checklist/${it['id']}/status', data: {'status': status, 'reason': ?reason}),
    )) {
      page._reload(ref);
    }
  }

  Future<void> _action(BuildContext context, WidgetRef ref, String v) async {
    final it = item;
    final tid = page.tender?['id'];
    final api = ref.read(apiProvider);
    switch (v) {
      case 'copy':
        await showCopyMenu(
          context,
          ref,
          title: '${it['title']}',
          text: tdItemCopyText(it, '${page.tender?['package_name'] ?? it['package_name'] ?? ''}'),
          link: '/viec-dau-thau/${it['id']}',
        );
      case 'edit':
        if (await openTenderItemForm(context, tenderId: '$tid', item: it)) page._reload(ref);
      case 'child':
        if (await openTenderItemForm(context, tenderId: '$tid', parentId: '${it['id']}')) page._reload(ref);
      case 'delete':
        if (!await confirm(context, 'Xoá đầu việc "${it['title']}" (và các việc con)?', ok: 'Xóa', danger: true) || !context.mounted) return;
        if (await tdRun(context, () => api.delete<dynamic>('/tender/checklist/${it['id']}'))) {
          tdInvalidate(ref, tid);
          if (context.mounted) Navigator.of(context).pop();
        }
      case 'review':
        final ok = await confirm(
          context,
          'Gửi đầu việc "${it['title']}" sang Trưởng ban duyệt?\nNhững tệp/thư mục đã đánh dấu loại sẽ không nằm trong bản gửi review.',
          ok: 'Gửi review',
        );
        if (!ok || !context.mounted) return;
        if (await tdRun(context, () => api.post<dynamic>('/tender/checklist/${it['id']}/review/submit'))) page._reload(ref);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final it = item;
    final locked = it['review_status'] == 'approved';
    final rb = tdReviewBadge(it['review_status']);
    final editable = !page._myTask && page.canEditTender && !locked;
    final muted = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    Widget note(String title, String text, Color color) => Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$title ',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: text),
          ],
        ),
      ),
    );
    final meta = <(String, String)>[
      if (page._myTask && '${it['investor'] ?? ''}'.isNotEmpty) ('Chủ đầu tư', '${it['investor']}'),
      ('Phòng', '${it['department_name'] ?? '—'}'),
      ('Người phụ trách', '${it['assignee_name'] ?? 'Chưa giao'}'),
      ('Người tạo', '${it['created_by_name'] ?? '—'}'),
      ('Hạn hoàn thành', it['due_date'] == null ? '—' : fmtDate(it['due_date'])),
      if (it['completed_at'] != null) ('Hoàn thành', fmtDate(it['completed_at'])),
    ];
    return RefreshIndicator(
      onRefresh: () async => page._reload(ref),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: Text('${locked ? '🔒 ' : ''}${it['title'] ?? ''}', style: Theme.of(context).textTheme.titleMedium)),
              PopupMenuButton<String>(
                onSelected: (v) => _action(context, ref, v),
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'copy', child: Text('Sao chép thông tin')),
                  if (canCurate) const PopupMenuItem(value: 'review', child: Text('Gửi review')),
                  if (editable) ...const [
                    PopupMenuItem(value: 'edit', child: Text('Sửa đầu việc')),
                    PopupMenuItem(value: 'child', child: Text('Thêm việc con')),
                    PopupMenuItem(value: 'delete', child: Text('Xóa')),
                  ],
                ],
              ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              CinPill('${it['status'] ?? ''}', tdItemStatusColor(it['status'])),
              if (rb != null) CinPill(rb.$1, rb.$2),
              if (toNum(it['rework_count']) > 0)
                CinPill('🔁 Sửa lần ${toNum(it['rework_count']).toInt()}', (const Color(0xFFFFEDD5), const Color(0xFFC2410C))),
            ],
          ),
          const SizedBox(height: 8),
          for (final (k, v) in meta)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(width: 130, child: Text(k, style: muted)),
                  Expanded(child: Text(v)),
                ],
              ),
            ),
          if ('${it['description'] ?? ''}'.isNotEmpty) ...[const SizedBox(height: 8), SelectableText('${it['description']}')],
          if (toNum(it['rework_count']) > 0 && '${it['rework_reason'] ?? ''}'.isNotEmpty)
            note('🔁 Yêu cầu làm lại (lần ${toNum(it['rework_count']).toInt()}):', '${it['rework_reason']}', const Color(0xFFEA580C)),
          if (it['review_status'] == 'returned' && '${it['review_comment'] ?? ''}'.isNotEmpty)
            note('↩ Trưởng ban trả lại:', '${it['review_comment']}', const Color(0xFFDC2626)),
          if (canCurate)
            note(
              'Curate trước khi gửi review:',
              'ở tab "Tệp sản phẩm", bấm ⋮ cạnh tệp để Loại khỏi bản review (không xóa bản gốc) hoặc Thay thế bằng bản đã sửa; '
                  'thư mục cũng có ⋮ → Loại. Xong thì bấm ⋮ ở trên → Gửi review.',
              const Color(0xFF2563EB),
            ),
          if (locked)
            note('🔒 Đã khoá:', 'đầu việc đã được duyệt. Trưởng ban thu hồi kết luận ở tab Review & Comment để chỉnh sửa.', const Color(0xFF16A34A)),
          const SizedBox(height: 12),
          Text('Cập nhật trạng thái', style: muted),
          const SizedBox(height: 4),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in tdItemStatuses)
                ChoiceChip(
                  label: Text(s),
                  selected: s == it['status'],
                  onSelected: canStatus && s != it['status'] ? (_) => _status(context, ref, s) : null,
                ),
            ],
          ),
          if (page._myTask && it['status'] == 'Hoàn thành' && !manage)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Công việc đã hoàn thành. Việc mở lại trạng thái do Trưởng phòng Kế hoạch Đấu thầu hoặc người phụ trách gói thực hiện.',
                style: muted,
              ),
            ),
          const Divider(height: 32),
          Text('Dòng thời gian — báo cáo · chỉ đạo · trao đổi', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          TenderItemTimeline(item: it, manage: manage),
        ],
      ),
    );
  }
}
