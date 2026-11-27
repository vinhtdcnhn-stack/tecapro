import 'adm_data.dart';

/// Đồ thị phụ thuộc `requires` (mirror `permGraph.js` web / server): bật một quyền tự bật
/// tiền đề; bỏ một quyền gỡ luôn quyền đang phụ thuộc vào nó.
class PermGraph {
  PermGraph(List<Json> perms) {
    for (final p in perms) {
      final k = '${p['key']}';
      final req = [for (final r in p['requires'] as List? ?? const []) '$r'];
      _requires[k] = req;
      for (final r in req) {
        (_dependents[r] ??= []).add(k);
      }
    }
  }
  final _requires = <String, List<String>>{};
  final _dependents = <String, List<String>>{};

  /// Bao đóng tiền đề: [keys] + mọi requires (đệ quy).
  Set<String> expand(Iterable<String> keys) {
    final out = <String>{};
    void visit(String k) {
      if (!out.add(k)) return;
      for (final r in _requires[k] ?? const <String>[]) {
        visit(r);
      }
    }

    keys.forEach(visit);
    return out;
  }

  /// Bao đóng phụ thuộc của [key] (không gồm chính nó).
  Set<String> dependentsClosure(String key) {
    final out = <String>{};
    void visit(String k) {
      for (final d in _dependents[k] ?? const <String>[]) {
        if (out.add(d)) visit(d);
      }
    }

    visit(key);
    return out;
  }
}

/// Kết quả bật/tắt một quyền trong bộ grant hiện có.
/// [next] = bộ mới; [added] = quyền tự bật kèm (tiền đề); [removed] = quyền phụ thuộc bị gỡ kèm.
({Set<String> next, List<String> added, List<String> removed}) permToggle(PermGraph g, Set<String> cur, String key, bool checked) {
  final next = {...cur};
  if (checked) {
    final exp = g.expand([key]);
    final added = [
      for (final k in exp)
        if (!cur.contains(k) && k != key) k,
    ];
    next.addAll(exp);
    return (next: next, added: added, removed: const []);
  }
  final deps = [
    for (final k in g.dependentsClosure(key))
      if (cur.contains(k)) k,
  ];
  next
    ..remove(key)
    ..removeAll(deps);
  return (next: next, added: const [], removed: deps);
}

/// Gom quyền theo `group`, giữ thứ tự `sort_order` → [(nhóm, [quyền])].
List<(String, List<Json>)> permGroups(List<Json> perms) {
  final sorted = [...perms]..sort((a, b) => (num.tryParse('${a['sort_order']}') ?? 0).compareTo(num.tryParse('${b['sort_order']}') ?? 0));
  final order = <String>[];
  final map = <String, List<Json>>{};
  for (final p in sorted) {
    final g = '${p['group'] ?? ''}';
    if (!map.containsKey(g)) order.add(g);
    (map[g] ??= []).add(p);
  }
  return [for (final g in order) (g, map[g]!)];
}

/// Ghi đè theo người dùng: chạm "Cho phép"/"Thu hồi" → bật/tắt hiệu lực đó, đồng thời bỏ
/// hiệu lực còn lại (một quyền chỉ ở một trong hai bộ).
(Set<String>, Set<String>) permSetEffect(Set<String> allow, Set<String> deny, String key, String effect) {
  final a = {...allow}, d = {...deny};
  if (effect == 'allow') {
    a.contains(key) ? a.remove(key) : a.add(key);
    d.remove(key);
  } else {
    d.contains(key) ? d.remove(key) : d.add(key);
    a.remove(key);
  }
  return (a, d);
}
