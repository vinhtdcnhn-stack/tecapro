// Nhóm hướng dẫn: Công việc — Ban Kỹ thuật (module riêng, tách khỏi Công việc phòng của ban Dự án & CGCN).

export const TECHWORK_GROUP = {
  id: 'techwork',
  icon: '🛠️',
  title: 'Công việc — Kỹ thuật',
  perm: 'module.techwork.view',
  pages: [
    {
      id: 'tw-board',
      title: 'Mục "Bảng công việc"',
      sections: [
        {
          heading: 'Màn hình thể hiện gì?',
          items: [
            'Vào menu Công việc → "Kỹ thuật". Cột trái có các mục: Bảng công việc, Báo cáo, Nhật ký công việc, Năng lực; Trưởng/Phó ban và quản trị viên có thêm mục Thống kê.',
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
      id: 'tw-report',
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
      id: 'tw-logs',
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
      id: 'tw-capacity',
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
      id: 'tw-stats',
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
