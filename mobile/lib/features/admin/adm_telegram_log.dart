import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format/formatters.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'adm_data.dart';
import 'adm_paged.dart';

/// Nội dung tin lưu dạng HTML (parse_mode=HTML) → bỏ thẻ + giải mã thực thể cơ bản.
String admPlainText(Object? s) =>
    '${s ?? ''}'.replaceAll(RegExp(r'<[^>]*>'), '').replaceAll('&lt;', '<').replaceAll('&gt;', '>').replaceAll('&amp;', '&');

/// Nhật ký gửi Telegram (bản app của `TelegramLogPanel`): tải dần 50 bản ghi/trang, tự xóa sau 3 ngày.
class AdmTelegramLogView extends ConsumerStatefulWidget {
  const AdmTelegramLogView({super.key});
  @override
  ConsumerState<AdmTelegramLogView> createState() => _State();
}

class _State extends AdmPagedState<AdmTelegramLogView> {
  @override
  (String, Map<String, dynamic>) request(int p) => ('/telegram-logs', const {});

  @override
  Widget build(BuildContext context) {
    if (error != null && items.isEmpty) return ErrorView(error: error!, onRetry: () => load(1));
    bool ok(Json it) => it['ok'] == true;
    return AdaptiveTable<Json>(
      rows: items,
      titleLabel: 'Người dùng',
      title: (it) => '${it['user_name'] ?? it['user_email'] ?? '-'}',
      subtitle: (it) => fmtDateTime(it['created_at']),
      trailingLabel: 'Trạng thái',
      trailing: (it) => ok(it)
          ? const CinPill('Thành công', (Color(0xFFDCFCE7), Color(0xFF15803D)))
          : const CinPill('Thất bại', (Color(0xFFFEE2E2), Color(0xFFB91C1C))),
      columns: [
        TableCol('Chat ID', (it) => Text('${it['chat_id'] ?? '-'}')),
        TableCol('Nội dung', (it) => Text(admPlainText(it['message'])), flex: 4),
        TableCol(
          'Lỗi',
          (it) => Text('${it['error'] ?? ''}', style: const TextStyle(color: Color(0xFFB91C1C))),
          flex: 2,
          cardIf: (it) => '${it['error'] ?? ''}'.isNotEmpty,
        ),
      ],
      onRefresh: () => load(1),
      header: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('$total bản ghi · tự xóa sau 3 ngày', style: const TextStyle(color: Colors.grey)),
            if (loading && items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            if (!loading && items.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: EmptyView(message: 'Chưa có nhật ký nào.'),
              ),
          ],
        ),
      ),
      footer: footer,
      wrap: (it, child) => CopyMenu(
        title: 'Nhật ký Telegram',
        text: () => [
          'Thời gian: ${fmtDateTime(it['created_at'])}',
          'Người dùng: ${it['user_name'] ?? it['user_email'] ?? '-'}',
          'Chat ID: ${it['chat_id'] ?? '-'}',
          'Trạng thái: ${ok(it) ? 'Thành công' : 'Thất bại'}',
          'Nội dung: ${admPlainText(it['message'])}',
          if ('${it['error'] ?? ''}'.isNotEmpty) 'Lỗi: ${it['error']}',
        ].join('\n'),
        child: child,
      ),
    );
  }
}
