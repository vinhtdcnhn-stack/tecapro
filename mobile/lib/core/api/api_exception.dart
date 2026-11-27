import 'package:dio/dio.dart';

/// Lỗi API đã chuẩn hóa: [message] là câu tiếng Việt hiển thị được cho người dùng
/// (server trả trong `{ error }`), [status] là mã HTTP (0 = không kết nối được).
class ApiException implements Exception {
  const ApiException(this.message, {this.status = 0, this.stale = false});
  final String message;
  final int status;

  /// 409 có cờ `conflict` từ `staleGuard` = người khác vừa lưu chen (khác 409 nghiệp vụ
  /// như trùng tên) → màn nên tải lại bản mới nhất.
  final bool stale;

  /// 409 — bản ghi đã bị người khác sửa (optimistic locking, `rejectIfStale`).
  bool get isConflict => status == 409;

  /// 423 — hợp đồng đã Hoàn thành / bảng giá đã khóa, mọi thao tác ghi bị chặn.
  bool get isLocked => status == 423;
  bool get isUnauthorized => status == 401;
  bool get isForbidden => status == 403;

  factory ApiException.fromDio(DioException e) {
    final res = e.response;
    if (res == null) {
      final tls = '${e.error}'.contains('Handshake') || '${e.error}'.contains('CERTIFICATE');
      return ApiException(
        tls
            ? 'Không bắt tay TLS được với máy chủ. Hãy nạp chứng chỉ máy khách (.p12) ở mục "Chứng chỉ máy khách".'
            : 'Không kết nối được máy chủ. Kiểm tra mạng và thử lại.',
      );
    }
    final data = res.data;
    final msg = data is Map && data['error'] is String ? data['error'] as String : null;
    return ApiException(
      msg ?? _fallback(res.statusCode ?? 0),
      status: res.statusCode ?? 0,
      stale: res.statusCode == 409 && data is Map && data['conflict'] == true,
    );
  }

  static String _fallback(int code) => switch (code) {
    401 => 'Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.',
    403 => 'Bạn không có quyền thực hiện thao tác này.',
    404 => 'Không tìm thấy dữ liệu.',
    409 => 'Dữ liệu đã được người khác cập nhật. Vui lòng tải lại.',
    423 => 'Dữ liệu đang bị khóa, không thể chỉnh sửa.',
    >= 500 => 'Máy chủ gặp lỗi. Vui lòng thử lại sau.',
    _ => 'Có lỗi xảy ra (HTTP $code).',
  };

  @override
  String toString() => message;
}
