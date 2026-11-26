import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../progress/progress_logic.dart' show dateDiff;

typedef Json = Map<String, dynamic>;

/// Hằng số + hàm thuần của tab Bảo hành HĐ bán — bản app của `warrantyUtils.js` / `serialPaste.js`.
const caseStatuses = ['Tiếp nhận', 'Đang xử lý', 'Chờ phụ kiện', 'Hoàn thành', 'Đóng'];
const casePriorities = ['Thấp', 'Bình thường', 'Cao', 'Khẩn'];
const activityTypes = ['Tiếp nhận', 'Kiểm tra hiện trường', 'Khắc phục', 'Thay thế thiết bị', 'Cập nhật tình trạng', 'Hoàn thành', 'Khác'];
const serialStatuses = ['Đang hoạt động', 'Lỗi', 'Đã thay thế', 'Ngừng sử dụng'];
const inactiveSerialStatuses = {'Đã thay thế', 'Ngừng sử dụng'};

String? _day(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : null;
}

enum WtyKind { none, active, expiring, expired }

/// Tình trạng bảo hành theo ngày hết hạn (≤ 30 ngày = sắp hết).
({String label, WtyKind kind}) warrantyStatus(Object? to, {String? today}) {
  final d = _day(to);
  if (d == null) return (label: 'Không xác định', kind: WtyKind.none);
  final days = dateDiff(today ?? todayIso(), d)!;
  if (days < 0) return (label: 'Hết bảo hành', kind: WtyKind.expired);
  if (days <= 30) return (label: 'Còn $days ngày', kind: WtyKind.expiring);
  return (label: 'Còn bảo hành', kind: WtyKind.active);
}

(Color, Color) wtyColor(WtyKind k) => switch (k) {
  WtyKind.expired => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  WtyKind.expiring => (const Color(0xFFFEF3C7), const Color(0xFFB45309)),
  WtyKind.active => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  WtyKind.none => (const Color(0xFFF3F4F6), const Color(0xFF6B7280)),
};

/// Hạn BH hiệu lực của serial: hạn riêng, không có thì kế thừa thiết bị.
({String? from, String? to}) effWarranty(Json? serial, Json? eq) =>
    (from: _day(serial?['warranty_from']) ?? _day(eq?['warranty_from']), to: _day(serial?['warranty_to']) ?? _day(eq?['warranty_to']));

List<Json> serialsOf(Json eq) => [for (final s in (eq['serials'] as List? ?? const [])) Map<String, dynamic>.from(s as Map)];

/// Thiết bị "linh kiện" (mọi serial đều có máy cha) — không hiện ở tab bàn giao.
bool isComponentEquipment(Json eq) {
  final ss = serialsOf(eq);
  return ss.isNotEmpty && ss.every((s) => s['parent_serial_id'] != null);
}

/// Gộp serial của mọi thiết bị thành danh sách phẳng (kèm tên/hãng/model/đợt + hạn hiệu lực).
List<Json> flattenSerials(List<Json> equipment) => [
  for (final eq in equipment)
    for (final s in serialsOf(eq))
      {
        ...s,
        'equipment_id': eq['id'],
        'eqName': eq['name'],
        'brand': eq['brand'],
        'model': eq['model'],
        'delivery_id': eq['delivery_id'],
        'effFrom': effWarranty(s, eq).from,
        'effTo': effWarranty(s, eq).to,
      },
];

/// Thống kê theo TỪNG serial; thiết bị không serial tính 1 đơn vị theo hạn thiết bị.
({int totalSerials, int expiring, int expired}) warrantyCounts(List<Json> equipment, {String? today}) {
  final tos = <String?>[];
  var total = 0;
  for (final eq in equipment) {
    final ss = serialsOf(eq);
    total += ss.length;
    if (ss.isEmpty) {
      tos.add(_day(eq['warranty_to']));
    } else {
      for (final s in ss) {
        tos.add(effWarranty(s, eq).to);
      }
    }
  }
  var expiring = 0, expired = 0;
  for (final to in tos) {
    final k = warrantyStatus(to, today: today).kind;
    if (k == WtyKind.expired) expired++;
    if (k == WtyKind.expiring) expiring++;
  }
  return (totalSerials: total, expiring: expiring, expired: expired);
}

/// Tách chuỗi dán (cột Excel = xuống dòng, hàng = Tab) thành serial; bỏ trống + trùng (không phân biệt hoa/thường).
List<String> splitSerials(String text) {
  final seen = <String>{};
  final out = <String>[];
  for (final raw in text.split(RegExp(r'[\r\n\t]+'))) {
    final sn = raw.trim();
    if (sn.isEmpty || !seen.add(sn.toLowerCase())) continue;
    out.add(sn);
  }
  return out;
}

/// Liệt kê gọn tối đa [max] mục cho hộp thoại.
String shortList(List<String> list, {int max = 10}) =>
    list.take(max).map((s) => '"$s"').join(', ') + (list.length > max ? '… (+${list.length - max})' : '');

bool caseOpen(Json c) => c['status'] != 'Đóng' && c['status'] != 'Hoàn thành';

(Color, Color) caseStatusColor(Object? s) => switch (s) {
  'Tiếp nhận' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  'Đang xử lý' => (const Color(0xFFFEF3C7), const Color(0xFFB45309)),
  'Chờ phụ kiện' => (const Color(0xFFEDE9FE), const Color(0xFF6D28D9)),
  'Hoàn thành' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  _ => (const Color(0xFFF3F4F6), const Color(0xFF4B5563)),
};

Color casePriorityColor(Object? p) => switch (p) {
  'Thấp' => const Color(0xFF6B7280),
  'Cao' => const Color(0xFFEA580C),
  'Khẩn' => const Color(0xFFDC2626),
  _ => const Color(0xFF2563EB),
};

String activityIcon(Object? type) => switch (type) {
  'Tiếp nhận' => '📥',
  'Kiểm tra hiện trường' => '🔍',
  'Khắc phục' => '🔧',
  'Thay thế thiết bị' => '🔄',
  'Hoàn thành' => '✅',
  _ => '📝',
};

/// Mã case gợi ý: `BH-năm-số thứ tự 3 chữ số`.
String nextCaseNo(int count, {int? year}) => 'BH-${year ?? DateTime.now().year}-${'${count + 1}'.padLeft(3, '0')}';

/// Lọc thiết bị theo từ khóa (tên/hãng/model/vị trí), không dấu.
bool equipmentMatches(Json e, String kw) {
  if (kw.isEmpty) return true;
  return [e['name'], e['brand'], e['model'], e['location']].any((v) => foldVi(v).contains(kw));
}

bool serialMatches(Json s, String kw) {
  if (kw.isEmpty) return true;
  return [s['serial_no'], s['eqName'], s['brand'], s['model']].any((v) => foldVi(v).contains(kw));
}

/// Số lượng gọn để sửa: "2.00" → "2", "1.50" → "1.5".
String qtyText(Object? v) {
  final n = num.tryParse('${v ?? ''}');
  if (n == null) return '';
  return n == n.roundToDouble() ? '${n.toInt()}' : '$n';
}
