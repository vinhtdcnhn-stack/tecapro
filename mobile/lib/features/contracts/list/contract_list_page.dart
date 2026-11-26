import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/config/server_config.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/copy_menu.dart';
import '../../../core/ui/date_range_sheet.dart';
import '../../../core/ui/responsive.dart';
import '../contract_data.dart';
import 'contract_list_logic.dart';

/// "Hợp đồng bán" — bản app của `ContractListPage.jsx`: tìm (không dấu) theo số HĐ / dự án /
/// CĐT / PM, tìm theo TÊN HÀNG trong bảng giá (server), lọc khoảng ngày ký (lưu máy, mặc định
/// năm nay), trạng thái, PM; sắp xếp; thẻ tổng. Cột tiền chỉ hiện khi có quyền
/// `module.contracts.amounts` (server cũng đã bỏ số). Tablet: bảng, ẩn/hiện cột (lưu máy).
class ContractListPage extends ConsumerStatefulWidget {
  const ContractListPage({super.key});
  @override
  ConsumerState<ContractListPage> createState() => _ContractListPageState();
}

class _ContractListPageState extends ConsumerState<ContractListPage> {
  static const _rangeKey = 'contractList.dateRange';
  static const _colsKey = 'contractList.mobileHiddenColumns';

  late DateRange _range = _loadRange();
  late Set<String> _hidden = _loadHidden();
  final _search = TextEditingController();
  final _itemSearch = TextEditingController();
  ContractFilter _f = const ContractFilter();
  Map<String, int>? _itemMatches; // null = không lọc theo hàng
  bool _itemLoading = false;
  Timer? _debounce;
  int _itemGen = 0;

  DateRange _loadRange() {
    try {
      return DateRange.tryParse(jsonDecode(ref.read(prefsProvider).getString(_rangeKey) ?? 'null')) ?? currentYearRange();
    } catch (_) {
      return currentYearRange();
    }
  }

  Set<String> _loadHidden() => {...?ref.read(prefsProvider).getStringList(_colsKey)};

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _itemSearch.dispose();
    super.dispose();
  }

  void _setRange(DateRange r) {
    setState(() => _range = r);
    ref.read(prefsProvider).setString(_rangeKey, jsonEncode(r.toJson()));
  }

  /// Tìm theo tên hàng hóa: ≥2 ký tự, đợi 300ms sau lần gõ cuối (giống useItemSearch).
  void _onItemSearch(String v) {
    _debounce?.cancel();
    final q = v.trim();
    if (q.length < 2) {
      setState(() {
        _itemMatches = null;
        _itemLoading = false;
      });
      return;
    }
    setState(() => _itemLoading = true);
    final gen = ++_itemGen;
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      Map<String, int> m;
      try {
        final rows = await ref.read(apiProvider).get<List<dynamic>>('/contracts/search-items', query: {'q': q});
        m = {for (final r in rows) '${(r as Map)['contract_out_id']}': (r['match_count'] as num?)?.toInt() ?? 0};
      } catch (_) {
        m = {};
      }
      if (!mounted || gen != _itemGen) return;
      setState(() {
        _itemMatches = m;
        _itemLoading = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    final canAmounts = user?.has('module.contracts.amounts') ?? false;
    final value = ref.watch(contractsProvider);
    return Scaffold(
      floatingActionButton: isPmUser(user)
          ? FloatingActionButton.extended(icon: const Icon(Icons.add), label: const Text('Thêm HĐ'), onPressed: () => context.push('/qlda/tao-moi'))
          : null,
      body: AsyncView(value: value, onRetry: () => ref.invalidate(contractsProvider), data: (all) => _body(context, all, canAmounts)),
    );
  }

  Widget _body(BuildContext context, List<Json> all, bool canAmounts) {
    final inRange = all.where((c) => _range.contains(c['contract_date'])).toList();
    final rows = applyContractFilter(inRange, _f.copyWith(text: _search.text), _itemMatches);
    final pms = {
      for (final c in inRange)
        if ('${c['pm_name'] ?? ''}'.isNotEmpty) '${c['pm_name']}',
    }.toList()..sort();
    final tablet = isTablet(context);
    String money(Object? v, Json c) => fmtMoney(contractVnd(v, c));

    final cols = <TableCol<Json>>[
      TableCol(
        'Số HĐ',
        (c) => Wrap(
          spacing: 4,
          runSpacing: 2,
          children: [
            Text('${c['contract_no'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w600)),
            if (c['is_joint_venture'] == true) const JointVentureTag(),
          ],
        ),
        flex: 3,
        inCard: false,
      ),
      if (!_hidden.contains('project_name'))
        TableCol('Tên dự án', (c) => Text('${c['project_name'] ?? '—'}', maxLines: 2, overflow: TextOverflow.ellipsis), flex: 4, inCard: false),
      if (!_hidden.contains('customer_name')) TableCol('Chủ đầu tư', (c) => Text('${c['customer_name'] ?? '—'}'), flex: 3),
      if (!_hidden.contains('contract_date')) TableCol('Ngày ký', (c) => Text(fmtDate(c['contract_date'])), flex: 2),
      if (!_hidden.contains('tender_name')) TableCol('Gói thầu', (c) => Text('${c['tender_name'] ?? '—'}'), flex: 2, inCard: false),
      if (canAmounts && !_hidden.contains('amount_before_vat'))
        TableCol('Trước VAT', (c) => Text(money(c['amount_before_vat'], c)), numeric: true, flex: 2, inCard: false),
      if (canAmounts && !_hidden.contains('amount_after_vat'))
        TableCol('Sau VAT', (c) => Text(money(c['amount_after_vat'], c)), numeric: true, flex: 2),
      if (canAmounts && !_hidden.contains('amount_usd'))
        TableCol(
          'USD',
          (c) => Text(c['currency_code'] == 'USD' ? fmtMoney(c['amount_after_vat'], currency: 'USD') : '—'),
          numeric: true,
          flex: 2,
          inCard: false,
        ),
      if (!_hidden.contains('pm_name')) TableCol('PM chính', (c) => Text('${c['pm_name'] ?? '—'}'), flex: 2),
      if (!_hidden.contains('status')) TableCol('Trạng thái', (c) => StatusBadge(c['status']), flex: 2, inCard: false),
    ];

    final total = inRange.fold<double>(0, (s, c) => s + (contractVnd(c['amount_after_vat'], c) ?? 0));
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search),
                    hintText: 'Số HĐ, dự án, chủ đầu tư, PM…',
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: _search.text.isEmpty ? null : IconButton(icon: const Icon(Icons.clear), onPressed: () => setState(_search.clear)),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (tablet) IconButton(tooltip: 'Ẩn/hiện cột', icon: const Icon(Icons.view_column_outlined), onPressed: () => _pickColumns(canAmounts)),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: TextField(
            controller: _itemSearch,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.inventory_2_outlined),
              hintText: 'Tìm theo tên hàng hóa trong bảng giá',
              isDense: true,
              border: const OutlineInputBorder(),
              suffixIcon: _itemLoading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  : _itemSearch.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _itemSearch.clear();
                        _onItemSearch('');
                      },
                    ),
            ),
            onChanged: _onItemSearch,
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            children: [
              ActionChip(
                avatar: const Icon(Icons.date_range, size: 18),
                label: Text(_range.label),
                onPressed: () => showDateRangeSheet(
                  context,
                  title: 'Lọc theo ngày ký',
                  initial: _range,
                  onPick: _setRange,
                  defaultRange: currentYearRange(),
                  defaultLabel: 'Mặc định (năm nay)',
                ),
              ),
              const SizedBox(width: 6),
              _menuChip<String?>(
                icon: Icons.flag_outlined,
                label: _f.status == null ? 'Trạng thái' : contractStatusLabel(_f.status),
                active: _f.status != null,
                items: [(null, 'Tất cả'), for (final s in contractStatuses) (s, contractStatusLabel(s))],
                onPick: (v) => setState(() => _f = _f.copyWith(status: () => v)),
              ),
              const SizedBox(width: 6),
              _menuChip<String?>(
                icon: Icons.person_outline,
                label: _f.pm ?? 'PM',
                active: _f.pm != null,
                items: [(null, 'Tất cả PM'), for (final p in pms) (p, p)],
                onPick: (v) => setState(() => _f = _f.copyWith(pm: () => v)),
              ),
              const SizedBox(width: 6),
              _menuChip<ContractSort>(
                icon: Icons.sort,
                label: _f.sort.label,
                active: _f.sort != ContractSort.none,
                items: [
                  for (final s in ContractSort.values)
                    if (canAmounts || !s.amount) (s, s.label),
                ],
                onPick: (v) => setState(() => _f = _f.copyWith(sort: v)),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              Text('${rows.length}/${inRange.length} HĐ', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('Đang thực hiện: ${inRange.where((c) => c['status'] == 'Active').length}'),
              Text('Hoàn thành: ${inRange.where((c) => c['status'] == 'Completed').length}'),
              if (canAmounts) Text('Tổng giá trị: ${fmtCompact(total)}'),
            ],
          ),
        ),
      ],
    );

    return AdaptiveTable<Json>(
      rows: rows,
      header: header,
      columns: cols,
      title: (c) => '${c['contract_no'] ?? '—'}',
      subtitle: (c) {
        final n = _itemMatches?['${c['id']}'];
        return '${c['project_name'] ?? ''}${n == null ? '' : '\n🔎 $n dòng hàng khớp'}';
      },
      trailing: (c) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (c['is_joint_venture'] == true) const Padding(padding: EdgeInsets.only(right: 4), child: JointVentureTag()),
          StatusBadge(c['status']),
        ],
      ),
      onTap: (c) => context.push('/qlda/${c['id']}'),
      onRefresh: () => ref.refresh(contractsProvider.future),
      rowColor: (c) => c['is_joint_venture'] == true ? const Color(0xFFFFF7ED) : null,
      wrap: (c, child) => CopyMenu(
        title: 'HĐ ${c['contract_no']}',
        text: () =>
            '📄 HĐ ${c['contract_no']} — ${c['project_name'] ?? ''}'
            '\nCĐT: ${c['customer_name'] ?? '—'} · Ký: ${fmtDate(c['contract_date'])} · PM: ${c['pm_name'] ?? '—'}'
            '${canAmounts ? '\nGiá trị sau VAT: ${fmtMoney(c['amount_after_vat'], currency: '${c['currency_code'] ?? 'VND'}', withCode: true)}' : ''}',
        link: '/qlda/${c['id']}',
        child: child,
      ),
    );
  }

  Widget _menuChip<T>({
    required IconData icon,
    required String label,
    required bool active,
    required List<(T, String)> items,
    required ValueChanged<T> onPick,
  }) => PopupMenuButton<int>(
    tooltip: '',
    onSelected: (i) => onPick(items[i].$1),
    itemBuilder: (_) => [for (final (i, it) in items.indexed) PopupMenuItem(value: i, child: Text(it.$2))],
    child: Chip(avatar: Icon(icon, size: 18), label: Text(label), backgroundColor: active ? Theme.of(context).colorScheme.secondaryContainer : null),
  );

  Future<void> _pickColumns(bool canAmounts) async {
    final options = [
      for (final (k, l, gated) in contractListColumns)
        if (!gated || canAmounts) (k, l),
    ];
    await showModalBottomSheet<void>(
      useRootNavigator: true,
      context: context,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text('Ẩn/hiện cột', style: TextStyle(fontWeight: FontWeight.w600)),
            ),
            for (final (k, l) in options)
              CheckboxListTile(
                value: !_hidden.contains(k),
                title: Text(l),
                onChanged: (v) {
                  setState(() => _hidden = v == true ? (_hidden..remove(k)) : (_hidden..add(k)));
                  setSheet(() {});
                  ref.read(prefsProvider).setStringList(_colsKey, _hidden.toList());
                },
              ),
            TextButton(
              onPressed: () {
                setState(() => _hidden = {});
                setSheet(() {});
                ref.read(prefsProvider).remove(_colsKey);
              },
              child: const Text('Hiện tất cả'),
            ),
          ],
        ),
      ),
    );
  }
}
