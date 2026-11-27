import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import 'adm_data.dart';
import 'adm_perf_system.dart';

/// "1.2s" khi ≥1000ms, còn lại "123ms".
String perfMs(Object? v) {
  final ms = num.tryParse('${v ?? ''}') ?? 0;
  return ms >= 1000 ? '${(ms / 1000).toStringAsFixed(1)}s' : '${ms.round()}ms';
}

/// Lọc route theo cột Cache: all | cached | uncached.
List<Json> perfFilterRoutes(List<Json> rows, String f) => switch (f) {
  'cached' => rows.where((r) => r['cached'] == true).toList(),
  'uncached' => rows.where((r) => r['cached'] != true).toList(),
  _ => rows,
};

/// Chẩn đoán hiệu năng (bản app của `CacheHintPage`, chỉ admin): ⓪ tổng quan hệ thống,
/// ① route đọc theo tải (cờ 🔴 nóng + chậm + chưa cache), ② câu truy vấn đắt nhất. Chỉ XEM.
class AdmPerfView extends ConsumerStatefulWidget {
  const AdmPerfView({super.key});
  @override
  ConsumerState<AdmPerfView> createState() => _State();
}

class _State extends ConsumerState<AdmPerfView> {
  String _tab = 'system', _cacheFilter = 'all';
  Json? _hints, _slow;
  bool _loading = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiProvider);
      final r = await Future.wait([
        api.get<Map>('/admin/cache-hints'),
        api.get<Map>('/admin/slow-queries', query: {'limit': 30}),
      ]);
      if (!mounted) return;
      setState(() {
        _hints = Map<String, dynamic>.from(r[0]);
        _slow = Map<String, dynamic>.from(r[1]);
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _reset() async {
    if (!await confirm(context, 'Đặt lại bộ đếm route (in-memory)? Số liệu tích lũy sẽ về 0.', ok: 'Đặt lại')) return;
    try {
      await ref.read(apiProvider).post<dynamic>('/admin/cache-hints/reset');
      await _load();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  List<Json> get _rows => [for (final e in _hints?['rows'] as List? ?? const []) Map<String, dynamic>.from(e as Map)];

  @override
  Widget build(BuildContext context) {
    final suggest = _rows.where((r) => r['suggest'] == true).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: SegmentedButton<String>(
            showSelectedIcon: false,
            segments: [
              const ButtonSegment(value: 'system', label: Text('Tổng quan')),
              ButtonSegment(value: 'routes', label: Text('Route theo tải${suggest > 0 ? ' ($suggest 🔴)' : ''}')),
              const ButtonSegment(value: 'queries', label: Text('Truy vấn đắt')),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
          ),
        ),
        if (_tab != 'system')
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _hints?['cacheReady'] == true ? '● Hệ thống cache: đang bật' : '○ Hệ thống cache: tắt (query thẳng DB)',
                  style: TextStyle(color: _hints?['cacheReady'] == true ? const Color(0xFF16A34A) : const Color(0xFFCC6600)),
                ),
                TextButton.icon(onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh), label: Text(_loading ? 'Đang tải…' : 'Làm mới')),
                if (_tab == 'routes') TextButton(onPressed: _loading ? null : _reset, child: const Text('Đặt lại bộ đếm')),
                Text(
                  'Chỉ để xem — gợi ý chỗ đáng bọc cache.${_hints?['since'] != null ? ' Đo từ ${fmtDateTime(_hints!['since'])}.' : ''}',
                  style: const TextStyle(color: Colors.grey, fontSize: 12.5),
                ),
              ],
            ),
          ),
        Expanded(
          child: switch (_tab) {
            'system' => const AdmSystemDashboard(),
            _ when _error != null && _hints == null => ErrorView(error: _error!, onRetry: _load),
            _ when _hints == null => const Center(child: CircularProgressIndicator()),
            'routes' => _routes(suggest),
            _ => _queries(),
          },
        ),
      ],
    );
  }

  Widget _warmer() {
    final w = _hints?['warmer'];
    if (_hints?['cacheReady'] != true || w is! Map) return const SizedBox.shrink();
    final items = [
      ('Key đang theo dõi', w['tracked']),
      ('Đang chờ nạp', w['queued']),
      ('Đã nạp lại', w['warmed']),
      ('Có người đọc trước', w['skippedFresh']),
      ('Bỏ vì đổi tiếp', w['discarded']),
      ('Bỏ vì máy bận', w['dropped']),
    ];
    return Card(
      color: const Color(0xFFF3F7FF),
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            const Text(
              '♻️ Tự nạp lại cache khi rảnh — dữ liệu đổi thì cache bị vô hiệu, hệ thống tự nạp lại ở nền lúc không có ai dùng.',
              style: TextStyle(color: Color(0xFF1D4ED8), fontSize: 13),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (l, v) in items)
                  Container(
                    width: 130,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: const Color(0xFFE5E7EB)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        Text('${v ?? 0}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
              ],
            ),
            if (w['lastWarmAt'] != null)
              Text('Lần nạp gần nhất: ${fmtDateTime(w['lastWarmAt'])}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
          ],
        ),
      ),
    );
  }

  Widget _routes(int suggest) {
    final all = _rows;
    final rows = perfFilterRoutes(all, _cacheFilter);
    final cached = all.where((r) => r['cached'] == true).length;
    return AdaptiveTable<Json>(
      rows: rows,
      titleLabel: 'Route',
      titleFlex: 4,
      title: (r) => '${r['suggest'] == true ? '🔴 ' : ''}${r['route']}',
      subtitle: (r) => 'Lần cuối ${fmtDateTime(r['lastAt'])}',
      rowColor: (r) => r['suggest'] == true ? const Color(0xFFFFF5E6) : null,
      trailingLabel: 'Cache',
      trailing: (r) => Text(r['cached'] == true ? '✅' : '—'),
      columns: [
        TableCol('Gọi', (r) => Text('${r['count']}'), numeric: true),
        TableCol('rpm', (r) => Text('${r['rpm']}'), numeric: true),
        TableCol('TB', (r) => Text(perfMs(r['avgMs'])), numeric: true),
        TableCol('p95', (r) => Text(perfMs(r['p95Ms']), style: TextStyle(fontWeight: r['suggest'] == true ? FontWeight.w700 : null)), numeric: true),
        TableCol('Max', (r) => Text(perfMs(r['maxMs']), style: const TextStyle(color: Colors.grey)), numeric: true),
      ],
      onRefresh: _load,
      header: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _warmer(),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  suggest > 0 ? '$suggest route 🔴 nên xem xét cache (nóng + chậm + chưa cache).' : 'Cột Cache: ✅ = đã bọc cacheWrap/304, — = chưa.',
                  style: TextStyle(color: suggest > 0 ? const Color(0xFFCC6600) : Colors.grey),
                ),
                SizedBox(
                  width: 220,
                  child: DropdownButtonFormField<String>(
                    initialValue: _cacheFilter,
                    isDense: true,
                    decoration: const InputDecoration(labelText: 'Lọc Cache', isDense: true),
                    items: [
                      DropdownMenuItem(value: 'all', child: Text('Tất cả (${all.length})')),
                      DropdownMenuItem(value: 'cached', child: Text('✅ Đã cache ($cached)')),
                      DropdownMenuItem(value: 'uncached', child: Text('— Chưa cache (${all.length - cached})')),
                    ],
                    onChanged: (v) => setState(() => _cacheFilter = v ?? 'all'),
                  ),
                ),
              ],
            ),
            if (rows.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: EmptyView(
                  message: all.isEmpty
                      ? 'Chưa có lượt gọi nào được ghi nhận (cần traffic thật; dữ liệu mất khi restart).'
                      : 'Không có route khớp bộ lọc.',
                ),
              ),
          ],
        ),
      ),
      wrap: (r, child) => CopyMenu(
        title: '${r['route']}',
        text: () =>
            '${r['route']}\nGọi: ${r['count']} · rpm ${r['rpm']} · TB ${perfMs(r['avgMs'])} · p95 ${perfMs(r['p95Ms'])} · Max ${perfMs(r['maxMs'])} · Cache: ${r['cached'] == true ? 'có' : 'chưa'}',
        child: child,
      ),
    );
  }

  Widget _queries() {
    final s = _slow;
    if (s != null && s['available'] != true) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Card(
          color: const Color(0xFFFFF8EF),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text('${s['hint'] ?? 'pg_stat_statements chưa bật.'}', style: const TextStyle(color: Color(0xFFCC6600))),
          ),
        ),
      );
    }
    final rows = [for (final e in s?['rows'] as List? ?? const []) Map<String, dynamic>.from(e as Map)];
    return AdaptiveTable<Json>(
      rows: rows,
      titleLabel: 'Query',
      titleFlex: 6,
      title: (q) => '${q['query']}',
      columns: [
        TableCol('Tổng', (q) => Text(perfMs(q['total_ms'])), numeric: true),
        TableCol('Gọi', (q) => Text('${q['calls']}'), numeric: true),
        TableCol('TB/lần', (q) => Text(perfMs(q['mean_ms'])), numeric: true),
        TableCol('Rows', (q) => Text('${q['rows']}', style: const TextStyle(color: Colors.grey)), numeric: true),
      ],
      onRefresh: _load,
      header: rows.isEmpty
          ? const Padding(
              padding: EdgeInsets.all(24),
              child: EmptyView(message: 'Chưa có dữ liệu.'),
            )
          : null,
      wrap: (q, child) => CopyMenu(title: 'Câu truy vấn', text: () => '${q['query']}', child: child),
    );
  }
}
