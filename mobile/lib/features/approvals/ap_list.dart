import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'ap_data.dart';
import 'ap_detail.dart';
import 'ap_form.dart';

/// Danh sách đơn của 1 mục (Đơn của tôi / Chờ tôi duyệt / Sắp đến lượt / Theo dõi / Tất cả).
/// Chạm mở chi tiết; "Đơn của tôi" có nút tạo đơn; "Tất cả" có thêm lọc trạng thái/phòng/tìm.
class ApRequestList extends ConsumerStatefulWidget {
  const ApRequestList({super.key, required this.section});
  final String section;

  @override
  ConsumerState<ApRequestList> createState() => _ApRequestListState();
}

class _ApRequestListState extends ConsumerState<ApRequestList> {
  String _form = '', _status = '', _dept = '', _vis = '', _q = '';

  static const _empty = {
    'my': 'Bạn chưa có đơn nào.',
    'inbox': 'Không có đơn nào đang chờ bạn duyệt.',
    'upcoming': 'Không có đơn nào sắp đến lượt bạn duyệt.',
    'following': 'Bạn không theo dõi đơn nào.',
    'all': 'Chưa có đề xuất nào.',
  };

  @override
  void didUpdateWidget(covariant ApRequestList old) {
    super.didUpdateWidget(old);
    if (old.section != widget.section) _form = _status = _dept = _vis = _q = '';
  }

  List<Json> _apply(List<Json> rows) {
    final kw = foldVi(_q.trim());
    return rows.where((r) {
      if (_form.isNotEmpty && '${r['form_id']}' != _form) return false;
      if (_status.isNotEmpty && r['status'] != _status) return false;
      if (_dept.isNotEmpty && r['requester_dept'] != _dept) return false;
      if (_vis == 'active' && r['deleted_at'] != null) return false;
      if (_vis == 'deleted' && r['deleted_at'] == null) return false;
      if (kw.isNotEmpty && !foldVi('${r['title'] ?? ''} ${r['requester_name'] ?? ''}').contains(kw)) return false;
      return true;
    }).toList();
  }

  Widget _drop(String label, String value, List<(String, String)> opts, ValueChanged<String> onChanged) => SizedBox(
    width: 200,
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        const DropdownMenuItem(value: '', child: Text('Tất cả')),
        for (final (v, l) in opts)
          DropdownMenuItem(
            value: v,
            child: Text(l, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => onChanged(v ?? '')),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final sec = widget.section;
    final isAll = sec == 'all';
    final dateField = sec == 'following' || sec == 'my' || isAll ? 'created_at' : 'submitted_at';
    return AsyncView<List<Json>>(
      value: ref.watch(apRequestsProvider(sec)),
      onRetry: () => ref.invalidate(apRequestsProvider(sec)),
      data: (rows) {
        final types = apFormTypes(rows);
        final depts = {for (final r in rows) '${r['requester_dept'] ?? ''}'}.where((d) => d.isNotEmpty).toList()
          ..sort((a, b) => foldVi(a).compareTo(foldVi(b)));
        final list = _apply(rows);
        final filters = <Widget>[
          if (types.length > 1 || isAll) _drop('Loại đơn', _form, types, (v) => _form = v),
          if (isAll) ...[
            _drop('Trạng thái', _status, [
              for (final e in apStatusLabels.entries)
                if (e.key != 'draft') (e.key, e.value),
            ], (v) => _status = v),
            if (depts.isNotEmpty) _drop('Phòng ban', _dept, [for (final d in depts) (d, d)], (v) => _dept = v),
            _drop('Tình trạng', _vis, const [('active', 'Còn hiệu lực'), ('deleted', 'Đã xóa')], (v) => _vis = v),
            SizedBox(
              width: 240,
              child: TextField(
                decoration: const InputDecoration(labelText: 'Tìm tiêu đề / người gửi', isDense: true, prefixIcon: Icon(Icons.search)),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
          ],
        ];
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: sec == 'my'
              ? FloatingActionButton.extended(
                  heroTag: 'ap-add',
                  onPressed: () async {
                    final id = await openApprovalForm(context);
                    if (id != null && context.mounted) openApprovalRequest(context, id);
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Tạo đơn'),
                )
              : null,
          body: AdaptiveTable<Json>(
            rows: list,
            titleLabel: 'Tiêu đề',
            titleFlex: 4,
            trailingLabel: 'Trạng thái',
            onRefresh: () async => ref.invalidate(apRequestsProvider(sec)),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (filters.isNotEmpty) Wrap(spacing: 8, runSpacing: 8, children: filters),
                  if (list.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 24),
                      child: EmptyView(message: rows.isEmpty ? _empty[sec] ?? 'Không có đơn nào.' : 'Không có đơn nào khớp bộ lọc.'),
                    ),
                ],
              ),
            ),
            title: (r) => '${r['deleted_at'] != null ? '🗑 ' : ''}${r['title'] ?? ''}',
            subtitle: (r) => sec == 'my' ? apFormLabel(r) : '${apFormLabel(r)} · ${r['requester_name'] ?? ''}',
            trailing: (r) => sec == 'inbox'
                ? CinPill('${r['current_step_name'] ?? ''}', apStatusColor('pending'))
                : CinPill(apStatusLabels[r['status']] ?? '${r['status']}', apStatusColor(r['status'])),
            onTap: (r) => openApprovalRequest(context, r['id']),
            wrap: (r, child) => CopyMenu(title: '${r['title'] ?? ''}', text: () => apCopyText(r), link: '$apBase/$sec?req=${r['id']}', child: child),
            columns: [
              if (isAll)
                TableCol('Phòng ban', (r) => Text('${r['requester_dept'] ?? ''}'), flex: 2, cardIf: (r) => '${r['requester_dept'] ?? ''}'.isNotEmpty),
              if (sec != 'inbox')
                TableCol(
                  'Bước hiện tại',
                  (r) => Text(r['status'] == 'pending' ? '${r['current_step_name'] ?? ''}' : ''),
                  flex: 2,
                  cardIf: (r) => r['status'] == 'pending' && '${r['current_step_name'] ?? ''}'.isNotEmpty,
                ),
              TableCol(dateField == 'created_at' ? 'Ngày tạo' : 'Ngày gửi', (r) => Text(fmtDate(r[dateField]))),
            ],
          ),
        );
      },
    );
  }
}
