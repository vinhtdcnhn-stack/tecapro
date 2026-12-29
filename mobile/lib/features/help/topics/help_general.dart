import 'package:material_ui/material_ui.dart';

import '../help_data.dart';

const helpGeneral = HelpGroup(
  id: 'general',
  icon: Icons.phone_android,
  title: 'Làm quen với ứng dụng',
  pages: [
    HelpPage(
      id: 'getting-started',
      title: 'Bắt đầu: cài đặt & đăng nhập',
      sections: [
        HelpSection('Lần đầu mở ứng dụng', [
          'App kết nối sẵn tới máy chủ của công ty — không cần nhập địa chỉ.',
          'Máy chủ yêu cầu chứng chỉ bảo mật: ngay ở màn đăng nhập, mục "Chứng chỉ máy khách" → bấm "Nạp chứng chỉ", chọn tệp .p12 do quản trị cấp rồi nhập mật khẩu của tệp. Chỉ làm một lần.',
          'Đăng nhập bằng đúng email và mật khẩu bạn dùng trên web. Không cần tài khoản riêng cho app.',
          'Lần sau mở app sẽ vào thẳng, không phải đăng nhập lại (trừ khi bạn bấm "Đăng xuất" hoặc tài khoản bị khoá).',
        ]),
        HelpSection('Thông báo đẩy', [
          'Sau khi đăng nhập, máy sẽ hỏi quyền "Cho phép thông báo" — hãy chọn Cho phép để nhận tin khi được giao việc, có đề xuất chờ duyệt, có trao đổi mới…',
          'Chạm vào một thông báo sẽ mở thẳng đúng màn hình liên quan (hợp đồng, công việc, đề xuất…).',
          'Đăng xuất thì máy ngừng nhận thông báo cho tới khi đăng nhập lại.',
        ]),
        HelpSection('Ứng dụng có gì khác bản web?', [
          'Có đủ các chức năng như web, TRỪ nhập/xuất Excel — việc đó làm trên máy tính.',
          'Tệp sao lưu tệp đính kèm (rất lớn) cũng nên tải trên máy tính.',
          'Máy tính bảng (tablet) hiện dạng bảng nhiều cột giống web; điện thoại hiện dạng thẻ, chạm vào thẻ để xem/sửa.',
        ]),
      ],
    ),
    HelpPage(
      id: 'basics',
      title: 'Thao tác cơ bản',
      sections: [
        HelpSection('Di chuyển giữa các phân hệ', [
          'Thanh điều hướng (dưới đáy trên điện thoại, bên trái trên tablet) có: Trang chủ, Hợp đồng, Công việc, Đề xuất, Bảo hành, Hệ thống — mỗi người chỉ thấy mục mình được cấp quyền.',
          'Mục "Công việc" có 2 phân hệ con (Dự án & chuyển giao công nghệ / Kế hoạch đấu thầu): chạm vào sẽ hiện danh sách để chọn.',
          'Nút ← ở góc trên trái để quay lại màn trước. Nút hình người ở góc trên phải mở "Cài đặt".',
        ]),
        HelpSection('Các cử chỉ hay dùng', [
          'Chạm: mở chi tiết hoặc mở form sửa của một dòng/thẻ.',
          'Ấn giữ một dòng: hiện "Sao chép thông tin" — chép nội dung dòng đó (kèm đường link) để dán vào Zalo/Telegram gửi đồng nghiệp.',
          'Kéo danh sách xuống từ trên cùng: tải lại dữ liệu mới nhất.',
          'Nút tròn ở góc dưới phải (ví dụ "+ Thêm…"): tạo mới bản ghi ở màn đang xem.',
        ]),
        HelpSection('Nhập ngày và số tiền', [
          'Ô ngày nhập theo dạng ngày/tháng/năm (dd/mm/yyyy). Gõ liền 8 chữ số, ví dụ 05032026, app tự thêm dấu "/". Hoặc bấm biểu tượng lịch để chọn.',
          'Ô số tiền tự chèn dấu chấm phân cách hàng nghìn khi gõ; dùng dấu phẩy cho phần thập phân.',
        ]),
        HelpSection('Mở hướng dẫn này', [
          'Bấm nút ❓ ở góc trên phải bất kỳ màn nào: hướng dẫn tự mở đúng phần của màn đang xem.',
          'Gõ vào ô "Tìm trong hướng dẫn" để tìm nhanh theo từ khoá (không cần gõ dấu).',
        ]),
      ],
    ),
    HelpPage(
      id: 'settings',
      title: 'Cài đặt & tài khoản của tôi',
      sections: [
        HelpSection('Đổi mật khẩu', [
          'Bấm nút hình người (góc trên phải) để vào Cài đặt → "Đổi mật khẩu".',
          'Nhập mật khẩu hiện tại, mật khẩu mới (ít nhất 8 ký tự) và nhập lại mật khẩu mới → "Lưu".',
          'Mật khẩu mới dùng chung cho cả web và app.',
        ]),
        HelpSection('Nhận thông báo qua Telegram', [
          'Vào Cài đặt → "Telegram nhận thông báo", nhập Telegram Chat ID của bạn.',
          'Bấm "Gửi thử" để kiểm tra — nếu Telegram nhận được tin nhắn là đúng — rồi bấm "Lưu".',
          'Muốn ngừng nhận qua Telegram: xoá trống ô rồi bấm "Lưu".',
        ]),
        HelpSection('Khóa app bằng vân tay / khuôn mặt', [
          'Vào Cài đặt → bật công tắc "Khóa app bằng vân tay / khuôn mặt". Máy sẽ hỏi vân tay / khuôn mặt một lần để xác nhận rồi mới bật.',
          'Từ đó, mỗi lần mở app, hoặc quay lại app sau khi rời đi hơn 1 phút, app hiện màn "Ứng dụng đang khóa" và hỏi vân tay / khuôn mặt. Mở khóa xong bạn quay lại đúng màn đang xem.',
          'Nếu vân tay / khuôn mặt không nhận, bấm tiếp để dùng mã PIN / hình vẽ khóa màn hình của máy.',
          'Máy chưa cài vân tay, khuôn mặt hay mã khóa màn hình thì không bật được — hãy cài trong Cài đặt của điện thoại trước.',
          'Quên cách mở khóa: bấm "Đăng xuất" ở màn khóa rồi đăng nhập lại bằng mật khẩu (khóa sẽ tự tắt, bật lại trong Cài đặt nếu muốn).',
          'Khóa chỉ áp dụng trên máy này; đăng nhập vẫn giữ 7 ngày như cũ.',
        ]),
        HelpSection('Thông tin khác', [
          'Cài đặt hiện máy chủ đang kết nối, chứng chỉ đang dùng (đổi/gỡ được), trạng thái thông báo đẩy và phiên bản app (gửi kèm khi báo lỗi).',
          'Nếu app báo "cần cập nhật phiên bản mới", hãy cập nhật app để tiếp tục dùng.',
        ]),
      ],
    ),
  ],
);

const helpHome = HelpGroup(
  id: 'home',
  icon: Icons.home_outlined,
  title: 'Trang chủ',
  pages: [
    HelpPage(
      id: 'home',
      title: 'Các bảng điều khiển ở Trang chủ',
      sections: [
        HelpSection('Chọn bảng điều khiển', [
          'Phía trên Trang chủ có hàng nút: Tiến độ dự án, Tổng quan hệ thống, Kế toán, Kế hoạch đấu thầu, Việc của phòng, Việc của tôi, Chưa đọc — bạn chỉ thấy những bảng được cấp quyền.',
          'Chạm một nút để đổi bảng; app nhớ bảng bạn chọn lần sau mở lại.',
        ]),
        HelpSection('Các bảng thể hiện gì?', [
          '"Tiến độ dự án": các hợp đồng bạn tham gia cùng tiến độ biên bản, công việc trễ hạn.',
          '"Tổng quan hệ thống": số liệu điều hành toàn công ty (doanh thu, công nợ, hợp đồng…). Chạm vào từng thẻ số để xem danh sách chi tiết đứng sau con số.',
          '"Kế toán": lối vào 7 báo cáo tài chính (xem nhóm "Kế toán").',
          '"Việc của phòng" / "Việc của tôi": công việc đang mở của phòng / được giao cho bạn; dòng tô màu vàng là có trao đổi mới bạn CHƯA ĐỌC.',
          '"Chưa đọc": gom mọi công việc có nội dung trao đổi mới bạn chưa xem. Số trên nút là số việc chưa đọc.',
        ]),
      ],
    ),
  ],
);
