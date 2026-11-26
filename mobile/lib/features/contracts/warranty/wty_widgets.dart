import 'package:material_ui/material_ui.dart';

import '../../../core/ui/serial_scanner.dart';
import 'warranty_logic.dart';

/// Widget nhỏ dùng chung trong tab Bảo hành.

/// Nhãn màu (tình trạng BH, trạng thái case…).
class Pill extends StatelessWidget {
  const Pill(this.text, this.colors, {super.key});
  final String text;
  final (Color, Color) colors;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(color: colors.$1, borderRadius: BorderRadius.circular(99)),
    child: Text(
      text,
      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: colors.$2),
    ),
  );
}

class WtyBadge extends StatelessWidget {
  const WtyBadge(this.to, {super.key});
  final Object? to;

  @override
  Widget build(BuildContext context) {
    final w = warrantyStatus(to);
    return Pill(w.label, wtyColor(w.kind));
  }
}

/// Ô nhập serial: gõ / dán nhiều dòng từ Excel / quét camera; [onSubmit] trả các serial
/// KHÔNG thêm được để ô giữ lại.
class SerialAddBox extends StatefulWidget {
  const SerialAddBox({super.key, required this.onSubmit, this.hint = 'Nhập / dán serial (mỗi dòng 1 serial)'});
  final Future<List<String>> Function(List<String> serials) onSubmit;
  final String hint;

  @override
  State<SerialAddBox> createState() => _SerialAddBoxState();
}

class _SerialAddBoxState extends State<SerialAddBox> {
  final _ctl = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final list = splitSerials(_ctl.text);
    if (list.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      final failed = await widget.onSubmit(list);
      _ctl.text = failed.join('\n');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    final codes = await scanSerials(context);
    if (codes == null || codes.isEmpty) return;
    final cur = _ctl.text.trim();
    setState(() => _ctl.text = [if (cur.isNotEmpty) cur, ...codes].join('\n'));
  }

  @override
  Widget build(BuildContext context) {
    final n = splitSerials(_ctl.text).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _ctl,
          minLines: 1,
          maxLines: 6,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: widget.hint,
            suffixIcon: IconButton(icon: const Icon(Icons.qr_code_scanner), tooltip: 'Quét mã', onPressed: _scan),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: n == 0 || _busy ? null : _submit,
          icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add),
          label: Text(n > 1 ? 'Thêm $n serial' : 'Thêm serial'),
        ),
      ],
    );
  }
}
