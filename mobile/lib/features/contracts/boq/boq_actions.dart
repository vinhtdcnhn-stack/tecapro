import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/password_prompt.dart';
import '../../../core/ui/pickers.dart';
import 'boq_logic.dart';

/// Body PUT đầy đủ của một dòng (server ghi đè mọi cột) — dùng khi chỉ đổi 1 cờ.
Json boqBodyFromRow(Json r, String currency, {Json overrides = const {}}) {
  final m = {...r, ...overrides};
  final amt = calcAmounts(m['quantity'], m['unit_price'], m['vat_rate'], currency);
  return {
    'parent_id': m['parent_id'] == null ? null : int.tryParse('${m['parent_id']}'),
    'row_kind': m['row_kind'] ?? 'leaf',
    'item_name': m['item_name'],
    'hs_code': m['hs_code'],
    'unit': m['unit'],
    'quantity': m['quantity'],
    'unit_price': m['unit_price'],
    'amount_before_vat': amt.before,
    'vat_rate': m['vat_rate'],
    'amount_after_vat': amt.after,
    'warranty_period': m['warranty_period'],
    'warranty_bb_id': m['warranty_bb_id'],
    'warranty_months': m['warranty_months'],
    'item_type': m['item_type'] ?? 'trong_nuoc',
    'multiply_qty': m['multiply_qty'] == true,
    'hide_amount': m['hide_amount'] == true,
    if (r['updated_at'] != null) '_updatedAt': r['updated_at'],
  };
}

/// Lưu thứ tự + cha mới cho TOÀN BỘ bảng (`POST /boq/reorder`, items theo thứ tự mảng).
Future<void> persistBoqOrder(WidgetRef ref, String contractId, List<Json> rows) => ref
    .read(apiProvider)
    .post<dynamic>(
      '/contracts/$contractId/boq/reorder',
      data: {
        'items': [
          for (final r in rows) {'id': int.tryParse('${r['id']}'), 'parent_id': r['parent_id'] == null ? null : int.tryParse('${r['parent_id']}')},
        ],
      },
    );

/// Chọn nơi chuyển dòng tới: cấp gốc hoặc một PHẦN/Hệ thống (không phải chính nó / con nó).
/// Trả id cha mới ('' = gốc), null = hủy.
Future<String?> pickBoqParent(BuildContext context, List<Json> rows, Json row) async {
  final banned = subtreeIds(rows, '${row['id']}');
  final nodes = buildTreeOrder(rows).where((n) => boqKind(n.row) != BoqKind.leaf && !banned.contains('${n.row['id']}'));
  final r = await showSearchPicker(
    context,
    title: 'Chuyển "${row['item_name']}" vào…',
    selected: [row['parent_id'] == null ? '' : '${row['parent_id']}'],
    items: [
      const PickItem('', '— Cấp gốc —'),
      for (final n in nodes)
        PickItem('${n.row['id']}', '${'   ' * n.depth}${n.no}. ${n.row['item_name']}', sub: boqKind(n.row) == BoqKind.zone ? 'PHẦN' : 'Hệ thống'),
    ],
  );
  return r?.firstOrNull;
}

/// Khóa / mở khóa bảng giá (TP/PP + admin). Mở khóa phải nhập lại mật khẩu.
Future<bool> toggleBoqLock(BuildContext context, WidgetRef ref, String contractId, bool locked) async {
  String? password;
  if (locked) {
    password = await askPassword(context, title: 'Mở khóa bảng giá', message: 'Nhập mật khẩu của bạn để mở khóa bảng giá hợp đồng này.');
    if (password == null) return false;
  } else if (!await confirm(context, 'Khóa bảng giá? Sau khi khóa, không ai sửa được bảng giá cho tới khi mở khóa.', ok: 'Khóa')) {
    return false;
  }
  try {
    await ref.read(apiProvider).patch<dynamic>('/contracts/$contractId/boq-lock', data: {'locked': !locked, 'password': ?password});
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}

/// Sửa mốc bảo hành MẶC ĐỊNH của cả bảng giá (biên bản + số tháng). Trả true khi đã lưu.
Future<bool?> editWarrantyDefault(
  BuildContext context,
  WidgetRef ref, {
  required String contractId,
  required List<BienBan> bbList,
  required ({String? bbId, int? months}) value,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => _WarrantyDefaultDialog(contractId: contractId, bbList: bbList, value: value),
  );
}

class _WarrantyDefaultDialog extends ConsumerStatefulWidget {
  const _WarrantyDefaultDialog({required this.contractId, required this.bbList, required this.value});
  final String contractId;
  final List<BienBan> bbList;
  final ({String? bbId, int? months}) value;
  @override
  ConsumerState<_WarrantyDefaultDialog> createState() => _WarrantyDefaultDialogState();
}

class _WarrantyDefaultDialogState extends ConsumerState<_WarrantyDefaultDialog> {
  late String? _bb = widget.bbList.any((b) => b.id == widget.value.bbId) ? widget.value.bbId : null;
  late final _months = TextEditingController(text: widget.value.months?.toString() ?? '');
  bool _busy = false;

  @override
  void dispose() {
    _months.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bb = widget.bbList.where((b) => b.id == _bb).firstOrNull;
    final m = normMonths(_months.text);
    final to = bb != null && bb.date.isNotEmpty && m != null ? addMonths(bb.date, m) : '';
    return AlertDialog(
      title: const Text('Mốc bảo hành mặc định'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Áp cho mọi dòng chưa tự đặt mốc / số tháng bảo hành.', style: TextStyle(fontSize: 13)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: _bb,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Biên bản mốc', border: OutlineInputBorder(), isDense: true),
            items: [
              const DropdownMenuItem(value: null, child: Text('— chưa chọn biên bản —')),
              for (final b in widget.bbList)
                DropdownMenuItem(
                  value: b.id,
                  child: Text(b.label, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => _bb = v),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _months,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Số tháng', border: OutlineInputBorder(), isDense: true),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          Text(
            to.isNotEmpty
                ? '→ ${fmtDate(bb!.date)} – ${fmtDate(to)}'
                : bb != null && bb.date.isEmpty
                ? 'Biên bản chưa có ngày thực tế'
                : '',
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        FilledButton(
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await ref
                        .read(apiProvider)
                        .patch<dynamic>(
                          '/contracts/${widget.contractId}/boq-warranty-default',
                          data: {'warranty_bb_id': _bb == null ? null : int.tryParse(_bb!), 'warranty_months': m},
                        );
                    if (context.mounted) Navigator.pop(context, true);
                  } catch (e) {
                    if (context.mounted) {
                      setState(() => _busy = false);
                      showApiError(context, e);
                    }
                  }
                },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
