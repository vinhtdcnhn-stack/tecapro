import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/auth/auth_controller.dart';
import 'core/brand/brand.dart';
import 'core/live/live_counts.dart';
import 'core/push/push_service.dart';
import 'core/router/app_router.dart';
import 'core/security/app_lock.dart';
import 'core/version/version_gate.dart';
import 'features/auth/lock_screen.dart';

class QldaApp extends ConsumerStatefulWidget {
  const QldaApp({super.key});

  @override
  ConsumerState<QldaApp> createState() => _QldaAppState();
}

class _QldaAppState extends ConsumerState<QldaApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(pushServiceProvider).start();
      ref.read(liveCountsProvider); // khởi động long-poll cảnh báo
      ref.read(authControllerProvider.notifier).refreshMe();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Quay lại app → làm mới quyền (admin có thể vừa đổi quyền / khóa tài khoản) và nối
  // lại long-poll cảnh báo; rời app → ngắt long-poll (nền đã có push kèm số badge).
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final live = ref.read(liveCountsProvider.notifier);
    final lock = ref.read(appLockProvider.notifier);
    if (state == AppLifecycleState.resumed) {
      lock.onResume();
      ref.read(authControllerProvider.notifier).refreshMe();
      live.resume();
    } else if (state == AppLifecycleState.paused) {
      lock.onBackground();
      live.pause();
    }
  }

  @override
  Widget build(BuildContext context) {
    final brand = ref.watch(brandProvider).value ?? Brand.fallback;
    final needsUpdate = ref.watch(needsUpdateProvider).value ?? false;
    final loggedIn = ref.watch(authControllerProvider.select((s) => s.isLoggedIn));
    final locked = ref.watch(appLockProvider.select((s) => s.locked));
    // Đăng nhập bằng mật khẩu xong thì không bắt mở khóa vân tay nữa.
    ref.listen(authControllerProvider.select((s) => s.isLoggedIn), (prev, next) {
      if (next && prev == false) ref.read(appLockProvider.notifier).markUnlocked();
    });
    return MaterialApp.router(
      title: brand.name,
      debugShowCheckedModeBanner: false,
      theme: buildTheme(brand),
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('vi', 'VN'),
      supportedLocales: const [Locale('vi', 'VN'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      // Màn khóa CHỒNG lên router (không thay) để giữ nguyên màn đang xem sau khi mở khóa.
      builder: (context, child) => needsUpdate
          ? const _UpdateRequired()
          : Stack(
              children: [
                child!,
                if (loggedIn && locked) const Positioned.fill(child: LockScreen()),
              ],
            ),
    );
  }
}

class _UpdateRequired extends StatelessWidget {
  const _UpdateRequired();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.system_update, size: 56),
              SizedBox(height: 12),
              Text('Cần cập nhật ứng dụng', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
              SizedBox(height: 8),
              Text('Phiên bản ứng dụng này đã cũ so với máy chủ. Vui lòng cập nhật lên bản mới nhất để tiếp tục.', textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
