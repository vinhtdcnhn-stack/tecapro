import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config/server_config.dart';
import '../settings/cert_section.dart';

/// Lần đầu mở app: nhập địa chỉ máy chủ của doanh nghiệp, app thử gọi `/api/health`
/// trước khi lưu. Máy chủ bật mTLS thì phải nạp chứng chỉ trước (mục bên dưới).
class ServerSetupPage extends ConsumerStatefulWidget {
  const ServerSetupPage({super.key});

  @override
  ConsumerState<ServerSetupPage> createState() => _ServerSetupPageState();
}

class _ServerSetupPageState extends ConsumerState<ServerSetupPage> {
  final _ctrl = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final url = normalizeServerUrl(_ctrl.text);
    if (url.isEmpty) {
      setState(() => _error = 'Vui lòng nhập địa chỉ máy chủ.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final res = await Dio(BaseOptions(connectTimeout: const Duration(seconds: 10))).get<Map<String, dynamic>>('$url/api/health');
      if (res.data?['ok'] != true) throw Exception('bad health');
      await ref.read(serverConfigProvider.notifier).set(url);
    } on DioException catch (e) {
      final tls = '${e.error}'.contains('Handshake') || '${e.error}'.contains('CERTIFICATE');
      setState(
        () => _error = tls
            ? 'Máy chủ yêu cầu chứng chỉ máy khách. Hãy nạp chứng chỉ (.p12) ở mục bên dưới rồi thử lại.'
            : 'Không kết nối được "$url". Kiểm tra địa chỉ và mạng.',
      );
    } catch (_) {
      setState(() => _error = '"$url" không phải máy chủ phần mềm QLDA.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Chọn máy chủ')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text('Nhập địa chỉ phần mềm của công ty bạn (giống địa chỉ bạn vẫn mở trên trình duyệt).'),
                const SizedBox(height: 16),
                TextField(
                  controller: _ctrl,
                  keyboardType: TextInputType.url,
                  autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Địa chỉ máy chủ', hintText: 'vd: cnhn.tecapro.com.vn'),
                  onSubmitted: (_) => _connect(),
                ),
                if (_error != null) ...[const SizedBox(height: 12), Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _connect,
                  child: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Kết nối'),
                ),
                const SizedBox(height: 32),
                const CertSection(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
