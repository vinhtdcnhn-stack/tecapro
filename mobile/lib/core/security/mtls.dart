import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Chứng chỉ máy khách (mTLS) cho server production đòi client certificate.
///
/// Người dùng nạp file `.p12` + mật khẩu MỘT lần; app lưu trong secure storage
/// (Keychain/Keystore) và cài [HttpOverrides.global] để MỌI HttpClient của dart:io —
/// gồm dio lẫn Image.network — đều trình chứng chỉ khi server yêu cầu.
class MtlsStore {
  MtlsStore(this._storage);
  final FlutterSecureStorage _storage;

  static const _kP12 = 'mtls.p12';
  static const _kPass = 'mtls.password';
  static const _kName = 'mtls.name';

  /// Kiểm tra file + mật khẩu hợp lệ (ném [TlsException] nếu sai), rồi lưu và áp dụng.
  Future<void> save(Uint8List p12, String password, String fileName) async {
    buildContext(p12, password); // ném lỗi nếu file/mật khẩu sai
    await _storage.write(key: _kP12, value: base64Encode(p12));
    await _storage.write(key: _kPass, value: password);
    await _storage.write(key: _kName, value: fileName);
    apply(p12, password);
  }

  Future<void> remove() async {
    await _storage.delete(key: _kP12);
    await _storage.delete(key: _kPass);
    await _storage.delete(key: _kName);
    HttpOverrides.global = null;
  }

  /// Tên file chứng chỉ đang dùng (null = chưa nạp).
  Future<String?> currentName() => _storage.read(key: _kName);

  /// Gọi ở main(): nạp lại chứng chỉ đã lưu (nếu có).
  Future<void> restore() async {
    final b64 = await _storage.read(key: _kP12);
    final pass = await _storage.read(key: _kPass);
    if (b64 == null || pass == null) return;
    try {
      apply(base64Decode(b64), pass);
    } catch (_) {
      // Chứng chỉ hỏng → bỏ qua, người dùng nạp lại ở Cài đặt.
    }
  }

  static SecurityContext buildContext(Uint8List p12, String password) {
    return SecurityContext(withTrustedRoots: true)
      ..useCertificateChainBytes(p12, password: password)
      ..usePrivateKeyBytes(p12, password: password);
  }

  static void apply(Uint8List p12, String password) {
    HttpOverrides.global = _MtlsOverrides(buildContext(p12, password));
  }
}

class _MtlsOverrides extends HttpOverrides {
  _MtlsOverrides(this._ctx);
  final SecurityContext _ctx;

  @override
  HttpClient createHttpClient(SecurityContext? context) => super.createHttpClient(_ctx);
}
