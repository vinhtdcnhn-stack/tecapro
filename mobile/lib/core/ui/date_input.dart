import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Ô nhập ngày LUÔN dd/mm/yyyy (giống `DateInput` của web — không theo locale máy).
/// Giá trị vào/ra là chuỗi ISO `yyyy-mm-dd` (đúng kiểu cột DATE của API) hoặc `null`.
/// Gõ tay tự chèn dấu `/`; nút lịch mở bộ chọn ngày. Chỉ phát [onChanged] khi ngày hợp lệ
/// hoặc ô bị xóa trống.
class DateInput extends StatefulWidget {
  const DateInput({
    super.key,
    required this.value,
    required this.onChanged,
    this.label,
    this.enabled = true,
    this.firstYear = 2000,
    this.lastYear = 2100,
  });

  final String? value;
  final ValueChanged<String?> onChanged;
  final String? label;
  final bool enabled;
  final int firstYear;
  final int lastYear;

  @override
  State<DateInput> createState() => _DateInputState();
}

class _DateInputState extends State<DateInput> {
  late final _ctl = TextEditingController(text: isoToDmy(widget.value));
  String? _error;

  @override
  void didUpdateWidget(DateInput old) {
    super.didUpdateWidget(old);
    // Giá trị đổi từ ngoài (nạp lại, lưu xong) → cập nhật, không đè lúc đang gõ dở.
    if (widget.value != old.value && dmyToIso(_ctl.text) != widget.value) {
      _ctl.text = isoToDmy(widget.value);
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _onText(String t) {
    if (t.isEmpty) {
      setState(() => _error = null);
      widget.onChanged(null);
      return;
    }
    final iso = dmyToIso(t);
    setState(() => _error = t.length == 10 && iso == null ? 'Ngày không hợp lệ' : null);
    if (iso != null) widget.onChanged(iso);
  }

  Future<void> _pick() async {
    final now = DateTime.now();
    final cur = _parseIso(widget.value) ?? now;
    final d = await showDatePicker(
      context: context,
      initialDate: cur,
      firstDate: DateTime(widget.firstYear),
      lastDate: DateTime(widget.lastYear, 12, 31),
      locale: const Locale('vi', 'VN'),
    );
    if (d == null) return;
    final iso = _iso(d);
    _ctl.text = isoToDmy(iso);
    setState(() => _error = null);
    widget.onChanged(iso);
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctl,
      enabled: widget.enabled,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly, _DmyFormatter()],
      onChanged: _onText,
      decoration: InputDecoration(
        labelText: widget.label,
        hintText: 'dd/mm/yyyy',
        errorText: _error,
        suffixIcon: IconButton(icon: const Icon(Icons.calendar_month_outlined), tooltip: 'Chọn ngày', onPressed: widget.enabled ? _pick : null),
      ),
    );
  }
}

/// Chèn `/` sau ngày và tháng khi gõ: "01022026" → "01/02/2026".
class _DmyFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final d = digits.length > 8 ? digits.substring(0, 8) : digits;
    final b = StringBuffer();
    for (var i = 0; i < d.length; i++) {
      if (i == 2 || i == 4) b.write('/');
      b.write(d[i]);
    }
    final t = b.toString();
    return TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }
}

String _two(int n) => n.toString().padLeft(2, '0');
String _iso(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

DateTime? _parseIso(String? s) {
  if (s == null || s.length < 10) return null;
  final p = s.substring(0, 10).split('-');
  if (p.length != 3) return null;
  final y = int.tryParse(p[0]), m = int.tryParse(p[1]), d = int.tryParse(p[2]);
  if (y == null || m == null || d == null) return null;
  return DateTime(y, m, d);
}

/// `2026-02-01` → `01/02/2026` (tách chuỗi, không qua múi giờ).
String isoToDmy(String? iso) {
  final d = _parseIso(iso);
  return d == null ? '' : '${_two(d.day)}/${_two(d.month)}/${d.year}';
}

/// `01/02/2026` → `2026-02-01`; sai định dạng / ngày không tồn tại (31/02) → null.
String? dmyToIso(String dmy) {
  final m = RegExp(r'^(\d{2})/(\d{2})/(\d{4})$').firstMatch(dmy);
  if (m == null) return null;
  final d = int.parse(m[1]!), mo = int.parse(m[2]!), y = int.parse(m[3]!);
  final dt = DateTime(y, mo, d);
  if (dt.year != y || dt.month != mo || dt.day != d) return null;
  return _iso(dt);
}
