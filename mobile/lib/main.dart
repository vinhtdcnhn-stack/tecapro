import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/auth/auth_controller.dart';
import 'core/config/server_config.dart';
import 'core/push/push_service.dart';
import 'core/security/mtls.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('vi_VN');

  const storage = FlutterSecureStorage();
  final prefs = await SharedPreferences.getInstance();
  // Chứng chỉ mTLS phải cài TRƯỚC mọi request (kể cả nạp brand.json).
  await MtlsStore(storage).restore();
  final auth = await AuthController.restore(storage);

  // Firebase chỉ có khi bản build kèm google-services.json / GoogleService-Info.plist.
  var firebaseReady = false;
  try {
    await Firebase.initializeApp();
    firebaseReady = true;
  } catch (e) {
    debugPrint('[push] Firebase chưa cấu hình — tắt thông báo đẩy: $e');
  }

  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        initialAuthProvider.overrideWithValue(auth),
        firebaseReadyProvider.overrideWithValue(firebaseReady),
      ],
      child: const QldaApp(),
    ),
  );
}
