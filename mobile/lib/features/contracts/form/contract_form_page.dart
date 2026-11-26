import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api/api_client.dart';
import '../../../core/auth/auth_controller.dart';
import '../../../core/data/common_providers.dart';
import '../../../core/format/formatters.dart';
import '../../../core/ui/async_view.dart';
import '../../../core/ui/date_input.dart';
import '../../../core/ui/pickers.dart';
import '../contract_data.dart';

/// Thêm / cập nhật HĐ bán — bản app của `ContractModal.jsx`. [id] null = tạo mới.
/// Giá trị HĐ tự tính từ Bảng giá nên không nhập ở đây. Tiền tệ + tỷ giá chỉ chọn lúc tạo.
class ContractFormPage extends ConsumerWidget {
  const ContractFormPage({super.key, this.id});
  final String? id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (id == null) return const _ContractForm(initial: null, canComplete: false);
    final scope = ref.watch(contractScopeProvider(id!));
    return AsyncView(
      value: scope,
      onRetry: () => invalidateContract(ref, id!),
      data: (s) => s.canEdit
          ? _ContractForm(initial: s.contract, canComplete: s.canToggleCompletion)
          : const ErrorView(error: 'Bạn không có quyền sửa hợp đồng này (hoặc hợp đồng đã Hoàn thành).'),
    );
  }
}

/// Nhóm nhân sự: (field gửi lên, field id trong chi tiết, nhãn).
const _teams = [
  ('pm_team', 'pm_member_ids', 'PM (người đầu tiên là PM chính)'),
  ('sale_team', 'sale_member_ids', 'Nhân viên kinh doanh (Sale)'),
  ('presale_team', 'presale_member_ids', 'Presale'),
  ('technical_team', 'technical_member_ids', 'Kỹ thuật triển khai'),
  ('import_export_team', 'import_export_member_ids', 'Xuất nhập khẩu'),
  ('accounting_team', 'accounting_member_ids', 'Kế toán'),
  ('followers', 'follower_member_ids', 'Người theo dõi'),
];

class _ContractForm extends ConsumerStatefulWidget {
  const _ContractForm({required this.initial, required this.canComplete});
  final Json? initial;
  final bool canComplete;
  @override
  ConsumerState<_ContractForm> createState() => _ContractFormState();
}

class _ContractFormState extends ConsumerState<_ContractForm> {
  bool get _edit => widget.initial != null;
  late final Json _c = widget.initial ?? const {};
  late final _no = TextEditingController(text: '${_c['contract_no'] ?? ''}');
  late final _project = TextEditingController(text: '${_c['project_name'] ?? ''}');
  late final _tender = TextEditingController(text: '${_c['tender_name'] ?? ''}');
  late final _rate = TextEditingController(text: _c['exchange_rate'] == null ? '' : '${_c['exchange_rate']}');
  late final _terms = TextEditingController(text: '${_c['terms'] ?? ''}');
  late String? _date = _c['contract_date'] == null ? todayIso() : '${_c['contract_date']}'.substring(0, 10);
  late String? _customer = _c['customer_id']?.toString();
  late String _currency = '${_c['currency_code'] ?? 'VND'}';
  late String _status = '${_c['status'] ?? 'Pending'}';
  late bool _jv = _c['is_joint_venture'] == true;
  late final Map<String, List<String>> _members = {for (final (k, src, _) in _teams) k: _initialTeam(k, src)};
  Map<String, String> _err = {};
  bool? _dup; // null = chưa kiểm/đang kiểm
  bool _checking = false, _saving = false;

  List<String> _initialTeam(String key, String src) {
    final ids = [for (final e in (_c[src] as List? ?? const [])) '$e'];
    if (key != 'pm_team') return ids;
    if (!_edit) {
      final me = ref.read(authControllerProvider).user?.id;
      return [if (me != null) '$me'];
    }
    final primary = _c['pm_primary_id']?.toString();
    return primary == null ? ids : [primary, ...ids.where((i) => i != primary)];
  }

  @override
  void dispose() {
    for (final c in [_no, _project, _tender, _rate, _terms]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _checkNo() async {
    final v = _no.text.trim();
    if (v.isEmpty || (_edit && v.toUpperCase() == '${_c['contract_no']}'.trim().toUpperCase())) {
      setState(() => _dup = false);
      return;
    }
    setState(() => _checking = true);
    try {
      final r = await ref.read(apiProvider).post<Map<String, dynamic>>('/contracts/check-contract-no', data: {'contract_no': v});
      if (mounted) setState(() => _dup = r['exists'] == true);
    } catch (_) {
      if (mounted) setState(() => _err = {..._err, 'contract_no': '⚠ Không kiểm tra được số hợp đồng'});
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Map<String, String> _validate() => {
    if (_no.text.trim().isEmpty) 'contract_no': 'Vui lòng nhập số hợp đồng',
    if (_dup == true) 'contract_no': 'Số hợp đồng đã tồn tại',
    if (_date == null) 'contract_date': 'Vui lòng chọn ngày ký',
    if (_project.text.trim().isEmpty) 'project_name': 'Vui lòng nhập tên dự án',
    if (_customer == null || _customer!.isEmpty) 'customer_id': 'Vui lòng chọn chủ đầu tư',
    if (!_edit && _currency != 'VND' && !((double.tryParse(_rate.text.replaceAll(',', '.')) ?? 0) > 1))
      'exchange_rate': 'Nhập tỷ giá quy đổi VNĐ cho $_currency',
  };

  Future<void> _save() async {
    await _checkNo();
    final errs = _validate();
    setState(() => _err = errs);
    if (errs.isNotEmpty) return;
    final pm = _members['pm_team']!;
    final body = <String, dynamic>{
      'contract_no': _no.text.trim(),
      'contract_date': _date,
      'project_name': _project.text.trim(),
      'customer_id': _customer,
      'tender_name': _tender.text.trim(),
      'currency_code': _currency,
      'exchange_rate': double.tryParse(_rate.text.replaceAll(',', '.')),
      'terms': _terms.text,
      'status': _status,
      'is_joint_venture': _jv,
      for (final (k, _, _) in _teams) k: [for (final id in _members[k]!) int.tryParse(id) ?? id],
      'pm_primary_id': pm.isNotEmpty ? int.tryParse(pm.first) : ref.read(authControllerProvider).user?.id,
    };
    setState(() => _saving = true);
    try {
      final api = ref.read(apiProvider);
      if (_edit) {
        await api.put<dynamic>('/contracts/${_c['id']}', data: body);
        invalidateContract(ref, '${_c['id']}');
        if (!mounted) return;
        showOk(context, 'Cập nhật hợp đồng thành công');
        context.pop();
      } else {
        final r = await api.post<dynamic>('/contracts', data: body);
        ref.invalidate(contractsProvider);
        if (!mounted) return;
        showOk(context, 'Tạo hợp đồng thành công');
        final newId = r is Map ? (r['id'] ?? (r['contract'] is Map ? r['contract']['id'] : null)) : null;
        newId == null ? context.pop() : context.pushReplacement('/qlda/$newId');
      }
    } catch (e) {
      if (mounted) showApiError(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customersProvider).value ?? const [];
    final custItems = [
      for (final c in customers)
        if (c['is_active'] != false || '${c['id']}' == _customer) PickItem('${c['id']}', '${c['name'] ?? ''}', sub: c['code'] as String?),
    ];
    InputDecoration dec(String label, [String? key]) =>
        InputDecoration(labelText: label, border: const OutlineInputBorder(), errorText: key == null ? null : _err[key]);
    const gap = SizedBox(height: 12);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
              children: [
                Text(_edit ? 'Cập nhật thông tin hợp đồng' : 'Thêm hợp đồng mới', style: Theme.of(context).textTheme.titleLarge),
                gap,
                const _SectionTitle('Thông tin chung'),
                Focus(
                  onFocusChange: (f) {
                    if (!f) _checkNo();
                  },
                  child: TextField(
                    controller: _no,
                    decoration: dec('Số hợp đồng *', 'contract_no').copyWith(
                      hintText: 'VD: HD-2026-001',
                      helperText: _checking ? 'Đang kiểm tra…' : null,
                      errorText: _dup == true ? '❌ Số hợp đồng đã tồn tại' : _err['contract_no'],
                    ),
                    onChanged: (_) => setState(() {
                      _dup = null;
                      _err.remove('contract_no');
                    }),
                  ),
                ),
                gap,
                DateInput(label: 'Ngày ký *', value: _date, onChanged: (v) => setState(() => _date = v)),
                if (_err['contract_date'] != null) _ErrText(_err['contract_date']!),
                gap,
                TextField(controller: _project, decoration: dec('Tên dự án *', 'project_name'), maxLines: null),
                gap,
                PickField(
                  label: 'Chủ đầu tư *',
                  items: custItems,
                  value: _customer,
                  errorText: _err['customer_id'],
                  onChanged: (v) => setState(() {
                    _customer = v;
                    _err.remove('customer_id');
                  }),
                ),
                gap,
                TextField(controller: _tender, decoration: dec('Tên gói thầu')),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _jv,
                  onChanged: (v) => setState(() => _jv = v ?? false),
                  title: const Text('Hợp đồng liên danh'),
                  subtitle: const Text('Đánh dấu nếu HĐ thực hiện theo hình thức liên danh'),
                ),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0xFFEFF6FF), borderRadius: BorderRadius.circular(8)),
                  child: const Text(
                    'ℹ Giá trị hợp đồng (trước/sau VAT) được tự động tính từ phần Bảng giá.',
                    style: TextStyle(color: Color(0xFF1D4ED8), fontSize: 13),
                  ),
                ),
                gap,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _currency,
                        decoration: dec('Đơn vị tiền tệ'),
                        items: [
                          for (final c in ['VND', 'USD', 'EUR', 'JPY']) DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: _edit ? null : (v) => setState(() => _currency = v ?? 'VND'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _rate,
                        enabled: !_edit && _currency != 'VND',
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: dec(
                          _currency != 'VND' && !_edit ? 'Tỷ giá *' : 'Tỷ giá',
                          'exchange_rate',
                        ).copyWith(hintText: _currency == 'VND' ? '1' : 'VNĐ/$_currency'),
                      ),
                    ),
                  ],
                ),
                gap,
                DropdownButtonFormField<String>(
                  initialValue: _status,
                  decoration: dec('Trạng thái'),
                  items: [
                    for (final s in contractStatuses)
                      DropdownMenuItem(
                        value: s,
                        enabled: s != 'Completed' || widget.canComplete || _status == 'Completed',
                        child: Text(s == 'Completed' && !widget.canComplete ? 'Hoàn thành (chỉ TP/PP Ban Triển khai Dự án)' : contractStatusLabel(s)),
                      ),
                  ],
                  onChanged: (v) => setState(() => _status = v ?? _status),
                ),
                gap,
                TextField(controller: _terms, decoration: dec('Điều khoản'), minLines: 3, maxLines: 8),
                const SizedBox(height: 20),
                const _SectionTitle('Thông tin nhân sự'),
                for (final (k, _, label) in _teams) ...[
                  UserMultiField(
                    label: label,
                    ids: _members[k]!,
                    firstLabel: k == 'pm_team' ? 'PM chính' : null,
                    onChanged: (v) => setState(() => _members[k] = v),
                  ),
                  gap,
                ],
              ],
            ),
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saving ? null : _save,
        icon: _saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.save_outlined),
        label: Text(_edit ? 'Lưu thay đổi' : 'Tạo hợp đồng'),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(text, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
  );
}

class _ErrText extends StatelessWidget {
  const _ErrText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4, left: 12),
    child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
  );
}
