// Công thức ngày của tab "Tiến độ theo biên bản" — bản Dart của `progressUtils.js` web.
// Dùng chung HĐ bán và HĐ nhập. Ngày là chuỗi ISO `yyyy-mm-dd` (cột DATE); tính bằng
// DateTime.utc để không lệch múi giờ.

typedef Json = Map<String, dynamic>;

String? _d10(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : null;
}

DateTime? _parse(String? iso) => iso == null ? null : DateTime.tryParse('${iso}T00:00:00Z');

String addDaysIso(String iso, int n) {
  final d = _parse(iso)!.add(Duration(days: n));
  return d.toIso8601String().substring(0, 10);
}

/// actual - planned (ngày); null khi thiếu một trong hai.
int? dateDiff(String? planned, String? actual) {
  final p = _parse(planned), a = _parse(actual);
  if (p == null || a == null) return null;
  return a.difference(p).inDays;
}

enum ProgType { unknown, overdue, pending, done, ok, late }

class ProgStatus {
  const ProgStatus(this.type, this.label);
  final ProgType type;
  final String label;
  bool get bad => type == ProgType.late || type == ProgType.overdue;
}

ProgStatus progStatus(String? planned, Object? actualRaw, {String? today}) {
  final actual = _d10(actualRaw);
  if (actual == null) {
    if (planned == null) return const ProgStatus(ProgType.unknown, '—');
    final left = dateDiff(today ?? _todayIso(), planned)!;
    if (left < 0) return ProgStatus(ProgType.overdue, 'Quá hạn ${-left} ngày');
    return const ProgStatus(ProgType.pending, 'Chưa hoàn thành');
  }
  final diff = dateDiff(planned, actual);
  if (diff == null) return const ProgStatus(ProgType.done, 'Hoàn thành');
  if (diff <= 0) return const ProgStatus(ProgType.ok, 'Đúng hạn');
  return ProgStatus(ProgType.late, 'Trễ $diff ngày');
}

String _todayIso() {
  final n = DateTime.now();
  return DateTime.utc(n.year, n.month, n.day).toIso8601String().substring(0, 10);
}

/// "Cần giục: còn N ngày" khi mốc dự kiến (biên bản chưa ký) còn 0..5 ngày.
String? forecastHint(String? forecast, {String? today}) {
  if (forecast == null) return null;
  final days = dateDiff(today ?? _todayIso(), forecast)!;
  return days >= 0 && days <= 5 ? 'Cần giục: còn $days ngày' : null;
}

bool _has(Object? v) => v != null && '$v' != '';
int? _int(Object? v) => int.tryParse('${v ?? ''}'.trim());

Map<String, Json> _byType(List<Json> rows) {
  final m = <String, Json>{};
  for (final r in rows) {
    if (_has(r['bb_type_id'])) m.putIfAbsent('${r['bb_type_id']}', () => r);
  }
  return m;
}

/// "Ngày theo HĐ" (động) cho từng dòng, khóa theo `_key`:
///  hd_base_anchor='contract' → ngày ký + hd_offset_days; hd_base_bb_type_id → ngày theo HĐ
///  của BB gốc (đệ quy, chặn vòng) + hd_offset_days; còn lại → planned_date nhập tay.
Map<String, String?> computePlannedDates(List<Json> rows, String? contractDate) {
  final anchor = _d10(contractDate);
  final byType = _byType(rows);
  final out = <String, String?>{};
  final visiting = <String>{};

  String? resolve(Json r) {
    final key = '${r['_key']}';
    if (out.containsKey(key)) return out[key];
    if (visiting.contains(key)) return null;
    visiting.add(key);
    final offset = _int(r['hd_offset_days']);
    String? result;
    if (r['hd_base_anchor'] == 'contract') {
      result = anchor != null && offset != null ? addDaysIso(anchor, offset) : null;
    } else if (_has(r['hd_base_bb_type_id'])) {
      final base = byType['${r['hd_base_bb_type_id']}'];
      final baseDate = base != null && '${base['_key']}' != key ? resolve(base) : null;
      result = baseDate != null && offset != null ? addDaysIso(baseDate, offset) : null;
    } else {
      result = _d10(r['planned_date']);
    }
    visiting.remove(key);
    out[key] = result;
    return result;
  }

  rows.forEach(resolve);
  return out;
}

/// "Ngày dự kiến" (động): theo NGÀY THỰC TẾ của mốc gốc (+ offset_days); mặc định mốc gốc là
/// biên bản liền trước; 'contract' = ngày ký; dòng đầu không mốc gốc → Ngày theo HĐ.
Map<String, String?> computeForecasts(List<Json> rows, String? contractDate, Map<String, String?> planned) {
  final anchor = _d10(contractDate);
  final byType = _byType(rows);
  final out = <String, String?>{};
  for (var i = 0; i < rows.length; i++) {
    final r = rows[i];
    final key = '${r['_key']}';
    final offset = _int(r['offset_days']);
    final base = _has(r['base_bb_type_id']) ? byType['${r['base_bb_type_id']}'] : null;
    String? result;
    if (r['base_anchor'] == 'contract' && anchor != null && offset != null) {
      result = addDaysIso(anchor, offset);
    } else if (base != null && '${base['_key']}' != key) {
      final a = _d10(base['actual_date']);
      result = a != null && offset != null ? addDaysIso(a, offset) : null;
    } else if (i > 0) {
      final a = _d10(rows[i - 1]['actual_date']);
      result = a != null && offset != null ? addDaysIso(a, offset) : null;
    } else {
      result = planned[key];
    }
    out[key] = result;
  }
  return out;
}

/// Giá trị ô chọn mốc gốc: '' (BB trước / Nhập ngày), 'contract', hoặc id loại BB.
String baseValue(Object? anchor, Object? typeId) => anchor == 'contract' ? 'contract' : (_has(typeId) ? '$typeId' : '');

/// Ghi lại mốc gốc vào dòng từ giá trị ô chọn (prefix '' cho Ngày dự kiến, 'hd_' cho Ngày theo HĐ).
void applyBase(Json r, String prefix, String val) {
  r['${prefix}base_anchor'] = val == 'contract' ? 'contract' : '';
  r['${prefix}base_bb_type_id'] = val == 'contract' || val.isEmpty ? '' : val;
}
