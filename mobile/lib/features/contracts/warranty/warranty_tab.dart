import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ui/async_view.dart';
import '../contract_data.dart' show ContractScope;
import 'cases_view.dart';
import 'equipment_view.dart';
import 'serial_view.dart';
import 'warranty_data.dart';
import 'warranty_logic.dart';

/// Tab "Bảo hành" HĐ bán — bản app của `ContractWarrantyTab`: 4 tab con, mỗi tab hiện theo
/// quyền `co.warranty.<key>.view`. (Nhập Excel / xuất serial bàn giao: không làm trên app.)
class WarrantyTab extends ConsumerStatefulWidget {
  const WarrantyTab({super.key, required this.scope});
  final ContractScope scope;

  @override
  ConsumerState<WarrantyTab> createState() => _WarrantyTabState();
}

class _WarrantyTabState extends ConsumerState<WarrantyTab> {
  String? _sub;

  static const _subs = [
    ('equipment', 'Thiết bị bàn giao'),
    ('serials', 'Quản lý Serial'),
    ('cases', 'Case bảo hành'),
    ('activities', 'Nhật ký xử lý'),
  ];

  @override
  Widget build(BuildContext context) {
    final s = widget.scope;
    final subs = _subs.where((x) => s.canView('co.warranty.${x.$1}.view')).toList();
    if (subs.isEmpty) return const Center(child: Text('Bạn không có quyền xem mục nào của tab Bảo hành.'));
    final cur = subs.any((x) => x.$1 == _sub) ? _sub! : subs.first.$1;
    final openCases = (ref.watch(warrantyCasesProvider(s.id)).value ?? const <Json>[]).where(caseOpen).length;

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
          child: Row(
            children: [
              for (final x in subs)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(x.$1 == 'cases' && openCases > 0 ? '${x.$2} ($openCases)' : x.$2),
                    selected: cur == x.$1,
                    onSelected: (_) => setState(() => _sub = x.$1),
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: _body(cur)),
      ],
    );
  }

  Widget _body(String sub) {
    final s = widget.scope;
    if (sub == 'equipment' || sub == 'serials') {
      final eqV = ref.watch(equipmentProvider(s.id));
      final dV = ref.watch(deliveriesProvider(s.id));
      return AsyncView(
        value: eqV,
        onRetry: () => reloadEquipment(ref, s.id),
        data: (eq) => AsyncView(
          value: dV,
          onRetry: () => reloadEquipment(ref, s.id),
          data: (d) =>
              sub == 'equipment' ? EquipmentView(scope: s, equipment: eq, deliveries: d) : SerialView(scope: s, equipment: eq, deliveries: d),
        ),
      );
    }
    final casesV = ref.watch(warrantyCasesProvider(s.id));
    if (sub == 'cases') {
      return AsyncView(
        value: casesV,
        onRetry: () => reloadCases(ref, s.id),
        data: (c) => CasesView(scope: s, cases: c),
      );
    }
    return AsyncView(
      value: ref.watch(allActivitiesProvider(s.id)),
      onRetry: () => reloadCases(ref, s.id),
      data: (a) => ActivitiesView(scope: s, activities: a, caseCount: casesV.value?.length ?? 0),
    );
  }
}
