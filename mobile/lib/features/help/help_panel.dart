import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/format/formatters.dart';
import 'help_data.dart';

/// Mở Hướng dẫn sử dụng (nút ❓), cuộn tới trang của màn hình [location] đang xem.
/// [pageId] ép trang cụ thể (màn tự quản tab, vd chi tiết HĐ nhập).
Future<void> showHelpPanel(BuildContext context, Uri location, {String? pageId}) => Navigator.of(
  context,
  rootNavigator: true,
).push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => HelpPanel(targetId: pageId ?? helpPageFor(location))));

/// Nút ❓ cho AppBar của màn đẩy ngoài shell.
class HelpButton extends StatelessWidget {
  const HelpButton({super.key, required this.pageId});
  final String pageId;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Hướng dẫn sử dụng',
    icon: const Icon(Icons.help_outline),
    onPressed: () => showHelpPanel(context, Uri(), pageId: pageId),
  );
}

class HelpPanel extends ConsumerStatefulWidget {
  const HelpPanel({super.key, this.targetId});
  final String? targetId;
  @override
  ConsumerState<HelpPanel> createState() => _HelpPanelState();
}

class _HelpPanelState extends ConsumerState<HelpPanel> {
  final _targetKey = GlobalKey();
  String _q = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final c = _targetKey.currentContext;
      if (c != null) Scrollable.ensureVisible(c, duration: const Duration(milliseconds: 250), alignment: .05);
    });
  }

  @override
  Widget build(BuildContext context) {
    final groups = visibleHelp(ref.watch(authControllerProvider).user);
    final hits = searchHelp(groups, _q, foldVi);
    return Scaffold(
      appBar: AppBar(title: const Text('Hướng dẫn sử dụng')),
      // Column (không lazy) để thẻ trang đích luôn được dựng → ensureVisible cuộn tới được.
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              decoration: const InputDecoration(labelText: 'Tìm trong hướng dẫn', prefixIcon: Icon(Icons.search), isDense: true),
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 8),
            if (_q.trim().isNotEmpty) ...[
              if (hits.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: Text('Không tìm thấy nội dung phù hợp.')),
                ),
              for (final (g, p) in hits) _PageTile(group: g, page: p, expanded: true),
            ] else
              for (final g in groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 14, 4, 4),
                  child: Row(
                    children: [
                      Icon(g.icon, size: 20, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(g.title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                ),
                for (final p in g.pages)
                  _PageTile(key: p.id == widget.targetId ? _targetKey : null, group: g, page: p, expanded: p.id == widget.targetId),
              ],
          ],
        ),
      ),
    );
  }
}

class _PageTile extends StatelessWidget {
  const _PageTile({super.key, required this.group, required this.page, required this.expanded});
  final HelpGroup group;
  final HelpPage page;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        initiallyExpanded: expanded,
        shape: const Border(),
        title: Text(page.title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: expanded ? Text(group.title, style: t.textTheme.bodySmall) : null,
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in page.sections) ...[
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
              child: Text(
                s.heading,
                style: TextStyle(fontWeight: FontWeight.w700, color: t.colorScheme.primary),
              ),
            ),
            for (final (i, it) in s.items.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 22,
                      child: Text('${i + 1}.', style: const TextStyle(color: Colors.grey)),
                    ),
                    Expanded(child: Text(it, style: const TextStyle(height: 1.35))),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }
}
