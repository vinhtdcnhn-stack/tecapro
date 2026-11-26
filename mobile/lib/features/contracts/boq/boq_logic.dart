import '../../../core/format/formatters.dart';

typedef Json = Map<String, dynamic>;

/// Loại dòng bảng giá phân cấp: PHẦN (zone) → Hệ thống/nhóm (group) → dòng có giá (leaf).
enum BoqKind { zone, group, leaf }

BoqKind boqKind(Json r) => switch ('${r['row_kind'] ?? 'leaf'}') {
  'zone' => BoqKind.zone,
  'group' => BoqKind.group,
  _ => BoqKind.leaf,
};

String _id(Json r) => '${r['id']}';
String? _pid(Json r) => r['parent_id'] == null ? null : '${r['parent_id']}';

/// Làm tròn tiền theo đồng tiền HĐ: VND → số nguyên; ngoại tệ → 2 số lẻ (khớp server).
double roundMoney(Object? v, String currency) {
  final n = toNum(v);
  return currency == 'VND' ? n.roundToDouble() : (n * 100).roundToDouble() / 100;
}

/// Tiền 1 dòng lá: trước VAT = SL × đơn giá; sau VAT = trước × (1 + VAT%).
({double before, double after}) calcAmounts(Object? qty, Object? price, Object? vat, String currency) {
  final before = roundMoney(toNum(qty) * roundMoney(price, currency), currency);
  final after = roundMoney(before * (1 + toNum(vat) / 100), currency);
  return (before: before, after: after);
}

/// Một nút trên cây hiển thị: dòng + độ sâu + số thứ tự phân cấp ("1", "1.2", "1.2.3").
class BoqNode {
  const BoqNode(this.row, this.depth, this.no);
  final Json row;
  final int depth;
  final String no;
}

/// Thứ tự hiển thị theo cây (DFS), anh em giữ thứ tự mảng (đã sort theo sort_order).
/// Cha không tồn tại → coi là gốc. Bản app của `buildTreeOrder`.
List<BoqNode> buildTreeOrder(List<Json> rows) {
  final ids = {for (final r in rows) _id(r)};
  final kids = <String, List<Json>>{};
  final roots = <Json>[];
  for (final r in rows) {
    final p = _pid(r);
    if (p != null && ids.contains(p)) {
      (kids[p] ??= []).add(r);
    } else {
      roots.add(r);
    }
  }
  final out = <BoqNode>[];
  final seen = <String>{};
  void walk(Json n, int depth, String no) {
    if (!seen.add(_id(n))) return;
    out.add(BoqNode(n, depth, no));
    var i = 0;
    for (final k in kids[_id(n)] ?? const <Json>[]) {
      walk(k, depth + 1, '$no.${++i}');
    }
  }

  var seq = 0;
  for (final r in roots) {
    walk(r, 0, '${++seq}');
  }
  for (final r in rows) {
    if (!seen.contains(_id(r))) out.add(BoqNode(r, 0, '${++seq}'));
  }
  return out;
}

/// id của một dòng + toàn bộ cây con (chặn chuyển một nhóm vào chính con của nó).
Set<String> subtreeIds(List<Json> rows, String rootId) {
  final out = {rootId};
  var changed = true;
  while (changed) {
    changed = false;
    for (final r in rows) {
      final p = _pid(r);
      if (p != null && out.contains(p) && out.add(_id(r))) changed = true;
    }
  }
  return out;
}

/// Tiền đã cộng dồn: lá = SL × đơn giá; nút có con = tổng con; nhóm bật `multiply_qty`
/// = tổng con × SL hệ thống. Trả id → (before, after, unitAfter = giá 1 bộ).
Map<String, ({double before, double after, double unitAfter})> computeRollup(List<Json> rows, String currency) {
  final ids = {for (final r in rows) _id(r)};
  final kids = <String, List<Json>>{};
  for (final r in rows) {
    final p = _pid(r);
    if (p != null && ids.contains(p)) (kids[p] ??= []).add(r);
  }
  final memo = <String, ({double before, double after, double unitAfter})>{};
  ({double before, double after, double unitAfter}) calc(Json r, Set<String> stack) {
    final id = _id(r);
    final m = memo[id];
    if (m != null) return m;
    final ks = kids[id];
    ({double before, double after, double unitAfter}) res;
    if (ks != null && ks.isNotEmpty && stack.add(id)) {
      var b = 0.0, a = 0.0;
      for (final k in ks) {
        final c = calc(k, stack);
        b += c.before;
        a += c.after;
      }
      stack.remove(id);
      if (r['multiply_qty'] == true) {
        final q = toNum(r['quantity']);
        res = (before: roundMoney(b * q, currency), after: roundMoney(a * q, currency), unitAfter: a);
      } else {
        res = (before: b, after: a, unitAfter: a);
      }
    } else if (boqKind(r) != BoqKind.leaf) {
      res = (before: 0, after: 0, unitAfter: 0);
    } else {
      final x = calcAmounts(r['quantity'], r['unit_price'], r['vat_rate'], currency);
      res = (before: x.before, after: x.after, unitAfter: x.after);
    }
    return memo[id] = res;
  }

  return {for (final r in rows) _id(r): calc(r, <String>{})};
}

/// Tổng HĐ = tổng các nút GỐC đã cộng dồn (tránh đếm trùng nhóm + con).
({double before, double after}) treeTotals(List<Json> rows, Map<String, ({double before, double after, double unitAfter})> roll) {
  final ids = {for (final r in rows) _id(r)};
  var b = 0.0, a = 0.0;
  for (final r in rows) {
    final p = _pid(r);
    if (p != null && ids.contains(p)) continue;
    b += roll[_id(r)]?.before ?? 0;
    a += roll[_id(r)]?.after ?? 0;
  }
  return (before: b, after: a);
}

String _normName(Object? s) => '${s ?? ''}'.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Tên trống / trùng tên với dòng khác CÙNG CHA → thông báo lỗi (server cũng chặn).
String? siblingNameError(List<Json> rows, {required String name, required String? parentId, String? selfId}) {
  final n = _normName(name);
  if (n.isEmpty) return 'Tên không được để trống.';
  final dup = rows.any((r) => _id(r) != selfId && _pid(r) == parentId && _normName(r['item_name']) == n);
  return dup ? 'Tên "${name.trim()}" đã trùng với một dòng khác trong cùng cành (cùng cấp).' : null;
}

/// Thứ tự mới sau khi đưa dòng [id] lên/xuống 1 bậc giữa các anh em (cùng cha).
/// Trả null nếu không đổi được (đã ở đầu/cuối).
List<Json>? moveAmongSiblings(List<Json> rows, String id, int delta) {
  final i = rows.indexWhere((r) => _id(r) == id);
  if (i < 0) return null;
  final p = _pid(rows[i]);
  final sib = [
    for (var k = 0; k < rows.length; k++)
      if (_pid(rows[k]) == p) k,
  ];
  final pos = sib.indexOf(i);
  final to = pos + delta;
  if (to < 0 || to >= sib.length) return null;
  final out = [...rows];
  final j = sib[to];
  out[i] = rows[j];
  out[j] = rows[i];
  return out;
}

// ── Bảo hành theo biên bản ──────────────────────────────────────────────────

/// Biên bản (tab Tiến độ) làm mốc bảo hành: ngày = NGÀY THỰC TẾ (rỗng = chưa ký).
class BienBan {
  const BienBan(this.id, this.name, this.date);
  final String id, name, date;
  String get label => date.isNotEmpty ? '$name — ${fmtDate(date)}' : '$name — (chưa có ngày thực tế)';
}

/// Cộng N tháng vào ngày ISO, kẹp về cuối tháng (31/1 + 1 tháng = 28/2).
String addMonths(String iso, int months) {
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso);
  if (m == null) return '';
  final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
  final first = DateTime(y, mo + months, 1);
  final last = DateTime(first.year, first.month + 1, 0).day;
  final r = DateTime(first.year, first.month, d > last ? last : d);
  return '${r.year.toString().padLeft(4, '0')}-${r.month.toString().padLeft(2, '0')}-${r.day.toString().padLeft(2, '0')}';
}

/// Số tháng hợp lệ 0..1200, ngoài khoảng/rỗng → null.
int? normMonths(Object? v) {
  final n = int.tryParse('${v ?? ''}'.trim());
  return n != null && n >= 0 && n <= 1200 ? n : null;
}

/// Hiệu lực bảo hành của một dòng (trống → lấy mặc định cấp HĐ).
class RowWarranty {
  const RowWarranty({this.bbId, this.months, this.from = '', this.to = '', this.usesDefault = false, this.hasBBDate = false});
  final String? bbId;
  final int? months;
  final String from, to;
  final bool usesDefault, hasBBDate;

  /// Vì sao chưa tính ra ngày.
  String get missingHint {
    if (bbId == null && months == null) return 'Chưa đặt mốc BH';
    if (bbId == null) return 'Chưa chọn biên bản mốc';
    if (!hasBBDate) return 'Biên bản chưa có ngày thực tế';
    if (months == null) return 'Chưa nhập số tháng';
    return '';
  }
}

RowWarranty rowWarranty(Json row, ({String? bbId, int? months}) fallback, Map<String, BienBan> bbById) {
  final rowBB = row['warranty_bb_id'] == null || '${row['warranty_bb_id']}'.isEmpty ? null : '${row['warranty_bb_id']}';
  final rowMonths = normMonths(row['warranty_months']);
  final bbId = rowBB ?? fallback.bbId;
  final months = rowMonths ?? fallback.months;
  final from = bbId == null ? '' : (bbById[bbId]?.date ?? '');
  return RowWarranty(
    bbId: bbId,
    months: months,
    from: from,
    to: from.isNotEmpty && months != null ? addMonths(from, months) : '',
    usesDefault: rowBB == null && rowMonths == null && (bbId != null || months != null),
    hasBBDate: from.isNotEmpty,
  );
}
