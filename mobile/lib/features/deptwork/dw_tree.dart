import '../../core/format/formatters.dart';
import 'dw_data.dart';

// Cây việc phòng (cha → con → cháu) — bản Dart của `src/components/deptwork/deptWorkTree.js`,
// quy tắc phải khớp server (`server/services/deptWorkTree.js`).

const dwMaxLevel = 3;

String _k(Object? v) => '${v ?? ''}';
bool _isRoot(Json t) => _k(t['parent_id']).isEmpty;
bool _closed(Json t) => (t['status'] == 'Hoàn thành' && t['completion_pending'] != true) || t['status'] == 'Hủy';

List<Json> dwChildren(List<Json> tasks, Object? id) => tasks.where((t) => !_isRoot(t) && _k(t['parent_id']) == _k(id)).toList();

/// "Việc ông › Việc cha" — rỗng nếu là việc gốc.
String dwParentPath(Json t) => [t['grandparent_title'], t['parent_title']].where((x) => _k(x).isNotEmpty).join(' › ');

typedef DwRow = ({Json task, int depth, bool context, bool hasKids});

/// Số đầu việc: việc cha có việc con hiện bên dưới chỉ là tiêu đề, không đếm.
int dwCountWork(Iterable<DwRow> rows) => rows.where((r) => !r.hasKids).length;

/// Còn việc con chưa xong thì ẩn trạng thái việc cha; xong hết thì hiện lại. Việc đã Hủy vẫn hiện.
bool dwStatusHidden(Json t) => toNum(t['child_count']) > toNum(t['child_done_count']) && t['status'] != 'Hủy';

/// Xếp việc thành cây. Việc khớp tìm kiếm kéo theo việc con của nó; việc cha không khớp nhưng có
/// việc con khớp vẫn hiện với [DwRow.context] = true. Lọc trạng thái áp cho từng việc.
List<DwRow> dwTreeRows(List<Json> tasks, bool Function(Json) search, bool Function(Json) filter) {
  final byId = {for (final t in tasks) _k(t['id']): t};
  List<Json> up(Json t) {
    final out = <Json>[];
    for (var p = byId[_k(t['parent_id'])]; p != null && out.length < dwMaxLevel; p = byId[_k(p['parent_id'])]) {
      out.add(p);
    }
    return out;
  }

  final hit = <String>{}, shown = <String>{}, roots = <String>{};
  for (final t in tasks) {
    final chain = [t, ...up(t)];
    if (!filter(t) || !chain.any(search)) continue;
    hit.add(_k(t['id']));
    shown.addAll(chain.map((x) => _k(x['id'])));
    roots.add(_k(chain.last['id']));
  }
  final out = <DwRow>[];
  void walk(Json t, int depth) {
    final kids = dwChildren(tasks, t['id']).where((c) => shown.contains(_k(c['id']))).toList();
    out.add((task: t, depth: depth, context: !hit.contains(_k(t['id'])), hasKids: kids.isNotEmpty));
    for (final c in kids) {
      walk(c, depth + 1);
    }
  }

  for (final id in roots) {
    walk(byId[id]!, 0);
  }
  return out;
}

/// Thêm việc con: quản lý, người tạo, mọi người đã nhận việc, nhóm trưởng việc cấp trên.
/// Server cũ chưa trả `level` → coi như chưa hỗ trợ.
bool dwCanAddChild(Json t, int? uid, bool manage) {
  final level = toNum(t['level']).toInt();
  if (level < 1 || level >= dwMaxLevel || t['status'] == 'Hoàn thành' || t['status'] == 'Hủy') return false;
  return manage ||
      t['is_upper_lead'] == true ||
      _k(t['created_by']) == '$uid' ||
      dwAssignees(t).any((a) => _k(a['assignee_id']) == '$uid' && a['accept_state'] == 'accepted');
}

/// Các việc chọn được làm việc cha cho [task] (null = việc đang tạo mới).
List<Json> dwParentOptions(List<Json> tasks, Json? task) {
  final banned = <String>{};
  int height(Json t) {
    banned.add(_k(t['id']));
    return 1 + dwChildren(tasks, t['id']).map(height).fold(0, (a, b) => a > b ? a : b);
  }

  final h = task == null ? 1 : height(task);
  return tasks.where((p) {
    if (banned.contains(_k(p['id'])) || toNum(p['level']).toInt() + h > dwMaxLevel) return false;
    if (task != null && !_isRoot(task) && _k(p['id']) == _k(task['parent_id'])) return true;
    return (p['status'] != 'Hoàn thành' && p['status'] != 'Hủy') || (task != null && _closed(task));
  }).toList();
}
