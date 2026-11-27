import 'package:material_ui/material_ui.dart';

import '../help_data.dart';

// Quyền từng tab HĐ là quyền theo vai trò trong hợp đồng (lớp B) — không lọc ở đây,
// chỉ lọc cả nhóm theo quyền vào module.

const helpContracts = HelpGroup(
  id: 'contracts',
  icon: Icons.description_outlined,
  title: 'Hợp đồng bán',
  perm: 'module.contracts.view',
  pages: [
    HelpPage(
      id: 'contract-list',
      title: 'Danh sách hợp đồng',
      sections: [
        HelpSection('Tìm hợp đồng', [
          'Chạm "Hợp đồng" ở thanh điều hướng. Danh sách chỉ gồm hợp đồng bạn là thành viên (người có quyền "xem tất cả" thấy toàn bộ).',
          'Gõ số hợp đồng, tên dự án hoặc khách hàng vào ô tìm kiếm — không cần gõ dấu.',
          'Dùng bộ lọc (trạng thái, năm…) để thu hẹp danh sách. Chạm một hợp đồng để mở chi tiết.',
          'Cột giá trị tiền chỉ hiện với người được cấp quyền xem giá trị.',
        ]),
        HelpSection('Mẹo', [
          'Ấn giữ một hợp đồng → "Sao chép thông tin" để gửi nhanh số HĐ, dự án, khách hàng kèm link cho đồng nghiệp.',
          'Kéo danh sách xuống để tải lại.',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-form',
      title: 'Tạo / sửa hợp đồng',
      sections: [
        HelpSection('Các bước', [
          'Ở danh sách, bấm nút "+" (góc dưới phải) để tạo hợp đồng mới; ở tab Thông tin bấm "Sửa" để sửa hợp đồng đang mở.',
          'Điền số hợp đồng, ngày ký, khách hàng (chọn từ danh sách), tên dự án, loại tiền + tỷ giá, thời gian thực hiện.',
          'Thêm thành viên và vai trò (PM, Kế toán, Kỹ thuật…) — vai trò quyết định ai được xem/sửa tab nào.',
          'Bấm "Lưu". Hợp đồng mới bắt đầu với cây thư mục tài liệu trống.',
        ]),
        HelpSection('Lưu ý', [
          'Chỉ PM của hợp đồng (hoặc quản trị) được sửa các phần chính.',
          'Hợp đồng đã chốt "Hoàn thành" bị khoá mọi chỉnh sửa (trừ bảo hành); chỉ Trưởng/Phó Ban Triển khai DA mở lại được.',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-info',
      title: 'Tab "Thông tin hợp đồng"',
      sections: [
        HelpSection('Màn hình thể hiện gì?', [
          'Thông tin chung: số HĐ, khách hàng, dự án, giá trị (theo loại tiền của hợp đồng), thời gian, trạng thái, danh sách thành viên.',
          'Các tab khác nằm ở thanh tab phía trên (điện thoại: vuốt ngang thanh tab để thấy hết). Bạn chỉ thấy tab mà vai trò của bạn được xem.',
        ]),
        HelpSection('Chốt hoàn thành / mở lại', [
          'Người có quyền chốt sẽ thấy nút đổi trạng thái "Hoàn thành". Sau khi chốt, mọi dữ liệu hợp đồng bị khoá (trừ bảo hành).',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-documents',
      title: 'Tab "Tài liệu hợp đồng"',
      sections: [
        HelpSection('Xem & tải tài liệu', [
          'Tài liệu xếp theo thư mục. Chạm thư mục để vào, chạm tệp để mở bằng ứng dụng trên máy (PDF, Word, ảnh…).',
          'Thanh đường dẫn phía trên giúp quay lại thư mục cha.',
        ]),
        HelpSection('Thêm / sắp xếp', [
          'Bấm nút "+" để tạo thư mục hoặc tải tệp từ máy lên (chụp ảnh / chọn tệp).',
          'Ấn giữ thư mục/tệp để đổi tên, di chuyển hoặc xoá (nếu bạn có quyền sửa tài liệu).',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-pricing',
      title: 'Tab "Bảng giá"',
      sections: [
        HelpSection('Đọc bảng giá', [
          'Bảng giá phân cấp: Khu vực → Nhóm → Hàng hoá. Chỉ dòng hàng hoá (lá) có đơn giá; nhóm/khu vực tự cộng tổng các dòng con.',
          'Mọi số tiền tính theo LOẠI TIỀN của hợp đồng (VND hoặc ngoại tệ); tỷ giá chỉ để tham khảo.',
          'Tổng bảng giá tự đồng bộ thành giá trị hợp đồng.',
        ]),
        HelpSection('Sửa bảng giá', [
          'Chạm một dòng để sửa tên, số lượng, đơn vị, đơn giá, VAT, mốc bảo hành; nút "+" để thêm dòng.',
          'Bảng giá đã KHOÁ (biểu tượng ổ khoá) thì không ai sửa được; chỉ Trưởng/Phó ban mở khoá (cần nhập mật khẩu).',
          'Nếu người khác vừa sửa cùng dòng, app báo "dữ liệu đã thay đổi" — tải lại rồi sửa tiếp để không ghi đè nhau.',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-supply',
      title: 'Tab "Theo dõi nhập hàng"',
      sections: [
        HelpSection('Ý nghĩa màu', [
          'Mỗi dòng hàng bán cho biết đã có hợp đồng nhập cung cấp đủ chưa: 🔴 chưa nhập, 🟡 nhập chưa đủ số lượng, 🟢 đã đủ.',
          'Dòng đánh dấu "không cần nhập" (dịch vụ, nhân công…) không tính vào độ phủ.',
          'Hàng được gắn vào khi người tạo hợp đồng nhập chọn "Nhập cho" dòng hàng bán tương ứng.',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-progress',
      title: 'Tab "Tiến độ theo biên bản"',
      sections: [
        HelpSection('Màn hình thể hiện gì?', [
          'Danh sách mốc biên bản (giao hàng, lắp đặt, nghiệm thu…) với Ngày theo HĐ, Ngày dự kiến và Ngày thực tế.',
          'Mốc trễ so với hợp đồng được tô màu cảnh báo; ghi rõ nguyên nhân chậm trễ ở mỗi mốc.',
        ]),
        HelpSection('Cập nhật', [
          'Chạm một mốc để nhập ngày thực tế, nguyên nhân, ghi chú. Ngày theo HĐ/dự kiến có thể tính tự động từ một mốc gốc + số ngày.',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-debt',
      title: 'Tab "Công nợ"',
      sections: [
        HelpSection('Đọc tab Công nợ', [
          'Mỗi khoản phải thu (theo đợt thanh toán của hợp đồng) có hạn thu, số tiền, % theo hợp đồng; bên trong là các lần tiền về.',
          'Tất cả tính theo loại tiền của hợp đồng. Cột "Quy đổi VNĐ" chỉ để tham khảo.',
          'Phải thu / Đã thu / Còn thiếu cho biết khoản nào chưa thu đủ; khoản quá hạn được tô cảnh báo.',
        ]),
        HelpSection('Ghi nhận tiền về', ['Chạm một khoản phải thu → thêm lần tiền về (ngày, số tiền, ghi chú). Nút "+" để thêm khoản phải thu mới.']),
      ],
    ),
    HelpPage(
      id: 'contract-invoice',
      title: 'Tab "Quản lý hóa đơn"',
      sections: [
        HelpSection('Các bước', [
          'Mỗi đợt xuất hóa đơn gồm số hóa đơn, ngày, và các dòng hàng lấy từ bảng giá.',
          'Đợt đã KHOÁ thì không sửa được; chỉ kế toán của dự án được khoá, và chỉ đúng người đã khoá được mở lại.',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-warranty',
      title: 'Tab "Bảo hành"',
      sections: [
        HelpSection('Thiết bị bàn giao & serial', [
          'Thiết bị bàn giao chia theo đợt, mỗi thiết bị gắn với một dòng bảng giá (tên + thời hạn bảo hành lấy từ bảng giá).',
          'Nhập serial: dán nhiều serial cùng lúc (mỗi dòng một serial) hoặc bấm biểu tượng quét để quét mã vạch/QR bằng camera.',
          'Serial là duy nhất trên toàn hệ thống (mỗi phía nhập/bán); app báo nếu trùng.',
        ]),
        HelpSection('Case bảo hành', [
          'Tạo case khi khách báo lỗi: chọn thiết bị, mô tả, người xử lý; ghi nhật ký xử lý từng bước tới khi đóng case.',
          'Thay thế serial (đổi máy) giữ lại lịch sử thay thế để tra cứu sau.',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-guarantee',
      title: 'Tab "Bảo lãnh"',
      sections: [
        HelpSection('Màn hình thể hiện gì?', [
          'Các thư bảo lãnh (dự thầu, thực hiện HĐ, tạm ứng, bảo hành) với ngân hàng, số tiền, ngày hiệu lực và ngày hết hạn.',
          'Bảo lãnh sắp hết hạn được tô cảnh báo để kịp gia hạn hoặc thu hồi. Chạm để sửa, "+" để thêm.',
        ]),
      ],
    ),
    HelpPage(
      id: 'contract-tasks',
      title: 'Tab "Công việc triển khai"',
      sections: [
        HelpSection('Theo dõi công việc', [
          'Danh sách công việc của hợp đồng (có việc con nhiều cấp) với người thực hiện, ngày bắt đầu/kết thúc, trạng thái.',
          'Việc "Chờ" tự chuyển "Đang thực hiện" khi tới ngày bắt đầu hoặc khi bước trước xong.',
          'Chạm một việc để mở chi tiết + dòng thời gian trao đổi (báo cáo, chỉ đạo, ảnh, tệp).',
        ]),
        HelpSection('Báo hoàn thành & duyệt', [
          'Người được giao bấm "Hoàn thành" → việc chuyển "chờ duyệt ⏳". Người giao việc / PM / Trưởng phòng duyệt hoặc trả lại kèm lý do.',
          'Chuyển việc cho người khác bằng "Chuyển việc" — lịch sử chuyển được lưu lại.',
          'Bài trao đổi chỉ người viết xoá được trong 3 phút đầu; sau đó chỉ quản trị xoá được.',
        ]),
      ],
    ),
  ],
);

const helpContractIn = HelpGroup(
  id: 'contract-in',
  icon: Icons.call_received,
  title: 'Hợp đồng nhập (mua hàng)',
  perm: 'module.contracts.view',
  pages: [
    HelpPage(
      id: 'cin-list',
      title: 'Danh sách hợp đồng nhập',
      sections: [
        HelpSection('Mở & tạo', [
          'Trong hợp đồng bán, mở tab "Hợp đồng nhập" để thấy các hợp đồng mua hàng phục vụ hợp đồng bán đó (kể cả HĐ nhập "dùng chung" cho nhiều HĐ bán).',
          'PM hoặc người phụ trách xuất nhập khẩu của hợp đồng bán bấm "+" để tạo hợp đồng nhập: chọn nhà cung cấp, số HĐ, ngày ký, loại tiền.',
          'Chỉ người tạo hợp đồng nhập (và quản trị) được sửa nó.',
        ]),
      ],
    ),
    HelpPage(
      id: 'cin-info',
      title: 'Thông tin & Tài liệu',
      sections: [
        HelpSection('Thông tin', [
          'Thông tin chung của hợp đồng nhập; có thể gắn thêm hợp đồng bán khác mà hợp đồng nhập này cũng cung cấp hàng.',
          'Không bỏ được hợp đồng bán đã có hàng gắn ở "Theo dõi nhập hàng".',
        ]),
      ],
    ),
    HelpPage(
      id: 'cin-documents',
      title: 'Tab "Tài liệu"',
      sections: [
        HelpSection('Cách dùng', ['Giống tab Tài liệu của hợp đồng bán: thư mục + tệp, chạm để mở, "+" để thêm.']),
      ],
    ),
    HelpPage(
      id: 'cin-pricing',
      title: 'Tab "Bảng giá mua"',
      sections: [
        HelpSection('Cách dùng', [
          'Danh sách hàng mua với số lượng, đơn giá (theo loại tiền của HĐ nhập).',
          'Cột "Nhập cho": chọn dòng hàng bán mà hàng mua này cung cấp — từ đó tab "Theo dõi nhập hàng" bên HĐ bán đổi màu.',
        ]),
      ],
    ),
    HelpPage(
      id: 'cin-delivery',
      title: 'Tab "Nhận hàng" & "Quản lý Serial"',
      sections: [
        HelpSection('Nhận hàng', [
          'Mỗi đợt nhận hàng gồm ngày, các dòng hàng và số lượng thực nhận.',
          'Nhập serial cho hàng nhận: dán nhiều serial một lượt hoặc quét mã bằng camera.',
        ]),
        HelpSection('Quản lý Serial', ['Tra toàn bộ serial đã nhận, thêm linh kiện con cho máy, thay thế serial (đổi hàng với NCC).']),
      ],
    ),
    HelpPage(
      id: 'cin-serials',
      title: 'Tab "Quản lý Serial"',
      sections: [
        HelpSection('Cách dùng', ['Xem phần "Nhận hàng & Quản lý Serial" ở trên.']),
      ],
    ),
    HelpPage(
      id: 'cin-payment',
      title: 'Tab "Thanh toán"',
      sections: [
        HelpSection('Cách dùng', [
          'Các khoản phải trả nhà cung cấp, bên trong là các đợt đã thanh toán — giống tab Công nợ của HĐ bán nhưng chiều ngược lại.',
          'Mục "Chưa gắn khoản" chứa các đợt thanh toán cũ chưa thuộc khoản phải trả nào — chạm để gắn vào đúng khoản.',
        ]),
      ],
    ),
    HelpPage(
      id: 'cin-progress',
      title: 'Tab "Tiến độ theo BB"',
      sections: [
        HelpSection('Cách dùng', ['Giống tab Tiến độ theo biên bản của HĐ bán, áp cho các mốc với nhà cung cấp.']),
      ],
    ),
    HelpPage(
      id: 'cin-warranty',
      title: 'Tab "Bảo hành NCC"',
      sections: [
        HelpSection('Cách dùng', [
          'Thời hạn bảo hành nhà cung cấp cho từng hàng; tạo yêu cầu bảo hành gửi NCC khi hàng lỗi và theo dõi tới khi xong.',
        ]),
      ],
    ),
    HelpPage(
      id: 'cin-guarantee',
      title: 'Tab "Bảo lãnh"',
      sections: [
        HelpSection('Cách dùng', ['Các thư bảo lãnh liên quan tới hợp đồng nhập; sắp hết hạn được tô cảnh báo.']),
      ],
    ),
    HelpPage(
      id: 'cin-customs',
      title: 'Tab "Xuất nhập khẩu"',
      sections: [
        HelpSection('Cách dùng', ['Thông tin tờ khai, ETD (ngày đi) / ETA (ngày đến), cảng, thuế… cho hàng nhập khẩu.']),
      ],
    ),
    HelpPage(
      id: 'cin-logistics',
      title: 'Tab "Theo dõi logistics"',
      sections: [
        HelpSection('Cách dùng', ['Các cập nhật vận chuyển theo thời gian (đã xuất kho, đang trên đường, đã về cảng…), mới nhất ở trên.']),
      ],
    ),
  ],
);
