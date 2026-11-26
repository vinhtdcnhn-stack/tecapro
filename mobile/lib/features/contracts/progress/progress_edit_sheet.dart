import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_input.dart';
import 'progress_logic.dart';

/// Sheet thêm/sửa một biên bản (bản app của `ProgressMobile` + `saveRow`). Trả `true` khi đã
/// lưu/xóa (hoặc gặp xung đột cần tải lại). Không có quyền → chỉ xem.
Future<bool?> showProgressEditSheet(
  BuildContext context, {
  required Json? row,
  required List<Json> rows,
  required List<Json> types,
  required String? contractDate,
  required String listPath,
  required String Function(String id) itemPath,
  required bool canManage,
}) => showRecordSheet<bool>(
  context,
  title: row == null ? 'Thêm biên bản' : (canManage ? 'Sửa biên bản' : 'Biên bản'),
  builder: (_) =>
      _ProgressForm(row: row, rows: rows, types: types, contractDate: contractDate, listPath: listPath, itemPath: itemPath, canManage: canManage),
);

class _ProgressForm extends ConsumerStatefulWidget {
  const _ProgressForm({
    required this.row,
    required this.rows,
    required this.types,
    required this.contractDate,
    required this.listPath,
    required this.itemPath,
    required this.canManage,
  });
  final Json? row;
  final List<Json> rows, types;
  final String? contractDate;
  final String listPath;
  final String Function(String id) itemPath;
  final bool canManage;

  @override
  ConsumerState<_ProgressForm> createState() => _ProgressFormState();
}

class _ProgressFormState extends ConsumerState<_ProgressForm> {
  late final Json _r =
      widget.row == null
            ? <String, dynamic>{
                '_key': '_new',
                'bb_type_id': '',
                'offset_days': '',
                'base_bb_type_id': '',
                'base_anchor': '',
                'hd_offset_days': '',
                'hd_base_bb_type_id': '',
                'hd_base_anchor': '',
                'planned_date': '',
                'actual_date': '',
                'reason': '',
                'penalty_note': '',
              }
            : {...widget.row!}
        ..updateAll((k, v) => v ?? '');
  late final _offset = TextEditingController(text: '${_r['offset_days']}');
  late final _hdOffset = TextEditingController(text: '${_r['hd_offset_days']}');
  late final _reason = TextEditingController(text: '${_r['reason']}');
  late final _note = TextEditingController(text: '${_r['penalty_note']}');
  bool _busy = false;

  bool get _isNew => widget.row == null;

  @override
  void dispose() {
    for (final c in [_offset, _hdOffset, _reason, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  /// Danh sách dòng với bản đang sửa thay vào chỗ cũ (hoặc nối cuối nếu thêm mới) — để
  /// tính Ngày theo HĐ / Ngày dự kiến ngay khi gõ, đúng như lúc lưu.
  List<Json> get _rowsNow => _isNew ? [...widget.rows, _r] : [for (final x in widget.rows) x['_key'] == _r['_key'] ? _r : x];

  String? get _planned => computePlannedDates(_rowsNow, widget.contractDate)['${_r['_key']}'];
  String? get _forecast {
    final rows = _rowsNow;
    return computeForecasts(rows, widget.contractDate, computePlannedDates(rows, widget.contractDate))['${_r['_key']}'];
  }

  /// Mốc gốc chọn được: các loại BB đang có trong HĐ (không trùng), trừ chính loại của dòng.
  List<(String, String)> get _baseOptions {
    final seen = <String>{};
    final out = <(String, String)>[];
    for (final r in widget.rows) {
      final t = '${r['bb_type_id'] ?? ''}';
      if (t.isEmpty || !seen.add(t) || t == '${_r['bb_type_id']}') continue;
      final ty = widget.types.where((x) => '${x['id']}' == t).firstOrNull;
      out.add((t, '${ty?['code'] ?? '—'}'));
    }
    return out;
  }

  Future<void> _save() async {
    _r['offset_days'] = _offset.text.trim();
    _r['hd_offset_days'] = _hdOffset.text.trim();
    _r['reason'] = _reason.text;
    _r['penalty_note'] = _note.text;
    String? nz(Object? v) => '${v ?? ''}'.isEmpty ? null : '$v';
    final body = <String, dynamic>{
      'bb_type_id': nz(_r['bb_type_id']),
      'offset_days': _r['offset_days'],
      'base_bb_type_id': nz(_r['base_bb_type_id']),
      'base_anchor': nz(_r['base_anchor']),
      'hd_offset_days': _r['hd_offset_days'],
      'hd_base_bb_type_id': nz(_r['hd_base_bb_type_id']),
      'hd_base_anchor': nz(_r['hd_base_anchor']),
      'planned_date': _planned, // lưu Ngày theo HĐ đã giải để nơi khác đọc mốc thực
      'actual_date': nz(_r['actual_date']),
      'reason': _r['reason'],
      'penalty_note': _r['penalty_note'],
      if (!_isNew && '${widget.row!['updated_at'] ?? ''}'.isNotEmpty) '_updatedAt': widget.row!['updated_at'],
    };
    setState(() => _busy = true);
    try {
      final api = ref.read(apiProvider);
      if (_isNew) {
        await api.post<dynamic>(widget.listPath, data: body);
      } else {
        await api.put<dynamic>(widget.itemPath('${_r['id']}'), data: body);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
      if (e is ApiException && e.stale) Navigator.pop(context, true);
    }
  }

  Future<void> _delete() async {
    final code = widget.types.where((t) => '${t['id']}' == '${_r['bb_type_id']}').firstOrNull?['code'] ?? 'dòng này';
    if (!await confirm(context, 'Xóa biên bản "$code"?', ok: 'Xóa', danger: true)) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiProvider).delete<dynamic>(widget.itemPath('${_r['id']}'));
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  Widget _baseDrop(String label, String prefix, String emptyLabel) {
    final val = baseValue(_r['${prefix}base_anchor'], _r['${prefix}base_bb_type_id']);
    final opts = _baseOptions;
    final items = <DropdownMenuItem<String>>[
      DropdownMenuItem(value: '', child: Text(emptyLabel)),
      const DropdownMenuItem(value: 'contract', child: Text('Ngày ký HĐ')),
      for (final (id, code) in opts)
        DropdownMenuItem(
          value: id,
          child: Text(code, overflow: TextOverflow.ellipsis),
        ),
    ];
    return DropdownButtonFormField<String>(
      isExpanded: true,
      initialValue: items.any((i) => i.value == val) ? val : '',
      decoration: InputDecoration(labelText: label),
      items: items,
      onChanged: widget.canManage ? (v) => setState(() => applyBase(_r, prefix, v ?? '')) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final ro = !widget.canManage;
    const gap = SizedBox(height: 12);
    final digits = [FilteringTextInputFormatter.digitsOnly];
    final hdComputed = baseValue(_r['hd_base_anchor'], _r['hd_base_bb_type_id']).isNotEmpty;
    final muted = TextStyle(color: Theme.of(context).colorScheme.outline, fontSize: 13);
    final typeVal = '${_r['bb_type_id']}';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: widget.types.any((t) => '${t['id']}' == typeVal) ? typeVal : '',
            decoration: const InputDecoration(labelText: 'Loại biên bản'),
            items: [
              const DropdownMenuItem(value: '', child: Text('— Chọn loại —')),
              for (final t in widget.types)
                DropdownMenuItem(
                  value: '${t['id']}',
                  child: Text('${t['code']} – ${t['name']}', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: ro ? null : (v) => setState(() => _r['bb_type_id'] = v ?? ''),
          ),
          gap,
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _offset,
                  enabled: !ro,
                  keyboardType: TextInputType.number,
                  inputFormatters: digits,
                  decoration: const InputDecoration(labelText: 'Số ngày (từ mốc gốc)', hintText: '20'),
                  onChanged: (v) => setState(() => _r['offset_days'] = v.trim()),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: _baseDrop('Mốc gốc', '', 'Biên bản trước')),
            ],
          ),
          gap,
          _baseDrop('Ngày theo HĐ — mốc gốc', 'hd_', 'Nhập ngày'),
          gap,
          if (hdComputed) ...[
            TextField(
              controller: _hdOffset,
              enabled: !ro,
              keyboardType: TextInputType.number,
              inputFormatters: digits,
              decoration: const InputDecoration(labelText: 'Ngày theo HĐ — số ngày từ mốc gốc', hintText: '0'),
              onChanged: (v) => setState(() => _r['hd_offset_days'] = v.trim()),
            ),
            const SizedBox(height: 6),
            Text('Ngày theo HĐ (tự tính): ${fmtDate(_planned)}', style: muted),
          ] else
            DateInput(
              label: 'Ngày theo HĐ',
              enabled: !ro,
              value: '${_r['planned_date']}'.length >= 10 ? '${_r['planned_date']}'.substring(0, 10) : null,
              onChanged: (v) => setState(() => _r['planned_date'] = v ?? ''),
            ),
          const SizedBox(height: 6),
          Text('Ngày dự kiến (tự tính): ${fmtDate(_forecast)}', style: muted),
          gap,
          DateInput(
            label: 'Ngày thực tế (đã ký)',
            enabled: !ro,
            value: '${_r['actual_date']}'.length >= 10 ? '${_r['actual_date']}'.substring(0, 10) : null,
            onChanged: (v) => setState(() => _r['actual_date'] = v ?? ''),
          ),
          gap,
          TextField(
            controller: _reason,
            enabled: !ro,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Nguyên nhân chậm trễ', hintText: '(nếu có)'),
          ),
          gap,
          TextField(
            controller: _note,
            enabled: !ro,
            maxLines: null,
            decoration: const InputDecoration(labelText: 'Ghi chú', hintText: '(nếu có)'),
          ),
          if (!ro) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                if (!_isNew)
                  TextButton.icon(
                    onPressed: _busy ? null : _delete,
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Xóa'),
                    style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                  ),
                const Spacer(),
                FilledButton(onPressed: _busy ? null : _save, child: Text(_busy ? 'Đang lưu…' : 'Lưu')),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
