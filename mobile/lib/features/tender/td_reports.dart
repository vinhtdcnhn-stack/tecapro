import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/date_input.dart';
import '../home/widgets/stat_card.dart';
import 'td_data.dart';

int _pct(Object? n, Object? d) => toNum(d) > 0 ? (toNum(n) * 100 / toNum(d)).round() : 0;

/// Báo cáo đấu thầu (bản app của `TenderReports`, bỏ xuất Excel): 4 ô tổng + bảng theo lĩnh
/// vực / tháng / hiệu suất người làm thầu / đóng góp phòng ban, lọc theo khoảng ngày nộp.
class TenderReportsView extends ConsumerStatefulWidget {
  const TenderReportsView({super.key});

  @override
  ConsumerState<TenderReportsView> createState() => _TenderReportsViewState();
}

class _TenderReportsViewState extends ConsumerState<TenderReportsView> {
  String? _from, _to;

  @override
  Widget build(BuildContext context) {
    final key = (_from ?? '', _to ?? '');
    return RefreshIndicator(
      onRefresh: () async => ref.invalidate(tenderReportsProvider(key)),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 32),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 180,
                child: DateInput(label: 'Từ ngày nộp', value: _from, onChanged: (v) => setState(() => _from = v)),
              ),
              SizedBox(
                width: 180,
                child: DateInput(label: 'Đến', value: _to, onChanged: (v) => setState(() => _to = v)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AsyncView<Json>(
            value: ref.watch(tenderReportsProvider(key)),
            onRetry: () => ref.invalidate(tenderReportsProvider(key)),
            data: (d) => _body(context, d),
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, Json d) {
    final t = Map<String, dynamic>.from(d['totals'] as Map? ?? const {});
    List<Json> rows(String k) => [for (final e in (d[k] as List? ?? const [])) Map<String, dynamic>.from(e as Map)];
    String vnd(Object? v) => '${fmtMoney(v)} đ';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridView.count(
          crossAxisCount: MediaQuery.sizeOf(context).width >= 700 ? 4 : 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 2.2,
          children: [
            StatCard(label: 'Tổng số gói', value: '${t['total'] ?? 0}', color: const Color(0xFF2563EB)),
            StatCard(label: 'Trúng (${_pct(t['won'], t['total'])}%)', value: '${t['won'] ?? 0}', color: const Color(0xFF15803D)),
            StatCard(label: 'Trượt', value: '${t['lost'] ?? 0}', color: const Color(0xFFB91C1C)),
            StatCard(
              label: 'Hủy/Chưa có KQ',
              value: '${toNum(t['cancelled']).toInt() + toNum(t['pending']).toInt()}',
              color: const Color(0xFF64748B),
            ),
          ],
        ),
        _ReportTable(
          'Theo lĩnh vực',
          const ['Lĩnh vực', 'Số gói', 'Dự toán (quy đổi VNĐ)'],
          [
            for (final r in rows('byField')) ['${r['field']}', '${r['count']}', vnd(r['estimate'])],
          ],
        ),
        _ReportTable(
          'Theo tháng',
          const ['Tháng', 'Số gói', 'Trúng', 'Dự toán (quy đổi VNĐ)'],
          [
            for (final r in rows('byMonth')) ['${r['month'] ?? '—'}', '${r['count']}', '${r['won']}', vnd(r['estimate'])],
          ],
        ),
        _ReportTable(
          'Hiệu suất người làm thầu',
          const ['Người', 'Số gói', 'Trúng', 'Tỷ lệ', 'Vòng review'],
          [
            for (final r in rows('staff'))
              ['${r['full_name'] ?? ''}', '${r['total']}', '${r['won']}', '${_pct(r['won'], r['total'])}%', '${r['review_rounds']}'],
          ],
        ),
        _ReportTable(
          'Đóng góp phòng ban',
          const ['Phòng ban', 'Đầu việc', 'Hoàn thành', 'Đúng hạn'],
          [
            for (final r in rows('dept')) ['${r['department']}', '${r['items']}', '${r['done']}', '${r['on_time']}'],
          ],
        ),
      ],
    );
  }
}

class _ReportTable extends StatelessWidget {
  const _ReportTable(this.title, this.head, this.rows);
  final String title;
  final List<String> head;
  final List<List<String>> rows;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(top: 12),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 6),
          if (rows.isEmpty)
            const Text('Không có dữ liệu.')
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                headingRowHeight: 36,
                dataRowMinHeight: 32,
                dataRowMaxHeight: 44,
                columns: [for (final (i, h) in head.indexed) DataColumn(label: Text(h), numeric: i > 0)],
                rows: [
                  for (final r in rows) DataRow(cells: [for (final c in r) DataCell(Text(c))]),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
