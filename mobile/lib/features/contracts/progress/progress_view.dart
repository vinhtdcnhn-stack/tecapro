import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/adaptive_table.dart';
import '../../../core/ui/async_view.dart';
import 'progress_edit_sheet.dart';
import 'progress_logic.dart';

/// Danh sách loại biên bản (`GET /bb-types`): {id, code, name}.
final bbTypesProvider = FutureProvider.autoDispose<List<Json>>((ref) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>('/bb-types', conditional: true);
  return [for (final e in list) Map<String, dynamic>.from(e as Map)];
});

/// Các biên bản của một hợp đồng (đường dẫn GET làm khóa; server đã sort theo sort_order).
final progressRowsProvider = FutureProvider.autoDispose.family<List<Json>, String>((ref, listPath) async {
  ref.watch(userIdProvider);
  final list = await ref.watch(apiProvider).get<List<dynamic>>(listPath, conditional: true);
  return [
    for (final e in list) {...Map<String, dynamic>.from(e as Map), '_key': '${e['id']}'},
  ];
});

(Color, Color) progColor(ProgType t) => switch (t) {
  ProgType.overdue || ProgType.late => (const Color(0xFFFEE2E2), const Color(0xFFB91C1C)),
  ProgType.done || ProgType.ok => (const Color(0xFFDCFCE7), const Color(0xFF15803D)),
  ProgType.pending => (const Color(0xFFDBEAFE), const Color(0xFF1D4ED8)),
  ProgType.unknown => (const Color(0xFFF3F4F6), const Color(0xFF6B7280)),
};

class ProgBadge extends StatelessWidget {
  const ProgBadge(this.st, {super.key, this.prefix = ''});
  final ProgStatus st;
  final String prefix;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = progColor(st.type);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Text(
        '$prefix${st.label}',
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Tab "Tiến độ theo biên bản" — dùng chung HĐ bán ([listPath] `/contracts/:id/progress`,
/// [itemPath] `/progress/:id`) và HĐ nhập (`/contract-ins/:id/progress`, `/progress-in/:id`).
/// Tablet = bảng, điện thoại = thẻ; chạm → sheet sửa đúng một biên bản (mẫu thẻ + sheet).
class ProgressView extends ConsumerWidget {
  const ProgressView({
    super.key,
    required this.listPath,
    required this.itemPath,
    required this.contractDate,
    required this.canManage,
    this.onChanged,
  });

  final String listPath;
  final String Function(String id) itemPath;
  final String? contractDate;
  final bool canManage;

  /// Gọi sau mỗi lần lưu/xóa (vd làm mới mốc bảo hành của bảng giá).
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rowsV = ref.watch(progressRowsProvider(listPath));
    final types = ref.watch(bbTypesProvider).value ?? const <Json>[];
    void reload() => ref.invalidate(progressRowsProvider(listPath));

    return AsyncView<List<Json>>(
      value: rowsV,
      onRetry: reload,
      data: (rows) {
        final planned = computePlannedDates(rows, contractDate);
        final fc = computeForecasts(rows, contractDate, planned);
        final typeById = {for (final t in types) '${t['id']}': t};
        String label(Json r) {
          final t = typeById['${r['bb_type_id']}'];
          return t == null ? '(chưa chọn loại)' : '${t['code']} – ${t['name']}';
        }

        final done = rows.where((r) => '${r['actual_date'] ?? ''}'.isNotEmpty).length;
        final late = rows.where((r) => progStatus(fc[r['_key']], r['actual_date']).bad).length;

        Future<void> open([Json? row]) async {
          final ok = await showProgressEditSheet(
            context,
            row: row,
            rows: rows,
            types: types,
            contractDate: contractDate,
            listPath: listPath,
            itemPath: itemPath,
            canManage: canManage,
          );
          if (ok == true) {
            reload();
            onChanged?.call();
          }
        }

        Widget dateCell(Json r, String? v, ProgStatus st, {String? hint}) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(fmtDate(v)),
            if (v != null) ProgBadge(st),
            if (hint != null)
              Text(
                hint,
                style: const TextStyle(color: Color(0xFFD97706), fontSize: 11, fontWeight: FontWeight.w600),
              ),
          ],
        );

        return Stack(
          children: [
            AdaptiveTable<Json>(
              rows: rows,
              onRefresh: () async => reload(),
              onTap: (r) => open(r),
              titleLabel: 'Mốc',
              trailingLabel: 'Tình trạng',
              title: (r) => '${rows.indexOf(r) + 1}. ${label(r)}',
              trailing: (r) => ProgBadge(progStatus(fc[r['_key']], r['actual_date'])),
              header: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        Chip(label: Text('${rows.length} biên bản')),
                        Chip(label: Text('$done hoàn thành'), backgroundColor: const Color(0xFFDCFCE7)),
                        if (late > 0) Chip(label: Text('$late trễ hạn'), backgroundColor: const Color(0xFFFEE2E2)),
                      ],
                    ),
                    if (rows.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 24),
                        child: EmptyView(message: 'Chưa có biên bản nào. Nhấn "Thêm biên bản" để bắt đầu.'),
                      ),
                  ],
                ),
              ),
              columns: [
                TableCol('Ngày theo HĐ', (r) => dateCell(r, planned[r['_key']], progStatus(planned[r['_key']], r['actual_date'])), flex: 2),
                TableCol(
                  'Ngày dự kiến',
                  (r) => dateCell(
                    r,
                    fc[r['_key']],
                    progStatus(fc[r['_key']], r['actual_date']),
                    hint: '${r['actual_date'] ?? ''}'.isEmpty ? forecastHint(fc[r['_key']]) : null,
                  ),
                  flex: 2,
                ),
                TableCol('Ngày thực tế', (r) => Text(fmtDate(r['actual_date'])), flex: 2),
                TableCol('Nguyên nhân chậm trễ', (r) => Text('${r['reason'] ?? ''}'), flex: 3, inCard: false),
                TableCol('Ghi chú', (r) => Text('${r['penalty_note'] ?? ''}'), flex: 3, inCard: false),
              ],
            ),
            if (canManage)
              Positioned(
                right: 16,
                bottom: 16,
                child: FloatingActionButton.extended(
                  heroTag: 'prog-add',
                  onPressed: () => open(),
                  icon: const Icon(Icons.add),
                  label: const Text('Thêm biên bản'),
                ),
              ),
          ],
        );
      },
    );
  }
}
