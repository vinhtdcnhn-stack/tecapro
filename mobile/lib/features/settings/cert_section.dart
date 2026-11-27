import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/brand/brand.dart';
import '../../core/security/mtls.dart';
import '../../core/version/version_gate.dart';

final mtlsStoreProvider = Provider<MtlsStore>((ref) => MtlsStore(ref.watch(secureStorageProvider)));

final _certNameProvider = FutureProvider<String?>((ref) => ref.watch(mtlsStoreProvider).currentName());

/// Nạp / gỡ chứng chỉ máy khách (.p12) cho máy chủ bật mTLS.
class CertSection extends ConsumerWidget {
  const CertSection({super.key});

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty) return;
    final file = picked.first;
    final bytes = await file.readAsBytes();
    if (!context.mounted) return;
    final password = await _askPassword(context, file.name);
    if (password == null) return;
    try {
      await ref.read(mtlsStoreProvider).save(bytes, password, file.name);
      ref.invalidate(_certNameProvider);
      ref.invalidate(dioProvider); // dựng lại HttpClient với chứng chỉ mới
      ref.invalidate(brandProvider); // nạp lại logo/màu + kiểm tra phiên bản qua kết nối mới
      ref.invalidate(needsUpdateProvider);
      if (context.mounted) _snack(context, 'Đã nạp chứng chỉ ${file.name}.');
    } on TlsException catch (_) {
      if (context.mounted) _snack(context, 'Sai mật khẩu hoặc file không phải chứng chỉ .p12.');
    } catch (e) {
      if (context.mounted) _snack(context, 'Không nạp được chứng chỉ: $e');
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    await ref.read(mtlsStoreProvider).remove();
    ref.invalidate(_certNameProvider);
    ref.invalidate(dioProvider);
    ref.invalidate(brandProvider); // nạp lại logo/màu + kiểm tra phiên bản qua kết nối mới
    ref.invalidate(needsUpdateProvider);
    if (context.mounted) _snack(context, 'Đã gỡ chứng chỉ.');
  }

  Future<String?> _askPassword(BuildContext context, String name) {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Mật khẩu chứng chỉ'),
        content: TextField(
          controller: ctrl,
          obscureText: true,
          autofocus: true,
          decoration: InputDecoration(labelText: 'Mật khẩu của $name'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: const Text('Nạp')),
        ],
      ),
    );
  }

  void _snack(BuildContext context, String msg) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = ref.watch(_certNameProvider).value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Chứng chỉ máy khách', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              name == null
                  ? 'Chưa nạp. Máy chủ công ty yêu cầu chứng chỉ (file .p12 do quản trị cấp) — nạp trước rồi mới đăng nhập được.'
                  : 'Đang dùng: $name',
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _import(context, ref),
                  icon: const Icon(Icons.upload_file),
                  label: Text(name == null ? 'Nạp chứng chỉ' : 'Đổi chứng chỉ'),
                ),
                if (name != null) TextButton(onPressed: () => _remove(context, ref), child: const Text('Gỡ')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
