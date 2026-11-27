import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/pickers.dart';
import '../../../core/ui/serial_scanner.dart';
import 'cin_data.dart';

/// Ô tên chủng loại có gợi ý (tên các chủng loại đã có trong HĐ nhập), gõ tự do được.
class NameSuggestField extends StatelessWidget {
  const NameSuggestField({super.key, required this.label, required this.options, required this.initial, required this.onChanged});
  final String label;
  final List<String> options;
  final String initial;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Autocomplete<String>(
    initialValue: TextEditingValue(text: initial),
    optionsBuilder: (v) {
      final q = v.text.trim().toLowerCase();
      return q.isEmpty ? options : options.where((o) => o.toLowerCase().contains(q));
    },
    onSelected: onChanged,
    fieldViewBuilder: (context, ctl, focus, onSubmit) => TextField(
      controller: ctl,
      focusNode: focus,
      decoration: InputDecoration(labelText: label, isDense: true),
      onChanged: onChanged,
    ),
  );
}

/// Ô serial + nút quét camera 1 mã.
class ScanField extends StatelessWidget {
  const ScanField({super.key, required this.controller, required this.label, this.onChanged});
  final TextEditingController controller;
  final String label;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: (_) => onChanged?.call(),
    decoration: InputDecoration(
      labelText: label,
      isDense: true,
      suffixIcon: IconButton(
        icon: const Icon(Icons.qr_code_scanner),
        tooltip: 'Quét mã',
        onPressed: () async {
          final r = await scanSerials(context, multi: false);
          if (r != null && r.isNotEmpty) {
            controller.text = r.first;
            onChanged?.call();
          }
        },
      ),
    ),
  );
}

/// Nhập 1 MÁY + các linh kiện của nó (`POST /deliveries/:id/scan-batch`, 1 transaction: trùng thì
/// từ chối cả máy). Lưu xong form giữ tên các loại linh kiện để quét tiếp máy sau — bản app của
/// `BarcodeScanImportModal` (máy bắn mã → camera).
class MachineScanForm extends ConsumerStatefulWidget {
  const MachineScanForm({super.key, required this.deliveryId, required this.machineItem, required this.itemNames});
  final String deliveryId;
  final Json machineItem;
  final List<String> itemNames;
  @override
  ConsumerState<MachineScanForm> createState() => _MachineScanFormState();
}

class _MachineScanFormState extends ConsumerState<MachineScanForm> {
  final _machine = TextEditingController();
  final _comps = <({String name, TextEditingController ctl})>[];
  int _saved = 0;
  bool _busy = false;

  @override
  void dispose() {
    _machine.dispose();
    for (final c in _comps) {
      c.ctl.dispose();
    }
    super.dispose();
  }

  void _addComp(String name, [String serial = '']) => _comps.add((name: name, ctl: TextEditingController(text: serial)));

  Future<void> _scanMany() async {
    final name = await showDialog<String>(
      context: context,
      builder: (c) {
        var v = _comps.isEmpty ? '' : _comps.last.name;
        return AlertDialog(
          title: const Text('Quét nhiều linh kiện cùng loại'),
          content: NameSuggestField(label: 'Loại linh kiện (vd RAM, Mainboard)', options: widget.itemNames, initial: v, onChanged: (x) => v = x),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(c, v.trim()), child: const Text('Quét')),
          ],
        );
      },
    );
    if (name == null || name.isEmpty || !mounted) return;
    final codes = await scanSerials(context);
    if (codes == null || codes.isEmpty) return;
    setState(() {
      for (final s in codes) {
        _addComp(name, s);
      }
    });
  }

  Future<void> _save() async {
    final machine = _machine.text.trim();
    if (machine.isEmpty) return showApiError(context, 'Thiếu serial máy chính');
    final comps = [
      for (final c in _comps)
        if (c.ctl.text.trim().isNotEmpty)
          {'name': c.name.trim().isEmpty ? '${widget.machineItem['item_name']}' : c.name.trim(), 'serial': c.ctl.text.trim()},
    ];
    setState(() => _busy = true);
    try {
      await ref
          .read(apiProvider)
          .post<dynamic>(
            '/deliveries/${widget.deliveryId}/scan-batch',
            data: {'machineItemId': widget.machineItem['id'], 'machineSerial': machine, 'components': comps},
          );
      setState(() {
        _saved++;
        _machine.clear();
        for (final c in _comps) {
          c.ctl.clear();
        }
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Máy: ${widget.machineItem['item_name']}', style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        if (_saved > 0)
          Text(
            '✓ Đã lưu $_saved máy trong phiên này',
            style: const TextStyle(color: Color(0xFF15803D), fontWeight: FontWeight.w600),
          ),
        const SizedBox(height: 12),
        ScanField(controller: _machine, label: 'Serial máy chính *'),
        const SizedBox(height: 16),
        Text('Linh kiện (${_comps.length})', style: const TextStyle(fontWeight: FontWeight.w700)),
        for (final (i, c) in _comps.indexed)
          Padding(
            key: ObjectKey(c.ctl),
            padding: const EdgeInsets.only(top: 8),
            child: Row(
              children: [
                Expanded(
                  child: NameSuggestField(
                    label: 'Loại',
                    options: widget.itemNames,
                    initial: c.name,
                    onChanged: (v) => _comps[i] = (name: v, ctl: c.ctl),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ScanField(controller: c.ctl, label: 'Serial'),
                ),
                IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _comps.removeAt(i).ctl.dispose())),
              ],
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: () => setState(() => _addComp(_comps.isEmpty ? '' : _comps.last.name)),
              icon: const Icon(Icons.add),
              label: const Text('Thêm linh kiện'),
            ),
            OutlinedButton.icon(onPressed: _scanMany, icon: const Icon(Icons.qr_code_scanner), label: const Text('Quét nhiều')),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _busy ? null : _save,
          icon: const Icon(Icons.save_outlined),
          label: Text(_busy ? 'Đang lưu…' : 'Lưu máy này & quét máy tiếp'),
        ),
        const SizedBox(height: 4),
        Text('Serial trùng (đã có ở phía nhập hoặc lặp trong máy) → từ chối cả máy.', style: t.textTheme.bodySmall),
      ],
    );
  }
}

/// Nhập thiết bị lẻ (máy độc lập) vào 1 đợt nhận chưa khóa: chọn đợt + tên chủng loại, quét serial
/// liên tục (`POST /deliveries/:id/scan-standalone`, mỗi serial 1 lần) — bản app của
/// `BarcodeScanStandaloneModal`.
class StandaloneScanForm extends ConsumerStatefulWidget {
  const StandaloneScanForm({super.key, required this.deliveries, required this.itemNames});
  final List<Json> deliveries;
  final List<String> itemNames;
  @override
  ConsumerState<StandaloneScanForm> createState() => _StandaloneScanFormState();
}

class _StandaloneScanFormState extends ConsumerState<StandaloneScanForm> {
  late String _delivery = widget.deliveries.isEmpty ? '' : '${widget.deliveries.first['id']}';
  String _name = '';
  final _log = <String>[];
  bool _busy = false;

  Future<void> _scan() async {
    if (_delivery.isEmpty || _name.trim().isEmpty) return showApiError(context, 'Chọn đợt nhận và nhập tên chủng loại trước');
    final codes = await scanSerials(context);
    if (codes == null || codes.isEmpty || !mounted) return;
    setState(() => _busy = true);
    final api = ref.read(apiProvider);
    for (final s in codes) {
      try {
        await api.post<dynamic>('/deliveries/$_delivery/scan-standalone', data: {'name': _name.trim(), 'serial': s});
        _log.insert(0, '✓ $s');
      } catch (e) {
        _log.insert(0, '✗ $s — ${errorText(e)}');
      }
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    if (widget.deliveries.isEmpty) return const Text('Chưa có đợt nhận nào chưa khóa. Tạo đợt ở tab Nhận hàng trước.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PickField(
          label: 'Đợt nhận',
          items: [
            for (final d in widget.deliveries)
              PickItem('${d['id']}', '${d['batch_name'] ?? ''}'.isEmpty ? 'Đợt nhận #${d['id']}' : '${d['batch_name']}'),
          ],
          value: _delivery,
          onChanged: (v) => setState(() => _delivery = v),
        ),
        const SizedBox(height: 12),
        NameSuggestField(label: 'Tên chủng loại *', options: widget.itemNames, initial: _name, onChanged: (v) => setState(() => _name = v)),
        const SizedBox(height: 16),
        FilledButton.icon(onPressed: _busy ? null : _scan, icon: const Icon(Icons.qr_code_scanner), label: Text(_busy ? 'Đang lưu…' : 'Quét serial')),
        const SizedBox(height: 12),
        for (final l in _log.take(30))
          Text(l, style: TextStyle(color: l.startsWith('✓') ? const Color(0xFF15803D) : Theme.of(context).colorScheme.error)),
      ],
    );
  }
}
