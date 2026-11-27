import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'td_data.dart';
import 'td_form.dart';

/// Danh sách gói thầu (bản app của `TenderList`): `all` = mọi gói (có nút thêm), `my` = gói
/// mình làm thầu. Lọc lĩnh vực / tình trạng / trạng thái / kết quả + tìm; chạm mở chi tiết.
class TenderList extends ConsumerStatefulWidget {
  const TenderList({super.key, required this.mode});
  final String mode;

  @override
  ConsumerState<TenderList> createState() => _TenderListState();
}

class _TenderListState extends ConsumerState<TenderList> {
  String _field = '', _status = '', _bid = '', _result = '', _q = '';

  List<Json> _apply(List<Json> rows) {
    final kw = foldVi(_q.trim());
    return rows.where((t) {
      if (_field.isNotEmpty && t['field'] != _field) return false;
      if (_status.isNotEmpty && t['workflow_status'] != _status) return false;
      if (_bid.isNotEmpty && '${t['bid_status'] ?? ''}' != _bid) return false;
      if (_result.isNotEmpty && '${t['result'] ?? ''}' != _result) return false;
      if (kw.isNotEmpty) {
        final hay = foldVi([t['package_name'], t['package_code'], t['investor'], t['bid_maker_name'], t['am_name']].map((v) => v ?? '').join(' '));
        if (!hay.contains(kw)) return false;
      }
      return true;
    }).toList();
  }

  Widget _drop(String label, String value, List<String> opts, ValueChanged<String> on) => SizedBox(
    width: 170,
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        const DropdownMenuItem(value: '', child: Text('Tất cả')),
        for (final o in opts)
          DropdownMenuItem(
            value: o,
            child: Text(o, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => on(v ?? '')),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final mode = widget.mode;
    final members = ref.watch(tenderMembersProvider).value ?? const [];
    final head = isTenderHead(ref.watch(authControllerProvider).user, members);
    return AsyncView<List<Json>>(
      value: ref.watch(tendersProvider(mode)),
      onRetry: () => ref.invalidate(tendersProvider(mode)),
      data: (rows) {
        final list = _apply(rows);
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: mode == 'all'
              ? FloatingActionButton.extended(
                  heroTag: 'td-add',
                  onPressed: () async {
                    final id = await openTenderForm(context, head: head, members: members);
                    if (id != null && context.mounted) context.push('$tdBase/goi/$id');
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm gói thầu'),
                )
              : null,
          body: AdaptiveTable<Json>(
            rows: list,
            titleLabel: 'Tên gói thầu',
            titleFlex: 4,
            trailingLabel: 'Tình trạng',
            onRefresh: () async => ref.invalidate(tendersProvider(mode)),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: 260,
                        child: TextField(
                          decoration: const InputDecoration(
                            labelText: 'Tìm tên gói / mã / chủ đầu tư / người làm',
                            isDense: true,
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (v) => setState(() => _q = v),
                        ),
                      ),
                      _drop('Lĩnh vực', _field, tdFields, (v) => _field = v),
                      _drop('Tình trạng', _status, tdWorkflow, (v) => _status = v),
                      _drop('Trạng thái', _bid, tdBidStatuses, (v) => _bid = v),
                      _drop('Kết quả', _result, tdResults, (v) => _result = v),
                    ],
                  ),
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: EmptyView(
                        message: rows.isEmpty
                            ? (mode == 'my' ? 'Bạn chưa phụ trách gói thầu nào.' : 'Chưa có gói thầu nào.')
                            : 'Không có gói khớp bộ lọc.',
                      ),
                    ),
                ],
              ),
            ),
            title: (t) => '${t['package_name'] ?? ''}${'${t['package_code'] ?? ''}'.isEmpty ? '' : ' (${t['package_code']})'}',
            subtitle: (t) =>
                [if ('${t['investor'] ?? ''}'.isNotEmpty) '${t['investor']}', if ('${t['field'] ?? ''}'.isNotEmpty) '${t['field']}'].join(' · '),
            trailing: (t) => CinPill('${t['workflow_status'] ?? ''}', tenderStatusColor('${t['workflow_status']}')),
            onTap: (t) => context.push('$tdBase/goi/${t['id']}'),
            wrap: (t, child) =>
                CopyMenu(title: '${t['package_name'] ?? ''}', text: () => tdCopyText(t), link: '$tdBase/goi/${t['id']}', child: child),
            columns: [
              TableCol('Dự toán', (t) => Text(tdAmount(t['estimate'], t['currency_code'])), flex: 2, cardIf: (t) => t['estimate'] != null),
              TableCol('Ngày nộp', (t) {
                final due = tdDueSoon(t);
                return Text(
                  '${fmtDate(t['submit_date'])}${due ? ' ⚠' : ''}',
                  style: due ? const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w600) : null,
                );
              }, cardIf: (t) => t['submit_date'] != null),
              TableCol('Người làm thầu', (t) => Text('${t['bid_maker_name'] ?? 'Chưa giao'}'), flex: 2),
              TableCol('AM', (t) => Text('${t['am_name'] ?? ''}'), cardIf: (t) => t['am_name'] != null),
              TableCol(
                'Trạng thái / KQ',
                (t) => Wrap(
                  spacing: 4,
                  runSpacing: 2,
                  children: [
                    if ('${t['bid_status'] ?? ''}'.isNotEmpty) CinPill('${t['bid_status']}', tdBidStatusColor('${t['bid_status']}')),
                    if (tdResultColor(t['result']) != null) CinPill('${t['result']}', tdResultColor(t['result'])!),
                  ],
                ),
                flex: 2,
                cardIf: (t) => '${t['bid_status'] ?? ''}'.isNotEmpty || t['result'] != null,
              ),
            ],
          ),
        );
      },
    );
  }
}
