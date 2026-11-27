import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api/api_client.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'adm_data.dart';

/// Gọi API ghi + báo lỗi; true khi thành công.
Future<bool> admRun(BuildContext context, Future<void> Function() f, {String? ok}) async {
  try {
    await f();
    if (context.mounted && ok != null) showOk(context, ok);
    return true;
  } catch (e) {
    if (context.mounted) showApiError(context, e);
    return false;
  }
}

/// Danh mục Mã + Tên (phòng ban / vị trí / loại biên bản): bảng ↔ thẻ, chạm sửa (khi có quyền).
class AdmCatalogView extends ConsumerWidget {
  const AdmCatalogView({super.key, required this.catalog, required this.canManage});
  final AdmCatalog catalog;
  final bool canManage;

  Future<void> _open(BuildContext context, WidgetRef ref, [Json? item]) async {
    final p = admCatalogProvider(catalog);
    final r = await showRecordSheet<String>(
      context,
      title: '${item == null ? 'Thêm' : 'Sửa'} ${catalog.title}',
      builder: (_) => _CodeNameForm(catalog: catalog, item: item),
    );
    if (r != null) ref.invalidate(p);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = admCatalogProvider(catalog);
    return AsyncView<List<Json>>(
      value: ref.watch(p),
      onRetry: () => ref.invalidate(p),
      data: (rows) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: canManage
            ? FloatingActionButton.extended(
                heroTag: 'adm-${catalog.path}',
                onPressed: () => _open(context, ref),
                icon: const Icon(Icons.add),
                label: Text(catalog.addLabel),
              )
            : null,
        body: AdaptiveTable<Json>(
          rows: rows,
          titleLabel: catalog.nameLabel,
          title: (r) => '${r['name'] ?? ''}',
          columns: [TableCol(catalog.codeLabel, (r) => Text('${r['code'] ?? ''}'))],
          onRefresh: () async => ref.invalidate(p),
          header: rows.isEmpty
              ? const Padding(
                  padding: EdgeInsets.all(24),
                  child: EmptyView(message: 'Chưa có dữ liệu.'),
                )
              : null,
          onTap: canManage ? (r) => _open(context, ref, r) : null,
          wrap: (r, child) =>
              CopyMenu(title: '${r['name'] ?? ''}', text: () => '${catalog.codeLabel}: ${r['code'] ?? ''} — ${r['name'] ?? ''}', child: child),
        ),
      ),
    );
  }
}

class _CodeNameForm extends ConsumerStatefulWidget {
  const _CodeNameForm({required this.catalog, this.item});
  final AdmCatalog catalog;
  final Json? item;
  @override
  ConsumerState<_CodeNameForm> createState() => _CodeNameFormState();
}

class _CodeNameFormState extends ConsumerState<_CodeNameForm> {
  late final _code = TextEditingController(text: '${widget.item?['code'] ?? ''}');
  late final _name = TextEditingController(text: '${widget.item?['name'] ?? ''}');
  String? _err;
  bool _saving = false;

  @override
  void dispose() {
    _code.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final c = widget.catalog;
    if (_code.text.trim().isEmpty || _name.text.trim().isEmpty) {
      return setState(() => _err = 'Vui lòng nhập ${c.codeLabel.toLowerCase()} và ${c.nameLabel.toLowerCase()}!');
    }
    setState(() => _saving = true);
    final body = {'code': _code.text.trim(), 'name': _name.text.trim()};
    final api = ref.read(apiProvider);
    final id = widget.item?['id'];
    final ok = await admRun(
      context,
      () => id == null ? api.post<dynamic>(c.path, data: body) : api.put<dynamic>('${c.path}/$id', data: body),
      ok: id == null ? 'Đã thêm.' : 'Đã cập nhật.',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, 'ok');
  }

  Future<void> _delete() async {
    final c = widget.catalog;
    if (!await confirm(context, 'Xóa ${c.title} "${widget.item?['name']}"?', ok: 'Xóa', danger: true) || !mounted) return;
    final ok = await admRun(context, () => ref.read(apiProvider).delete<dynamic>('${c.path}/${widget.item!['id']}'), ok: 'Đã xóa.');
    if (ok && mounted) Navigator.pop(context, 'ok');
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_err != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ),
      TextField(
        controller: _code,
        decoration: InputDecoration(labelText: '${widget.catalog.codeLabel} *'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _name,
        decoration: InputDecoration(labelText: '${widget.catalog.nameLabel} *'),
      ),
      const SizedBox(height: 16),
      Row(
        children: [
          if (widget.item != null && widget.catalog.canDelete)
            TextButton.icon(onPressed: _saving ? null : _delete, icon: const Icon(Icons.delete_outline), label: const Text('Xóa')),
          const Spacer(),
          FilledButton(onPressed: _saving ? null : _save, child: Text(widget.item == null ? 'Lưu' : 'Cập nhật')),
        ],
      ),
    ],
  );
}

/// Khách hàng / Nhà cung cấp: tìm (tên, mã, MST, địa chỉ), chạm sửa khi có quyền.
class AdmPartnerView extends ConsumerStatefulWidget {
  const AdmPartnerView({super.key, required this.partner, required this.canManage});
  final AdmPartner partner;
  final bool canManage;
  @override
  ConsumerState<AdmPartnerView> createState() => _AdmPartnerViewState();
}

class _AdmPartnerViewState extends ConsumerState<AdmPartnerView> {
  String _q = '';

  Future<void> _open([Json? item]) async {
    final p = widget.partner;
    final r = await showRecordSheet<String>(
      context,
      title: '${item == null ? 'Thêm' : 'Sửa'} ${p.noun}',
      builder: (_) => _PartnerForm(partner: p, item: item),
    );
    if (r != null) ref.invalidate(admPartnerProvider(p));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.partner;
    final prov = admPartnerProvider(p);
    return AsyncView<List<Json>>(
      value: ref.watch(prov),
      onRetry: () => ref.invalidate(prov),
      data: (all) {
        final rows = admFilterPartners(all, _q);
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: widget.canManage
              ? FloatingActionButton.extended(heroTag: 'adm-${p.path}', onPressed: _open, icon: const Icon(Icons.add), label: Text('Thêm ${p.noun}'))
              : null,
          body: AdaptiveTable<Json>(
            rows: rows,
            titleLabel: 'Tên ${p.noun}',
            titleFlex: 3,
            title: (r) => '${r['name'] ?? ''}',
            subtitle: (r) => r['code'] as String?,
            trailingLabel: 'Trạng thái',
            trailing: (r) => r['is_active'] == false
                ? const CinPill('Ngừng hoạt động', (Color(0xFFF3F4F6), Color(0xFF6B7280)))
                : const CinPill('Hoạt động', (Color(0xFFDCFCE7), Color(0xFF15803D))),
            columns: [
              TableCol('Mã số thuế', (r) => Text('${r['tax_code'] ?? ''}'), cardIf: (r) => '${r['tax_code'] ?? ''}'.isNotEmpty),
              TableCol('Địa chỉ', (r) => Text('${r['address'] ?? ''}'), flex: 3, cardIf: (r) => '${r['address'] ?? ''}'.isNotEmpty),
            ],
            onRefresh: () async => ref.invalidate(prov),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 320,
                      child: TextField(
                        decoration: const InputDecoration(labelText: 'Tìm (Tên, Mã, MST, Địa chỉ...)', isDense: true, prefixIcon: Icon(Icons.search)),
                        onChanged: (v) => setState(() => _q = v),
                      ),
                    ),
                  ),
                  if (rows.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: EmptyView(message: 'Không tìm thấy kết quả nào phù hợp.'),
                    ),
                ],
              ),
            ),
            onTap: widget.canManage ? _open : null,
            wrap: (r, child) => CopyMenu(
              title: '${r['name'] ?? ''}',
              text: () => [
                '${p.codeLabel}: ${r['code'] ?? ''}',
                'Tên: ${r['name'] ?? ''}',
                if ('${r['tax_code'] ?? ''}'.isNotEmpty) 'MST: ${r['tax_code']}',
                if ('${r['address'] ?? ''}'.isNotEmpty) 'Địa chỉ: ${r['address']}',
              ].join('\n'),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

class _PartnerForm extends ConsumerStatefulWidget {
  const _PartnerForm({required this.partner, this.item});
  final AdmPartner partner;
  final Json? item;
  @override
  ConsumerState<_PartnerForm> createState() => _PartnerFormState();
}

class _PartnerFormState extends ConsumerState<_PartnerForm> {
  Json get _i => widget.item ?? const {};
  late final _c = {
    for (final k in ['code', 'name', 'tax_code', 'address', 'note']) k: TextEditingController(text: '${_i[k] ?? ''}'),
  };
  late bool _active = _i['is_active'] != false;
  String? _err;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final p = widget.partner;
    if (_c['code']!.text.trim().isEmpty || _c['name']!.text.trim().isEmpty) {
      return setState(() => _err = 'Vui lòng nhập mã và tên ${p.noun}!');
    }
    setState(() => _saving = true);
    final body = {
      for (final e in _c.entries)
        if (e.key != 'note' || p.hasNote) e.key: e.value.text.trim(),
      'is_active': _active,
    };
    final api = ref.read(apiProvider);
    final id = _i['id'];
    final ok = await admRun(
      context,
      () => id == null ? api.post<dynamic>(p.path, data: body) : api.put<dynamic>('${p.path}/$id', data: body),
      ok: id == null ? 'Thêm mới thành công!' : 'Cập nhật thành công!',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (ok) Navigator.pop(context, 'ok');
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.partner;
    Widget field(String k, String label, {int lines = 1}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: _c[k],
        minLines: lines,
        maxLines: lines == 1 ? 1 : null,
        decoration: InputDecoration(labelText: label),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_err != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_err!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        field('code', '${p.codeLabel} *'),
        field('name', 'Tên ${p.noun} *'),
        field('tax_code', 'Mã số thuế'),
        field('address', 'Địa chỉ', lines: 3),
        if (p.hasNote) field('note', 'Ghi chú', lines: 2),
        DropdownButtonFormField<bool>(
          initialValue: _active,
          decoration: const InputDecoration(labelText: 'Trạng thái'),
          items: const [
            DropdownMenuItem(value: true, child: Text('Hoạt động')),
            DropdownMenuItem(value: false, child: Text('Ngừng hoạt động')),
          ],
          onChanged: (v) => setState(() => _active = v ?? true),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _saving ? null : _save, child: Text(_i['id'] == null ? 'Lưu' : 'Cập nhật')),
      ],
    );
  }
}
