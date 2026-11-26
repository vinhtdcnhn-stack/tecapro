import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../../core/ui/responsive.dart';
import 'tracking_item.dart';
import 'tracking_provider.dart';

/// Bảng theo dõi mốc thời hạn / công việc + ghim/nhắc — bản app của `TrackingTable.jsx`.
/// Tablet: bảng 3 cột (Số HĐ · Mốc/Công việc · Ghim & nhắc); điện thoại: thẻ.
/// Chạm → mở thẳng nơi chứa mốc (quay lại thì tải lại để việc đã đọc rời danh sách);
/// ấn giữ → "Sao chép thông tin" kèm 🔗. [header] cuộn cùng danh sách (ô thống kê…).
class TrackingList extends ConsumerStatefulWidget {
  const TrackingList({
    super.key,
    required this.source,
    required this.title,
    this.windowDays,
    this.emptyMessage = 'Chưa có mục nào cần theo dõi.',
    this.header,
    this.due,
    this.onClearDue,
  });

  final TrackingSource source;
  final String title;

  /// Chỉ giữ mốc đến hạn trong N ngày tới (quá hạn vẫn hiện). null = mọi mốc, kể cả không hạn.
  final int? windowDays;
  final String emptyMessage;
  final Widget? header;
  final DueFilter? due;
  final VoidCallback? onClearDue;

  @override
  ConsumerState<TrackingList> createState() => _TrackingListState();
}

class _TrackingListState extends ConsumerState<TrackingList> {
  String? _contract;

  Future<void> _open(TrackingItem it) async {
    final url = it.targetUrl;
    if (url == null) return;
    await context.push(url);
    if (mounted) ref.invalidate(trackingProvider(widget.source));
  }

  Future<void> _save(TrackingItem it, {bool? pinned, Object? remindAt = #keep}) async {
    try {
      await ref.read(trackingProvider(widget.source).notifier).save(it, pinned: pinned, remindAt: remindAt);
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final value = ref.watch(trackingProvider(widget.source));
    return AsyncView(value: value, onRetry: () => ref.invalidate(trackingProvider(widget.source)), data: (d) => _body(context, d.items));
  }

  Widget _body(BuildContext context, List<TrackingItem> items) {
    final tablet = isTablet(context);
    final base = visibleItems(items, windowDays: widget.windowDays);
    final contracts = {
      for (final it in base)
        if (it.contractNo.isNotEmpty) it.contractNo,
    }.toList()..sort();
    final contract = contracts.contains(_contract) ? _contract : null;
    final rows = visibleItems(items, windowDays: widget.windowDays, contractNo: contract, due: widget.due);

    final bar = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Text('${widget.title} (${rows.length})', style: Theme.of(context).textTheme.titleMedium),
          if (widget.due != null)
            InputChip(label: Text(widget.due == DueFilter.overdue ? '⚠️ Quá hạn' : '⏰ Sắp đến hạn (≤7 ngày)'), onDeleted: widget.onClearDue),
          if (contracts.isNotEmpty)
            DropdownButton<String?>(
              value: contract,
              hint: const Text('Tất cả hợp đồng'),
              underline: const SizedBox.shrink(),
              items: [
                const DropdownMenuItem(value: null, child: Text('Tất cả hợp đồng')),
                for (final c in contracts) DropdownMenuItem(value: c, child: Text(c)),
              ],
              onChanged: (v) => setState(() => _contract = v),
            ),
        ],
      ),
    );

    final children = <Widget>[
      ?widget.header,
      bar,
      if (items.isEmpty)
        EmptyView(message: widget.emptyMessage)
      else if (rows.isEmpty)
        const EmptyView(message: 'Không có mục nào cho bộ lọc đã chọn.')
      else ...[
        if (tablet) _tableHead(context),
        for (final it in rows)
          CopyMenu(
            title: it.contractNo.isNotEmpty ? 'HĐ ${it.contractNo}' : it.title,
            text: it.copyText,
            link: it.targetUrl,
            child: tablet ? _tableRow(context, it) : _card(context, it),
          ),
      ],
    ];
    return RefreshIndicator(
      onRefresh: () => ref.refresh(trackingProvider(widget.source).future),
      child: ListView(physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.only(bottom: 32), children: children),
    );
  }

  Color? _bg(TrackingItem it) => it.unreadCount > 0
      ? const Color(0xFFFEF3C7) // nền hổ phách = có trao đổi chưa đọc
      : it.pinned
      ? const Color(0xFFFFFBEB)
      : null;

  Widget _tableHead(BuildContext context) {
    final s = Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600);
    return Container(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Expanded(flex: 2, child: Text('Số HĐ', style: s)),
          Expanded(flex: 7, child: Text('Mốc thời hạn / Công việc', style: s)),
          Expanded(flex: 3, child: Text('Ghim & nhắc', style: s)),
        ],
      ),
    );
  }

  Widget _tableRow(BuildContext context, TrackingItem it) => Material(
    color: _bg(it) ?? Colors.transparent,
    child: InkWell(
      onTap: it.targetUrl == null ? null : () => _open(it),
      child: Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: Theme.of(context).dividerColor)),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          children: [
            Expanded(
              flex: 2,
              child: Text(
                it.contractNo.isEmpty ? '—' : it.contractNo,
                style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600),
              ),
            ),
            Expanded(flex: 7, child: _content(context, it)),
            Expanded(flex: 3, child: _actions(it)),
          ],
        ),
      ),
    ),
  );

  Widget _card(BuildContext context, TrackingItem it) => Card(
    color: _bg(it),
    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: it.targetUrl == null ? null : () => _open(it),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _content(context, it),
            Row(
              children: [
                Text(
                  it.contractNo.isEmpty ? '' : '${it.contractId != null ? 'HĐ ' : ''}${it.contractNo}',
                  style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600, fontSize: 13),
                ),
                const Spacer(),
                _actions(it),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _content(BuildContext context, TrackingItem it) {
    final muted = Theme.of(context).colorScheme.outline;
    final meta = [
      if (it.sub != null) it.sub!,
      if (it.completionPending) '${it.completionBy} đã báo hoàn thành${it.completionAt == null ? '' : ' ${fmtDate(it.completionAt)}'} — chờ duyệt',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _tag(it.side, it.side == 'Nhập' ? const Color(0xFF7C3AED) : const Color(0xFF0F766E)),
            if (it.kind.isNotEmpty) _tag(it.kind, kindColor(it.kind)),
            if (it.reminding) const Text('🔔'),
            Text(it.title, style: const TextStyle(fontWeight: FontWeight.w600)),
            if (it.completionPending) _tag('⏳ chờ duyệt', const Color(0xFFD97706)),
            if (it.unreadCount > 0) Badge(label: Text('${it.unreadCount}'), backgroundColor: const Color(0xFFD97706)),
          ],
        ),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: it.dueDate == null ? 'Không có hạn' : '${fmtDate(it.dueDate)} · ${it.dueLabel}',
                style: TextStyle(color: it.dueColor(), fontWeight: FontWeight.w500),
              ),
              for (final m in meta)
                TextSpan(
                  text: ' · $m',
                  style: TextStyle(color: muted),
                ),
            ],
          ),
          style: const TextStyle(fontSize: 13),
        ),
      ],
    );
  }

  Widget _tag(String text, Color c) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(4)),
    child: Text(
      text,
      style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );

  Widget _actions(TrackingItem it) {
    final remind = it.effRemind;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          visualDensity: VisualDensity.compact,
          tooltip: it.pinned ? 'Bỏ ghim' : 'Ghim lên đầu',
          icon: Icon(it.pinned ? Icons.push_pin : Icons.push_pin_outlined, color: it.pinned ? const Color(0xFFD97706) : null, size: 20),
          onPressed: () => _save(it, pinned: !it.pinned),
        ),
        Flexible(
          child: TextButton.icon(
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            icon: Icon(it.remindAt != null ? Icons.notifications_active : Icons.notifications_none, size: 18),
            label: Text(remind == null ? 'Ngày nhắc' : fmtDate(remind), overflow: TextOverflow.ellipsis),
            onPressed: () => _pickRemind(it),
          ),
        ),
      ],
    );
  }

  /// Chọn ngày nhắc; có nút "Mặc định" để xóa (về hạn − 7 ngày) như ô trống bên web.
  Future<void> _pickRemind(TrackingItem it) async {
    final init = DateTime.tryParse(it.effRemind ?? '') ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: init,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Ngày nhắc (bỏ trống = nhắc khi còn 7 ngày)',
      cancelText: it.remindAt != null ? 'Hủy' : null,
      builder: (ctx, child) => it.remindAt == null
          ? child!
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(child: child!),
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: FilledButton.tonalIcon(
                    icon: const Icon(Icons.restart_alt),
                    label: const Text('Về mặc định (hạn − 7 ngày)'),
                    onPressed: () => Navigator.pop(ctx, DateTime(1)),
                  ),
                ),
              ],
            ),
    );
    if (picked == null) return;
    if (picked.year == 1) return _save(it, remindAt: null);
    final iso = '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    return _save(it, remindAt: iso);
  }
}
