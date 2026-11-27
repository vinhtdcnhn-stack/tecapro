import 'dart:async';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/format/formatters.dart';
import '../../core/ui/async_view.dart';
import 'adm_data.dart';

const admRestorePhrase = 'KHÔI PHỤC';

/// Dung lượng kiểu web `fmtSize`: ≥1 GB → "x.xx GB", còn lại "x.x MB".
String admFmtSize(Object? b) {
  final n = num.tryParse('${b ?? ''}');
  if (n == null) return '';
  final gb = n / (1024 * 1024 * 1024);
  return gb >= 1 ? '${gb.toStringAsFixed(2)} GB' : '${(n / (1024 * 1024)).toStringAsFixed(1)} MB';
}

/// Sao lưu / Khôi phục (bản app của `BackupPanel` + `UploadsBackupSection`).
/// CSDL: tạo .tgz → lưu vào máy (hộp thoại lưu tệp); khôi phục: chọn .tgz + gõ cụm xác nhận.
/// Uploads (hàng chục GB): gói/xoá/khôi phục trên máy chủ; tải bản .tar về thì làm trên máy tính.
class AdmBackupView extends ConsumerStatefulWidget {
  const AdmBackupView({super.key});
  @override
  ConsumerState<AdmBackupView> createState() => _State();
}

class _State extends ConsumerState<AdmBackupView> {
  bool _backupBusy = false, _restoreBusy = false;
  (String, Uint8List)? _file;
  final _confirm = TextEditingController(), _upConfirm = TextEditingController();
  (bool, String)? _msg, _upMsg; // (ok, text)

  Json _job = const {'state': 'idle'};
  List<Json> _items = [];
  String _dir = '';
  String? _restoreName;
  Timer? _poll;

  Api get _api => ref.read(apiProvider);

  @override
  void initState() {
    super.initState();
    _loadList();
    _loadStatus().then((j) {
      if (j?['state'] == 'running') _startPolling();
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _confirm.dispose();
    _upConfirm.dispose();
    super.dispose();
  }

  Future<void> _loadList() async {
    try {
      final d = Map<String, dynamic>.from(await _api.get<Map>('/admin/uploads-backups'));
      if (!mounted) return;
      setState(() {
        _items = [for (final e in d['items'] as List? ?? const []) Map<String, dynamic>.from(e as Map)];
        _dir = '${d['dir'] ?? ''}';
        if (!_items.any((e) => e['name'] == _restoreName)) _restoreName = null;
      });
    } catch (_) {}
  }

  Future<Json?> _loadStatus() async {
    try {
      final d = Map<String, dynamic>.from(await _api.get<Map>('/admin/uploads-backup/status'));
      if (mounted) setState(() => _job = d);
      return d;
    } catch (_) {
      return null;
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 3), (_) async {
      final d = await _loadStatus();
      if (d == null || d['state'] == 'running') return;
      _poll?.cancel();
      _loadList();
      if (!mounted) return;
      setState(() {
        if (d['state'] == 'done') _upMsg = (true, d['kind'] == 'restore' ? 'Khôi phục uploads thành công.' : 'Đã tạo xong bản sao uploads.');
        if (d['state'] == 'error') _upMsg = (false, 'Tác vụ lỗi: ${d['error'] ?? ''}');
      });
    });
  }

  String _err(Object e) => '$e'.replaceFirst('Exception: ', '');

  Future<void> _backup() async {
    setState(() {
      _backupBusy = true;
      _msg = null;
    });
    try {
      final res = await ref.read(dioProvider).get<List<int>>('/admin/backup', options: Options(responseType: ResponseType.bytes));
      final cd = res.headers.value('content-disposition') ?? '';
      final m = RegExp(r'filename="?([^";]+)"?').firstMatch(cd);
      final name = m?.group(1) ?? 'tecapro-backup-${DateTime.now().millisecondsSinceEpoch}.tgz';
      final saved = await FilePicker.saveFile(fileName: name, bytes: Uint8List.fromList(res.data ?? const []), mimeType: 'application/gzip');
      if (mounted) setState(() => _msg = saved == null ? (false, 'Đã hủy lưu tệp backup.') : (true, 'Đã tạo và lưu bản backup: $name'));
    } catch (e) {
      if (mounted) setState(() => _msg = (false, 'Không tạo được bản backup: ${_err(e)}'));
    } finally {
      if (mounted) setState(() => _backupBusy = false);
    }
  }

  Future<void> _pick() async {
    final f = await FilePicker.pickFile();
    if (f == null) return;
    final b = await f.readAsBytes();
    if (mounted) setState(() => _file = (f.name, b));
  }

  Future<void> _restore() async {
    final f = _file;
    if (f == null || _confirm.text.trim() != admRestorePhrase) return;
    final ok = await confirm(
      context,
      'CẢNH BÁO: Khôi phục sẽ GHI ĐÈ TOÀN BỘ dữ liệu hiện tại bằng dữ liệu trong tệp backup. Hành động này không thể hoàn tác. Bạn chắc chắn?',
      ok: 'Khôi phục',
      danger: true,
    );
    if (!ok) return;
    setState(() {
      _restoreBusy = true;
      _msg = null;
    });
    try {
      await _api.upload<dynamic>(
        '/admin/restore',
        files: {
          'backup': [f],
        },
        fields: {'confirm': _confirm.text.trim()},
      );
      _confirm.clear();
      if (mounted) {
        setState(() {
          _file = null;
          _msg = (true, 'Khôi phục thành công! Nên kéo xuống làm mới các màn hình để dữ liệu hiển thị đúng.');
        });
      }
    } catch (e) {
      if (mounted) setState(() => _msg = (false, 'Không khôi phục được: ${_err(e)}'));
    } finally {
      if (mounted) setState(() => _restoreBusy = false);
    }
  }

  Future<void> _build() async {
    setState(() => _upMsg = null);
    try {
      await _api.post<dynamic>('/admin/uploads-backup');
      setState(() {
        _job = {'state': 'running', 'kind': 'build'};
        _upMsg = (true, 'Đang gói uploads trên máy chủ... (có thể mất vài phút với dữ liệu lớn)');
      });
      _startPolling();
    } catch (e) {
      setState(() => _upMsg = (false, _err(e)));
    }
  }

  Future<void> _deleteTar(String name) async {
    if (!await confirm(context, 'Xoá bản sao "$name" khỏi đĩa máy chủ?', ok: 'Xoá', danger: true)) return;
    try {
      await _api.delete<dynamic>('/admin/uploads-backups?file=${Uri.encodeQueryComponent(name)}');
      _loadList();
    } catch (e) {
      if (mounted) setState(() => _upMsg = (false, _err(e)));
    }
  }

  Future<void> _restoreUploads() async {
    final name = _restoreName;
    if (name == null || _upConfirm.text.trim() != admRestorePhrase) return;
    if (!await confirm(context, 'CẢNH BÁO: Khôi phục sẽ GHI ĐÈ toàn bộ thư mục uploads hiện tại. Tiếp tục?', ok: 'Khôi phục', danger: true)) return;
    try {
      await _api.post<dynamic>('/admin/uploads-restore', data: {'file': name, 'confirm': _upConfirm.text.trim()});
      _upConfirm.clear();
      setState(() {
        _job = {'state': 'running', 'kind': 'restore'};
        _upMsg = (true, 'Đang khôi phục uploads...');
      });
      _startPolling();
    } catch (e) {
      setState(() => _upMsg = (false, _err(e)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final running = _job['state'] == 'running';
    final restoreReady = _file != null && _confirm.text.trim() == admRestorePhrase && !_restoreBusy;
    final upReady = !running && _restoreName != null && _upConfirm.text.trim() == admRestorePhrase;
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 32),
      children: [
        _Section(
          color: const Color(0xFF166534),
          icon: Icons.storage,
          title: 'Cơ sở dữ liệu',
          children: [
            const Text(
              'Tạo một tệp .tgz chứa toàn bộ cơ sở dữ liệu (không kèm tệp đính kèm — uploads sao lưu riêng bên dưới) rồi lưu vào máy. '
              'Tệp này chứa dữ liệu nhạy cảm — hãy cất giữ ở nơi an toàn.',
            ),
            if (_msg != null) _Msg(_msg!),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                onPressed: _backupBusy ? null : _backup,
                icon: const Icon(Icons.download),
                label: Text(_backupBusy ? 'Đang tạo bản backup...' : 'Tạo & lưu bản backup CSDL'),
              ),
            ),
          ],
        ),
        _Section(
          color: const Color(0xFF1E40AF),
          icon: Icons.folder_zip_outlined,
          title: 'Tệp đính kèm (uploads)',
          children: [
            const Text(
              'Thư mục uploads có thể rất lớn (hàng chục GB). Máy chủ gói thành một tệp .tar trên đĩa. '
              'Việc tải tệp .tar về để cất giữ nên làm trên máy tính (web) vì dung lượng lớn.',
            ),
            if (_upMsg != null) _Msg(_upMsg!),
            Wrap(
              spacing: 12,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.tonalIcon(
                  onPressed: running ? null : _build,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: Text(running && _job['kind'] == 'build' ? 'Đang gói uploads...' : 'Tạo bản sao uploads'),
                ),
                if (running)
                  Text(
                    'Đang chạy (${_job['kind'] == 'restore' ? 'khôi phục' : 'gói'})... cập nhật mỗi 3 giây.',
                    style: const TextStyle(color: Color(0xFF1E40AF)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Bản sao trên máy chủ', style: Theme.of(context).textTheme.titleSmall),
            if (_dir.isNotEmpty) Text('Thư mục: $_dir', style: const TextStyle(color: Colors.grey, fontSize: 12)),
            if (_items.isEmpty) const Text('Chưa có bản sao nào.', style: TextStyle(color: Colors.grey)),
            for (final it in _items)
              ListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                leading: const Icon(Icons.archive_outlined),
                title: Text('${it['name']}'),
                subtitle: Text(
                  '${admFmtSize(it['size'])} · ${fmtDateTime(it['mtime'] == null ? null : DateTime.fromMillisecondsSinceEpoch((it['mtime'] as num).toInt()).toIso8601String())}',
                ),
                trailing: IconButton(
                  tooltip: 'Xoá',
                  onPressed: running ? null : () => _deleteTar('${it['name']}'),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ),
            const Divider(height: 24),
            const Text(
              'Khôi phục uploads',
              style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w600),
            ),
            const Text(
              '⚠️ Ghi đè toàn bộ thư mục uploads hiện tại. Để khôi phục từ bản đã cất ở máy tính, chép tệp .tar vào thư mục bản sao trên máy chủ (qua scp) rồi chọn ở đây.',
              style: TextStyle(color: Color(0xFFB91C1C)),
            ),
            DropdownButtonFormField<String>(
              initialValue: _restoreName,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Tệp .tar trên máy chủ'),
              items: [
                for (final it in _items)
                  DropdownMenuItem(
                    value: '${it['name']}',
                    child: Text('${it['name']} (${admFmtSize(it['size'])})', overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: running ? null : (v) => setState(() => _restoreName = v),
            ),
            _PhraseField(controller: _upConfirm, enabled: !running, onChanged: () => setState(() {})),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                onPressed: upReady ? _restoreUploads : null,
                icon: const Icon(Icons.restore),
                label: const Text('Khôi phục uploads'),
              ),
            ),
          ],
        ),
        _Section(
          color: const Color(0xFFB91C1C),
          icon: Icons.settings_backup_restore,
          title: 'Khôi phục cơ sở dữ liệu',
          children: [
            const Text(
              '⚠️ Thao tác này sẽ GHI ĐÈ TOÀN BỘ cơ sở dữ liệu hiện tại bằng dữ liệu trong tệp backup CSDL (.tgz) và KHÔNG THỂ hoàn tác. '
              'Tệp đính kèm (uploads) khôi phục riêng ở phần trên.',
              style: TextStyle(color: Color(0xFFB91C1C), fontWeight: FontWeight.w600),
            ),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _restoreBusy ? null : _pick,
                  icon: const Icon(Icons.attach_file),
                  label: const Text('Chọn tệp backup'),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(_file?.$1 ?? 'Chưa chọn tệp', overflow: TextOverflow.ellipsis)),
              ],
            ),
            _PhraseField(controller: _confirm, enabled: !_restoreBusy, onChanged: () => setState(() {})),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
                onPressed: restoreReady ? _restore : null,
                icon: const Icon(Icons.restore),
                label: Text(_restoreBusy ? 'Đang khôi phục...' : 'Khôi phục CSDL'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.color, required this.icon, required this.title, required this.children});
  final Color color;
  final IconData icon;
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 14),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: color.withValues(alpha: .35)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ],
          ),
          ...children,
        ],
      ),
    ),
  );
}

class _Msg extends StatelessWidget {
  const _Msg(this.msg);
  final (bool, String) msg;
  @override
  Widget build(BuildContext context) {
    final (ok, text) = msg;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: ok ? const Color(0xFFDCFCE7) : const Color(0xFFFEE2E2), borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: TextStyle(color: ok ? const Color(0xFF15803D) : const Color(0xFFB91C1C))),
    );
  }
}

class _PhraseField extends StatelessWidget {
  const _PhraseField({required this.controller, required this.enabled, required this.onChanged});
  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onChanged;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    enabled: enabled,
    onChanged: (_) => onChanged(),
    decoration: const InputDecoration(labelText: 'Gõ $admRestorePhrase để xác nhận', hintText: admRestorePhrase),
  );
}
