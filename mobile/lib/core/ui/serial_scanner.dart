import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Quét mã vạch / QR serial bằng camera. Trả danh sách serial đã quét (không trùng, giữ thứ
/// tự). [multi] = quét liên tục nhiều serial (bàn giao, HĐ nhập), bấm "Xong" để trả về; ngược
/// lại trả ngay mã đầu tiên. Kiểm tra trùng/tồn tại vẫn do server (serialUtils.js).
Future<List<String>?> scanSerials(BuildContext context, {bool multi = true}) =>
    Navigator.of(context).push<List<String>>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => _ScannerPage(multi: multi)));

class _ScannerPage extends StatefulWidget {
  const _ScannerPage({required this.multi});
  final bool multi;

  @override
  State<_ScannerPage> createState() => _ScannerPageState();
}

class _ScannerPageState extends State<_ScannerPage> {
  final _ctl = MobileScannerController(detectionSpeed: DetectionSpeed.noDuplicates);
  final _codes = <String>[];

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture cap) {
    for (final b in cap.barcodes) {
      final v = b.rawValue?.trim();
      if (v == null || v.isEmpty || _codes.contains(v)) continue;
      HapticFeedback.selectionClick();
      if (!widget.multi) {
        Navigator.pop(context, [v]);
        return;
      }
      setState(() => _codes.insert(0, v));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.multi ? 'Quét serial (${_codes.length})' : 'Quét serial'),
        actions: [
          IconButton(icon: const Icon(Icons.flash_on), tooltip: 'Đèn', onPressed: _ctl.toggleTorch),
          if (widget.multi) TextButton(onPressed: () => Navigator.pop(context, _codes.reversed.toList()), child: const Text('Xong')),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            flex: 3,
            child: MobileScanner(
              controller: _ctl,
              onDetect: _onDetect,
              errorBuilder: (context, error) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text('Không mở được camera. Hãy cấp quyền Camera cho ứng dụng.\n(${error.errorCode.name})', textAlign: TextAlign.center),
                ),
              ),
            ),
          ),
          if (widget.multi)
            Expanded(
              flex: 2,
              child: _codes.isEmpty
                  ? const Center(child: Text('Đưa mã vạch / QR vào khung để quét'))
                  : ListView(
                      children: [
                        for (final c in _codes)
                          ListTile(
                            dense: true,
                            title: Text(c),
                            trailing: IconButton(icon: const Icon(Icons.close), onPressed: () => setState(() => _codes.remove(c))),
                          ),
                      ],
                    ),
            ),
        ],
      ),
    );
  }
}
