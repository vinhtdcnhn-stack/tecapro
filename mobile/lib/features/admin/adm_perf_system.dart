import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/password_prompt.dart';
import 'adm_data.dart';

// ⓪ Tổng quan sức khỏe hệ thống (bản app của `SystemDashboard`) — chỉ xem, tự làm mới mỗi 6s.

const _green = Color(0xFF16A34A), _amber = Color(0xFFD97706), _red = Color(0xFFDC2626);

String perfBytes(Object? n) {
  final x = num.tryParse('${n ?? ''}');
  if (x == null) return '—';
  const u = ['B', 'KB', 'MB', 'GB', 'TB'];
  var i = 0;
  var v = x.toDouble();
  while (v >= 1024 && i < u.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(v >= 100 || i == 0 ? 0 : 1)} ${u[i]}';
}

String perfDur(Object? s) {
  final sec = num.tryParse('${s ?? ''}')?.toInt();
  if (sec == null) return '—';
  final d = sec ~/ 86400, h = (sec % 86400) ~/ 3600, m = (sec % 3600) ~/ 60;
  if (d > 0) return '${d}n ${h}g';
  if (h > 0) return '${h}g ${m}p';
  return '${m}p';
}

double? perfPct(Object? used, Object? total) {
  final u = num.tryParse('${used ?? ''}'), t = num.tryParse('${total ?? ''}');
  if (u == null || t == null || t == 0) return null;
  return (u / t * 1000).round() / 10;
}

/// Màu theo mức dùng (<70 xanh, <90 hổ phách, ≥90 đỏ); [inverse] cho chỉ số "cao là tốt".
Color perfColor(num? p, {bool inverse = false}) {
  if (p == null) return Colors.grey;
  if (inverse) return p >= 90 ? _green : (p >= 70 ? _amber : _red);
  return p >= 90 ? _red : (p >= 70 ? _amber : _green);
}

String _n(Object? v) => v == null ? '0' : NumberFormat('#,##0', 'vi_VN').format(num.tryParse('$v') ?? 0);

class AdmSystemDashboard extends ConsumerStatefulWidget {
  const AdmSystemDashboard({super.key});
  @override
  ConsumerState<AdmSystemDashboard> createState() => _State();
}

class _State extends ConsumerState<AdmSystemDashboard> {
  Json? _data;
  Object? _error;
  bool _loading = false, _flushing = false;
  (bool, String)? _flushMsg;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 6), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() => _loading = true);
    try {
      final d = Map<String, dynamic>.from(await ref.read(apiProvider).get<Map>('/admin/system-health'));
      if (mounted) {
        setState(() {
          _data = d;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _flush() async {
    final pw = await askPassword(
      context,
      title: 'Xóa toàn bộ cache',
      message: 'Thao tác này xóa sạch cache Redis, mọi API sẽ nạp lại từ DB. Nhập mật khẩu của bạn để xác nhận.',
      ok: 'Xóa cache',
    );
    if (pw == null) return;
    setState(() {
      _flushing = true;
      _flushMsg = null;
    });
    try {
      final r = await ref.read(apiProvider).post<Map>('/admin/cache/flush', data: {'password': pw});
      if (mounted) setState(() => _flushMsg = (true, 'Đã xóa ${_n(r['cleared'])} key.'));
      _load();
    } catch (e) {
      if (mounted) setState(() => _flushMsg = (false, '$e'.replaceFirst('Exception: ', '')));
    } finally {
      if (mounted) setState(() => _flushing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      return _error != null ? ErrorView(error: _error!, onRetry: _load) : const Center(child: CircularProgressIndicator());
    }
    Json m(Object? o) => o is Map ? Map<String, dynamic>.from(o) : <String, dynamic>{};
    final os = m(d['os']), cpu = m(os['cpu']), mem = m(os['mem']), proc = m(d['process']);
    final disk = d['disk'] is Map ? m(d['disk']) : null;
    final db = m(d['db']), redis = m(d['redis']), sec = m(d['security']);
    final app = d['app'] is Map ? m(d['app']) : null;
    final load = [for (final x in cpu['loadavg'] as List? ?? const []) (x as num).toDouble()];
    final conns = m(db['connections']), pool = m(db['pool']);

    final cards = <Widget>[
      _Card('🖥️ Phần cứng / Hệ điều hành', [
        _Row('Máy chủ', '${os['hostname'] ?? '—'}'),
        _Row('Nền tảng', '${os['platform']} ${os['release']} (${os['arch']})'),
        _Row('Uptime máy', perfDur(os['uptimeSec'])),
        _Gauge('CPU (${cpu['cores']} nhân)', cpu['usagePct'] as num?, cpu['usagePct'] == null ? 'không đo được' : '${cpu['usagePct']}%'),
        _Row('CPU model', '${cpu['model'] ?? '—'}', small: true),
        _Row('Load avg', load.any((x) => x > 0) ? load.map((x) => x.toStringAsFixed(2)).join(' / ') : '— (chỉ có trên Linux)', small: true),
        _Gauge('RAM', perfPct(mem['usedBytes'], mem['totalBytes']), '${perfBytes(mem['usedBytes'])} / ${perfBytes(mem['totalBytes'])}'),
      ]),
      _Card('💾 Đĩa', [
        if (disk == null)
          const _Row('Trạng thái', 'Không đọc được')
        else ...[
          _Gauge(
            'Dung lượng',
            perfPct(disk['usedBytes'], disk['totalBytes']),
            'Đã dùng ${perfBytes(disk['usedBytes'])} / ${perfBytes(disk['totalBytes'])} — trống ${perfBytes(disk['freeBytes'])}',
          ),
          ..._diskBreakdown(disk),
        ],
      ]),
      _Card('🐘 Hệ thống CSDL PostgreSQL', [
        if (db['ok'] != true)
          _Row('Trạng thái', 'Lỗi: ${db['error'] ?? 'không kết nối'}', color: _red)
        else ...[
          _Row('Phiên bản', '${db['version'] ?? '—'}'),
          _Row('Kích thước DB', perfBytes(db['sizeBytes'])),
          () {
            final cp = perfPct(conns['total'], conns['max']);
            return _Row(
              'Kết nối',
              '${conns['active']} chạy · ${conns['total']} tổng / ${conns['max'] ?? '—'}${cp != null ? ' ($cp%)' : ''}',
              color: cp == null ? null : (cp >= 90 ? _red : (cp >= 80 ? _amber : null)),
            );
          }(),
          () {
            final pk = db['connPeakWeek'];
            if (pk is! Map) return const _Row('Đỉnh kết nối (7 ngày)', '— (đang thu thập)', small: true);
            final p = pk['pct'] as num?;
            return _Row(
              'Đỉnh kết nối (7 ngày)',
              '${pk['peak']} / ${pk['max']}${p != null ? ' ($p%)' : ''} · lúc ${fmtDateTime(pk['peakAt'])}',
              small: true,
              color: p == null ? null : (p >= 90 ? _red : (p >= 80 ? _amber : null)),
            );
          }(),
          () {
            final n = (conns['idleInTx'] as num?) ?? 0;
            return _Row('Idle in transaction', '$n', color: n > 0 ? _amber : _green);
          }(),
          () {
            final h = db['cacheHitPct'] as num?;
            return _Row(
              'Tỷ lệ hit cache',
              h == null ? '— (chưa có truy vấn)' : '$h%',
              color: h == null ? null : (h >= 99 ? _green : (h >= 95 ? _amber : _red)),
            );
          }(),
          _Row('Pool ứng dụng', '${pool['total']} mở · ${pool['idle']} rảnh · ${pool['waiting']} chờ', small: true),
        ],
      ]),
      _Card('🧠 Hệ thống Cache', [
        if (redis['ready'] != true)
          const _Row('Trạng thái', '○ tắt (query thẳng DB)', color: _amber)
        else ...[
          const _Row('Trạng thái', '● đang bật', color: _green),
          _Row('Số key', _n(redis['keys'])),
          if (redis['hitRatePct'] != null)
            _Gauge(
              'Tỷ lệ hit',
              redis['hitRatePct'] as num?,
              '${redis['hitRatePct']}% (${_n(redis['hits'])} hit / ${_n(redis['misses'])} miss)',
              inverse: true,
            )
          else
            const _Row('Tỷ lệ hit', '— (chưa có lượt truy vấn)'),
          if (redis['maxBytes'] != null && redis['maxBytes'] != 0)
            _Gauge('Bộ nhớ', perfPct(redis['usedBytes'], redis['maxBytes']), '${redis['usedHuman']} / ${redis['maxHuman']}')
          else
            _Row('Bộ nhớ dùng', '${redis['usedHuman'] ?? perfBytes(redis['usedBytes'])} (không giới hạn)'),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFB91C1C)),
            onPressed: _flushing ? null : _flush,
            icon: const Icon(Icons.delete_sweep_outlined),
            label: Text(_flushing ? 'Đang xóa…' : 'Xóa cache'),
          ),
          if (_flushMsg != null)
            Text('${_flushMsg!.$1 ? '✓' : '✕'} ${_flushMsg!.$2}', style: TextStyle(fontSize: 12, color: _flushMsg!.$1 ? _green : _red)),
        ],
      ]),
      _Card('⚙️ Tiến trình ứng dụng', [
        _Row('Node', '${os['nodeVersion'] ?? '—'}'),
        _Row('Môi trường', '${proc['env'] ?? '—'}'),
        _Row('Uptime tiến trình', perfDur(proc['uptimeSec'])),
        _Row('RSS', perfBytes(proc['rssBytes'])),
        _Row('Heap', '${perfBytes(proc['heapUsedBytes'])} / ${perfBytes(proc['heapTotalBytes'])}'),
        if (proc['eventLoopDelay'] is Map)
          () {
            final el = m(proc['eventLoopDelay']);
            final v = (el['p99'] as num?) ?? 0;
            return _Row('Trễ vòng lặp', 'p99 ${el['p99']}ms · đỉnh ${el['max']}ms', color: v >= 200 ? _red : (v >= 50 ? _amber : _green));
          }(),
        () {
          final p = proc['cpuPct'] as num?;
          return _Row('CPU tiến trình', p == null ? '— không đo được' : '$p%', color: p == null ? null : perfColor(p));
        }(),
      ]),
      if (app?['online'] is Map)
        () {
          final on = m(app!['online']);
          final users = [for (final u in on['users'] as List? ?? const []) '$u'];
          return _Card('🟢 Đang online', [
            _Row('Số người', _n(on['count']), color: (on['count'] as num? ?? 0) > 0 ? _green : null),
            if (users.isNotEmpty)
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final u in users)
                    Chip(
                      label: Text(u, style: const TextStyle(fontSize: 12)),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
          ]);
        }(),
      _Card('🛡️ Chống dò quét (fail2ban)', [
        if (sec['available'] != true)
          _Row('Trạng thái', '○ ${sec['hint'] ?? 'Không có dữ liệu'}', color: _amber)
        else ...[
          _Row('IP đang bị chặn', _n(sec['currentlyBanned']), color: (sec['currentlyBanned'] as num? ?? 0) > 0 ? _red : _green),
          _Row('Tổng lượt chặn', _n(sec['totalBanned'])),
          _Row('Tổng lượt dò/thất bại', _n(sec['totalFailed']), small: true),
          for (final j in sec['jails'] as List? ?? const [])
            _Row(
              '${(j as Map)['name']}',
              j['currentlyBanned'] == null ? '—' : '🔒 ${_n(j['currentlyBanned'])} · Σ ${_n(j['totalBanned'])}',
              small: true,
            ),
        ],
      ]),
      if (app != null)
        _Card('📊 Dữ liệu', [
          _Row('Người dùng', _n(app['users'])),
          _Row('Khách hàng', _n(app['customers'])),
          _Row('Hợp đồng bán', _n(app['contracts'])),
        ]),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 32),
        children: [
          Text(
            'Tự làm mới mỗi 6s.${_loading ? ' ● đang cập nhật' : ''}  Cập nhật: ${fmtDateTime(d['now'])}',
            style: const TextStyle(color: Colors.grey, fontSize: 12.5),
          ),
          const SizedBox(height: 8),
          LayoutBuilder(
            builder: (context, c) {
              final cols = (c.maxWidth / 320).floor().clamp(1, 3);
              final w = (c.maxWidth - (cols - 1) * 12) / cols;
              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [for (final card in cards) SizedBox(width: w, child: card)],
              );
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _diskBreakdown(Json disk) {
    final b = disk['breakdown'];
    if (b is! Map) return const [];
    if (b['uploadsBytes'] == null) return const [Text('Đang đo phân rã dung lượng…', style: TextStyle(fontSize: 12, color: Colors.grey))];
    num v(Object? x) => num.tryParse('${x ?? ''}') ?? 0;
    final used = v(disk['usedBytes']), up = v(b['uploadsBytes']), bk = v(b['backupBytes']);
    final dbB = [v(disk['dbSizeBytes']), (used - up - bk).clamp(0, double.infinity)].reduce((a, c) => a < c ? a : c);
    final other = (used - up - bk - dbB).clamp(0, double.infinity);
    return [
      const Divider(height: 12),
      const Text('Phân rã dung lượng', style: TextStyle(fontSize: 12, color: Colors.grey)),
      _Row('Tệp đính kèm (uploads)', perfBytes(up), small: true),
      _Row('Bản sao lưu (.tar)', perfBytes(bk), small: true),
      _Row('Cơ sở dữ liệu', perfBytes(dbB), small: true),
      _Row('Khác / hệ thống', perfBytes(other), small: true),
      _Row('Trống', perfBytes(disk['freeBytes']), small: true),
      if (b['measuredAt'] != null)
        Text(
          'Đo lúc ${fmtDateTime(b['measuredAt'])} · làm mới ~10 phút/lần${b['computing'] == true ? ' · đang đo lại…' : ''}',
          style: const TextStyle(fontSize: 11, color: Colors.grey),
        ),
    ];
  }
}

class _Card extends StatelessWidget {
  const _Card(this.title, this.children);
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          ...children,
        ],
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.k, this.v, {this.small = false, this.color});
  final String k, v;
  final bool small;
  final Color? color;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        k,
        style: TextStyle(color: Colors.grey.shade600, fontSize: small ? 12 : 13),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          v,
          textAlign: TextAlign.right,
          style: TextStyle(
            fontSize: small ? 12 : 13,
            color: color ?? (small ? Colors.grey : null),
            fontWeight: color != null || !small ? FontWeight.w600 : FontWeight.w400,
          ),
        ),
      ),
    ],
  );
}

class _Gauge extends StatelessWidget {
  const _Gauge(this.label, this.pct, this.text, {this.inverse = false});
  final String label, text;
  final num? pct;
  final bool inverse;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Text(label, style: TextStyle(color: Colors.grey.shade600, fontSize: 13)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
          ),
        ],
      ),
      const SizedBox(height: 4),
      ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: LinearProgressIndicator(
          value: pct == null ? 0 : (pct! / 100).clamp(0, 1).toDouble(),
          minHeight: 8,
          backgroundColor: const Color(0xFFF1F5F9),
          color: perfColor(pct, inverse: inverse),
        ),
      ),
    ],
  );
}
