import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Ô nhập số kiểu Việt Nam (1.234.567,89) — bản Flutter của `common/NumberInput` web:
/// hiển thị chấm ngăn nghìn / phẩy thập phân ngay khi gõ; [onChanged] nhận chuỗi số "thô"
/// dấu chấm thập phân (`"1234567.89"`) để gửi API. `integer: true` chỉ nhận số nguyên
/// (tiền VND). Làm tròn theo tiền tệ là việc của SERVER lúc lưu (roundMoney).
class MoneyInput extends StatefulWidget {
  const MoneyInput({super.key, required this.value, required this.onChanged, this.integer = false, this.label, this.suffix, this.enabled = true});

  /// Số thô (num hoặc chuỗi `"2500000.00"` từ cột numeric) hoặc null.
  final Object? value;
  final ValueChanged<String> onChanged;
  final bool integer;
  final String? label;
  final String? suffix;
  final bool enabled;

  @override
  State<MoneyInput> createState() => _MoneyInputState();
}

class _MoneyInputState extends State<MoneyInput> {
  late final _ctl = TextEditingController(text: formatRawVi(widget.value, integer: widget.integer));
  late String _lastEmit = '${widget.value ?? ''}';

  @override
  void didUpdateWidget(MoneyInput old) {
    super.didUpdateWidget(old);
    final v = '${widget.value ?? ''}';
    if (v != _lastEmit) {
      _ctl.text = formatRawVi(widget.value, integer: widget.integer);
      _lastEmit = v;
    }
  }

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _ctl,
      enabled: widget.enabled,
      textAlign: TextAlign.right,
      keyboardType: TextInputType.numberWithOptions(decimal: !widget.integer),
      inputFormatters: [ViNumberFormatter(integer: widget.integer)],
      onChanged: (t) {
        _lastEmit = parseViToRaw(t, integer: widget.integer);
        widget.onChanged(_lastEmit);
      },
      decoration: InputDecoration(labelText: widget.label, suffixText: widget.suffix),
    );
  }
}

String _group(String digits) => digits.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');

/// Số thô → chuỗi hiển thị: `"15000000.02"` → `"15.000.000,02"`.
String formatRawVi(Object? v, {bool integer = false}) {
  if (v == null || '$v'.isEmpty) return '';
  final parts = '$v'.split('.');
  final i = parts[0].replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final intPart = _group(i.isEmpty ? '0' : i);
  if (integer || parts.length < 2) return intPart;
  return '$intPart,${parts[1]}';
}

/// Chuỗi hiển thị → số thô: `"1.234,5"` → `"1234.5"`.
String parseViToRaw(String s, {bool integer = false}) {
  if (integer) return s.replaceAll(RegExp(r'\D'), '').replaceFirst(RegExp(r'^0+(?=\d)'), '');
  final cleaned = s.replaceAll(RegExp(r'[^\d,]'), '');
  final c = cleaned.indexOf(',');
  if (c == -1) return cleaned.replaceFirst(RegExp(r'^0+(?=\d)'), '');
  var i = cleaned.substring(0, c).replaceFirst(RegExp(r'^0+(?=\d)'), '');
  if (i.isEmpty) i = '0';
  return '$i.${cleaned.substring(c + 1).replaceAll(',', '')}';
}

/// Định dạng lại khi gõ, giữ vị trí con trỏ theo số ký tự "có nghĩa" (chữ số + phẩy).
class ViNumberFormatter extends TextInputFormatter {
  ViNumberFormatter({this.integer = false});
  final bool integer;

  static int _sig(String s) => RegExp(r'[\d,]').allMatches(s).length;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final raw = parseViToRaw(newValue.text, integer: integer);
    final hasComma = !integer && newValue.text.contains(',');
    var display = formatRawVi(raw, integer: integer);
    if (hasComma && !display.contains(',')) display = '$display,'; // vừa gõ dấu phẩy
    final sigBefore = _sig(newValue.text.substring(0, newValue.selection.end.clamp(0, newValue.text.length)));
    var pos = display.length, count = 0;
    if (sigBefore == 0) pos = 0;
    for (var i = 0; i < display.length && sigBefore > 0; i++) {
      if (RegExp(r'[\d,]').hasMatch(display[i]) && ++count == sigBefore) {
        pos = i + 1;
        break;
      }
    }
    return TextEditingValue(
      text: display,
      selection: TextSelection.collapsed(offset: pos),
    );
  }
}
