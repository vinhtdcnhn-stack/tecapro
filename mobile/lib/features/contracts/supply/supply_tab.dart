import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/money_input.dart';
import '../contract_data.dart' show ContractScope, Json;
import 'supply_data.dart';

/// Tab "Theo dõi nhập hàng" (phía HĐ bán) — bản app của `ContractSupplyCoverageTab`.
/// Chỉ liệt kê dòng CẦN NHẬP (cờ "không cần nhập" đặt ở tab Bảng giá). Người có
/// `co.supply.manage` tách/sửa/xóa "đầu bán"; HĐ nhập gắn hàng vào từ phía HĐ nhập.
class SupplyTab extends ConsumerStatefulWidget {
  const SupplyTab({super.key, required this.scope});
  final ContractScope scope;

  @override
  ConsumerState<SupplyTab> createState() => _SupplyTabState();
}

class _SupplyTabState extends ConsumerState<SupplyTab> {
  String? _status; // lọc theo trạng thái

  String get _id => widget.scope.id;
  bool get _canManage => widget.scope.canManage('co.supply.manage');

  void _reload() {
    ref.invalidate(supplyCoverageProvider(_id));
    ref.invalidate(supplySummaryProvider(_id));
  }

  Future<void> _run(Future<void> Function(Api api) fn) async {
    try {
      await fn(ref.read(apiProvider));
      _reload();
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _slotForm(Json leaf, {Json? slot}) async {
    final remaining = toNum(leaf['needed']) - toNum(leaf['covered']);
    final vals = await showRecordSheet<Json>(
      context,
      title: slot == null ? 'Tách đầu bán' : 'Sửa đầu bán',
      builder: (_) =>
          _SlotForm(initial: slot ?? {'needed_qty': leaf['split'] == true ? null : (remaining > 0 ? remaining : 0), 'unit': leaf['unit']}),
    );
    if (vals == null) return;
    await _run((api) async {
      if (slot == null) {
        await api.post<dynamic>('/contracts/$_id/supply-slots', data: {'boq_id': leaf['boq_id'], ...vals});
      } else {
        await api.put<dynamic>('/supply-slots/${slot['id']}', data: vals);
      }
    });
  }

  Future<void> _deleteSlot(Json slot) async {
    if (!await confirm(context, 'Xóa đầu bán "${slot['name'] ?? ''}"? Các ghép nhập vào đầu này cũng bị gỡ.', ok: 'Xóa', danger: true)) return;
    await _run((api) => api.delete<dynamic>('/supply-slots/${slot['id']}'));
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(supplyCoverageProvider(_id));
    return AsyncView<List<Json>>(
      value: async,
      onRetry: _reload,
      data: (leaves) {
        final counts = <String, int>{};
        for (final l in leaves) {
          counts['${l['status']}'] = (counts['${l['status']}'] ?? 0) + 1;
        }
        final shown = _status == null ? leaves : leaves.where((l) => '${l['status']}' == _status).toList();
        return RefreshIndicator(
          onRefresh: () async => _reload(),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Text(
                'Chỉ hiện các dòng cần nhập (đánh dấu "không cần nhập" ở tab Bảng giá). Hàng gồm nhiều thành phần '
                'mua từ nhiều HĐ nhập thì tách thành các "đầu bán" để mỗi HĐ nhập gắn hàng vào đúng phần.',
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in supplyStatuses)
                    FilterChip(
                      avatar: CircleAvatar(radius: 5, backgroundColor: supplyStatusMeta(s).color),
                      label: Text('${supplyStatusMeta(s).label} (${counts[s] ?? 0})'),
                      selected: _status == s,
                      onSelected: (v) => setState(() => _status = v ? s : null),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (leaves.isEmpty)
                const EmptyView(message: 'Chưa có hàng hóa cần nhập. Thêm dòng ở tab Bảng giá, hoặc bỏ dấu "Không cần nhập" cho dòng cần theo dõi.')
              else if (shown.isEmpty)
                const EmptyView(message: 'Không có dòng nào ở trạng thái này.')
              else
                for (final l in shown)
                  _LeafCard(
                    key: ValueKey('leaf-${l['boq_id']}'),
                    leaf: l,
                    canManage: _canManage,
                    onAdd: () => _slotForm(l),
                    onEdit: (s) => _slotForm(l, slot: s),
                    onDelete: _deleteSlot,
                  ),
            ],
          ),
        );
      },
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.status, {this.small = false});
  final Object? status;
  final bool small;
  @override
  Widget build(BuildContext context) {
    final m = supplyStatusMeta(status);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 6 : 8, vertical: 2),
      decoration: BoxDecoration(color: m.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(radius: small ? 3.5 : 4.5, backgroundColor: m.color),
          const SizedBox(width: 4),
          Text(
            m.label,
            style: TextStyle(color: m.color, fontSize: small ? 11 : 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// HĐ nhập đang phủ (chỉ đọc).
class _Links extends StatelessWidget {
  const _Links(this.links);
  final Object? links;
  @override
  Widget build(BuildContext context) {
    final list = links as List? ?? const [];
    if (list.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final l in list.cast<Map>())
            Tooltip(
              message: '${l['in_item_name'] ?? ''}',
              child: Chip(
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(
                  'HĐ nhập ${l['contract_in_no'] ?? '#${l['contract_in_id']}'} · ${fmtQty(l['covered_qty'])}',
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _LeafCard extends StatefulWidget {
  const _LeafCard({super.key, required this.leaf, required this.canManage, required this.onAdd, required this.onEdit, required this.onDelete});
  final Json leaf;
  final bool canManage;
  final VoidCallback onAdd;
  final ValueChanged<Json> onEdit, onDelete;
  @override
  State<_LeafCard> createState() => _LeafCardState();
}

class _LeafCardState extends State<_LeafCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final l = widget.leaf;
    final split = l['split'] == true;
    final open = split || _expanded; // dòng đã tách luôn mở; chưa tách thì bấm để mở
    final muted = TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline);
    final path = '${l['group_path'] ?? ''}';
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: supplyStatusMeta(l['status']).color.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: split ? null : () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Pill(l['status']),
                        const SizedBox(height: 4),
                        if (path.isNotEmpty) Text('$path ›', style: muted),
                        Text('${l['item_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        Text(supplyQtyLine(l['needed'], l['covered'], l['unit']), style: const TextStyle(fontSize: 13)),
                      ],
                    ),
                  ),
                  if (!split) Icon(open ? Icons.expand_less : Icons.expand_more),
                ],
              ),
            ),
          ),
          if (open) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (split)
                    for (final s in (l['slots'] as List? ?? const []).cast<Map>()) _slot(Map<String, dynamic>.from(s), muted)
                  else ...[Text('Chưa tách đầu bán — nhập trọn cả dòng.', style: muted), _Links(l['direct_links'])],
                  if (widget.canManage)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(onPressed: widget.onAdd, icon: const Icon(Icons.call_split), label: const Text('Tách đầu bán')),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _slot(Json s, TextStyle muted) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Pill(s['status'], small: true),
                  Text('${s['name'] ?? ''}'.isEmpty ? '(chưa đặt tên)' : '${s['name']}', style: const TextStyle(fontWeight: FontWeight.w500)),
                ],
              ),
              Text(supplyQtyLine(s['needed_qty'], s['covered'], s['unit']), style: muted),
              _Links(s['links']),
            ],
          ),
        ),
        if (widget.canManage)
          PopupMenuButton<String>(
            onSelected: (v) => v == 'edit' ? widget.onEdit(s) : widget.onDelete(s),
            itemBuilder: (_) => const [PopupMenuItem(value: 'edit', child: Text('Sửa')), PopupMenuItem(value: 'delete', child: Text('Xóa'))],
          ),
      ],
    ),
  );
}

/// Form thêm/sửa đầu bán: tên + SL kỳ vọng + ĐVT (không có giá).
class _SlotForm extends StatefulWidget {
  const _SlotForm({required this.initial});
  final Json initial;
  @override
  State<_SlotForm> createState() => _SlotFormState();
}

class _SlotFormState extends State<_SlotForm> {
  late final _name = TextEditingController(text: '${widget.initial['name'] ?? ''}');
  late final _unit = TextEditingController(text: '${widget.initial['unit'] ?? ''}');
  late String _qty = '${widget.initial['needed_qty'] ?? ''}';
  String? _err;

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.text.trim().isEmpty) {
      setState(() => _err = 'Nhập tên đầu bán');
      return;
    }
    Navigator.of(context).pop(<String, dynamic>{'name': _name.text.trim(), 'needed_qty': _qty, 'unit': _unit.text.trim()});
  }

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          autofocus: true,
          decoration: InputDecoration(labelText: 'Tên đầu bán (vd: Khung tủ)', errorText: _err),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: MoneyInput(value: _qty, label: 'SL kỳ vọng', onChanged: (v) => _qty = v),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _unit,
                decoration: const InputDecoration(labelText: 'ĐVT'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _save, child: const Text('Lưu')),
      ],
    ),
  );
}
