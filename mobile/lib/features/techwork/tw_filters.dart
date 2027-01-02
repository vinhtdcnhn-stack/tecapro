import '../../core/format/formatters.dart';
import '../../core/ui/date_range_sheet.dart' show DateRange;
import 'tw_data.dart';

// Tìm kiếm + lọc theo kỳ của bảng việc phòng — bản Dart của
// `src/components/techwork/techWorkFilters.js` (quy tắc phải khớp nhau).

/// Tìm không dấu theo tên việc, mã, khách hàng, mô tả, người nhận.
bool twMatchesSearch(Json t, String query) {
  final q = foldVi(query.trim());
  if (q.isEmpty) return true;
  return [
    t['title'],
    t['task_code'],
    t['customer_name'],
    t['description'],
    for (final a in twAssignees(t)) a['assignee_name'],
  ].any((v) => foldVi(v).contains(q));
}

const twPeriods = {'': 'Mọi thời gian', 'week': 'Tuần này', 'lastWeek': 'Tuần trước', 'month': 'Tháng này', 'custom': 'Khoảng ngày…'};

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

/// Khoảng ngày của kỳ chứa [today]; tuần từ thứ Hai đến Chủ nhật.
DateRange twPeriodRange(String key, {String? today}) {
  final p = (today ?? todayIso()).split('-').map(int.parse).toList();
  if (key == 'month') return DateRange(_iso(DateTime.utc(p[0], p[1], 1)), _iso(DateTime.utc(p[0], p[1] + 1, 0)));
  final d = DateTime.utc(p[0], p[1], p[2]);
  final monday = d.subtract(Duration(days: d.weekday - 1 + (key == 'lastWeek' ? 7 : 0)));
  return DateRange(_iso(monday), _iso(monday.add(const Duration(days: 6))));
}

/// Ngày hoàn thành theo giờ VN (UTC+7), null nếu việc chưa xong.
String? twCompletedDay(Json t) {
  if (t['status'] != 'Hoàn thành') return null;
  final d = DateTime.tryParse('${t['completed_at'] ?? ''}');
  return d == null ? null : _iso(d.toUtc().add(const Duration(hours: 7)));
}

/// Nhóm của việc trong kỳ: 'done' | 'doing' | null (không thuộc kỳ). Việc xong SAU kỳ vẫn là
/// đang làm trong kỳ đó. Đầu khoảng để trống = không giới hạn.
String? twPeriodGroup(Json t, DateRange r) {
  if (t['status'] == 'Hủy' || t['status'] == 'Chờ xử lý') return null;
  final to = r.to.isEmpty ? '9999-12-31' : r.to;
  final done = twCompletedDay(t);
  if (done != null && done.compareTo(r.from) >= 0 && done.compareTo(to) <= 0) return 'done';
  final start = '${t['start_date'] ?? ''}';
  if (start.isNotEmpty && start.compareTo(to) <= 0 && (done == null || done.compareTo(to) > 0)) return 'doing';
  return null;
}

/// "đã N ngày" (chưa xong) / "làm trong N ngày" (đã xong) — tính cả ngày đầu và ngày cuối.
String twDurationText(Json t, {String? today}) {
  final start = DateTime.tryParse('${t['start_date'] ?? ''}');
  if (start == null || t['status'] == 'Hủy') return '';
  final done = twCompletedDay(t);
  final end = DateTime.parse(done ?? today ?? todayIso());
  final n = DateTime.utc(end.year, end.month, end.day).difference(DateTime.utc(start.year, start.month, start.day)).inDays + 1;
  if (done != null) return 'làm trong ${n < 1 ? 1 : n} ngày';
  return n < 1 ? 'chưa tới ngày bắt đầu' : 'đã $n ngày';
}
