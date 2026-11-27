import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../home/widgets/stat_card.dart';
import 'cin_data.dart';

const logisticsStatuses = ['Chờ vận chuyển', 'Đang vận chuyển', 'Đã về kho', 'Giao hàng thành công'];

(Color, Color) logisticsStatusColor(Object? s) => switch ('$s') {
  'Giao hàng thành công' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  'Đã về kho' => (const Color(0xFFD1FAE5), const Color(0xFF065F46)),
  'Đang vận chuyển' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  _ => (const Color(0xFFF3F4F6), const Color(0xFF6B7280)),
};

final logisticsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, inId) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contract-ins/$inId/logistics', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

final logisticsUpdatesProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, id) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/contract-in-logistics/$id/updates');
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Tab "Logistics" HĐ nhập — bản app của `ContractInLogisticsTab`: các lô vận chuyển (đơn vị,
/// tracking, trạng thái, bảo hiểm), mở ra xem dòng thời gian cập nhật vận chuyển + thêm/xóa cập nhật.
class LogisticsTab extends ConsumerWidget {
  const LogisticsTab({super.key, required this.scope});
  final CinScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = scope;
    void reload() => ref.invalidate(logisticsProvider(s.id));

    Future<void> form([Json? r]) async {
      final body = await showRecordSheet<Json>(
        context,
        title: r == null ? 'Thêm lô vận chuyển' : 'Cập nhật lô vận chuyển',
        builder: (_) => _LogisticsForm(row: r),
      );
      if (body == null) return;
      try {
        final api = ref.read(apiProvider);
        if (r == null) {
          await api.post<dynamic>('/contract-ins/${s.id}/logistics', data: body);
        } else {
          await api.put<dynamic>('/contract-in-logistics/${r['id']}', data: body);
        }
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    Future<void> delete(Json r) async {
      if (!await confirm(context, 'Xóa lô vận chuyển "${r['carrier'] ?? r['tracking_no'] ?? '#${r['id']}'}"?', ok: 'Xóa', danger: true)) return;
      try {
        await ref.read(apiProvider).delete<dynamic>('/contract-in-logistics/${r['id']}');
        reload();
      } catch (e) {
        if (context.mounted) showApiError(context, e);
      }
    }

    return AsyncView<List<Json>>(
      value: ref.watch(logisticsProvider(s.id)),
      onRetry: reload,
      data: (list) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: s.canEdit
            ? FloatingActionButton.extended(heroTag: 'lgs-add', onPressed: form, icon: const Icon(Icons.add), label: const Text('Lô vận chuyển'))
            : null,
        body: RefreshIndicator(
          onRefresh: () async => reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (list.isNotEmpty)
                StatGrid(
                  children: [
                    StatCard(label: 'Tổng lô', value: '${list.length}', color: const Color(0xFF3B82F6)),
                    StatCard(
                      label: 'Đang vận chuyển',
                      value: '${list.where((r) => r['status'] == 'Đang vận chuyển').length}',
                      color: const Color(0xFF2563EB),
                    ),
                    StatCard(
                      label: 'Đã về kho / xong',
                      value: '${list.where((r) => r['status'] == 'Đã về kho' || r['status'] == 'Giao hàng thành công').length}',
                      color: const Color(0xFF16A34A),
                    ),
                    StatCard(label: 'Có bảo hiểm', value: '${list.where((r) => r['has_insurance'] == true).length}', color: const Color(0xFFD97706)),
                  ],
                ),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 24),
                  child: EmptyView(message: 'Chưa có lô vận chuyển nào.'),
                ),
              for (final r in list)
                CopyMenu(
                  title: '${r['carrier'] ?? 'Lô vận chuyển'}',
                  text: () => [
                    '🚚 Lô vận chuyển: ${r['carrier'] ?? '—'}${'${r['tracking_no'] ?? ''}'.isEmpty ? '' : ' · ${r['tracking_no']}'}',
                    'Trạng thái: ${r['status'] ?? ''} · ${r['has_insurance'] == true ? 'Có bảo hiểm' : 'Không có BH'}',
                    if ('${r['last_description'] ?? ''}'.isNotEmpty)
                      'Cập nhật cuối: ${r['last_description']} (${fmtDateTime(r['last_update_time'])})',
                    'HĐ nhập: ${s.contractNo}',
                  ].join('\n'),
                  link: absLink(ref, s.link('logistics')),
                  extra: [
                    if (s.canEdit) ...[
                      CopyMenuAction(Icons.edit_outlined, 'Sửa lô vận chuyển', () => form(r)),
                      CopyMenuAction(Icons.delete_outline, 'Xóa lô vận chuyển', () => delete(r)),
                    ],
                  ],
                  child: _LogisticsCard(scope: s, rec: r, onEdit: () => form(r), onDelete: () => delete(r)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LogisticsCard extends ConsumerWidget {
  const _LogisticsCard({required this.scope, required this.rec, required this.onEdit, required this.onDelete});
  final CinScope scope;
  final Json rec;
  final VoidCallback onEdit, onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = rec;
    final t = Theme.of(context);
    final muted = TextStyle(fontSize: 12, color: t.colorScheme.outline);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: Text(
          '${r['carrier'] ?? ''}'.isEmpty ? '(Chưa có đơn vị vận chuyển)' : '${r['carrier']}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ('${r['tracking_no'] ?? ''}'.isNotEmpty) Text('${r['tracking_no']}', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                CinPill('${r['status'] ?? ''}', logisticsStatusColor(r['status'])),
                CinPill(
                  r['has_insurance'] == true ? '🛡 Có bảo hiểm' : 'Không có BH',
                  r['has_insurance'] == true
                      ? (const Color(0xFFFEF9C3), const Color(0xFFA16207))
                      : (const Color(0xFFF3F4F6), const Color(0xFF9CA3AF)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              [
                if ('${r['last_description'] ?? ''}'.isNotEmpty) 'Cuối: ${r['last_description']}',
                if (r['last_update_time'] != null) fmtDateTime(r['last_update_time']),
                '${toNum(r['update_count']).toInt()} cập nhật',
              ].join(' · '),
              style: muted,
            ),
          ],
        ),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if ('${r['note'] ?? ''}'.isNotEmpty) Text('Ghi chú: ${r['note']}'),
          if (r['has_insurance'] == true && '${r['insurance_note'] ?? ''}'.isNotEmpty) Text('Bảo hiểm: ${r['insurance_note']}'),
          if (scope.canEdit) ...[
            Row(
              children: [
                TextButton.icon(onPressed: onEdit, icon: const Icon(Icons.edit_outlined), label: const Text('Sửa')),
                TextButton.icon(
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Xóa'),
                  style: TextButton.styleFrom(foregroundColor: t.colorScheme.error),
                ),
              ],
            ),
            _AddUpdate(logisticsId: '${r['id']}', inId: scope.id),
          ],
          _Updates(logisticsId: '${r['id']}', inId: scope.id, canEdit: scope.canEdit),
        ],
      ),
    );
  }
}

/// Ô thêm cập nhật vận chuyển: mô tả *, địa điểm, thời điểm (trống = ngay bây giờ).
class _AddUpdate extends ConsumerStatefulWidget {
  const _AddUpdate({required this.logisticsId, required this.inId});
  final String logisticsId, inId;
  @override
  ConsumerState<_AddUpdate> createState() => _AddUpdateState();
}

class _AddUpdateState extends ConsumerState<_AddUpdate> {
  final _desc = TextEditingController();
  final _loc = TextEditingController();
  DateTime? _time;
  bool _busy = false;

  @override
  void dispose() {
    _desc.dispose();
    _loc.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: _time ?? now, firstDate: DateTime(now.year - 5), lastDate: DateTime(now.year + 2));
    if (d == null || !mounted) return;
    final tm = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_time ?? now));
    if (tm == null) return;
    setState(() => _time = DateTime(d.year, d.month, d.day, tm.hour, tm.minute));
  }

  Future<void> _add() async {
    if (_desc.text.trim().isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(apiProvider)
          .post<dynamic>(
            '/contract-in-logistics/${widget.logisticsId}/updates',
            data: {
              'description': _desc.text.trim(),
              'location': _loc.text,
              'update_time': _time == null ? '' : DateFormat("yyyy-MM-dd'T'HH:mm").format(_time!),
            },
          );
      _desc.clear();
      _loc.clear();
      _time = null;
      ref.invalidate(logisticsUpdatesProvider(widget.logisticsId));
      ref.invalidate(logisticsProvider(widget.inId));
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 4, bottom: 8),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFF0FDF4),
      border: Border.all(color: const Color(0xFFBBF7D0)),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Thêm cập nhật vận chuyển',
          style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF15803D), fontSize: 12),
        ),
        TextField(
          controller: _desc,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Mô tả cập nhật *', hintText: 'VD: Hàng đã đến cảng Hải Phòng...', isDense: true),
        ),
        TextField(
          controller: _loc,
          decoration: const InputDecoration(labelText: 'Địa điểm', isDense: true),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: TextButton.icon(
                onPressed: _pickTime,
                icon: const Icon(Icons.schedule, size: 18),
                label: Text(
                  _time == null ? 'Thời điểm: ngay bây giờ' : DateFormat('dd/MM/yyyy HH:mm').format(_time!),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            FilledButton(onPressed: _busy || _desc.text.trim().isEmpty ? null : _add, child: Text(_busy ? 'Đang lưu…' : 'Thêm')),
          ],
        ),
      ],
    ),
  );
}

class _Updates extends ConsumerWidget {
  const _Updates({required this.logisticsId, required this.inId, required this.canEdit});
  final String logisticsId, inId;
  final bool canEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView<List<Json>>(
    value: ref.watch(logisticsUpdatesProvider(logisticsId)),
    onRetry: () => ref.invalidate(logisticsUpdatesProvider(logisticsId)),
    data: (ups) {
      if (ups.isEmpty) return const Padding(padding: EdgeInsets.all(8), child: Text('Chưa có cập nhật nào.'));
      final muted = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline);
      return Column(
        children: [
          for (final (i, u) in ups.indexed)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.circle, size: 12, color: i == 0 ? const Color(0xFF16A34A) : const Color(0xFFD1D5DB)),
              minLeadingWidth: 12,
              title: Text('${u['description']}', style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                [if ('${u['location'] ?? ''}'.isNotEmpty) '📍 ${u['location']}', fmtDateTime(u['update_time'])].join(' · '),
                style: muted,
              ),
              trailing: canEdit
                  ? IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      tooltip: 'Xóa cập nhật',
                      onPressed: () async {
                        if (!await confirm(context, 'Xóa mục cập nhật này?', ok: 'Xóa', danger: true)) return;
                        try {
                          await ref.read(apiProvider).delete<dynamic>('/contract-in-logistics-updates/${u['id']}');
                          ref.invalidate(logisticsUpdatesProvider(logisticsId));
                          ref.invalidate(logisticsProvider(inId));
                        } catch (e) {
                          if (context.mounted) showApiError(context, e);
                        }
                      },
                    )
                  : null,
            ),
        ],
      );
    },
  );
}

class _LogisticsForm extends StatefulWidget {
  const _LogisticsForm({this.row});
  final Json? row;
  @override
  State<_LogisticsForm> createState() => _LogisticsFormState();
}

class _LogisticsFormState extends State<_LogisticsForm> {
  late final _carrier = TextEditingController(text: '${widget.row?['carrier'] ?? ''}');
  late final _tracking = TextEditingController(text: '${widget.row?['tracking_no'] ?? ''}');
  late final _insNote = TextEditingController(text: '${widget.row?['insurance_note'] ?? ''}');
  late final _note = TextEditingController(text: '${widget.row?['note'] ?? ''}');
  late String _status = logisticsStatuses.contains(widget.row?['status']) ? widget.row!['status'] as String : logisticsStatuses.first;
  late bool _ins = widget.row?['has_insurance'] == true;

  @override
  void dispose() {
    for (final c in [_carrier, _tracking, _insNote, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _carrier,
          decoration: const InputDecoration(labelText: 'Đơn vị vận chuyển', hintText: 'VD: Maersk, COSCO, DHL...'),
        ),
        gap,
        TextField(
          controller: _tracking,
          decoration: const InputDecoration(labelText: 'Mã theo dõi (Tracking No.)'),
        ),
        gap,
        DropdownButtonFormField<String>(
          initialValue: _status,
          decoration: const InputDecoration(labelText: 'Trạng thái vận chuyển'),
          items: [for (final x in logisticsStatuses) DropdownMenuItem(value: x, child: Text(x))],
          onChanged: (v) => setState(() => _status = v ?? _status),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Đã mua bảo hiểm vận chuyển'),
          value: _ins,
          onChanged: (v) => setState(() => _ins = v),
        ),
        if (_ins)
          TextField(
            controller: _insNote,
            decoration: const InputDecoration(labelText: 'Thông tin bảo hiểm', hintText: 'Số HĐ BH, giá trị, công ty BH...'),
          ),
        gap,
        TextField(
          controller: _note,
          maxLines: null,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop<Json>(context, {
            'carrier': _carrier.text,
            'tracking_no': _tracking.text,
            'has_insurance': _ins,
            'insurance_note': _insNote.text,
            'status': _status,
            'note': _note.text,
          }),
          child: Text(widget.row == null ? 'Thêm' : 'Cập nhật'),
        ),
      ],
    );
  }
}
