import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/pickers.dart';
import 'cin_data.dart' show Json;

const claimStatuses = ['Tiếp nhận', 'Đang xử lý', 'Đã giải quyết', 'Từ chối'];

String _raw(Object? v) => v == null ? '' : '$v';
String? _d10(Object? v) => _raw(v).length >= 10 ? _raw(v).substring(0, 10) : null;

(Color, Color) claimStatusColor(Object? s) => switch ('$s') {
  'Đã giải quyết' => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  'Từ chối' => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  'Đang xử lý' => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  _ => (const Color(0xFFF3F4F6), const Color(0xFF6B7280)),
};

/// Nhãn + màu hạn bảo hành NCC (giống `warrantyExpiry` web): hết hạn / ≤ 30 ngày / còn hạn.
({String label, Color bg, Color fg})? supplierWarrantyExpiry(Json w, {String? today}) {
  final end = _d10(w['warranty_end']);
  if (end == null) return null;
  final d = today == null ? daysUntil(end) : DateTime.parse(end).difference(DateTime.parse(today)).inDays;
  if (d == null) return null;
  if (d < 0) return (label: 'Hết hạn', bg: const Color(0xFFFEE2E2), fg: const Color(0xFFB91C1C));
  if (d <= 30) return (label: 'Còn $d ngày', bg: const Color(0xFFFEF9C3), fg: const Color(0xFFA16207));
  return (label: 'Còn $d ngày', bg: const Color(0xFFDCFCE7), fg: const Color(0xFF15803D));
}

/// Thêm/sửa bảo hành theo chủng loại → body `POST .../supplier-warranty` / `PUT /supplier-warranty/:id`.
class SupplierWarrantyForm extends StatefulWidget {
  const SupplierWarrantyForm({super.key, this.row});
  final Json? row;
  @override
  State<SupplierWarrantyForm> createState() => _SupplierWarrantyFormState();
}

class _SupplierWarrantyFormState extends State<SupplierWarrantyForm> {
  late final _name = TextEditingController(text: _raw(widget.row?['item_name']));
  late final _period = TextEditingController(text: _raw(widget.row?['warranty_period_text']));
  late final _note = TextEditingController(text: _raw(widget.row?['note']));
  late String? _start = _d10(widget.row?['warranty_start']);
  late String? _end = _d10(widget.row?['warranty_end']);
  late bool _guarantee = widget.row?['has_guarantee'] == true;

  @override
  void dispose() {
    for (final c in [_name, _period, _note]) {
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
          controller: _name,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Chủng loại hàng hóa *', hintText: 'VD: UPS Vertiv 350KVA'),
        ),
        gap,
        TextField(
          controller: _period,
          decoration: const InputDecoration(labelText: 'Thời hạn bảo hành (theo BoQ IN)', hintText: 'VD: 12 tháng, 24 months...'),
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: DateInput(label: 'Ngày bắt đầu BH', value: _start, onChanged: (v) => setState(() => _start = v)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DateInput(label: 'Ngày hết hạn BH', value: _end, onChanged: (v) => setState(() => _end = v)),
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Có bảo lãnh bảo hành'),
          value: _guarantee,
          onChanged: (v) => setState(() => _guarantee = v),
        ),
        TextField(
          controller: _note,
          maxLines: null,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _name.text.trim().isEmpty
              ? null
              : () => Navigator.pop<Json>(context, {
                  'item_name': _name.text.trim(),
                  'warranty_period_text': _period.text,
                  'warranty_start': _start,
                  'warranty_end': _end,
                  'has_guarantee': _guarantee,
                  'note': _note.text,
                }),
          child: Text(widget.row == null ? 'Thêm' : 'Cập nhật'),
        ),
      ],
    );
  }
}

/// Body đầy đủ cho `PUT /supplier-warranty/:id` khi chỉ đổi 1 trường (giữ nguyên phần còn lại).
Json warrantyPutBody(Json w, Map<String, dynamic> patch) => {
  'item_name': w['item_name'],
  'warranty_period_text': w['warranty_period_text'],
  'warranty_start': _d10(w['warranty_start']),
  'warranty_end': _d10(w['warranty_end']),
  'has_guarantee': w['has_guarantee'] == true,
  'note': w['note'],
  ...patch,
};

/// Thêm/sửa claim bảo hành với NCC → body `POST .../warranty-claims` / `PUT /warranty-claims/:id`.
class ClaimForm extends StatefulWidget {
  const ClaimForm({super.key, this.claim, required this.warranties});
  final Json? claim;
  final List<Json> warranties;
  @override
  State<ClaimForm> createState() => _ClaimFormState();
}

class _ClaimFormState extends State<ClaimForm> {
  late final _no = TextEditingController(text: _raw(widget.claim?['claim_no']));
  late final _title = TextEditingController(text: _raw(widget.claim?['title']));
  late final _desc = TextEditingController(text: _raw(widget.claim?['description']));
  late final _note = TextEditingController(text: _raw(widget.claim?['note']));
  late String? _reported = _d10(widget.claim?['reported_date']) ?? todayIso();
  late String? _resolved = _d10(widget.claim?['resolved_date']);
  late String _status = claimStatuses.contains(widget.claim?['status']) ? widget.claim!['status'] as String : 'Tiếp nhận';
  late String _warranty = _raw(widget.claim?['warranty_id']);

  @override
  void dispose() {
    for (final c in [_no, _title, _desc, _note]) {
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
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _no,
                decoration: const InputDecoration(labelText: 'Mã claim', hintText: 'CLM-2026-001'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DateInput(label: 'Ngày báo', value: _reported, onChanged: (v) => setState(() => _reported = v)),
            ),
          ],
        ),
        gap,
        TextField(
          controller: _title,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(labelText: 'Tiêu đề *', hintText: 'Mô tả ngắn gọn vấn đề bảo hành...'),
        ),
        gap,
        PickField(
          label: 'Hàng hóa liên quan',
          items: [const PickItem('', '— Chọn chủng loại hàng —'), for (final w in widget.warranties) PickItem('${w['id']}', '${w['item_name']}')],
          value: _warranty,
          onChanged: (v) => setState(() => _warranty = v),
        ),
        gap,
        TextField(
          controller: _desc,
          maxLines: null,
          minLines: 2,
          decoration: const InputDecoration(labelText: 'Mô tả chi tiết', hintText: 'Chi tiết lỗi hỏng hóc, yêu cầu xử lý...'),
        ),
        gap,
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: _status,
                decoration: const InputDecoration(labelText: 'Trạng thái'),
                items: [for (final s in claimStatuses) DropdownMenuItem(value: s, child: Text(s))],
                onChanged: (v) => setState(() => _status = v ?? _status),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DateInput(label: 'Ngày giải quyết', value: _resolved, onChanged: (v) => setState(() => _resolved = v)),
            ),
          ],
        ),
        gap,
        TextField(
          controller: _note,
          maxLines: null,
          decoration: const InputDecoration(labelText: 'Ghi chú'),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _title.text.trim().isEmpty
              ? null
              : () => Navigator.pop<Json>(context, {
                  'warranty_id': _warranty.isEmpty ? null : _warranty,
                  'claim_no': _no.text,
                  'title': _title.text.trim(),
                  'description': _desc.text,
                  'reported_date': _reported,
                  'status': _status,
                  'resolved_date': _resolved,
                  'note': _note.text,
                }),
          child: Text(widget.claim == null ? 'Thêm claim' : 'Cập nhật'),
        ),
      ],
    );
  }
}

/// Nhập nhanh ngày bắt đầu/hết hạn cho nhiều dòng → `(start, end)`; ô trống = không đổi.
class BulkWarrantyForm extends StatefulWidget {
  const BulkWarrantyForm({super.key, required this.count});
  final int count;
  @override
  State<BulkWarrantyForm> createState() => _BulkWarrantyFormState();
}

class _BulkWarrantyFormState extends State<BulkWarrantyForm> {
  String? _start, _end;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Áp dụng cho ${widget.count} dòng đang chọn. Trường nào để trống sẽ không thay đổi.'),
      const SizedBox(height: 12),
      DateInput(label: 'Ngày bắt đầu bảo hành', value: _start, onChanged: (v) => setState(() => _start = v)),
      const SizedBox(height: 12),
      DateInput(label: 'Ngày hết hạn bảo hành', value: _end, onChanged: (v) => setState(() => _end = v)),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: () {
          if (_start == null && _end == null) return showApiError(context, 'Vui lòng nhập ít nhất một ngày');
          Navigator.pop<(String?, String?)>(context, (_start, _end));
        },
        child: Text('Cập nhật ${widget.count} dòng'),
      ),
    ],
  );
}
