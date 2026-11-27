import 'package:material_ui/material_ui.dart';

import '../help_data.dart';

const helpAccounting = HelpGroup(
  id: 'accounting',
  icon: Icons.account_balance_outlined,
  title: 'Kế toán — báo cáo tài chính',
  perm: 'dashboard.accounting.view',
  pages: [
    HelpPage(
      id: 'accounting',
      title: '7 báo cáo kế toán',
      sections: [
        HelpSection('Cách mở', [
          'Trang chủ → chọn bảng "Kế toán" → chạm báo cáo muốn xem. Hàng nút trên cùng của báo cáo để chuyển nhanh sang báo cáo khác.',
        ]),
        HelpSection('Các báo cáo', [
          '"Xuất hóa đơn": hóa đơn đã xuất trong khoảng ngày (nút Tháng trước / hiện tại / sau). Tổng trước VAT và sau VAT quy đổi VNĐ.',
          '"Cảnh báo nợ": khoản phải thu đã quá hạn, xếp theo số ngày quá hạn.',
          '"Phải thu" / "Phải trả": công nợ khách hàng / nhà cung cấp tại một ngày chọn (có thể xem lại quá khứ).',
          '"Tổng hợp công nợ": tổng phải thu – đã thu – còn lại theo khách hàng; chạm khách hàng để bung từng hợp đồng.',
          '"Tiến độ thu": tỷ lệ đã thu của từng hợp đồng; lọc theo khoảng giá trị.',
          '"Báo cáo bảo hành": thống kê thiết bị, case bảo hành, sản phẩm hay lỗi.',
        ]),
        HelpSection('Lưu ý', [
          'Số liệu lấy từ tab Công nợ / Thanh toán / Hóa đơn của từng hợp đồng — hợp đồng cập nhật đủ thì báo cáo mới đúng.',
          'Ô tìm kiếm lọc ngay danh sách; tổng tiền tính theo kết quả lọc.',
        ]),
      ],
    ),
  ],
);

const helpWarrantyLookup = HelpGroup(
  id: 'warranty-lookup',
  icon: Icons.verified_user_outlined,
  title: 'Tra cứu bảo hành',
  perm: 'module.warranty_lookup.view',
  pages: [
    HelpPage(
      id: 'warranty-lookup',
      title: 'Tra cứu theo serial',
      sections: [
        HelpSection('Các bước', [
          'Chạm "Bảo hành" ở thanh điều hướng.',
          'Gõ serial rồi bấm "Tra cứu", hoặc bấm biểu tượng quét để quét mã trên thiết bị bằng camera.',
          'Kết quả chia 2 phần: phía BÁN (hợp đồng bán, khách hàng, hạn bảo hành với khách) và phía NHẬP (hợp đồng nhập, nhà cung cấp, hạn bảo hành của NCC).',
          'Màu trạng thái: còn bảo hành / sắp hết / đã hết. Có lịch sử thay thế serial nếu thiết bị từng được đổi.',
        ]),
      ],
    ),
  ],
);

const helpAdmin = HelpGroup(
  id: 'admin',
  icon: Icons.settings_outlined,
  title: 'Hệ thống (quản trị)',
  perm: 'module.system.view',
  pages: [
    HelpPage(
      id: 'admin-catalog',
      title: 'Người dùng & danh mục',
      sections: [
        HelpSection('Người dùng', [
          'Hệ thống → "Người dùng". Lọc theo phòng ban (gồm cả kiêm nhiệm), vai trò, trạng thái (mặc định chỉ người đang làm việc).',
          'Bấm "Thêm người dùng" hoặc chạm một người để sửa: thông tin, phòng chính, ban kiêm nhiệm, vị trí (chọn nhiều), quản lý trực tiếp, vai trò.',
          'Nhân sự nghỉ việc: đổi "Trạng thái làm việc" thành Đã nghỉ việc — KHÔNG xoá tài khoản. Người đó không đăng nhập được nữa nhưng dữ liệu cũ vẫn giữ.',
        ]),
        HelpSection('Danh mục', [
          'Phòng ban, Vị trí, Loại biên bản: mã + tên. Khách hàng, Nhà cung cấp: mã, tên, MST, địa chỉ, trạng thái.',
          'Chạm một dòng để sửa, nút "+" để thêm. Chỉ người có quyền quản lý mục đó thấy nút thêm/sửa.',
        ]),
      ],
    ),
    HelpPage(
      id: 'admin-perm',
      title: 'Phân quyền',
      sections: [
        HelpSection('Cấp quyền theo vị trí / phòng ban / vai trò HĐ', [
          'Chọn tab "Theo vị trí", "Theo phòng ban" hoặc "Theo vai trò HĐ".',
          'Chọn một vị trí (phòng ban / vai trò) ở ô trên cùng → danh sách quyền theo nhóm hiện ra. Tick là LƯU NGAY.',
          'Tick một quyền mà cần quyền khác đi kèm thì app tự bật luôn quyền đó và báo cho bạn. Bỏ tick một quyền đang được quyền khác cần thì app hỏi lại trước khi gỡ cả hai.',
          'Ở tab "Theo vị trí" có nút "Thành viên" để thêm/gỡ người giữ vị trí đó.',
          'Trưởng ban / Phó ban tự có mọi quyền mà thành viên cùng phòng được cấp.',
        ]),
        HelpSection('Ghi đè theo người dùng', [
          'Tab "Ghi đè người dùng": chọn một người → tick "Cho phép" để thêm quyền, "Thu hồi" để cấm quyền (thu hồi thắng cho phép) → bấm "Lưu ghi đè".',
          'Không tick gì = theo vị trí / phòng ban. Người dùng cần đăng nhập lại để quyền mới có hiệu lực đầy đủ.',
        ]),
      ],
    ),
    HelpPage(
      id: 'admin-feedback',
      title: 'Góp ý cải thiện phần mềm',
      sections: [
        HelpSection('Gửi góp ý', [
          'Hệ thống → "Góp ý". Chọn loại (Đề xuất tính năng / Giao diện / Hiệu năng / Báo lỗi / Khác), nhập nội dung, bấm "Chọn ảnh" để đính ảnh chụp màn hình → "Gửi góp ý".',
          'Bạn xem lại góp ý của mình cùng trạng thái xử lý và phản hồi của quản trị; lọc theo trạng thái (mặc định "Mới").',
        ]),
        HelpSection('Quản trị xử lý', [
          'Quản trị thấy tất cả góp ý: nút ⇄ để đổi trạng thái (Mới / Đang xử lý / Đã xong / Không tiếp nhận), "Thêm phản hồi" để trả lời. Người góp ý nhận thông báo.',
        ]),
      ],
    ),
    HelpPage(
      id: 'admin-tools',
      title: 'Nhật ký · Chẩn đoán · Sao lưu',
      sections: [
        HelpSection('Nhật ký thay đổi & Nhật ký Telegram', [
          '"Nhật ký thay đổi" (chỉ quản trị): mọi lần tạo/sửa/xoá dữ liệu hợp đồng bán và nhập. Lọc theo đối tượng, người thao tác, loại thao tác, khoảng ngày. Chạm một dòng để xem giá trị cũ → mới.',
          '"Nhật ký Telegram": các tin đã gửi qua Telegram và kết quả (thành công/thất bại kèm lỗi); tự xoá sau 3 ngày.',
        ]),
        HelpSection('Chẩn đoán hiệu năng', [
          '"Tổng quan": CPU, RAM, đĩa, cơ sở dữ liệu, cache, người đang online — tự làm mới mỗi 6 giây. Thanh màu xanh/vàng/đỏ theo mức sử dụng.',
          '"Route theo tải": các API được gọi nhiều và chậm; 🔴 = nên xem xét cache. "Truy vấn đắt": câu truy vấn tốn thời gian nhất.',
          'Nút "Xóa cache" xoá toàn bộ cache (cần nhập lại mật khẩu) — chỉ dùng khi số liệu hiển thị bị cũ.',
        ]),
        HelpSection('Sao lưu / Khôi phục', [
          '"Tạo & lưu bản backup CSDL": tạo tệp .tgz chứa toàn bộ dữ liệu rồi chọn nơi lưu trên máy. Tệp chứa dữ liệu nhạy cảm — cất giữ cẩn thận.',
          'Tệp đính kèm (uploads) rất lớn: app chỉ tạo/xoá/khôi phục bản sao trên máy chủ; tải bản .tar về thì làm trên máy tính.',
          'Khôi phục GHI ĐÈ TOÀN BỘ dữ liệu hiện tại và không hoàn tác được: chọn tệp, gõ đúng "KHÔI PHỤC" rồi xác nhận.',
        ]),
      ],
    ),
  ],
);
