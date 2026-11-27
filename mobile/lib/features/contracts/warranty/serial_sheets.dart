import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/pickers.dart';
import '../../../core/ui/serial_scanner.dart';
import 'warranty_data.dart';
import 'warranty_logic.dart';

/// Sheet/form quanh một serial phía bán: xem linh kiện, sửa, thay thế, thêm linh kiện.

// ── Linh kiện của một máy (chỉ đọc) ─────────────────────────────────────────────
class SerialComponentsView extends ConsumerWidget {
  const SerialComponentsView({super.key, required this.serialId, this.itemName, this.inSide = false});
  final String serialId;
  final String? itemName;

  /// true = serial phía HĐ nhập (`/delivery-serials`).
  final bool inSide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final path = inSide ? '/delivery-serials/$serialId/components' : '/serials/$serialId/components';
    final v = ref.watch(serialComponentsProvider(path));
    return AsyncView(
      value: v,
      onRetry: () => ref.invalidate(serialComponentsProvider(path)),
      data: (d) {
        final comps = [for (final c in (d['components'] as List? ?? const [])) Map<String, dynamic>.from(c as Map)];
        final groups = <String, List<Json>>{};
        for (final c in comps) {
          groups.putIfAbsent('${c['type_name'] ?? ''}', () => []).add(c);
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Linh kiện của ${itemName ?? 'máy này'} · ${comps.length} linh kiện', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 8),
            if (comps.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('Máy này chưa gắn linh kiện nào.')),
              ),
            for (final g in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 2),
                child: Text('${g.key} · ${g.value.length}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              for (final c in g.value)
                ListTile(
                  dense: true,
                  contentPadding: const EdgeInsets.only(left: 12),
                  leading: const Text('↳'),
                  title: Text(
                    '${c['serial_no']}',
                    style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF1D4ED8)),
                  ),
                  subtitle: Text(
                    [if (c['status'] != null && c['status'] != 'Đang hoạt động') c['status'], if ((c['note'] ?? '') != '') c['note']].join(' · '),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

String? _d(Object? v) {
  final s = '${v ?? ''}';
  return s.length >= 10 ? s.substring(0, 10) : null;
}

// ── Sửa một serial ─────────────────────────────────────────────────────────────
/// Trống BH từ/đến = kế thừa hạn của thiết bị (gợi ý hiện bên dưới ô).
class SerialEditForm extends StatefulWidget {
  const SerialEditForm({super.key, required this.row, required this.all});
  final Json row;
  final List<Json> all;
  @override
  State<SerialEditForm> createState() => _SerialEditFormState();
}

class _SerialEditFormState extends State<SerialEditForm> {
  late final _sn = TextEditingController(text: '${widget.row['serial_no'] ?? ''}');
  late final _note = TextEditingController(text: '${widget.row['note'] ?? ''}');
  late String _status = '${widget.row['status'] ?? 'Đang hoạt động'}';
  late String? _from = _d(widget.row['warranty_from']), _to = _d(widget.row['warranty_to']);
  late String? _parent = widget.row['parent_serial_id']?.toString();

  @override
  void dispose() {
    _sn.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.row;
    final hint = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${r['eqName'] ?? ''}${(r['model'] ?? '') != '' ? ' · ${r['model']}' : ''}', style: hint),
        const SizedBox(height: 8),
        TextField(
          controller: _sn,
          decoration: const InputDecoration(labelText: 'Serial'),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: serialStatuses.contains(_status) ? _status : serialStatuses.first,
          decoration: const InputDecoration(labelText: 'Tình trạng'),
          items: [for (final s in serialStatuses) DropdownMenuItem(value: s, child: Text(s))],
          onChanged: (v) => _status = v ?? _status,
        ),
        const SizedBox(height: 12),
        DateInput(label: 'BH từ (trống = theo thiết bị)', value: _from, onChanged: (v) => _from = v),
        if (_from == null && r['effFrom'] != null) Text('Đang kế thừa: ${fmtDate(r['effFrom'])}', style: hint),
        const SizedBox(height: 12),
        DateInput(label: 'BH đến (trống = theo thiết bị)', value: _to, onChanged: (v) => _to = v),
        if (_to == null && r['effTo'] != null) Text('Đang kế thừa: ${fmtDate(r['effTo'])}', style: hint),
        const SizedBox(height: 12),
        PickField(
          label: 'Thuộc máy',
          items: [
            const PickItem('', '— Rời / chưa rõ —'),
            for (final o in widget.all)
              if (o['id'] != r['id']) PickItem('${o['id']}', '${o['serial_no']} · ${o['eqName'] ?? ''}'),
          ],
          value: _parent ?? '',
          onChanged: (v) => setState(() => _parent = v.isEmpty ? null : v),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.pop(context, <String, dynamic>{
            'serial_no': _sn.text.trim(),
            'status': _status,
            'note': _note.text.trim(),
            'warranty_from': _from,
            'warranty_to': _to,
            'parent_serial_id': _parent,
          }),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

// ── Thay thế serial sau bảo hành ────────────────────────────────────────────────
class ReplaceSerialForm extends StatefulWidget {
  const ReplaceSerialForm({super.key, required this.serial});
  final Json serial;
  @override
  State<ReplaceSerialForm> createState() => _ReplaceSerialFormState();
}

class _ReplaceSerialFormState extends State<ReplaceSerialForm> {
  final _sn = TextEditingController(), _note = TextEditingController();
  late String? _from = _d(widget.serial['warranty_from']), _to = _d(widget.serial['warranty_to']);
  String? _at = todayIso(), _err;

  @override
  void dispose() {
    _sn.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: 'Serial cũ: '),
            TextSpan(
              text: '${widget.serial['serial_no']}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (widget.serial['eqName'] != null) TextSpan(text: ' — ${widget.serial['eqName']}'),
          ],
        ),
      ),
      const SizedBox(height: 4),
      Text('Serial cũ chuyển sang "Đã thay thế" nhưng vẫn giữ trong danh sách quản lý.', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      TextField(
        controller: _sn,
        autofocus: true,
        decoration: InputDecoration(
          labelText: 'Serial mới *',
          errorText: _err,
          suffixIcon: IconButton(
            icon: const Icon(Icons.qr_code_scanner),
            onPressed: () async {
              final c = await scanSerials(context, multi: false);
              if (c != null && c.isNotEmpty) _sn.text = c.first;
            },
          ),
        ),
      ),
      const SizedBox(height: 12),
      DateInput(label: 'Bảo hành từ', value: _from, onChanged: (v) => _from = v),
      const SizedBox(height: 12),
      DateInput(label: 'Bảo hành đến', value: _to, onChanged: (v) => _to = v),
      const SizedBox(height: 12),
      DateInput(label: 'Ngày thay thế', value: _at, onChanged: (v) => _at = v),
      const SizedBox(height: 12),
      TextField(
        controller: _note,
        decoration: const InputDecoration(labelText: 'Ghi chú', hintText: 'VD: NCC đổi mới do lỗi nguồn'),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () {
          if (_sn.text.trim().isEmpty) {
            setState(() => _err = 'Nhập số serial mới');
            return;
          }
          Navigator.pop(context, <String, dynamic>{
            'new_serial_no': _sn.text.trim(),
            'warranty_from': _from,
            'warranty_to': _to,
            'replaced_at': _at,
            'note': _note.text.trim().isEmpty ? null : _note.text.trim(),
          });
        },
        child: const Text('Thay thế'),
      ),
    ],
  );
}

// ── Thêm linh kiện (tự tạo loại nếu chưa có) ────────────────────────────────────
/// Ô serial nhận nhiều serial (dán / quét) → mỗi serial thành 1 linh kiện cùng tên/hãng/model/hạn.
/// Trả MẢNG form cho `POST /contracts/:id/serials/import` (lưu cả lô hoặc không gì).
class ComponentForm extends StatefulWidget {
  const ComponentForm({super.key, required this.equipmentNames, required this.serials});
  final List<String> equipmentNames;
  final List<Json> serials;
  @override
  State<ComponentForm> createState() => _ComponentFormState();
}

class _ComponentFormState extends State<ComponentForm> {
  final _name = TextEditingController(), _brand = TextEditingController(), _model = TextEditingController(), _sn = TextEditingController();
  String? _from, _to, _parent, _err;

  @override
  void dispose() {
    for (final c in [_name, _brand, _model, _sn]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final list = splitSerials(_sn.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Autocomplete<String>(
          optionsBuilder: (v) => widget.equipmentNames.where((n) => foldVi(n).contains(foldVi(v.text))),
          onSelected: (v) => _name.text = v,
          fieldViewBuilder: (context, ctl, focus, onSubmit) => TextField(
            controller: ctl,
            focusNode: focus,
            onChanged: (v) => _name.text = v,
            decoration: InputDecoration(labelText: 'Tên linh kiện *', hintText: 'VD: Ổ cứng SSD 960GB', errorText: _err),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _brand,
                decoration: const InputDecoration(labelText: 'Hãng'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _model,
                decoration: const InputDecoration(labelText: 'Model'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _sn,
          minLines: 1,
          maxLines: 6,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: list.length > 1 ? 'Serial * — ${list.length} serial' : 'Serial * (mỗi dòng 1 serial)',
            suffixIcon: IconButton(
              icon: const Icon(Icons.qr_code_scanner),
              onPressed: () async {
                final c = await scanSerials(context);
                if (c == null || c.isEmpty) return;
                final cur = _sn.text.trim();
                setState(() => _sn.text = [if (cur.isNotEmpty) cur, ...c].join('\n'));
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        DateInput(label: 'Bảo hành từ', value: _from, onChanged: (v) => _from = v),
        const SizedBox(height: 12),
        DateInput(label: 'Bảo hành đến', value: _to, onChanged: (v) => _to = v),
        const SizedBox(height: 12),
        PickField(
          label: 'Thuộc máy (tùy chọn)',
          items: [
            const PickItem('', '— Rời / chưa rõ —'),
            for (final o in widget.serials) PickItem('${o['id']}', '${o['serial_no']} · ${o['eqName'] ?? ''}'),
          ],
          value: _parent ?? '',
          onChanged: (v) => setState(() => _parent = v.isEmpty ? null : v),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () {
            if (_name.text.trim().isEmpty || list.isEmpty) {
              setState(() => _err = 'Nhập tên linh kiện và serial');
              return;
            }
            Navigator.pop(context, [
              for (final sn in list)
                <String, dynamic>{
                  'name': _name.text.trim(),
                  'brand': _brand.text.trim(),
                  'model': _model.text.trim(),
                  'serial_no': sn,
                  'warranty_from': _from,
                  'warranty_to': _to,
                  'parent_serial_id': _parent,
                },
            ]);
          },
          child: Text(list.length > 1 ? 'Thêm ${list.length} linh kiện' : 'Thêm'),
        ),
      ],
    );
  }
}
