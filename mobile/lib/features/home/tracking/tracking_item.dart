import 'package:material_ui/material_ui.dart';

import '../../../core/format/formatters.dart';

/// Một mốc thời hạn / công việc trên bảng theo dõi (PM, Việc của tôi, Chưa đọc, Việc
/// của phòng) — khớp item của `/pm/:id/dashboard|assigned-tasks|unread-inbox` và
/// `/dept/:id/work-dashboard`. Bản app của `trackingUtils.js` + `TrackingTable.jsx`.
class TrackingItem {
  TrackingItem(this.raw);
  final Map<String, dynamic> raw;

  String get sourceType => '${raw['source_type'] ?? ''}';
  String get sourceId => '${raw['source_id'] ?? ''}';
  String get key => '$sourceType:$sourceId';
  String? get contractId => raw['contract_id']?.toString();
  String? get contractInId => raw['contract_in_id']?.toString();
  String get contractNo => '${raw['contract_no'] ?? ''}';
  String get side => '${raw['side'] ?? 'Bán'}';
  String get kind => '${raw['kind'] ?? ''}';
  String get title => '${raw['title'] ?? ''}';
  String? get sub => _str(raw['sub']);
  String? get dueDate => _date(raw['due_date']);
  bool get pinned => raw['pinned'] == true;
  String? get remindAt => _date(raw['remind_at']);
  int get unreadCount => (raw['unread_count'] as num?)?.toInt() ?? int.tryParse('${raw['unread_count']}') ?? 0;
  bool get completionPending => raw['completion_pending'] == true;
  String get completionBy => _str(raw['completion_requested_by_name']) ?? 'Người thực hiện';
  String? get completionAt => _str(raw['completion_requested_at']);

  TrackingItem copyWith({bool? pinned, Object? remindAt = _keep}) =>
      TrackingItem({...raw, 'pinned': ?pinned, if (remindAt != _keep) 'remind_at': remindAt});

  static String? _str(Object? v) => (v == null || '$v'.isEmpty) ? null : '$v';
  static String? _date(Object? v) {
    final s = _str(v);
    return s == null || s.length < 10 ? null : s.substring(0, 10);
  }

  /// Còn bao nhiêu ngày tới hạn (âm = quá hạn); null khi không có hạn.
  int? get daysLeft => daysUntil(dueDate);

  /// Ngày nhắc hiệu lực: do người dùng đặt, hoặc mặc định hạn − 7 ngày.
  String? get effRemind {
    if (remindAt != null) return remindAt;
    final d = dueDate == null ? null : DateTime.tryParse(dueDate!);
    if (d == null) return null;
    final r = DateTime.utc(d.year, d.month, d.day).subtract(const Duration(days: 7));
    return r.toIso8601String().substring(0, 10);
  }

  /// Đã tới ngày nhắc (chuông 🔔).
  bool get reminding {
    final r = effRemind;
    return r != null && r.compareTo(todayIso()) <= 0;
  }

  String get dueLabel {
    final d = daysLeft;
    if (d == null) return '—';
    if (d < 0) return 'Quá hạn ${-d} ngày';
    if (d == 0) return 'Đến hạn hôm nay';
    return 'Còn $d ngày';
  }

  /// Màu chữ hạn: quá hạn/đến hạn → đỏ; đang nhắc → vàng; còn lại → xanh.
  Color dueColor() {
    final d = daysLeft;
    if (d != null && d <= 0) return const Color(0xFFDC2626);
    if (reminding) return const Color(0xFFD97706);
    return const Color(0xFF2563EB);
  }

  /// Đường dẫn mở thẳng tới đúng nơi chứa mốc (giống `targetUrl` web).
  String? get targetUrl {
    if (sourceType == 'dept_work_task') return '/cong-viec/kt-co-dien/board?task=$sourceId';
    if (sourceType == 'tech_work_task') return '/cong-viec/ky-thuat/board?task=$sourceId';
    if (sourceType == 'tender_checklist') return '/viec-dau-thau/$sourceId?tl=1';
    if (contractId == null) return null;
    if (side == 'Nhập' && contractInId != null) {
      final inTab = _inTab[sourceType] ?? 'info';
      return '/qlda/$contractId?tab=purchase-contract-info&inId=$contractInId&inTab=$inTab';
    }
    final menu = _sellMenu[sourceType];
    if (sourceType == 'task') return '/qlda/$contractId?tab=$menu&taskId=$sourceId';
    return menu == null ? '/qlda/$contractId' : '/qlda/$contractId?tab=$menu';
  }

  /// Đoạn dán chat (kèm 🔗 do CopyMenu tự nối từ [targetUrl]).
  String copyText() {
    final crumbs = [if (contractNo.isNotEmpty) contractId != null ? 'HĐ $contractNo' : contractNo, if (kind.isNotEmpty) kind, title];
    final due = dueDate == null ? '' : ' — Hạn: ${fmtDate(dueDate)} ($dueLabel)';
    final wait = completionPending ? '\n⏳ $completionBy đã báo hoàn thành — chờ duyệt' : '';
    return '📌 ${crumbs.join(' › ')}$due$wait';
  }

  static const _sellMenu = {
    'progress': 'contract-progress',
    'receivable': 'contract-debt',
    'guarantee': 'contract-guarantee',
    'task': 'contract-tasks',
  };
  static const _inTab = {
    'in_progress': 'progress',
    'in_payable': 'payment',
    'in_delivery': 'delivery',
    'in_customs': 'customs',
    'in_guarantee': 'guarantee',
    'in_warranty': 'warranty',
  };
}

const _keep = Object();

/// Màu nhãn loại mốc (khớp KIND_META/PMDashboard.css bên web).
Color kindColor(String kind) => switch (kind) {
  'Biên bản' => const Color(0xFF0891B2),
  'Công nợ' => const Color(0xFF16A34A),
  'Bảo lãnh' => const Color(0xFF7C3AED),
  'Công việc' => const Color(0xFF2563EB),
  'Phải trả' => const Color(0xFFDC2626),
  'Nhận hàng' => const Color(0xFFD97706),
  'Logistics' => const Color(0xFF0D9488),
  'Bảo hành NCC' => const Color(0xFFDB2777),
  _ => const Color(0xFF6B7280),
};

/// Lọc theo hạn khi bấm ô thống kê PM.
enum DueFilter { overdue, upcoming }

/// Sắp xếp + lọc như web: giữ mốc trong cửa sổ [windowDays] (ghim luôn hiện; không có hạn
/// chỉ hiện khi windowDays = null = mọi mốc) → ghim → tới ngày nhắc → hạn gần nhất.
List<TrackingItem> visibleItems(List<TrackingItem> items, {int? windowDays, String? contractNo, DueFilter? due}) {
  final inWindow = items.where((it) {
    if (it.pinned) return true;
    final d = it.daysLeft;
    if (d == null) return windowDays == null;
    return windowDays == null || d <= windowDays;
  }).toList();
  inWindow.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    if (a.reminding != b.reminding) return a.reminding ? -1 : 1;
    return (a.dueDate ?? '9999-12-31').compareTo(b.dueDate ?? '9999-12-31');
  });
  return inWindow.where((it) {
    if (contractNo != null && it.contractNo != contractNo) return false;
    if (due != null) {
      final d = it.daysLeft;
      if (d == null) return false;
      return due == DueFilter.overdue ? d < 0 : (d >= 0 && d <= 7);
    }
    return true;
  }).toList();
}
