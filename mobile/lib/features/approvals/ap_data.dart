import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/auth/app_user.dart';
import '../../core/data/common_providers.dart';
import '../../core/format/formatters.dart';

typedef Json = Map<String, dynamic>;

const apBase = '/de-xuat';

/// Các mục của module (giống `approvalNav.js`): [admin] = cần quyền `approvals.forms.manage`.
const apSections = <String, ({String label, bool admin})>{
  'my': (label: 'Đơn của tôi', admin: false),
  'inbox': (label: 'Chờ tôi duyệt', admin: false),
  'upcoming': (label: 'Sắp đến lượt tôi', admin: false),
  'following': (label: 'Tôi theo dõi', admin: false),
  'all': (label: 'Tất cả đề xuất', admin: true),
  'forms': (label: 'Loại đơn', admin: true),
};

bool canManageApprovals(AppUser? u) => u?.has('approvals.forms.manage') ?? false;

List<Json> _list(Object? v) => [for (final e in (v as List? ?? const [])) Map<String, dynamic>.from(e as Map)];

/// Danh sách đơn theo mục (my / inbox / upcoming / following / all).
final apRequestsProvider = FutureProvider.family<List<Json>, String>((ref, section) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/approvals/requests/$section'));
});

final apRequestProvider = FutureProvider.family<Json, String>((ref, id) async {
  ref.watch(userIdProvider);
  return Map<String, dynamic>.from(await ref.watch(apiProvider).get<Map>('/approvals/requests/$id'));
});

/// Loại đơn người dùng được tạo (đã lọc theo phòng ban).
final apFormOptionsProvider = FutureProvider<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/approvals/form-options'));
});

final apSchemaProvider = FutureProvider.family<Json, String>((ref, formId) async {
  return Map<String, dynamic>.from(await ref.watch(apiProvider).get<Map>('/approvals/forms/$formId/schema'));
});

/// Chuỗi duyệt RÚT GỌN áp cho người đang đăng nhập (bỏ bước không hợp chức danh).
final apPreviewProvider = FutureProvider.family<Json, String>((ref, formId) async {
  ref.watch(userIdProvider);
  return Map<String, dynamic>.from(await ref.watch(apiProvider).get<Map>('/approvals/forms/$formId/preview-chain'));
});

/// Quản trị: mọi loại đơn + cấu hình đầy đủ 1 loại.
final apFormsProvider = FutureProvider<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  return _list(await ref.watch(apiProvider).get<dynamic>('/approvals/forms'));
});

final apFormProvider = FutureProvider.family<Json, String>((ref, id) async {
  return Map<String, dynamic>.from(await ref.watch(apiProvider).get<Map>('/approvals/forms/$id'));
});

/// Sau mỗi thao tác ghi: làm mới mọi danh sách + chi tiết đơn [id].
void apInvalidate(WidgetRef ref, [Object? id]) {
  ref.invalidate(apRequestsProvider);
  if (id != null) ref.invalidate(apRequestProvider('$id'));
}

// ── Trạng thái ──────────────────────────────────────────────────────────────

const apStatusLabels = {'draft': 'Nháp', 'pending': 'Chờ duyệt', 'approved': 'Đã duyệt', 'rejected': 'Từ chối', 'cancelled': 'Đã hủy'};
const apDecisionLabels = {'pending': 'Chờ', 'approved': 'Đã duyệt', 'rejected': 'Từ chối'};

(Color, Color) apStatusColor(Object? s) => switch ('$s') {
  'pending' => (const Color(0xFFFEF3C7), const Color(0xFFB45309)),
  'approved' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  'rejected' || 'cancelled' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  _ => (const Color(0xFFF1F5F9), const Color(0xFF475569)),
};

String apFormLabel(Json r) => '${'${r['form_icon'] ?? ''}'.isEmpty ? '' : '${r['form_icon']} '}${r['form_name'] ?? ''}';

// ── Quyền trên 1 đơn ────────────────────────────────────────────────────────

/// Tôi là người duyệt đang chờ ở bước hiện tại của đơn?
bool apCanDecide(Json r, int? uid) {
  if (uid == null || r['deleted_at'] != null || r['status'] != 'pending') return false;
  for (final s in _list(r['steps'])) {
    if ('${s['step_order']}' != '${r['current_step']}' || s['status'] != 'pending') continue;
    if (_list(s['approvers']).any((a) => '${a['approver_id']}' == '$uid' && a['decision'] == 'pending')) return true;
  }
  return false;
}

bool apIsMine(Json r, int? uid) => uid != null && '${r['requester_id']}' == '$uid';

/// Người gửi được đính kèm khi đơn còn nháp/chờ duyệt (và chưa bị xóa).
bool apCanAttach(Json r, int? uid) => apIsMine(r, uid) && r['deleted_at'] == null && (r['status'] == 'draft' || r['status'] == 'pending');

// ── Giá trị trường ──────────────────────────────────────────────────────────

/// Loại tiền của trường/cột "Số tiền" (mặc định VND).
String apCurrency(Object? cfg) => cfg is Map && '${cfg['currency'] ?? ''}'.isNotEmpty ? '${cfg['currency']}' : 'VND';

String apMoney(Object? v, String cur) {
  final n = num.tryParse('${v ?? ''}');
  if (n == null) return '${v ?? ''}';
  return cur == 'VND' ? '${fmtMoney(n)} ₫' : '${fmtMoney(n, currency: cur)} $cur';
}

/// Hiển thị giá trị 1 trường (không phải bảng) theo kiểu — giống `fmtValue` web.
String apFieldValue(Json field, Object? v) {
  if (v == null || v == '') return '—';
  switch (field['field_type']) {
    case 'date':
      return fmtDate(v);
    case 'date_range':
      final m = v is Map ? v : const {};
      return (m['from'] ?? m['to']) == null ? '—' : '${fmtDate(m['from'])} → ${fmtDate(m['to'])}';
    case 'checkbox':
      return v == true ? 'Có' : 'Không';
    case 'money':
      return apMoney(v, apCurrency(field['config']));
    default:
      return '$v';
  }
}

List<Json> apTableColumns(Json field) => _list(field['config'] is Map ? (field['config'] as Map)['columns'] : null);

String apCellValue(Json col, Object? v) {
  if (v == null || v == '') return '';
  return switch (col['type']) {
    'date' => fmtDate(v),
    'money' => fmtMoney(num.tryParse('$v') ?? 0, currency: '${col['currency'] ?? 'VND'}'),
    _ => '$v',
  };
}

/// Lỗi kiểm tra trước khi lưu/gửi: thiếu tiêu đề, trường bắt buộc, người duyệt tự chọn.
String? apValidate({
  required String title,
  required List<Json> fields,
  required Json values,
  required bool submit,
  List<Json> previewSteps = const [],
  Map<String, List<String>> picked = const {},
}) {
  if (title.trim().isEmpty) return 'Hãy nhập tiêu đề.';
  if (!submit) return null;
  // Cùng quy tắc với server lúc gửi (null / chuỗi rỗng / mảng rỗng = thiếu).
  final missingFields = [
    for (final f in fields)
      if (f['is_required'] == true && _blank(values['${f['field_key']}'])) '${f['label']}',
  ];
  if (missingFields.isNotEmpty) return 'Thiếu trường bắt buộc: ${missingFields.join(', ')}';
  final missing = [
    for (final s in previewSteps)
      if (s['approver_source'] == 'requester_pick' && (picked['${s['step_id']}'] ?? const []).isEmpty) '${s['name']}',
  ];
  if (missing.isNotEmpty) return 'Hãy chọn người duyệt cho bước: ${missing.join(', ')}';
  return null;
}

bool _blank(Object? v) => v == null || v == '' || (v is List && v.isEmpty);

/// Lọc theo loại đơn: danh sách loại suy từ chính các dòng (như `useFormTypeFilter`).
List<(String, String)> apFormTypes(List<Json> rows) {
  final m = <String, String>{};
  for (final r in rows) {
    m.putIfAbsent('${r['form_id']}', () => apFormLabel(r));
  }
  final out = [for (final e in m.entries) (e.key, e.value)];
  out.sort((a, b) => foldVi(a.$2).compareTo(foldVi(b.$2)));
  return out;
}

String apCopyText(Json r) {
  final b = StringBuffer('📝 ${r['title'] ?? ''}\nLoại đơn: ${apFormLabel(r)}\nNgười gửi: ${r['requester_name'] ?? ''}');
  b.write('\nTrạng thái: ${apStatusLabels[r['status']] ?? r['status']}');
  if (r['status'] == 'pending' && '${r['current_step_name'] ?? ''}'.isNotEmpty) b.write(' — bước ${r['current_step_name']}');
  final d = r['submitted_at'] ?? r['created_at'];
  if (d != null) b.write('\nNgày: ${fmtDate(d)}');
  return b.toString();
}
