import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/brand/brand.dart';
import '../../core/live/live_counts.dart';
import '../../core/ui/responsive.dart';
import '../help/help_panel.dart';
import 'nav_items.dart';

/// Khung chung sau đăng nhập: điện thoại → thanh điều hướng đáy; tablet → NavigationRail
/// bên trái. Mục hiện theo quyền (buildNavItems).
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  Future<void> _go(BuildContext context, NavItem item) async {
    if (item.children.length < 2) {
      context.go(item.path);
      return;
    }
    final picked = await showModalBottomSheet<NavItem>(
      useRootNavigator: true,
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [for (final c in item.children) ListTile(leading: Icon(c.icon), title: Text(c.label), onTap: () => Navigator.pop(ctx, c))],
        ),
      ),
    );
    if (picked != null && context.mounted) context.go(picked.path);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    final brand = ref.watch(brandProvider).value ?? Brand.fallback;
    if (user == null) return child;

    final items = buildNavItems(user);
    final live = ref.watch(liveCountsProvider);
    // Badge: Trang chủ = việc có trao đổi chưa đọc (xem ở dashboard "Chưa đọc"),
    // Đề xuất = đơn đang chờ mình duyệt — giống chấm đỏ trên web.
    Widget icon(NavItem i) {
      final n = i.path == '/'
          ? live.unread
          : i.path == '/de-xuat'
          ? live.inbox
          : 0;
      return Badge(isLabelVisible: n > 0, label: Text(n > 99 ? '99+' : '$n'), child: Icon(i.icon));
    }

    var selected = items.indexWhere((i) => i.owns(location));
    final inSettings = location == '/cai-dat';
    final title = inSettings ? 'Cài đặt' : (selected >= 0 ? items[selected].label : brand.name);

    // Màn chi tiết (không phải màn gốc của mục điều hướng) → nút quay lại: lùi nếu được,
    // không thì về màn gốc của mục (vd mở thẳng từ thông báo đẩy).
    final isRoot = inSettings || items.any((i) => i.isRoot(location));
    final appBar = AppBar(
      leading: isRoot
          ? null
          : BackButton(
              onPressed: () {
                if (context.canPop()) {
                  context.pop();
                } else {
                  context.go(selected >= 0 ? items[selected].path : '/');
                }
              },
            ),
      title: Text(title),
      actions: [
        IconButton(
          tooltip: 'Hướng dẫn sử dụng',
          icon: const Icon(Icons.help_outline),
          // Lấy URI đầy đủ (kèm ?tab=) để mở đúng trang hướng dẫn của tab đang xem.
          onPressed: () => showHelpPanel(context, GoRouter.of(context).routerDelegate.currentConfiguration.uri),
        ),
        IconButton(tooltip: 'Cài đặt', icon: const Icon(Icons.account_circle_outlined), onPressed: () => context.go('/cai-dat')),
      ],
    );

    if (isTablet(context)) {
      return Scaffold(
        appBar: appBar,
        body: Row(
          children: [
            // Cuộn được khi chiều cao thiếu (bàn phím mở / tablet ngang) — tránh tràn rail.
            LayoutBuilder(
              builder: (context, c) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight),
                  child: IntrinsicHeight(
                    child: NavigationRail(
                      selectedIndex: selected >= 0 ? selected : null,
                      labelType: NavigationRailLabelType.all,
                      onDestinationSelected: (i) => _go(context, items[i]),
                      destinations: [for (final i in items) NavigationRailDestination(icon: icon(i), label: Text(i.label))],
                    ),
                  ),
                ),
              ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: child),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: appBar,
      body: child,
      bottomNavigationBar: items.length < 2
          ? null
          : NavigationBar(
              selectedIndex: selected >= 0 ? selected : 0,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              onDestinationSelected: (i) => _go(context, items[i]),
              destinations: [for (final i in items) NavigationDestination(icon: icon(i), label: i.label)],
            ),
    );
  }
}
