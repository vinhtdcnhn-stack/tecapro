import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/pickers.dart';
import 'warranty_logic.dart';

/// Form của Case bảo hành: thông tin case, nhật ký xử lý, liên kết thiết bị.

String? _d(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : null;
}

class CaseForm extends StatefulWidget {
  const CaseForm({super.key, this.data, required this.defaultCaseNo});
  final Json? data;
  final String defaultCaseNo;
  @override
  State<CaseForm> createState() => _CaseFormState();
}

class _CaseFormState extends State<CaseForm> {
  Json get _c => widget.data ?? const {};
  late final _no = TextEditingController(text: '${_c['case_no'] ?? widget.defaultCaseNo}');
  late final _title = TextEditingController(text: '${_c['title'] ?? ''}');
  late final _desc = TextEditingController(text: '${_c['description'] ?? ''}');
  late final _by = TextEditingController(text: '${_c['reported_by'] ?? ''}');
  late String? _date = _d(_c['reported_date']) ?? todayIso(), _resolved = _d(_c['resolved_date']);
  late String _priority = '${_c['priority'] ?? 'Bình thường'}', _status = '${_c['status'] ?? 'Tiếp nhận'}';
  String? _err;

  @override
  void dispose() {
    for (final c in [_no, _title, _desc, _by]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _no,
              decoration: const InputDecoration(labelText: 'Mã case'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DateInput(label: 'Ngày báo', value: _date, onChanged: (v) => _date = v),
          ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _title,
        decoration: InputDecoration(labelText: 'Tiêu đề / Nội dung sự cố *', errorText: _err),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _desc,
        minLines: 2,
        maxLines: 6,
        decoration: const InputDecoration(labelText: 'Mô tả chi tiết'),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _by,
              decoration: const InputDecoration(labelText: 'Người báo cáo'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: casePriorities.contains(_priority) ? _priority : 'Bình thường',
              decoration: const InputDecoration(labelText: 'Ưu tiên'),
              items: [for (final p in casePriorities) DropdownMenuItem(value: p, child: Text(p))],
              onChanged: (v) => _priority = v ?? _priority,
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      Text(widget.data == null ? 'Trạng thái ban đầu' : 'Trạng thái', style: Theme.of(context).textTheme.labelLarge),
      const SizedBox(height: 6),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final st in caseStatuses)
            ChoiceChip(
              label: Text(st),
              selected: _status == st,
              selectedColor: caseStatusColor(st).$1,
              onSelected: (_) => setState(() => _status = st),
            ),
        ],
      ),
      if (widget.data != null && _status == 'Hoàn thành') ...[
        const SizedBox(height: 12),
        DateInput(label: 'Ngày hoàn thành', value: _resolved, onChanged: (v) => _resolved = v),
      ],
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () {
          if (_title.text.trim().isEmpty) {
            setState(() => _err = 'Tiêu đề sự cố không được để trống');
            return;
          }
          Navigator.pop(context, <String, dynamic>{
            ..._c,
            'case_no': _no.text.trim(),
            'title': _title.text.trim(),
            'description': _desc.text.trim(),
            'reported_by': _by.text.trim(),
            'reported_date': _date,
            'priority': _priority,
            'status': _status,
            if (widget.data != null) 'resolved_date': _resolved,
          });
        },
        child: Text(widget.data == null ? 'Tạo case' : 'Cập nhật'),
      ),
    ],
  );
}

// ── Ghi nhật ký xử lý ───────────────────────────────────────────────────────────
class ActivityForm extends StatefulWidget {
  const ActivityForm({super.key, this.lastBy = ''});
  final String lastBy;
  @override
  State<ActivityForm> createState() => _ActivityFormState();
}

class _ActivityFormState extends State<ActivityForm> {
  String _type = 'Tiếp nhận';
  late final _by = TextEditingController(text: widget.lastBy);
  final _desc = TextEditingController();
  String? _date = todayIso(), _err;
  TimeOfDay _time = TimeOfDay.now();

  @override
  void dispose() {
    _by.dispose();
    _desc.dispose();
    super.dispose();
  }

  String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      DropdownButtonFormField<String>(
        initialValue: _type,
        decoration: const InputDecoration(labelText: 'Loại hoạt động'),
        items: [for (final t in activityTypes) DropdownMenuItem(value: t, child: Text('${activityIcon(t)} $t'))],
        onChanged: (v) => _type = v ?? _type,
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _by,
        decoration: const InputDecoration(labelText: 'Người thực hiện'),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Expanded(
            child: DateInput(label: 'Ngày thực hiện', value: _date, onChanged: (v) => _date = v),
          ),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.schedule),
            label: Text('${_two(_time.hour)}:${_two(_time.minute)}'),
            onPressed: () async {
              final t = await showTimePicker(context: context, initialTime: _time);
              if (t != null) setState(() => _time = t);
            },
          ),
        ],
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _desc,
        minLines: 2,
        maxLines: 6,
        decoration: InputDecoration(labelText: 'Mô tả *', errorText: _err),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () {
          if (_desc.text.trim().isEmpty) {
            setState(() => _err = 'Vui lòng nhập mô tả hoạt động');
            return;
          }
          Navigator.pop(context, <String, dynamic>{
            'activity_type': _type,
            'performed_by': _by.text.trim(),
            'performed_at': '${_date ?? todayIso()}T${_two(_time.hour)}:${_two(_time.minute)}',
            'description': _desc.text.trim(),
          });
        },
        child: const Text('Ghi nhật ký'),
      ),
    ],
  );
}

// ── Liên kết thiết bị vào case ──────────────────────────────────────────────────
/// Chọn 1 thiết bị + nhiều serial (không chọn serial = gắn cả thiết bị). Trả `(equipmentId, [serialId|null])`.
class LinkEquipmentForm extends StatefulWidget {
  const LinkEquipmentForm({super.key, required this.equipment});
  final List<Json> equipment;
  @override
  State<LinkEquipmentForm> createState() => _LinkEquipmentFormState();
}

class _LinkEquipmentFormState extends State<LinkEquipmentForm> {
  String? _eq;
  final _sel = <String>{};

  @override
  Widget build(BuildContext context) {
    final eq = widget.equipment.where((e) => '${e['id']}' == _eq).firstOrNull;
    final serials = eq == null ? const <Json>[] : serialsOf(eq);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickField(
          label: 'Thiết bị',
          items: [
            for (final e in widget.equipment)
              PickItem(
                '${e['id']}',
                '${e['name']}${(e['model'] ?? '') != '' ? ' (${e['model']})' : ''}${(e['brand'] ?? '') != '' ? ' · ${e['brand']}' : ''}',
              ),
          ],
          value: _eq,
          onChanged: (v) => setState(() {
            _eq = v;
            _sel.clear();
          }),
        ),
        if (serials.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Serial (chọn nhiều; không chọn = cả thiết bị)', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final s in serials)
                FilterChip(
                  label: Text('${s['serial_no']}'),
                  selected: _sel.contains('${s['id']}'),
                  onSelected: (v) => setState(() => v ? _sel.add('${s['id']}') : _sel.remove('${s['id']}')),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _eq == null ? null : () => Navigator.pop(context, (_eq!, _sel.isEmpty ? <String?>[null] : _sel.toList())),
          child: Text(_sel.length > 1 ? 'Liên kết ${_sel.length} serial' : 'Liên kết'),
        ),
      ],
    );
  }
}
