import 'package:material_ui/material_ui.dart';

import '../help_data.dart';

const helpDeptWork = HelpGroup(
  id: 'deptwork',
  icon: Icons.engineering,
  title: 'Công việc — Dự án & chuyển giao công nghệ',
  perm: 'module.deptwork.view',
  pages: [
    HelpPage(
      id: 'deptwork',
      title: 'Bảng công việc · Nhật ký · Năng lực',
      sections: [
        HelpSection('Mở phân hệ', [
          'Chạm "Công việc" ở thanh điều hướng → "Dự án và chuyển giao công nghệ".',
          'Ba mục ở trên cùng: "Bảng công việc" (việc đang làm của phòng), "Nhật ký" (lịch sử thao tác), "Năng lực" (khối lượng việc từng người).',
        ]),
        HelpSection('Giao & theo dõi việc', [
          'Bấm "+" để tạo việc: tiêu đề, người thực hiện, hạn, mô tả, tệp đính kèm.',
          'Chạm một việc để mở chi tiết: cập nhật trạng thái, đính kèm tệp, viết trao đổi (báo cáo / chỉ đạo / trao đổi, kèm ảnh).',
          'Việc có trao đổi mới bạn chưa đọc sẽ được tô nổi bật.',
        ]),
      ],
    ),
  ],
);

const helpTender = HelpGroup(
  id: 'tender',
  icon: Icons.gavel,
  title: 'Công việc — Kế hoạch đấu thầu',
  perm: 'module.tender.view',
  pages: [
    HelpPage(
      id: 'tender-list',
      title: 'Danh sách gói thầu · Mẫu checklist · Báo cáo',
      sections: [
        HelpSection('Danh sách gói', [
          'Chạm "Công việc" → "Kế hoạch đấu thầu". Các mục: Danh sách gói, Việc của tôi, Mẫu checklist, Báo cáo.',
          'Tìm/lọc gói theo tên, chủ đầu tư, lĩnh vực, trạng thái. Chạm một gói để mở chi tiết.',
          'Trưởng ban bấm "+" để tạo gói: tên, chủ đầu tư, hạn nộp, dự toán (nhiều loại tiền).',
        ]),
        HelpSection('Mẫu checklist & Báo cáo', [
          '"Mẫu checklist": bộ đầu việc dùng chung — khi lập checklist cho gói, bấm "Áp dụng mẫu" để thêm nhanh.',
          '"Báo cáo": thống kê số gói, tỷ lệ trúng/trượt theo thời gian và lĩnh vực.',
        ]),
      ],
    ),
    HelpPage(
      id: 'tender-detail',
      title: 'Chi tiết gói thầu',
      sections: [
        HelpSection('Các tab của gói', [
          'Thông tin chung, Hồ sơ mời thầu (tài liệu đầu vào), Checklist (các đầu việc), Kết quả dự thầu.',
          'Checklist: mỗi đầu việc có người làm, hạn, trạng thái. Chạm đầu việc để xem chi tiết và dòng thời gian trao đổi.',
          'Trưởng ban review TỪNG đầu việc: đạt / yêu cầu làm lại kèm lý do (đếm số lần sửa); có thể đánh dấu loại/thay thế tệp mà không xoá bản gốc.',
        ]),
        HelpSection('Kết quả dự thầu', [
          'Chia LÔ (hoặc "Toàn gói"), nhập các nhà thầu dự thầu và giá; app tự xếp hạng giá theo từng lô.',
          'Ghi kết quả cuối: Trúng / Trượt / Hủy.',
        ]),
      ],
    ),
    HelpPage(
      id: 'tender-my',
      title: 'Việc thầu của tôi',
      sections: [
        HelpSection('Làm đầu việc được giao', [
          'Mục "Việc của tôi" liệt kê các đầu việc thầu giao cho bạn. Chạm để mở.',
          'Tab tệp sản phẩm: tải tệp kết quả lên (có thư mục). Tab trao đổi: báo cáo tiến độ, đính ảnh.',
          'Bị yêu cầu làm lại thì đọc lý do trong dòng thời gian, sửa rồi nộp lại.',
        ]),
      ],
    ),
  ],
);

const helpApprovals = HelpGroup(
  id: 'approvals',
  icon: Icons.inbox_outlined,
  title: 'Đề xuất (trình duyệt)',
  perm: 'module.approvals.view',
  pages: [
    HelpPage(
      id: 'approvals',
      title: 'Gửi & duyệt đề xuất',
      sections: [
        HelpSection('Các mục', [
          '"Đơn của tôi": đề xuất bạn đã tạo. "Chờ tôi duyệt": đơn đang đến lượt bạn. "Sắp đến lượt tôi": đơn sẽ tới bạn ở bước sau. "Tôi theo dõi": đơn bạn được thêm vào để nắm tin.',
        ]),
        HelpSection('Tạo đề xuất', [
          'Bấm "+" → chọn loại đơn → điền các trường (có thể có bảng nhiều dòng, số tiền, tệp đính kèm).',
          'Lưu nháp để sửa sau, hoặc "Gửi" để bắt đầu quy trình duyệt. Một số bước cho phép bạn tự chọn người duyệt.',
        ]),
        HelpSection('Duyệt đơn', ['Mở đơn ở "Chờ tôi duyệt" → "Duyệt" hoặc "Từ chối" (kèm ý kiến). Lịch sử từng bước hiện ở cuối đơn.']),
      ],
    ),
    HelpPage(
      id: 'approval-forms',
      title: 'Quản trị loại đơn & quy trình',
      perm: 'approvals.forms.manage',
      sections: [
        HelpSection('Thiết kế loại đơn', [
          'Mục "Loại đơn": tạo/sửa mẫu đơn — thêm trường (chữ, số, tiền, ngày, chọn, bảng, tệp…).',
          'Quy trình: các bước duyệt theo thứ tự; mỗi bước có thể chỉ áp cho người gửi giữ chức danh nhất định.',
          'Giới hạn phòng ban được dùng loại đơn nếu cần.',
        ]),
      ],
    ),
  ],
);
