// Nhóm hướng dẫn: Công việc phòng, Kế hoạch đấu thầu, Đề xuất & phê duyệt.

export const DEPTWORK_GROUP = {
  id: 'deptwork',
  icon: '🗂️',
  title: 'Công việc — Dự án và chuyển giao công nghệ',
  perm: 'module.deptwork.view',
  pages: [
    {
      id: 'dw-board',
      title: 'Mục "Bảng công việc"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Vào menu Công việc → "Dự án và chuyển giao công nghệ". Cột trái có các mục: Bảng công việc, Báo cáo, Nhật ký công việc, Năng lực; Trưởng/Phó ban và quản trị viên có thêm mục Thống kê.',
            '"Bảng công việc" liệt kê các đầu việc: mã đầu việc, tên việc, người nhận, ngày bắt đầu, hạn, trạng thái.',
            'AI XEM ĐƯỢC GÌ: nhân viên chỉ thấy việc đang giao cho mình (kể cả việc vừa được chuyển đến, đang chờ nhận) và việc mình tạo, kèm mọi việc con bên dưới. Người chỉ làm việc con thì thấy TÊN việc cha, không mở được việc cha. Trưởng ban, Phó ban và quản trị viên thấy việc của cả ban.',
            'Dưới ngày bắt đầu có số ngày: "đã N ngày" là việc chưa xong, tính đến hôm nay; "làm trong N ngày" là việc đã xong. Tính cả ngày đầu và ngày cuối.',
            'Dưới tên việc hiện chỉ đạo/quyết định mới nhất và báo cáo mới nhất, kèm ngày đăng.',
          ],
        },
        {
          heading: 'Tìm việc',
          items: [
            'Gõ vào ô tìm kiếm phía trên bảng: tên việc, mã đầu việc (số gói thầu), tên khách hàng, người nhận hoặc mô tả. Gõ một phần, không cần dấu hay viết hoa.',
            'Gõ trúng tên việc cha thì hiện luôn các việc con của nó. Gõ trúng việc con thì việc cha hiện mờ phía trên để biết việc con thuộc đâu.',
            'Ô tìm kiếm dùng chung với các bộ lọc. Không thấy việc cần tìm thì chọn lại "Tất cả" và "Mọi thời gian".',
          ],
        },
        {
          heading: 'Lọc việc theo tuần, tháng',
          items: [
            'Bốn nút Tất cả / Chờ xử lý / Đang thực hiện / Hoàn thành lọc theo trạng thái.',
            'Ô "Mọi thời gian" bên cạnh để chọn kỳ: Tuần này, Tuần trước, Tháng này, hoặc "Khoảng ngày…" để tự chọn từ ngày đến ngày. Tuần tính từ thứ Hai đến Chủ nhật.',
            'Chọn kỳ xong, bảng hiện chung cả việc đã hoàn thành và việc đang thực hiện trong kỳ, xem cột "Trạng thái" để biết việc nào đã xong. Chỉ muốn xem một loại thì bấm nút "Hoàn thành" hoặc "Đang thực hiện". Cần làm báo cáo tuần thì dùng mục "Báo cáo" ở cột trái: có thêm việc chờ xử lý, nội dung báo cáo và nút xuất Excel. Việc con vẫn thụt dưới việc cha.',
            'Số "N việc" cạnh khoảng ngày là số đầu việc đang hiện: việc cha có việc con bên dưới chỉ là tiêu đề, không đếm.',
            'Việc đang chờ xác nhận vẫn tính là đã hoàn thành, có dấu ⏳. Việc Chờ xử lý và việc Hủy không tính vào kỳ.',
            'Khi xem kỳ đã qua: việc lúc đó đang làm, sau này mới xong, vẫn được tính là đang thực hiện trong kỳ đó (nút "Đang thực hiện"), dù cột "Trạng thái" ghi trạng thái hiện nay.',
          ],
        },
        {
          heading: 'Cách thao tác',
          items: [
            'Trưởng phòng/Phó phòng thêm việc và giao cho thành viên; thành viên cập nhật trạng thái việc của mình.',
            'Khi thêm việc: "Ngày bắt đầu" mặc định là hôm nay và không được sau thời hạn hoàn thành; "Mã đầu việc / số gói thầu" không bắt buộc, nhiều việc được trùng mã.',
            'Nhân viên tự tạo việc khách hàng thì điền ngày bắt đầu và mã ngay lúc tạo. Tạo xong chỉ Trưởng/Phó ban và quản trị viên sửa được.',
            'Muốn đổi người nhận hoặc nhóm trưởng: Trưởng/Phó ban bấm "Sửa", tích hoặc bỏ tích ở mục "Giao cho" rồi lưu. Người mới và người bị bỏ đều được báo; người bị bỏ không còn xem được việc đó nữa (trừ khi họ là người tạo việc).',
            'Việc DÀI HẠN (vài tháng đến cả năm, ví dụ một gói thầu từ chuẩn bị, làm hồ sơ, ký hợp đồng đến thi công): tạo MỘT đầu việc, đăng "Báo cáo" vào dòng thời gian mỗi khi có tiến triển. Phần nào cần giao riêng cho người khác thì tạo VIỆC CON trong việc đó, đừng tạo việc rời.',
            'Bấm vào một việc để mở ngăn chi tiết: xem người GIAO việc, hạn hoàn thành, người nhận, trao đổi theo dòng thời gian, đính kèm tệp, xem lịch sử.',
            'Việc có trao đổi mới chưa đọc tô nền hổ phách — đọc xong nền trở lại bình thường.',
          ],
        },
        {
          heading: 'Việc cha, việc con',
          items: [
            'Một việc lớn chia được thành việc con, việc con chia tiếp thành việc cháu — tối đa 3 cấp. Mỗi việc con có người nhận, hạn, trạng thái, tệp và dòng thời gian riêng. Ví dụ: việc cha "Cải tạo phòng máy", việc con "Tháo điều hòa", "Giám sát thi công".',
            'THÊM VIỆC CON: bấm vào tên việc cha để mở ngăn chi tiết → mục "Việc con" → "+ Thêm việc con" → điền tên, chọn người ở "Giao cho" → Tạo việc. Nhân viên không chọn ai thì việc giao cho chính mình.',
            'AI THÊM ĐƯỢC: mọi người đã nhận việc cha, người tạo việc cha, nhóm trưởng của việc cấp trên, Trưởng/Phó ban và quản trị viên. Giao được cho bất kỳ ai trong ban.',
            'GOM VIỆC ĐÃ CÓ: Trưởng/Phó ban bấm "Sửa" ở việc cần gom, chọn việc cha ở ô "Thuộc việc cha" rồi lưu. Bấm × ở ô đó để tách ra thành việc riêng.',
            'Trên bảng, việc con thụt vào dưới việc cha; bấm mũi tên ▾ để thu gọn, ▸ để mở lại. "Việc con 2/5" nghĩa là đã xong 2 trong 5 việc con (không tính việc Hủy).',
            'Còn việc con chưa xong (kể cả đang chờ xác nhận) thì KHÔNG báo hoàn thành việc cha được; vì vậy ô trạng thái của việc cha tạm ẩn. Việc con xong hết thì ô hiện lại, người cầm việc cha chọn "Hoàn thành" ở đó để báo xong.',
            'Việc con đã xong mà mở lại thì việc cha đã hoàn thành cũng tự quay về "Đang thực hiện".',
            'CHUYỂN GIAI ĐOẠN (ví dụ trúng thầu, chuyển sang thi công): đừng báo hoàn thành việc cha. Mở việc cha → "Chuyển việc" cho người phụ trách giai đoạn sau; người đó bấm "Chấp nhận" là thêm và giao việc con tiếp được. Người chuyển đi không còn thấy việc, trừ khi là người tạo việc hoặc Trưởng/Phó ban.',
            'Việc cha đã hoàn thành hoặc hủy thì phải đổi về "Đang thực hiện" mới thêm được việc con. Việc còn việc con thì không xóa được.',
          ],
        },
        {
          heading: 'Báo hoàn thành và xác nhận kết quả',
          items: [
            'NGƯỜI ĐƯỢC GIAO (mọi người trong nhóm nhận việc, không riêng nhóm trưởng): làm xong thì chọn "Hoàn thành" ở ô trạng thái của dòng việc.',
            'Việc sẽ hiện thêm dấu ⏳ "chờ xác nhận" — đã báo xong nhưng người giao việc chưa kiểm tra. Đưa chuột vào dấu ⏳ để xem ai báo, lúc nào.',
            'NGƯỜI GIAO VIỆC (và nhóm trưởng việc cha, Trưởng/Phó phòng, quản trị viên) thấy 2 nút cạnh dấu ⏳: ✔ xác nhận hoàn thành, ✘ chưa đạt. Trên điện thoại thì bấm vào việc để mở ngăn chi tiết rồi bấm nút ở đó.',
            'Bấm ✘ Chưa đạt thì BẮT BUỘC gõ lý do: việc quay lại "Đang thực hiện", lý do được ghi vào dòng thời gian trao đổi của việc và người thực hiện nhận thông báo Telegram kèm nội dung.',
            'Việc từng bị trả lại hiện dòng đỏ "Bị trả lại N lần — lý do gần nhất..." trong ngăn chi tiết.',
            'Người tự giao việc cho mình, hoặc Trưởng/Phó phòng đổi trạng thái, thì chọn "Hoàn thành" là chốt luôn — không qua bước xác nhận.',
          ],
        },
      ],
    },
    {
      id: 'dw-report',
      title: 'Mục "Báo cáo"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Danh sách việc của kỳ từ ngày A đến ngày B, gồm cả việc đã xong và chưa xong, dùng làm báo cáo tuần, tháng.',
            'Tất cả nằm chung một bảng, đánh số liên tục, việc gần hạn xếp trước. Xem cột "Tình trạng" và "Hoàn thành" để biết việc nào đã xong.',
            'Nhân viên thấy việc của mình; Trưởng ban, Phó ban và quản trị viên thấy việc của cả ban.',
          ],
        },
        {
          heading: 'Cách làm báo cáo',
          items: [
            'Bước 1: chọn "Kỳ báo cáo": Tuần này, Tuần trước, Tháng này, hoặc "Khoảng ngày…" rồi nhập từ ngày và đến ngày.',
            'Bước 2: Trưởng/Phó ban muốn xem riêng một người thì chọn tên ở ô "Nhân viên".',
            'Bước 3: xem ngay trên màn hình, hoặc bấm "Xuất Excel" để tải tệp về. Nút này chỉ có trên máy tính.',
            'Bấm vào tên việc để mở chi tiết. Bấm chuột phải (điện thoại: ấn giữ) vào một dòng để sao chép thông tin.',
          ],
        },
        {
          heading: 'Ý nghĩa các cột',
          items: [
            '"Tình trạng": Đã xong, Xong trễ N ngày, Đang làm, Chờ xử lý hoặc Quá hạn N ngày. Kỳ đã qua thì tính theo ngày cuối kỳ, kỳ chưa hết thì tính đến hôm nay. "chờ xác nhận" là đã báo xong nhưng người giao việc chưa kiểm tra.',
            '"Báo cáo trong kỳ": các nội dung loại "Báo cáo" đăng trong kỳ ở dòng thời gian của việc. Muốn cột này có nội dung thì mở việc → "+ Thêm nội dung" → chọn loại "Báo cáo" rồi gửi. Loại "Trao đổi" không được đưa vào.',
            'Việc cha có việc con hiện bên dưới chỉ là tiêu đề nên không đánh số thứ tự; dòng mờ là việc cha không thuộc kỳ báo cáo.',
            'Không tính việc Hủy, và không tính việc có ngày bắt đầu sau kỳ báo cáo.',
          ],
        },
      ],
    },
    {
      id: 'dw-logs',
      title: 'Mục "Nhật ký công việc"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Nhật ký hàng ngày của phòng, chia theo khung giờ: Đêm hôm trước / Sáng / Chiều / Buổi tối.',
            'Mỗi ghi chép có phân loại: Báo cáo, Chỉ đạo, Quyết định, Trao đổi — để sau này lọc tìm lại.',
          ],
        },
        {
          heading: 'Cách ghi nhật ký',
          items: [
            'Chọn ngày, bấm thêm vào khung giờ tương ứng, chọn phân loại rồi gõ nội dung.',
            'Xem lại ngày cũ bằng cách đổi ngày ở bộ chọn phía trên.',
          ],
        },
      ],
    },
    {
      id: 'dw-capacity',
      title: 'Mục "Năng lực"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Bảng tổng hợp KHỐI LƯỢNG VIỆC theo từng người trong phòng: ai đang cầm bao nhiêu việc, tình trạng ra sao.',
            'Trưởng phòng dùng để cân đối — thấy ai quá tải thì san việc, ai trống thì giao thêm.',
          ],
        },
      ],
    },
    {
      id: 'dw-stats',
      title: 'Mục "Thống kê"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Chỉ Trưởng ban, Phó ban và quản trị viên thấy mục này. Chọn NĂM ở phía trên để xem năm đó ban có bao nhiêu đầu việc và mỗi người làm bao nhiêu việc.',
            'Các ô trên cùng là số của cả ban; bảng bên dưới là số của từng nhân viên.',
            'Tổng = Đã xong + Đang làm + Chờ xử lý. "Quá hạn" là phần việc chưa xong đã qua hạn, nằm sẵn trong Đang làm và Chờ xử lý.',
            'Bấm vào một con số để xem danh sách việc tương ứng, bấm tiếp vào tên việc để mở chi tiết.',
          ],
        },
        {
          heading: 'Cách tính',
          items: [
            'Việc được tính vào một năm nếu thời gian làm (từ ngày bắt đầu đến ngày hoàn thành) có chạm năm đó, nên việc kéo dài hai năm được tính ở cả hai năm. Không tính việc Hủy.',
            'Việc giao nhiều người thì tính cho từng người, còn tổng của ban chỉ đếm một lần. Vì vậy cộng cột nhân viên có thể lớn hơn tổng.',
            'Việc cha và mỗi việc con đều đếm là một việc, tính cho người nhận của chính việc đó. Ô Tổng ghi rõ có bao nhiêu việc con.',
            'Năm đã qua tính theo tình trạng cuối năm đó: việc sang năm sau mới xong thì ở năm trước vẫn là "Đang làm".',
          ],
        },
      ],
    },
  ],
}

export const TENDER_GROUP = {
  id: 'tender',
  icon: '📑',
  title: 'Kế hoạch đấu thầu',
  perm: 'module.tender.view',
  pages: [
    {
      id: 'td-list',
      title: 'Danh sách gói thầu',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Vào menu Công việc → "Kế hoạch đấu thầu": bảng các gói thầu đang theo dõi — tên gói, chủ đầu tư, hạn nộp hồ sơ, trạng thái.',
            'Bấm một gói để mở trang chi tiết với các tab: Thông tin chung, Hồ sơ mời thầu, Checklist công việc, Review & Comment, Lịch sử, Kết quả dự thầu.',
          ],
        },
        {
          heading: 'Thêm gói thầu',
          items: [
            'Bấm nút thêm gói, nhập tên gói, chọn CHỦ ĐẦU TƯ từ danh mục khách hàng, hạn nộp thầu... rồi lưu.',
          ],
        },
      ],
    },
    {
      id: 'td-info',
      title: 'Tab "Thông tin chung"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Thông tin gói: chủ đầu tư, hạn nộp, hình thức, và DỰ TOÁN (hỗ trợ nhiều loại tiền tệ).',
            'Gói lớn có thể chia thành nhiều LÔ — dự toán và kết quả dự thầu theo dõi riêng từng lô.',
          ],
        },
      ],
    },
    {
      id: 'td-invitation',
      title: 'Tab "Hồ sơ mời thầu"',
      sections: [
        {
          heading: 'Cách dùng',
          items: [
            'Nơi lưu các tài liệu ĐẦU VÀO của gói: hồ sơ mời thầu, bản vẽ, phụ lục do chủ đầu tư phát hành.',
            'Tải tệp lên để cả nhóm cùng tra cứu khi làm hồ sơ dự thầu.',
          ],
        },
      ],
    },
    {
      id: 'td-checklist',
      title: 'Tab "Checklist công việc"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Danh sách các ĐẦU VIỆC phải hoàn thành để nộp được hồ sơ dự thầu (đơn dự thầu, bảo lãnh, hồ sơ năng lực, phương án kỹ thuật...), mỗi đầu việc có người được giao và trạng thái.',
            'Trạng thái mỗi đầu việc: Đang thực hiện → Chờ review → Chờ sửa (nếu bị yêu cầu làm lại) → Sẵn sàng in/ký.',
          ],
        },
        {
          heading: 'Cách dùng',
          items: [
            'Bấm "Áp dụng mẫu" để sinh nhanh danh sách đầu việc từ MẪU CHECKLIST dùng chung (mẫu do trưởng ban soạn, dùng lại cho mọi gói).',
            'Giao từng đầu việc cho thành viên; người được giao vào trang việc của mình để nộp tệp sản phẩm (hỗ trợ cả thư mục).',
            'Người được giao mở gói từ trang riêng có 2 tab: tài liệu gói (để đọc) và chỗ nộp sản phẩm của mình.',
            'Bấm vào TÊN đầu việc để mở ngăn chi tiết bên phải: thông tin tóm tắt + DÒNG THỜI GIAN trao đổi (báo cáo · chỉ đạo · quyết định · trao đổi), dán được ảnh trực tiếp bằng Ctrl+V (trên điện thoại có nút 📷 chụp ảnh thẳng từ camera). Mục MỚI NHẤT nằm trên cùng và ô "+ Thêm nội dung" ở ngay đầu — không phải cuộn xuống đáy. Người liên quan (người tạo, người được giao, người làm thầu, trưởng phòng) được báo Telegram khi có mục mới.',
          ],
        },
      ],
    },
    {
      id: 'td-review',
      title: 'Tab "Review & Comment"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Nơi người review kiểm tra TỪNG ĐẦU VIỆC đã nộp: xem tệp, viết nhận xét, duyệt hoặc yêu cầu làm lại.',
          ],
        },
        {
          heading: 'Quy trình duyệt',
          items: [
            'Yêu cầu làm lại phải kèm LÝ DO; hệ thống đếm số lần sửa của từng đầu việc.',
            'Khi có bản thay thế: bản gốc KHÔNG bị xóa — người duyệt đánh dấu bản nào bị loại/được thay, rồi gửi trưởng ban duyệt lần cuối.',
            'Đầu việc đạt sẽ chuyển "Sẵn sàng in/ký" — đủ hết là gói sẵn sàng nộp.',
          ],
        },
      ],
    },
    {
      id: 'td-activity',
      title: 'Tab "Lịch sử"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Dòng thời gian mọi hoạt động trên gói: ai giao việc, ai nộp bản mới, ai duyệt/yêu cầu sửa, lúc nào — chỉ xem, để đối chiếu khi cần.',
          ],
        },
      ],
    },
    {
      id: 'td-bidders',
      title: 'Tab "Kết quả dự thầu"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Sau khi mở thầu: nhập các NHÀ THẦU THAM DỰ và giá dự thầu của họ THEO TỪNG LÔ.',
            'Hệ thống tự XẾP HẠNG GIÁ từng lô — thấy ngay mình đứng thứ mấy, chênh bao nhiêu so với đối thủ.',
            'Ghi kết quả cuối cùng (trúng/trượt) để thống kê tỷ lệ trúng thầu trên bảng điều khiển.',
          ],
        },
      ],
    },
  ],
}

export const APPROVALS_GROUP = {
  id: 'approvals',
  icon: '✅',
  title: 'Đề xuất & phê duyệt',
  perm: 'module.approvals.view',
  pages: [
    {
      id: 'ap-my',
      title: 'Mục "Đơn của tôi" — gửi một đề xuất',
      sections: [
        {
          heading: 'Cách gửi đề xuất',
          items: [
            'Vào menu "Đề xuất" → mục "Đơn của tôi" → bấm nút tạo đơn.',
            'Chọn LOẠI ĐƠN (mua sắm, thanh toán, nghỉ phép... — tùy công ty cấu hình) và điền các trường của mẫu.',
            'Bấm GỬI để đơn vào luồng duyệt. Đơn lưu nháp thì chưa ai thấy — trạng thái "Nháp".',
            'Trạng thái đơn: Nháp → Chờ duyệt → Đã duyệt hoặc Từ chối; bạn cũng có thể tự hủy đơn ("Đã hủy").',
            'Bấm vào đơn để xem đang chờ ở bước nào, ai đã duyệt, ai đang cầm.',
          ],
        },
        {
          heading: 'Lưu ý về luồng duyệt',
          items: [
            'Mỗi loại đơn có sẵn các bước duyệt; bước có thể kèm điều kiện theo CHỨC DANH người gửi — bước không áp dụng với bạn sẽ tự bỏ qua.',
            'Người duyệt nhận thông báo Telegram và thấy badge 🔔 trên menu.',
          ],
        },
      ],
    },
    {
      id: 'ap-inbox',
      title: 'Mục "Chờ tôi duyệt" — xử lý đơn',
      sections: [
        {
          heading: 'Cách duyệt',
          items: [
            'Mục "Chờ tôi duyệt" liệt kê các đơn đang đợi CHÍNH BẠN quyết định (menu "Đề xuất" hiện 🔔 kèm số lượng).',
            'Bấm vào đơn, đọc nội dung và tệp đính kèm, rồi bấm Duyệt hoặc Từ chối (từ chối nên ghi lý do).',
            'Duyệt xong, đơn tự chuyển sang bước tiếp theo hoặc hoàn tất; người gửi được báo qua Telegram.',
          ],
        },
      ],
    },
    {
      id: 'ap-other',
      title: 'Mục "Sắp đến lượt tôi" & "Tôi theo dõi"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            '"Sắp đến lượt tôi": đơn đang ở bước trước bạn — chưa cần làm gì, nhưng biết trước sắp tới lượt mình.',
            '"Tôi theo dõi": các đơn bạn liên quan (được thêm là người theo dõi) — chỉ xem tiến trình, không phải duyệt.',
          ],
        },
      ],
    },
    {
      id: 'ap-admin',
      title: 'Quản trị: "Tất cả đề xuất" & "Loại đơn"',
      sections: [
        {
          heading: 'Dành cho quản trị viên',
          items: [
            '"Tất cả đề xuất": xem mọi đơn trong hệ thống, phục vụ tra soát.',
            '"Loại đơn": thiết kế mẫu đơn — thêm các trường (văn bản, số, số tiền, ngày, khoảng ngày, chọn một, có/không, nhân viên, tệp đính kèm, bảng nhiều dòng) và cấu hình các bước duyệt kèm điều kiện chức danh.',
          ],
        },
      ],
    },
  ],
}
