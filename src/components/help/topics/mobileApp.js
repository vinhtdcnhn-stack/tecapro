// Nhóm hướng dẫn: ứng dụng di động (Android/iPad/iPhone) dùng chung tài khoản với web.
// Nội dung chi tiết từng màn của app nằm trong chính app (nút ❓ trên app).

export const MOBILE_APP_GROUP = {
  id: 'mobile-app',
  icon: '📱',
  title: 'Ứng dụng di động',
  pages: [
    {
      id: 'mobile-app',
      title: 'Cài đặt & dùng ứng dụng trên điện thoại / máy tính bảng',
      sections: [
        {
          heading: 'Cài đặt lần đầu',
          items: [
            'Nhận tệp cài đặt (hoặc đường link tải) từ quản trị hệ thống rồi cài vào điện thoại / máy tính bảng.',
            'App kết nối sẵn tới máy chủ của công ty — không cần nhập địa chỉ máy chủ.',
            'Máy chủ yêu cầu chứng chỉ bảo mật: ở màn đăng nhập của app, mục "Chứng chỉ máy khách" → "Nạp chứng chỉ", chọn tệp .p12 do quản trị cấp (gửi qua Zalo/email rồi lưu vào máy) và nhập mật khẩu của tệp. Chỉ cần làm một lần.',
            'Đăng nhập bằng CHÍNH email và mật khẩu đang dùng trên web — không cần tài khoản mới. Đổi mật khẩu ở web hay ở app đều áp dụng cho cả hai.',
          ],
        },
        {
          heading: 'Thông báo đẩy',
          items: [
            'Sau khi đăng nhập, máy hỏi quyền "Cho phép thông báo" — hãy chọn Cho phép để nhận tin khi được giao việc, có đề xuất chờ duyệt, có trao đổi mới…',
            'Chạm vào thông báo sẽ mở thẳng đúng màn hình liên quan (hợp đồng, công việc, đề xuất…).',
            'Đăng xuất khỏi app thì máy đó ngừng nhận thông báo. Thông báo Telegram (nếu đã cài) vẫn chạy song song.',
          ],
        },
        {
          heading: 'App có gì khác bản web?',
          items: [
            'App có đủ chức năng như web, quyền hạn giống hệt (ai không thấy menu nào trên web thì trên app cũng không thấy).',
            'KHÔNG có nhập/xuất Excel trên app — các việc đó làm trên máy tính.',
            'Tải tệp sao lưu tệp đính kèm (rất lớn) cũng chỉ làm trên máy tính.',
            'Máy tính bảng hiện dạng bảng nhiều cột như web; điện thoại hiện dạng thẻ, chạm một dòng để xem/sửa.',
            'Trong app có nút ❓ riêng, mở hướng dẫn đúng màn hình đang xem.',
          ],
        },
      ],
    },
  ],
}
