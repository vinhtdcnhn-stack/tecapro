import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/data/common_providers.dart';
import '../../core/ui/adaptive_table.dart';
import '../../core/ui/async_view.dart';
import '../../core/ui/copy_menu.dart';
import '../contracts/contract_in/cin_data.dart' show CinPill;
import 'adm_data.dart';
import 'adm_user_form.dart';

/// Quản lý người dùng (bản app của mục "users" + `UserTable`): lọc phòng ban (cả kiêm nhiệm)
/// / vai trò / trạng thái (mặc định đang làm việc) + tìm; chạm sửa khi có quyền.
class AdmUsersView extends ConsumerStatefulWidget {
  const AdmUsersView({super.key, required this.canManage});
  final bool canManage;
  @override
  ConsumerState<AdmUsersView> createState() => _AdmUsersViewState();
}

class _AdmUsersViewState extends ConsumerState<AdmUsersView> {
  String _q = '', _dept = '', _role = '', _status = 'active';

  Future<void> _open([Json? user]) async {
    final r = await openUserForm(context, user: user);
    if (r != null) {
      ref.invalidate(usersProvider);
      ref.invalidate(managersProvider);
    }
  }

  Widget _drop(String label, String value, List<(String, String)> opts, ValueChanged<String> on, {double width = 190}) => SizedBox(
    width: width,
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label, isDense: true),
      items: [
        for (final (v, l) in opts)
          DropdownMenuItem(
            value: v,
            child: Text(l, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) => setState(() => on(v ?? '')),
    ),
  );

  String _extra(Json u) {
    final ex = [for (final d in (u['extra_departments'] as List? ?? const [])) '${(d as Map)['name']}'];
    return ex.isEmpty ? '' : ' + kiêm nhiệm ${ex.join(', ')}';
  }

  @override
  Widget build(BuildContext context) {
    final depts = ref.watch(departmentsProvider).value ?? const [];
    return AsyncView<List<Json>>(
      value: ref.watch(usersProvider),
      onRetry: () => ref.invalidate(usersProvider),
      data: (all) {
        final rows = admFilterUsers(all, status: _status, dept: _dept, role: _role, q: _q);
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: widget.canManage
              ? FloatingActionButton.extended(
                  heroTag: 'adm-users',
                  onPressed: _open,
                  icon: const Icon(Icons.person_add_alt),
                  label: const Text('Thêm người dùng'),
                )
              : null,
          body: AdaptiveTable<Json>(
            rows: rows,
            titleLabel: 'Họ tên',
            title: (u) => '${u['full_name'] ?? u['username'] ?? ''}',
            subtitle: (u) => '${u['email'] ?? ''}',
            trailingLabel: 'Vai trò',
            trailing: (u) => Wrap(
              spacing: 4,
              runSpacing: 2,
              children: [
                if (int.tryParse('${u['role']}') == 1)
                  const CinPill('Admin', (Color(0xFFDBEAFE), Color(0xFF1E40AF)))
                else
                  const CinPill('User', (Color(0xFFF3F4F6), Color(0xFF6B7280))),
                if (!isUserActive(u)) const CinPill('Đã nghỉ việc', (Color(0xFFFEE2E2), Color(0xFF991B1B))),
              ],
            ),
            columns: [
              TableCol('Mã NV', (u) => Text('${u['employee_code'] ?? ''}'), cardIf: (u) => '${u['employee_code'] ?? ''}'.isNotEmpty),
              TableCol('Phòng ban', (u) => Text('${u['department_name'] ?? '-'}${_extra(u)}'), flex: 2),
              TableCol('Số ĐT', (u) => Text('${u['phone'] ?? ''}'), cardIf: (u) => '${u['phone'] ?? ''}'.isNotEmpty),
              TableCol('Quản lý', (u) => Text('${u['manager_name'] ?? ''}'), cardIf: (u) => u['manager_name'] != null),
              TableCol('Telegram', (u) => Text('${u['telegram_chat_id'] ?? ''}'), cardIf: (u) => '${u['telegram_chat_id'] ?? ''}'.isNotEmpty),
            ],
            onRefresh: () async => ref.invalidate(usersProvider),
            header: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      SizedBox(
                        width: 280,
                        child: TextField(
                          decoration: const InputDecoration(
                            labelText: 'Tìm tên, email, mã NV, SĐT...',
                            isDense: true,
                            prefixIcon: Icon(Icons.search),
                          ),
                          onChanged: (v) => setState(() => _q = v),
                        ),
                      ),
                      _drop(
                        'Phòng ban',
                        _dept,
                        [('', 'Tất cả phòng ban'), for (final d in depts) ('${d['id']}', '${d['name']}')],
                        (v) => _dept = v,
                        width: 220,
                      ),
                      _drop('Vai trò', _role, const [('', 'Tất cả vai trò'), ('admin', 'Admin'), ('user', 'User')], (v) => _role = v, width: 160),
                      _drop(
                        'Trạng thái',
                        _status,
                        const [('active', 'Đang làm việc'), ('inactive', 'Đã nghỉ việc'), ('', 'Tất cả')],
                        (v) => _status = v,
                        width: 170,
                      ),
                    ],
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
            wrap: (u, child) => CopyMenu(
              title: '${u['full_name'] ?? ''}',
              text: () => [
                'Họ tên: ${u['full_name'] ?? ''}',
                'Email: ${u['email'] ?? ''}',
                if ('${u['employee_code'] ?? ''}'.isNotEmpty) 'Mã NV: ${u['employee_code']}',
                'Phòng ban: ${u['department_name'] ?? '-'}${_extra(u)}',
                if ('${u['phone'] ?? ''}'.isNotEmpty) 'SĐT: ${u['phone']}',
              ].join('\n'),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
