import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import 'adm_data.dart';

/// State dùng chung cho danh sách tải dần theo trang `{ items, total }` (nhật ký Telegram,
/// góp ý): trang 1 thay thế, trang sau nối thêm; [footer] vẽ nút "Tải thêm" / "Đã hiển thị hết".
abstract class AdmPagedState<W extends ConsumerStatefulWidget> extends ConsumerState<W> {
  static const pageSize = 50;
  List<Json> items = [];
  int total = 0, page = 0;
  bool loading = false;
  Object? error;

  /// Đường dẫn + query cho trang [p].
  (String, Map<String, dynamic>) request(int p);

  Api get api => ref.read(apiProvider);

  @override
  void initState() {
    super.initState();
    load(1);
  }

  Future<void> load(int p) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final (path, q) = request(p);
      final res = Map<String, dynamic>.from(await api.get<Map>(path, query: {...q, 'page': p, 'pageSize': pageSize}));
      final got = [for (final e in res['items'] as List? ?? const []) Map<String, dynamic>.from(e as Map)];
      if (!mounted) return;
      setState(() {
        items = p == 1 ? got : [...items, ...got];
        total = int.tryParse('${res['total']}') ?? items.length;
        page = p;
      });
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Widget get footer => Padding(
    padding: const EdgeInsets.all(12),
    child: Center(
      child: items.length < total
          ? OutlinedButton(onPressed: loading ? null : () => load(page + 1), child: Text(loading ? 'Đang tải...' : 'Tải thêm'))
          : items.isEmpty
          ? const SizedBox.shrink()
          : const Text('Đã hiển thị hết.', style: TextStyle(color: Colors.grey)),
    ),
  );
}
