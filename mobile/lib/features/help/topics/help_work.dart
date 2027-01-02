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
      title: 'Bảng công việc · Nhật ký · Năng lực · Thống kê',
      sections: [
        HelpSection('Mở phân hệ', [
          'Chạm "Công việc" ở thanh điều hướng → "Dự án và chuyển giao công nghệ".',
          'Các mục ở trên cùng: "Bảng công việc", "Nhật ký" (ghi việc làm hằng ngày), "Năng lực" (khối lượng việc từng người). Trưởng/Phó ban và quản trị viên có thêm "Thống kê".',
          'Nhân viên chỉ thấy việc đang giao cho mình (kể cả việc vừa chuyển đến, đang chờ nhận) và việc mình tạo, kèm các việc con bên dưới. Trưởng/Phó ban và quản trị viên thấy việc của cả ban.',
        ]),
        HelpSection('Giao & theo dõi việc', [
          'Bấm "Thêm công việc" để tạo việc: tên, mã đầu việc / số gói thầu (không bắt buộc), ngày bắt đầu, hạn, người thực hiện, mô tả, tệp đính kèm.',
          'Tạo xong, chỉ Trưởng/Phó ban và quản trị viên sửa được ngày bắt đầu và mã đầu việc.',
          'Đổi người nhận: Trưởng/Phó ban mở việc → "Sửa công việc", chọn lại ở mục "Giao cho" rồi lưu. Người bị bỏ không còn xem được việc đó nữa.',
          'Việc dài hạn (vài tháng đến cả năm) tạo MỘT đầu việc rồi đăng "Báo cáo" vào dòng thời gian mỗi khi có tiến triển. Phần nào giao riêng cho người khác thì tạo việc con trong việc đó.',
          'Chạm một việc để mở chi tiết: cập nhật trạng thái, đính kèm tệp, viết trao đổi (báo cáo / chỉ đạo / trao đổi, kèm ảnh).',
          'Việc có trao đổi mới bạn chưa đọc sẽ được tô nổi bật.',
        ]),
        HelpSection('Việc cha, việc con', [
          'Một việc lớn chia được thành việc con, việc cháu (tối đa 3 cấp); mỗi việc có người nhận, hạn, trạng thái riêng.',
          'Mở việc cha → mục "Việc con" → "Thêm việc con", điền tên và chọn người ở "Giao cho". Mọi người đã nhận việc cha, người tạo việc cha, nhóm trưởng việc cấp trên và Trưởng/Phó ban đều thêm được.',
          'Gom việc đã có: Trưởng/Phó ban mở việc → "Sửa công việc" → chọn ở "Thuộc việc cha".',
          'Còn việc con chưa xong hoặc đang chờ xác nhận thì chưa báo hoàn thành việc cha được, nên trạng thái việc cha tạm ẩn. Việc con xong hết thì trạng thái hiện lại, người cầm việc cha chạm vào đó để báo hoàn thành.',
          'Chuyển giai đoạn (ví dụ trúng thầu sang thi công): đừng báo hoàn thành, dùng "Chuyển việc" cho người phụ trách tiếp; người đó chấp nhận là phân việc con được.',
          'Việc còn việc con thì không xóa được.',
        ]),
        HelpSection('Tìm & lọc việc', [
          'Ô tìm kiếm: gõ một phần tên việc, mã / số gói thầu, tên khách hàng, người nhận hoặc mô tả, không cần dấu.',
          'Ô "Kỳ": Tuần này, Tuần trước, Tháng này hoặc khoảng ngày tự chọn. App hiện chung một danh sách cả việc đã hoàn thành và việc đang thực hiện trong kỳ đó để làm báo cáo. Tuần tính từ thứ Hai đến Chủ nhật; không tính việc Chờ xử lý và Hủy.',
          'Khi xem theo kỳ, việc con vẫn nằm dưới việc cha. Việc cha có việc con hiện bên dưới chỉ là tiêu đề, không tính vào số việc trong kỳ.',
        ]),
        HelpSection('Thống kê (Trưởng/Phó ban, quản trị viên)', [
          'Chọn năm để xem ban có bao nhiêu đầu việc và mỗi người làm bao nhiêu: tổng, đã xong, đang làm, chờ xử lý, quá hạn. Chạm vào số để xem danh sách việc.',
          'Việc giao nhiều người được tính cho từng người, còn tổng của ban chỉ đếm một lần.',
        ]),
      ],
    ),
  ],
);

const helpTechWork = HelpGroup(
  id: 'techwork',
  icon: Icons.build_outlined,
  title: 'Công việc — Kỹ thuật',
  perm: 'module.techwork.view',
  pages: [
    HelpPage(
      id: 'techwork',
      title: 'Bảng công việc · Nhật ký · Năng lực · Thống kê',
      sections: [
        HelpSection('Mở phân hệ', [
          'Chạm "Công việc" ở thanh điều hướng → "Kỹ thuật".',
          'Các mục ở trên cùng: "Bảng công việc", "Nhật ký" (ghi việc làm hằng ngày), "Năng lực" (khối lượng việc từng người). Trưởng/Phó ban và quản trị viên có thêm "Thống kê".',
          'Nhân viên chỉ thấy việc đang giao cho mình (kể cả việc vừa chuyển đến, đang chờ nhận) và việc mình tạo, kèm các việc con bên dưới. Trưởng/Phó ban và quản trị viên thấy việc của cả ban.',
        ]),
        HelpSection('Giao & theo dõi việc', [
          'Bấm "Thêm công việc" để tạo việc: tên, mã đầu việc / số gói thầu (không bắt buộc), ngày bắt đầu, hạn, người thực hiện, mô tả, tệp đính kèm.',
          'Tạo xong, chỉ Trưởng/Phó ban và quản trị viên sửa được ngày bắt đầu và mã đầu việc.',
          'Đổi người nhận: Trưởng/Phó ban mở việc → "Sửa công việc", chọn lại ở mục "Giao cho" rồi lưu. Người bị bỏ không còn xem được việc đó nữa.',
          'Việc dài hạn (vài tháng đến cả năm) tạo MỘT đầu việc rồi đăng "Báo cáo" vào dòng thời gian mỗi khi có tiến triển. Phần nào giao riêng cho người khác thì tạo việc con trong việc đó.',
          'Chạm một việc để mở chi tiết: cập nhật trạng thái, đính kèm tệp, viết trao đổi (báo cáo / chỉ đạo / trao đổi, kèm ảnh).',
          'Việc có trao đổi mới bạn chưa đọc sẽ được tô nổi bật.',
        ]),
        HelpSection('Việc cha, việc con', [
          'Một việc lớn chia được thành việc con, việc cháu (tối đa 3 cấp); mỗi việc có người nhận, hạn, trạng thái riêng.',
          'Mở việc cha → mục "Việc con" → "Thêm việc con", điền tên và chọn người ở "Giao cho". Mọi người đã nhận việc cha, người tạo việc cha, nhóm trưởng việc cấp trên và Trưởng/Phó ban đều thêm được.',
          'Gom việc đã có: Trưởng/Phó ban mở việc → "Sửa công việc" → chọn ở "Thuộc việc cha".',
          'Còn việc con chưa xong hoặc đang chờ xác nhận thì chưa báo hoàn thành việc cha được, nên trạng thái việc cha tạm ẩn. Việc con xong hết thì trạng thái hiện lại, người cầm việc cha chạm vào đó để báo hoàn thành.',
          'Chuyển giai đoạn (ví dụ trúng thầu sang thi công): đừng báo hoàn thành, dùng "Chuyển việc" cho người phụ trách tiếp; người đó chấp nhận là phân việc con được.',
          'Việc còn việc con thì không xóa được.',
        ]),
        HelpSection('Tìm & lọc việc', [
          'Ô tìm kiếm: gõ một phần tên việc, mã / số gói thầu, tên khách hàng, người nhận hoặc mô tả, không cần dấu.',
          'Ô "Kỳ": Tuần này, Tuần trước, Tháng này hoặc khoảng ngày tự chọn. App hiện chung một danh sách cả việc đã hoàn thành và việc đang thực hiện trong kỳ đó để làm báo cáo. Tuần tính từ thứ Hai đến Chủ nhật; không tính việc Chờ xử lý và Hủy.',
          'Khi xem theo kỳ, việc con vẫn nằm dưới việc cha. Việc cha có việc con hiện bên dưới chỉ là tiêu đề, không tính vào số việc trong kỳ.',
        ]),
        HelpSection('Thống kê (Trưởng/Phó ban, quản trị viên)', [
          'Chọn năm để xem ban có bao nhiêu đầu việc và mỗi người làm bao nhiêu: tổng, đã xong, đang làm, chờ xử lý, quá hạn. Chạm vào số để xem danh sách việc.',
          'Việc giao nhiều người được tính cho từng người, còn tổng của ban chỉ đếm một lần.',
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
