import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../../core/ui/date_input.dart';
import 'adm_audit_labels.dart';
import 'adm_data.dart';
import 'adm_paged.dart';

/// Nhật ký thay đổi (bản app của `AuditLogPage`, chỉ admin): lọc từ khóa / đối tượng /
/// người thao tác / thao tác / khoảng ngày, tải dần; chạm một dòng để xem chi tiết cũ → mới.
class AdmAuditView extends ConsumerStatefulWidget {
  const AdmAuditView({super.key});
  @override
  ConsumerState<AdmAuditView> createState() => _State();
}

class _State extends AdmPagedState<AdmAuditView> {
  String _q = '', _table = '', _actor = '', _op = '';
  String? _from, _to;
  int _reset = 0;
  Timer? _debounce;
  List<String> _tables = [];
  List<Json> _actors = [];
  final _open = <Object?>{};

  @override
  void initState() {
    super.initState();
    api.get<Map>('/audit/options').then((d) {
      if (!mounted) return;
      setState(() {
        _tables = [for (final t in d['tables'] as List? ?? const []) '$t'];
        _actors = [for (final a in d['actors'] as List? ?? const []) Map<String, dynamic>.from(a as Map)];
      });
    }, onError: (_) {});
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  @override
  (String, Map<String, dynamic>) request(int p) => (
    '/audit/changes',
    {
      if (_q.trim().isNotEmpty) 'q': _q.trim(),
      if (_table.isNotEmpty) 'tableName': _table,
      if (_actor.isNotEmpty) 'actorId': _actor,
      if (_op.isNotEmpty) 'op': _op,
      if (_from != null) 'from': _from,
      if (_to != null) 'to': _to,
    },
  );

  void _changed(VoidCallback f) {
    setState(f);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () => load(1));
  }

  Widget _drop(String label, String value, List<(String, String)> opts, ValueChanged<String> on, double width) => SizedBox(
    width: width,
    child: DropdownButtonFormField<String>(
      key: ValueKey('$label$_reset'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        for (final (v, l) in opts)
          DropdownMenuItem(
            value: v,
            child: Text(l, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => _changed(() => on(v ?? '')),
    ),
  );

  Widget _filters() => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      SizedBox(
        width: 240,
        child: TextField(
          key: ValueKey('q$_reset'),
          decoration: const InputDecoration(labelText: 'Số HĐ / tên người thao tác', isDense: true, prefixIcon: Icon(Icons.search)),
          onChanged: (v) => _changed(() => _q = v),
        ),
      ),
      _drop('Đối tượng', _table, [('', 'Mọi đối tượng'), for (final t in _tables) (t, auditTableLabel(t))], (v) => _table = v, 220),
      _drop(
        'Người thao tác',
        _actor,
        [('', 'Mọi người thao tác'), for (final a in _actors) ('${a['id']}', '${a['full_name'] ?? a['email']}')],
        (v) => _actor = v,
        200,
      ),
      _drop('Thao tác', _op, [('', 'Mọi thao tác'), for (final e in auditOps.entries) (e.key, e.value.$1)], (v) => _op = v, 150),
      SizedBox(
        width: 160,
        child: DateInput(key: ValueKey('f$_reset'), label: 'Từ ngày', value: _from, onChanged: (v) => _changed(() => _from = v)),
      ),
      SizedBox(
        width: 160,
        child: DateInput(key: ValueKey('t$_reset'), label: 'Đến ngày', value: _to, onChanged: (v) => _changed(() => _to = v)),
      ),
      TextButton(
        onPressed: () => _changed(() {
          _q = _table = _actor = _op = '';
          _from = _to = null;
          _reset++;
        }),
        child: const Text('Xóa lọc'),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () => load(1),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 32),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          _filters(),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('$total bản ghi', style: const TextStyle(color: Colors.grey)),
          ),
          if (error != null && items.isEmpty) ErrorView(error: error!, onRetry: () => load(1)),
          if (loading && items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (!loading && error == null && items.isEmpty) const EmptyView(message: 'Chưa có thay đổi nào.'),
          for (final it in items)
            _AuditCard(
              row: it,
              open: _open.contains(it['id']),
              onToggle: () => setState(() => _open.contains(it['id']) ? _open.remove(it['id']) : _open.add(it['id'])),
            ),
          footer,
        ],
      ),
    );
  }
}

class _AuditCard extends StatelessWidget {
  const _AuditCard({required this.row, required this.open, required this.onToggle});
  final Json row;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final (opLabel, opColor) = auditOps['${row['op']}'] ?? ('${row['op']}', Colors.grey);
    final who = '${row['actor_name'] ?? row['actor_email'] ?? '(hệ thống)'}';
    final obj = '${auditTableLabel(row['table_name'])}${row['row_id'] != null ? ' #${row['row_id']}' : ''}';
    final cid = row['contract_out_id'];
    final diff = open ? auditDiffRows(row) : const <(String, String?, String)>[];
    return CopyMenu(
      title: 'Nhật ký thay đổi',
      text: () => [
        '${fmtDateTime(row['at'])} · $who · $opLabel $obj',
        if (cid != null) 'Hợp đồng: ${row['contract_no'] ?? 'HĐ #$cid'}',
        for (final (f, o, n) in auditDiffRows(row)) o == null ? '- $f: $n' : '- $f: $o → $n',
      ].join('\n'),
      child: Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(open ? Icons.expand_more : Icons.chevron_right, size: 20, color: Colors.grey),
                    Text(
                      opLabel,
                      style: TextStyle(color: opColor, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(obj, style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 20, top: 2),
                  child: Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(fmtDateTime(row['at']), style: const TextStyle(color: Colors.grey, fontSize: 12.5)),
                      Text(who, style: const TextStyle(fontSize: 12.5)),
                      if (cid != null)
                        InkWell(
                          onTap: () => context.push('/qlda/$cid'),
                          child: Text(
                            '${row['contract_no'] ?? 'HĐ #$cid'}',
                            style: TextStyle(color: Theme.of(context).colorScheme.primary, fontSize: 12.5),
                          ),
                        ),
                    ],
                  ),
                ),
                if (open)
                  Padding(
                    padding: const EdgeInsets.only(left: 20, top: 8),
                    child: diff.isEmpty
                        ? Text(row['op'] == 'U' ? 'Không có trường nào thay đổi.' : '(không có dữ liệu)', style: const TextStyle(color: Colors.grey))
                        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final d in diff) _DiffLine(d)]),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DiffLine extends StatelessWidget {
  const _DiffLine(this.d);
  final (String, String?, String) d;
  @override
  Widget build(BuildContext context) {
    final (field, old, now) = d;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$field: ',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (old != null) ...[
              TextSpan(
                text: old,
                style: const TextStyle(color: Color(0xFFB91C1C), decoration: TextDecoration.lineThrough),
              ),
              const TextSpan(text: '  →  '),
              TextSpan(
                text: now,
                style: const TextStyle(color: Color(0xFF15803D)),
              ),
            ] else
              TextSpan(text: now),
          ],
        ),
      ),
    );
  }
}
