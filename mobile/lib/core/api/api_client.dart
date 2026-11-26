import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../auth/auth_controller.dart';
import '../config/server_config.dart';
import 'api_exception.dart';

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) => const FlutterSecureStorage());

/// Dio gọi REST API của server đã chọn (`<server>/api`). Tự gắn `Authorization: Bearer`
/// từ phiên hiện tại; 401 ở request đã có token → đăng xuất cục bộ (phiên hết hạn / đổi
/// mật khẩu / nghỉ việc). Dựng lại khi đổi server.
final dioProvider = Provider<Dio>((ref) {
  final base = ref.watch(serverConfigProvider) ?? '';
  final dio = Dio(
    BaseOptions(
      baseUrl: '$base/api',
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 60),
      headers: {'Accept': 'application/json'},
    ),
  );
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final token = ref.read(authControllerProvider).token;
        if (token != null) options.headers['Authorization'] = 'Bearer $token';
        handler.next(options);
      },
      onError: (e, handler) {
        final hadToken = e.requestOptions.headers.containsKey('Authorization');
        if (e.response?.statusCode == 401 && hadToken) {
          ref.read(authControllerProvider.notifier).handleUnauthorized();
        }
        handler.next(e);
      },
    ),
  );
  return dio;
});

/// Lớp bọc mỏng: trả JSON đã decode, ném [ApiException] với thông điệp tiếng Việt.
///
/// `get(..., conditional: true)` bật xác thực nhẹ ETag/304 giống `apiGet` của web: lưu
/// `{etag, body}` theo URL, lần sau gửi `If-None-Match`; server trả 304 → dùng lại body cũ,
/// không tải/parse lại. Chỉ bật cho endpoint đọc đã có ETag ở backend (reports, lookups,
/// tab chi tiết HĐ/gói thầu — xem docs/etag-304-plan.md). Kho nằm trong [Api]: dựng lại khi
/// đổi server, và AuthController xóa khi đổi người dùng → không lộ body của user trước.
class Api {
  Api(this._dio);
  final Dio _dio;
  final Map<String, ({String etag, dynamic body})> _cond = {};

  Future<T> _wrap<T>(Future<Response<dynamic>> Function() call) async {
    try {
      final res = await call();
      return res.data as T;
    } on DioException catch (e) {
      throw ApiException.fromDio(e);
    }
  }

  Future<T> get<T>(String path, {Map<String, dynamic>? query, bool conditional = false}) {
    if (!conditional) return _wrap(() => _dio.get(path, queryParameters: query));
    final key = Uri(path: path, queryParameters: query?.map((k, v) => MapEntry(k, '$v'))).toString();
    final prev = _cond[key];
    return _wrap<dynamic>(
      () => _dio
          .get(
            path,
            queryParameters: query,
            options: Options(
              headers: {if (prev != null) 'If-None-Match': prev.etag},
              validateStatus: (s) => s != null && ((s >= 200 && s < 300) || s == 304),
            ),
          )
          .then((res) {
            if (res.statusCode == 304 && prev != null) return Response(requestOptions: res.requestOptions, data: prev.body);
            final etag = res.headers.value('etag');
            if (etag != null) _cond[key] = (etag: etag, body: res.data);
            return res;
          }),
    ).then((v) => v as T);
  }

  /// Gửi multipart (đính tệp): [files] là `{tên field: [(tên tệp, bytes)]}`, [fields] là trường chữ.
  Future<T> upload<T>(String path, {Map<String, List<(String, List<int>)>> files = const {}, Map<String, Object?> fields = const {}}) {
    final form = FormData();
    fields.forEach((k, v) {
      if (v != null) form.fields.add(MapEntry(k, '$v'));
    });
    files.forEach((k, list) {
      for (final (name, bytes) in list) {
        form.files.add(MapEntry(k, MultipartFile.fromBytes(bytes, filename: name)));
      }
    });
    return _wrap(() => _dio.post(path, data: form));
  }

  /// Xóa kho ETag (gọi khi cần ép tải mới, vd kéo để làm mới).
  void clearConditional() => _cond.clear();
  Future<T> post<T>(String path, {Object? data}) => _wrap(() => _dio.post(path, data: data));
  Future<T> put<T>(String path, {Object? data}) => _wrap(() => _dio.put(path, data: data));
  Future<T> patch<T>(String path, {Object? data}) => _wrap(() => _dio.patch(path, data: data));
  Future<T> delete<T>(String path, {Object? data}) => _wrap(() => _dio.delete(path, data: data));
}

/// KHÔNG được watch authControllerProvider ở đây: AuthController đọc apiProvider (login,
/// /auth/me) → Riverpod báo phụ thuộc vòng. Kho ETag theo user được AuthController xóa
/// (`clearConditional`) khi đổi người dùng / đăng xuất.
final apiProvider = Provider<Api>((ref) => Api(ref.watch(dioProvider)));
