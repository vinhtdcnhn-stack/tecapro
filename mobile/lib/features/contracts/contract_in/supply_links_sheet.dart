import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/pickers.dart';
import 'cin_data.dart';
import 'purchase_boq_sheet.dart' show stripNum;

/// Khóa nhận diện 1 đầu bán: "boqId:slotId" (slot rỗng khi hàng bán chưa tách đầu bán).
String targetKey(Object? boqId, Object? slotId) => '${boqId ?? ''}:${slotId ?? ''}';

/// Hàng bán / đầu bán của HĐ bán đang xem để ghép "Nhập cho" (không cache phía server).
final supplyTargetsProvider = FutureProvider.autoDispose.family<List<Json>, (String, String)>((ref, key) async {
  ref.watch(userIdProvider);
  final (inId, outId) = key;
  final r = await ref.watch(apiProvider).get<Map<String, dynamic>>('/contract-ins/$inId/supply-targets', query: {'contractOutId': outId});
  return [for (final e in (r['targets'] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
});

/// SL tối đa còn gán được cho 1 ghép: SL mua − (HĐ bán khác) − (các ghép khác trong HĐ này).
/// `rowQty <= 0` = dòng không có SL → không giới hạn.
double maxCoverFor(double rowQty, double otherCovered, double othersInView) =>
    rowQty <= 0 ? double.infinity : (rowQty - otherCovered - othersInView).clamp(0, double.infinity).toDouble();

/// Sheet "Nhập cho (hàng bán)" của 1 dòng bảng giá mua, PHẠM VI HĐ bán đang xem: thêm đầu bán,
/// sửa SL phủ, bỏ ghép; chặn tổng SL phủ vượt SL mua. Lưu = `PUT /purchase-boq/:id/supply-links`.
class SupplyLinksForm extends ConsumerStatefulWidget {
  const SupplyLinksForm({super.key, required this.scope, required this.row});
  final CinScope scope;
  final Json row;

  @override
  ConsumerState<SupplyLinksForm> createState() => _SupplyLinksFormState();
}

class _SupplyLinksFormState extends ConsumerState<SupplyLinksForm> {
  String get _outId => widget.scope.parent.id;
  bool _inView(Json l) => '${l['contract_out_id']}' == _outId;
  List<Json> get _all => [for (final l in (widget.row['links'] as List? ?? const [])) Map<String, dynamic>.from(l as Map)];

  late final List<Json> _links = [
    for (final l in _all)
      if (_inView(l)) {'boq_id': l['boq_id'], 'slot_id': l['slot_id'], 'covered_qty': toNum(l['covered_qty'])},
  ];
  late final double _otherCovered = _all.where((l) => !_inView(l)).fold(0.0, (a, l) => a + toNum(l['covered_qty']));
  late final double _rowQty = toNum(widget.row['quantity']);
  final _ctl = <String, TextEditingController>{};
  bool _busy = false;

  @override
  void dispose() {
    for (final c in _ctl.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _c(Json l) =>
      _ctl.putIfAbsent(targetKey(l['boq_id'], l['slot_id']), () => TextEditingController(text: stripNum(l['covered_qty'])));

  double _sumExcept(String key) => _links.where((l) => targetKey(l['boq_id'], l['slot_id']) != key).fold(0.0, (a, l) => a + toNum(l['covered_qty']));

  Future<void> _add(List<Json> targets) async {
    final used = {for (final l in _links) targetKey(l['boq_id'], l['slot_id'])};
    final avail = targets.where((t) => !used.contains(targetKey(t['boq_id'], t['slot_id']))).toList();
    final picked = await showSearchPicker(
      context,
      title: 'Thêm đầu bán để nhập cho',
      items: [
        for (final t in avail)
          PickItem(
            targetKey(t['boq_id'], t['slot_id']),
            '${t['label']}',
            sub: 'Cần ${stripNum(t['needed'])} · đã phủ ${stripNum(t['covered'])}${(t['unit'] ?? '') == '' ? '' : ' ${t['unit']}'}',
          ),
      ],
    );
    if (picked == null || picked.isEmpty) return;
    final t = avail.firstWhere((x) => targetKey(x['boq_id'], x['slot_id']) == picked.first);
    final need = (toNum(t['needed']) - toNum(t['covered'])).clamp(0, double.infinity).toDouble();
    final cap = maxCoverFor(_rowQty, _otherCovered, _sumExcept('-'));
    setState(() => _links.add({'boq_id': t['boq_id'], 'slot_id': t['slot_id'], 'covered_qty': need < cap ? need : cap}));
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(apiProvider)
          .put<dynamic>(
            '/purchase-boq/${widget.row['id']}/supply-links',
            data: {
              'contract_out_id': int.tryParse(_outId) ?? _outId,
              'links': [
                for (final l in _links) {'boq_id': l['boq_id'], 'slot_id': l['slot_id'], 'covered_qty': l['covered_qty']},
              ],
            },
          );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      showApiError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return AsyncView<List<Json>>(
      value: ref.watch(supplyTargetsProvider((widget.scope.id, _outId))),
      onRetry: () => ref.invalidate(supplyTargetsProvider((widget.scope.id, _outId))),
      data: (targets) {
        final byKey = {for (final x in targets) targetKey(x['boq_id'], x['slot_id']): x};
        final cur = _links.fold(0.0, (a, l) => a + toNum(l['covered_qty']));
        final remain = _rowQty - _otherCovered - cur;
        final over = _rowQty > 0 && remain < -1e-9;
        final usedAll = _links.length >= targets.length;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${widget.row['item_name'] ?? ''}', style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
            Text(
              'SL mua: ${stripNum(widget.row['quantity'])} ${widget.row['unit'] ?? ''} · Nhập cho HĐ bán ${widget.scope.parent.contractNo}',
              style: t.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (_links.isEmpty) const Text('— Chưa gán đầu bán nào —'),
            for (final l in _links)
              Builder(
                builder: (_) {
                  final k = targetKey(l['boq_id'], l['slot_id']);
                  final tg = byKey[k];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '${tg?['label'] ?? '(đầu bán đã xóa)'}${(tg?['unit'] ?? '') == '' ? '' : '\nĐVT: ${tg!['unit']} · cần ${stripNum(tg['needed'])}'}',
                            ),
                          ),
                          SizedBox(
                            width: 96,
                            child: TextField(
                              controller: _c(l),
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'SL phủ', isDense: true),
                              onChanged: (v) => setState(() {
                                var q = toNum(v.replaceAll(',', '.'));
                                final mx = maxCoverFor(_rowQty, _otherCovered, _sumExcept(k));
                                if (q > mx) q = mx;
                                l['covered_qty'] = q;
                              }),
                            ),
                          ),
                          IconButton(
                            icon: Icon(Icons.close, color: t.colorScheme.error),
                            tooltip: 'Bỏ ghép đầu bán này',
                            onPressed: () => setState(() {
                              _links.remove(l);
                              _ctl.remove(k)?.dispose();
                            }),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            if (_rowQty > 0 && (_links.isNotEmpty || _otherCovered > 0))
              Text(
                over
                    ? 'Vượt SL mua ${stripNum(_rowQty)} (đã nhập cho ${stripNum(_otherCovered + cur)})'
                    : 'Còn nhập được: ${stripNum(remain < 0 ? 0 : remain)}/${stripNum(_rowQty)}${_otherCovered > 0 ? ' · HĐ khác: ${stripNum(_otherCovered)}' : ''}',
                style: TextStyle(fontSize: 12, color: over ? t.colorScheme.error : t.colorScheme.onSurfaceVariant),
              ),
            const SizedBox(height: 8),
            if (!usedAll)
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(onPressed: () => _add(targets), icon: const Icon(Icons.add), label: const Text('Thêm đầu bán')),
              ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy || over ? null : _save, child: Text(_busy ? 'Đang lưu…' : 'Lưu')),
          ],
        );
      },
    );
  }
}
