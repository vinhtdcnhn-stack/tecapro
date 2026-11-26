import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/auth/login_page.dart';
import '../../features/common/coming_soon_page.dart';
import '../../features/contracts/detail/contract_detail_page.dart';
import '../../features/contracts/form/contract_form_page.dart';
import '../../features/contracts/list/contract_list_page.dart';
import '../../features/home/exec/exec_dashboard.dart';
import '../../features/home/home_page.dart';
import '../../features/settings/settings_page.dart';
import '../../features/setup/server_setup_page.dart';
import '../../features/shell/app_shell.dart';
import '../auth/auth_controller.dart';
import '../config/server_config.dart';

/// Đường dẫn trong app ĐẶT GIỐNG web (`/qlda/:id`, `/de-xuat`…) để link trong thông báo
/// đẩy / link 🔗 sao chép từ web mở thẳng đúng màn hình. Màn chưa chuyển lên app hiện
/// [ComingSoonPage] (kèm nút mở trên web) — xem docs/mobile-parity.md.
final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  ref.onDispose(refresh.dispose);

  ShellRoute shell(List<RouteBase> routes) => ShellRoute(
    builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
    routes: routes,
  );

  GoRoute soon(String path, String title) => GoRoute(
    path: path,
    builder: (context, state) => ComingSoonPage(title: title, webPath: state.uri.toString()),
  );

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    debugLogDiagnostics: kDebugMode,
    redirect: (context, state) {
      final server = ref.read(serverConfigProvider);
      final loggedIn = ref.read(authControllerProvider).isLoggedIn;
      final loc = state.matchedLocation;
      if (server == null) return loc == '/chon-may-chu' ? null : '/chon-may-chu';
      // Đã có server mà chưa đăng nhập → luôn về /login (kể cả đang ở /chon-may-chu vừa
      // kết nối xong). Muốn đổi server thì nút "Đổi" ở màn đăng nhập xóa server trước.
      if (!loggedIn) return loc == '/login' ? null : '/login';
      if (loc == '/login' || loc == '/chon-may-chu') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/chon-may-chu', builder: (context, state) => const ServerSetupPage()),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      shell([
        GoRoute(path: '/', builder: (context, state) => const HomePage()),
        // Chi tiết thẻ KPI dashboard điều hành (web: ?card= trên trang chủ).
        GoRoute(
          path: '/tong-quan/:card',
          builder: (context, state) => ExecCardPage(card: state.pathParameters['card']!),
        ),
        GoRoute(path: '/cai-dat', builder: (context, state) => const SettingsPage()),
        GoRoute(path: '/qlda', builder: (context, state) => const ContractListPage()),
        // 'tao-moi' đặt TRƯỚC '/qlda/:id' để không bị hiểu là id.
        GoRoute(path: '/qlda/tao-moi', builder: (context, state) => const ContractFormPage()),
        GoRoute(
          path: '/qlda/:id',
          builder: (context, state) {
            final q = state.uri.queryParameters;
            return ContractDetailPage(
              key: ValueKey('contract-${state.pathParameters['id']}'),
              id: state.pathParameters['id']!,
              tab: q['tab'],
              args: ContractLinkArgs(inId: q['inId'], inTab: q['inTab'], taskId: q['taskId']),
            );
          },
        ),
        GoRoute(
          path: '/qlda/:id/sua',
          builder: (context, state) => ContractFormPage(id: state.pathParameters['id']),
        ),
        soon('/cong-viec/kt-co-dien', 'Dự án và chuyển giao công nghệ'),
        soon('/cong-viec/kt-co-dien/:section', 'Dự án và chuyển giao công nghệ'),
        soon('/cong-viec/dau-thau', 'Kế hoạch đấu thầu'),
        soon('/cong-viec/dau-thau/goi/:id', 'Gói thầu'),
        soon('/cong-viec/dau-thau/:section', 'Kế hoạch đấu thầu'),
        soon('/viec-dau-thau/:itemId', 'Việc thầu'),
        soon('/de-xuat', 'Đề xuất'),
        soon('/de-xuat/:section', 'Đề xuất'),
        soon('/tracuu', 'Tra cứu bảo hành'),
        soon('/quantri', 'Hệ thống'),
        soon('/quantri/:section', 'Hệ thống'),
        soon('/giaoban', 'Trang chủ'),
        // Báo cáo kế toán (bên web là tab trong bảng Kế toán ở trang chủ) — GĐ6.
        GoRoute(
          path: '/ke-toan/:report',
          builder: (context, state) => const ComingSoonPage(title: 'Báo cáo kế toán', webPath: '/'),
        ),
      ]),
    ],
    errorBuilder: (context, state) => AppShell(
      location: state.uri.path,
      child: ComingSoonPage(title: 'Chức năng', webPath: state.uri.toString()),
    ),
  );
});

/// Báo go_router chạy lại redirect khi đổi server / đăng nhập / đăng xuất.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(serverConfigProvider, (_, _) => notifyListeners());
    ref.listen(authControllerProvider, (a, b) {
      if (a?.isLoggedIn != b.isLoggedIn) notifyListeners();
    });
  }
}

/// Tiện ích cho widget: kiểm tra quyền RBAC lớp A của người đang đăng nhập.
extension PermX on WidgetRef {
  bool can(String perm) => watch(authControllerProvider).user?.has(perm) ?? false;
}
