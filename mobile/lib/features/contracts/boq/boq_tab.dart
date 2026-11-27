import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../../core/ui/responsive.dart';
import '../contract_data.dart' show ContractScope, invalidateContract;
import '../supply/supply_data.dart' show supplyCoverageProvider, supplySummaryProvider;
import 'boq_actions.dart';
import 'boq_data.dart';
import 'boq_edit_sheet.dart';
import 'boq_logic.dart';
import 'boq_row_tile.dart';

/// Tab "Bảng giá" HĐ bán — bản app của `ContractBOQTab` + `BOQMobile`: cây PHẦN → Hệ thống →
/// dòng hàng (thụt lề + số thứ tự phân cấp), tiền nhóm cộng dồn (nhóm bật ×SL nhân theo SL hệ
/// thống), mốc bảo hành theo biên bản, khóa bảng giá (TP/PP + admin, mở khóa cần mật khẩu).
/// Chạm dòng → sheet sửa; ⋮ → chèn/thêm con/×SL/ẩn tiền/lên-xuống/chuyển nhóm/xóa.
/// Đơn giá che "•••" khi thiếu `co.boq.unit_price`. Nhập Excel KHÔNG có trên app.
class BoqTab extends ConsumerStatefulWidget {
  const BoqTab({super.key, required this.scope});
  final ContractScope scope;
  @override
  ConsumerState<BoqTab> createState() => _BoqTabState();
}

class _BoqTabState extends ConsumerState<BoqTab> {
  final _search = TextEditingController();
  String _type = 'all';
  bool _selecting = false;
  final _selected = <String>{};

  ContractScope get s => widget.scope;
  String get _cid => s.id;
  bool get _locked => s.contract['boq_locked'] == true;
  bool get _canWrite => s.canManage('co.boq.manage') && !_locked;
  ({String? bbId, int? months}) get _wDefault =>
      (bbId: s.contract['boq_warranty_bb_id']?.toString(), months: normMonths(s.contract['boq_warranty_months']));

  void _reload() => ref.invalidate(boqRowsProvider(_cid));

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _edit(List<Json> rows, List<BienBan> bbs, {Json? row, BoqKind kind = BoqKind.leaf, String? parentId, String? afterId}) async {
    final ok = await showBoqEditSheet(
      context,
      contractId: _cid,
      currency: s.currency,
      rows: rows,
      bbList: bbs,
      warrantyDefault: _wDefault,
      showPrice: s.canSection('co.boq.unit_price'),
      row: row,
      kind: kind,
      parentId: parentId,
      afterId: afterId,
    );
    if (ok == true) _afterWrite();
  }

  /// Sau khi ghi: tải lại bảng + chi tiết HĐ (tổng giá trị HĐ đồng bộ từ bảng giá).
  void _afterWrite() {
    _reload();
    invalidateContract(ref, _cid);
  }

  Future<void> _run(Future<void> Function() f) async {
    try {
      await f();
      _afterWrite();
    } catch (e) {
      if (mounted) showApiError(context, e, onReload: _reload);
      _reload();
    }
  }

  /// Bật/tắt cờ "không cần nhập" (loại dòng khỏi tab Theo dõi nhập hàng) — quyền `co.supply.manage`.
  Future<void> _toggleNoImport(Json r) async {
    try {
      await ref.read(apiProvider).put<dynamic>('/boq/${r['id']}/no-import-needed', data: {'value': r['no_import_needed'] != true});
      ref.invalidate(boqRowsProvider(_cid));
      ref.invalidate(supplySummaryProvider(_cid));
      ref.invalidate(supplyCoverageProvider(_cid));
    } catch (e) {
      if (mounted) showApiError(context, e);
    }
  }

  Future<void> _rowAction(String action, Json r, List<Json> rows, List<BienBan> bbs) async {
    final id = '${r['id']}';
    switch (action) {
      case 'after':
        return _edit(rows, bbs, kind: boqKind(r), parentId: r['parent_id']?.toString(), afterId: id);
      case 'child-group':
        return _edit(rows, bbs, kind: BoqKind.group, parentId: id);
      case 'child-leaf':
        return _edit(rows, bbs, kind: BoqKind.leaf, parentId: id);
      case 'multiply':
        return _run(
          () => ref
              .read(apiProvider)
              .put<dynamic>('/boq/$id', data: boqBodyFromRow(r, s.currency, overrides: {'multiply_qty': r['multiply_qty'] != true})),
        );
      case 'hide':
        return _run(
          () => ref
              .read(apiProvider)
              .put<dynamic>('/boq/$id', data: boqBodyFromRow(r, s.currency, overrides: {'hide_amount': r['hide_amount'] != true})),
        );
      case 'up':
      case 'down':
        final next = moveAmongSiblings(rows, id, action == 'up' ? -1 : 1);
        if (next != null) return _run(() => persistBoqOrder(ref, _cid, next));
        return;
      case 'move':
        final target = await pickBoqParent(context, rows, r);
        if (target == null || target == (r['parent_id']?.toString() ?? '')) return;
        final next = [
          for (final x in rows)
            if ('${x['id']}' != id) x,
          {...r, 'parent_id': target.isEmpty ? null : target},
        ];
        return _run(() => persistBoqOrder(ref, _cid, next));
      case 'delete':
        final kids = rows.any((x) => '${x['parent_id']}' == id);
        final msg = 'Xóa "${r['item_name'] ?? '(trống)'}"${kids ? ' cùng toàn bộ dòng con' : ''}?';
        if (!mounted || !await confirm(context, msg, ok: 'Xóa', danger: true)) return;
        return _run(() => ref.read(apiProvider).delete<dynamic>('/boq/$id'));
    }
  }

  Future<void> _bulkDelete() async {
    if (_selected.isEmpty) return;
    if (!await confirm(context, 'Xóa ${_selected.length} dòng đã chọn (kèm dòng con)?', ok: 'Xóa', danger: true)) return;
    await _run(
      () => ref
          .read(apiProvider)
          .post<dynamic>(
            '/boq/bulk-delete',
            data: {
              'ids': [for (final i in _selected) int.tryParse(i)],
            },
          ),
    );
    setState(() {
      _selected.clear();
      _selecting = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rowsV = ref.watch(boqRowsProvider(_cid));
    final bbs = ref.watch(bienBanProvider(('out', _cid))).value ?? const <BienBan>[];
    final cov = ref.watch(supplySummaryProvider(_cid)).value ?? const <String, String>{};
    return AsyncView(value: rowsV, onRetry: _reload, data: (rows) => _body(context, rows, bbs, cov));
  }

  Widget _body(BuildContext context, List<Json> rows, List<BienBan> bbs, Map<String, String> cov) {
    final canFlag = s.canManage('co.supply.manage');
    final cur = s.currency;
    final showPrice = s.canSection('co.boq.unit_price');
    final roll = computeRollup(rows, cur);
    final totals = treeTotals(rows, roll);
    final bbById = {for (final b in bbs) b.id: b};
    final kw = foldVi(_search.text.trim());
    final filtering = kw.isNotEmpty || _type != 'all';
    final nodes = filtering
        ? [
            for (final r in rows)
              if ((_type == 'all' || (boqKind(r) == BoqKind.leaf && '${r['item_type'] ?? 'trong_nuoc'}' == _type)) &&
                  (kw.isEmpty || foldVi('${r['item_name'] ?? ''} ${r['hs_code'] ?? ''}').contains(kw)))
                BoqNode(r, 0, ''),
          ]
        : buildTreeOrder(rows);
    final tablet = isTablet(context);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _lockBar(context),
        _warrantyBar(context, bbs),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            controller: _search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: 'Tìm tên hàng / HScode',
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: _search.text.isEmpty ? null : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(_search.clear)),
            ),
            onChanged: (_) => setState(() {}),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 4, 0),
          child: Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  children: [
                    for (final (v, l) in const [('all', 'Tất cả'), ('trong_nuoc', 'Trong nước'), ('di_thang', 'Đi thẳng')])
                      ChoiceChip(label: Text(l), selected: _type == v, onSelected: (_) => setState(() => _type = v)),
                  ],
                ),
              ),
              if (_canWrite)
                _selecting
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: 'Xóa ${_selected.length} dòng',
                            icon: Badge(
                              isLabelVisible: _selected.isNotEmpty,
                              label: Text('${_selected.length}'),
                              child: const Icon(Icons.delete_outline),
                            ),
                            onPressed: _selected.isEmpty ? null : _bulkDelete,
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _selecting = false;
                              _selected.clear();
                            }),
                            child: const Text('Xong'),
                          ),
                        ],
                      )
                    : IconButton(tooltip: 'Chọn nhiều để xóa', icon: const Icon(Icons.checklist), onPressed: () => setState(() => _selecting = true)),
            ],
          ),
        ),
        if (filtering)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text('Đang lọc — hiện danh sách phẳng, bỏ lọc để xem theo cây.', style: TextStyle(fontSize: 12)),
          ),
        if (tablet) BoqTableHead(showPrice: showPrice),
      ],
    );

    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              _reload();
              ref.invalidate(bienBanProvider(('out', _cid)));
            },
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: nodes.length + 2,
              itemBuilder: (context, i) {
                if (i == 0) return header;
                if (i == nodes.length + 1) {
                  return nodes.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: Text('Chưa có dòng nào trong bảng giá.')),
                        )
                      : const SizedBox.shrink();
                }
                final n = nodes[i - 1];
                final r = n.row;
                final id = '${r['id']}';
                final w = boqKind(r) == BoqKind.leaf ? rowWarranty(r, _wDefault, bbById) : null;
                return CopyMenu(
                  title: '${r['item_name'] ?? ''}',
                  text: () =>
                      '📦 HĐ ${s.contractNo} › Bảng giá › ${n.no.isEmpty ? '' : '${n.no}. '}${r['item_name'] ?? ''}'
                      '${boqKind(r) == BoqKind.leaf ? ' — SL ${fmtQty(r['quantity'])} ${r['unit'] ?? ''}' : ''}',
                  link: '/qlda/$_cid?tab=contract-pricing',
                  child: BoqRowTile(
                    node: n,
                    currency: cur,
                    roll: roll[id],
                    coverage: cov[id],
                    onToggleNoImport: canFlag && boqKind(r) == BoqKind.leaf && !_selecting ? () => _toggleNoImport(r) : null,
                    warranty: w,
                    showPrice: showPrice,
                    tablet: tablet,
                    selecting: _selecting,
                    selected: _selected.contains(id),
                    onSelect: (v) => setState(() => v ? _selected.add(id) : _selected.remove(id)),
                    onTap: _canWrite ? () => _edit(rows, bbs, row: r) : null,
                    onAction: _canWrite && !filtering ? (a) => _rowAction(a, r, rows, bbs) : null,
                  ),
                );
              },
            ),
          ),
        ),
        _footer(context, rows, bbs, totals, showPrice),
      ],
    );
  }

  Widget _lockBar(BuildContext context) {
    final canLock = s.canManage('co.boq.lock');
    if (!_locked && !canLock) return const SizedBox.shrink();
    final by = s.contract['boq_locked_by_name'];
    final at = s.contract['boq_locked_at'];
    return Container(
      color: _locked ? const Color(0xFFFEF3C7) : null,
      padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _locked ? '🔒 Bảng giá đã khóa${by != null ? ' · $by' : ''}${at != null ? ' · ${fmtDateTime(at)}' : ''}' : 'Bảng giá đang mở',
              style: TextStyle(fontSize: 13, color: _locked ? const Color(0xFF92400E) : null),
            ),
          ),
          if (canLock)
            TextButton.icon(
              icon: Icon(_locked ? Icons.lock_open : Icons.lock_outline, size: 18),
              label: Text(_locked ? 'Mở khóa' : 'Khóa bảng giá'),
              onPressed: () async {
                if (await toggleBoqLock(context, ref, _cid, _locked)) invalidateContract(ref, _cid);
              },
            ),
        ],
      ),
    );
  }

  Widget _warrantyBar(BuildContext context, List<BienBan> bbs) {
    final d = _wDefault;
    final bb = bbs.where((b) => b.id == d.bbId).firstOrNull;
    final to = bb != null && bb.date.isNotEmpty && d.months != null ? addMonths(bb.date, d.months!) : '';
    final text = bb == null && d.months == null
        ? 'Chưa đặt'
        : '${bb?.name ?? '—'} · ${d.months ?? '—'} tháng${to.isNotEmpty ? ' → ${fmtDate(bb!.date)} – ${fmtDate(to)}' : ''}';
    return ListTile(
      dense: true,
      leading: const Icon(Icons.verified_user_outlined),
      title: const Text('Mốc BH mặc định'),
      subtitle: Text(text),
      trailing: _canWrite ? const Icon(Icons.edit_outlined) : null,
      onTap: !_canWrite
          ? null
          : () async {
              final ok = await editWarrantyDefault(context, ref, path: '/contracts/$_cid/boq-warranty-default', bbList: bbs, value: d);
              if (ok == true) invalidateContract(ref, _cid);
            },
    );
  }

  Widget _footer(BuildContext context, List<Json> rows, List<BienBan> bbs, ({double before, double after}) t, bool showPrice) {
    final cur = s.currency;
    return Material(
      elevation: 3,
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_canWrite)
                Wrap(
                  spacing: 6,
                  children: [
                    ActionChip(avatar: const Icon(Icons.add, size: 18), label: const Text('Dòng'), onPressed: () => _edit(rows, bbs)),
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 18),
                      label: const Text('Phần'),
                      onPressed: () => _edit(rows, bbs, kind: BoqKind.zone),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.add, size: 18),
                      label: const Text('Hệ thống'),
                      onPressed: () => _edit(rows, bbs, kind: BoqKind.group),
                    ),
                  ],
                ),
              Row(
                children: [
                  const Text('TỔNG SAU VAT', style: TextStyle(fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Text(
                    showPrice ? fmtMoney(t.after, currency: cur, withCode: true) : '•••',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ],
              ),
              if (showPrice)
                Row(
                  children: [
                    const Text('Trước VAT', style: TextStyle(fontSize: 12)),
                    const Spacer(),
                    Text(fmtMoney(t.before, currency: cur), style: const TextStyle(fontSize: 12)),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
