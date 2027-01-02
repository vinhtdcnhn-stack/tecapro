import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../features/accounting/acc_page.dart';
import '../../features/admin/adm_page.dart';
import '../../features/auth/login_page.dart';
import '../../features/common/coming_soon_page.dart';
import '../../features/techwork/tw_page.dart';
import '../../features/tender/td_detail.dart';
import '../../features/warranty_lookup/wl_page.dart';
import '../../features/tender/td_item_page.dart';
import '../../features/tender/td_page.dart';
import '../../features/contracts/detail/contract_detail_page.dart';
import '../../features/contracts/form/contract_form_page.dart';
import '../../features/contracts/list/contract_list_page.dart';
import '../../features/approvals/ap_page.dart';
import '../../features/deptwork/dw_page.dart';
import '../../features/home/exec/exec_dashboard.dart';
import '../../features/home/home_page.dart';
import '../../features/settings/settings_page.dart';
import '../../features/shell/app_shell.dart';
import '../auth/auth_controller.dart';

/// Đường dẫn trong app ĐẶT GIỐNG web (`/qlda/:id`, `/de-xuat`…) để link trong thông báo
/// đẩy / link 🔗 sao chép từ web mở thẳng đúng màn hình. Màn chưa chuyển lên app hiện
/// [ComingSoonPage] (kèm nút mở trên web) — xem docs/mobile-parity.md.
/// Navigator gốc — để gỡ các màn đẩy tay (chi tiết việc, hướng dẫn…) khi mở link từ thông báo.
final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Mở [location] từ thông báo đẩy / link ngoài: gỡ các màn đẩy tay (route không có Page của
/// go_router — chi tiết việc, hộp thoại, bottom sheet) đang che rồi mới `go`, nếu không màn
/// đích nằm bên dưới và người dùng không thấy gì đổi.
void openExternalLink(GoRouter router, String location) {
  rootNavigatorKey.currentState?.popUntil((r) => r.settings is Page);
  router.go(location);
}

/// Deep link HỆ ĐIỀU HÀNH đưa vào (bấm link qlda://… ở app khác): go_router tự điều hướng,
/// observer này chỉ gỡ các màn đẩy tay đang che (giống [openExternalLink]) rồi trả false để
/// router vẫn xử lý link như thường.
class _DeepLinkObserver with WidgetsBindingObserver {
  @override
  Future<bool> didPushRouteInformation(RouteInformation routeInformation) {
    rootNavigatorKey.currentState?.popUntil((r) => r.settings is Page);
    return Future.value(false);
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _RouterRefresh(ref);
  ref.onDispose(refresh.dispose);
  final deepLinks = _DeepLinkObserver();
  WidgetsBinding.instance.addObserver(deepLinks);
  ref.onDispose(() => WidgetsBinding.instance.removeObserver(deepLinks));

  ShellRoute shell(List<RouteBase> routes) => ShellRoute(
    builder: (context, state, child) => AppShell(location: state.uri.path, child: child),
    routes: routes,
  );

  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/',
    refreshListenable: refresh,
    debugLogDiagnostics: kDebugMode,
    redirect: (context, state) {
      // Máy chủ cố định (VPS CNHN) → chỉ còn chặn theo đăng nhập.
      final loggedIn = ref.read(authControllerProvider).isLoggedIn;
      final loc = state.matchedLocation;
      if (!loggedIn) return loc == '/login' ? null : '/login';
      if (loc == '/login') return '/';
      return null;
    },
    routes: [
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
        GoRoute(
          path: '/cong-viec/kt-co-dien',
          builder: (context, state) => DeptWorkPage(taskId: state.uri.queryParameters['task']),
        ),
        GoRoute(
          path: '/cong-viec/kt-co-dien/:section',
          builder: (context, state) => DeptWorkPage(section: state.pathParameters['section'], taskId: state.uri.queryParameters['task']),
        ),
        GoRoute(
          path: '/cong-viec/ky-thuat',
          builder: (context, state) => TechWorkPage(taskId: state.uri.queryParameters['task']),
        ),
        GoRoute(
          path: '/cong-viec/ky-thuat/:section',
          builder: (context, state) => TechWorkPage(section: state.pathParameters['section'], taskId: state.uri.queryParameters['task']),
        ),
        GoRoute(path: '/cong-viec/dau-thau', builder: (context, state) => const TenderPage()),
        // '/goi/:id' đặt TRƯỚC '/:section' để không bị hiểu là mục.
        GoRoute(
          path: '/cong-viec/dau-thau/goi/:id',
          builder: (context, state) => TenderDetailPage(
            key: ValueKey('tender-${state.pathParameters['id']}-${state.uri.queryParameters['tab']}'),
            id: state.pathParameters['id']!,
            tab: state.uri.queryParameters['tab'],
          ),
        ),
        GoRoute(
          path: '/cong-viec/dau-thau/:section',
          builder: (context, state) => TenderPage(section: state.pathParameters['section']),
        ),
        // Việc đấu thầu của người được giao (link thông báo; `?tl=1` = vào từ trao đổi).
        GoRoute(
          path: '/viec-dau-thau/:itemId',
          builder: (context, state) => TenderItemPage(
            key: ValueKey('td-item-${state.pathParameters['itemId']}'),
            itemId: state.pathParameters['itemId']!,
            openTimeline: state.uri.queryParameters['tl'] == '1',
          ),
        ),
        GoRoute(
          path: '/de-xuat',
          builder: (context, state) => ApprovalPage(reqId: state.uri.queryParameters['req']),
        ),
        GoRoute(
          path: '/de-xuat/:section',
          builder: (context, state) => ApprovalPage(section: state.pathParameters['section'], reqId: state.uri.queryParameters['req']),
        ),
        GoRoute(path: '/tracuu', builder: (context, state) => const WarrantyLookupPage()),
        GoRoute(path: '/quantri', builder: (context, state) => const AdminPage()),
        GoRoute(
          path: '/quantri/:section',
          builder: (context, state) => AdminPage(section: state.pathParameters['section']),
        ),
        // `/giaoban` trên web là bí danh trang chủ.
        GoRoute(path: '/giaoban', redirect: (context, state) => '/'),
        // Báo cáo kế toán (bên web là tab trong bảng Kế toán ở trang chủ).
        GoRoute(
          path: '/ke-toan/:report',
          builder: (context, state) => AccountingReportPage(report: state.pathParameters['report']!),
        ),
      ]),
    ],
    errorBuilder: (context, state) => AppShell(
      location: state.uri.path,
      child: ComingSoonPage(title: 'Chức năng', webPath: state.uri.toString()),
    ),
  );
});

/// Báo go_router chạy lại redirect khi đăng nhập / đăng xuất.
class _RouterRefresh extends ChangeNotifier {
  _RouterRefresh(Ref ref) {
    ref.listen(authControllerProvider, (a, b) {
      if (a?.isLoggedIn != b.isLoggedIn) notifyListeners();
    });
  }
}

/// Tiện ích cho widget: kiểm tra quyền RBAC lớp A của người đang đăng nhập.
extension PermX on WidgetRef {
  bool can(String perm) => watch(authControllerProvider).user?.has(perm) ?? false;
}
