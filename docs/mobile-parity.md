# Checklist chuyển tính năng lên app mobile (Flutter)

Theo dõi độ phủ tính năng giữa **web** và **app mobile** (`mobile/`). App phải có đủ mọi
tính năng web, **trừ nhập/xuất Excel**. Có 2 bố cục: điện thoại (< 600dp: thẻ + sheet) và
tablet (≥ 600dp: bảng / danh sách–chi tiết).

**Ký hiệu:** ☐ chưa làm · ◐ đang làm · ☑ xong cả điện thoại + tablet · ⛔ không làm trên app

**Quy tắc đồng bộ:** thêm/sửa/xóa endpoint hoặc màn hình ở web → cập nhật file này trong
cùng task (thêm dòng ☐ mới, hoặc đánh dấu màn app cần sửa). Phần endpoint sinh ban đầu từ
`server/routes/*.js` ngày 2026-11-26 (411 endpoint, 10 endpoint Excel loại trừ).

## Nền tảng (GĐ0–GĐ1)

| Hạng mục | GĐ | Trạng thái |
|---|---|---|
| Backend: login `client:'mobile'` trả token Bearer (hạn `MOBILE_TOKEN_TTL_DAYS`) | GĐ0 | ☑ |
| Backend: logout thu hồi token Bearer | GĐ0 | ☑ |
| Backend: bảng `device_token` (migration 111) + `POST/DELETE /api/devices` | GĐ0 | ☑ (local; CẦN ÁP VPS) |
| Backend: `services/push.js` (FCM HTTP v1) nối vào `notifyUsers/notifyAction/notifyInfo/notifyHeads` | GĐ0 | ☑ |
| Backend: `/api/health` trả `minMobileVersion` (`MOBILE_MIN_VERSION`) | GĐ0 | ☑ |
| Backend: bổ sung `opts.link` cho các chỗ gọi notify (bấm thông báo mở đúng màn) | GĐ1 | ☑ (mọi lời gọi hiện có; dựng link qua `server/services/notifyLinks.js`) |
| Backend: số badge icon app (tổng chưa đọc + chờ duyệt) | GĐ2 | ☑ (push.js gửi `badge` = ct+dw+tn+inbox theo từng người; app cập nhật từ long-poll `/live/poll` khi đang mở) |
| App: khung project, theme theo `brand.json`, chọn server theo doanh nghiệp | GĐ1 | ☑ |
| App: đăng nhập, lưu token secure storage, tự đăng xuất khi 401 | GĐ1 | ☑ |
| App: nạp chứng chỉ mTLS `.p12` | GĐ1 | ◐ (code xong; chưa thử với chứng chỉ thật của Viettel) |
| App: push FCM (2 kênh "Cần xử lý"/"Thông tin"), bấm mở deep link | GĐ1 | ◐ (code xong; chờ google-services.json để test thật) |
| App: lớp API dio (401/409 xung đột/423 HĐ khóa/304 ETag) | GĐ1 | ☑ (`api.get(..., conditional: true)`; bật cho từng endpoint đã có ETag khi làm màn) |
| App: menu theo RBAC (`/auth/me` → permissions) | GĐ1 | ☑ |
| App: widget chung — DateInput dd/mm/yyyy, MoneyInput, bảng↔thẻ+sheet (AdaptiveTable/showRecordSheet), EditGuard, CopyMenu (ấn giữ), dòng thời gian, mở tệp (tải kèm token), quét serial, AsyncView/lỗi/xác nhận | GĐ1 | ☑ (`lib/core/ui/`, `lib/core/files/`) |
| App: cây thư mục/tệp (Tài liệu HĐ, tệp sản phẩm đầu việc thầu) | GĐ3 | ☑ (`DocumentsBrowser(resource: …)` dùng chung) |
| App: panel ❓ Hướng dẫn | GĐ8 | ☑ `features/help/` — mở đúng trang theo route/tab đang xem (`helpPageFor` + `helpScreenHint`), tìm không dấu, lọc theo quyền; nút ❓ trên AppBar shell + các màn đẩy (HelpButton) |
| App: kiểm tra `minMobileVersion` → buộc cập nhật | GĐ1 | ☑ |
| iOS: build (Mac/Codemagic), APNs key, test .p12/Keychain, phát hành | GĐ8 | ☐ |

## Màn hình

| Module | Màn hình / tab | GĐ | Trạng thái |
|---|---|---|---|
| Chung | Đăng nhập (kèm nạp chứng chỉ mTLS ngay màn đăng nhập) ☑ · Máy chủ CỐ ĐỊNH cnhn.tecapro.com.vn (bỏ màn Chọn máy chủ; dev: `--dart-define=QLDA_SERVER=…`) ☑ · Cài đặt (máy chủ, chứng chỉ, đăng xuất) ☑ · Header tra cứu deep-link · ❓ Hướng dẫn · Đổi mật khẩu · Telegram cá nhân | GĐ1 | ◐ |
| Trang chủ | HomePage · DashSwitcher · Dashboard điều hành (lọc năm, xem tại thời điểm) | GĐ2 | ☑ (`features/home/`; 12 thẻ KPI + 9 màn chi tiết) |
| Trang chủ | PMDashboard · AssigneeDashboard · UnreadDashboard · DeptWorkDashboard · TenderDashboard · AccountingDashboard · TrackingTable | GĐ2 | ☑ (Kế toán: tổng quan + lối vào 7 báo cáo `/ke-toan/:report`) |
| HĐ bán | Danh sách (cột tiền theo quyền, xem tất cả, ẩn/hiện cột) · Tạo/sửa HĐ | GĐ3 | ☑ (`features/contracts/list`, `form`) |
| HĐ bán | Tab Thông tin · Thành viên · Trạng thái / Hoàn thành-khóa | GĐ3 | ☑ (`detail/`) |
| HĐ bán | Tab Bảng giá (phân cấp zone/group/leaf, ×SL, mốc BH, khóa bảng giá) | GĐ3 | ☑ (`boq/`; chấm độ phủ + "Không cần nhập" trong menu ⋮; nhập Excel ⛔) |
| HĐ bán | Tab Theo dõi nhập hàng (độ phủ 🔴🟡🟢, đầu bán) | GĐ3 | ☑ (`supply/`) |
| HĐ bán | Tab Tiến độ / biên bản | GĐ3 | ☑ (`progress/` — dùng lại cho HĐ nhập ở GĐ4) |
| HĐ bán | Tab Công nợ (khoản phải thu, đợt thu, quy đổi VNĐ chỉ hiển thị) | GĐ3 | ☑ (`receivable/`; tiền về chưa gắn khoản chỉ hiện để xem) |
| HĐ bán | Tab Xuất hóa đơn (khóa đợt) | GĐ3 | ☑ (`invoice/`; "Gửi lệnh xuất HĐ" ở menu ⋮ đợt nháp → form công việc điền sẵn; nhập/xuất Excel ⛔) |
| HĐ bán | Tab Công việc (Gantt, việc con, chuyển việc, duyệt hoàn thành, drawer + dòng thời gian) | GĐ3 | ☑ (`tasks/`: cây + lọc + nhóm + ▲▼ dời thứ tự thay kéo-thả; Gantt chỉ xem; chi tiết = trang riêng, deep link `taskId`) |
| HĐ bán | Tab Tài liệu (cây thư mục, xem trước, tải lên) | GĐ3 | ☑ (`core/files/documents_browser.dart`; tải lên cả THƯ MỤC không có trên app — chỉ chọn nhiều tệp) |
| HĐ bán | Tab Bảo lãnh | GĐ3 | ☑ (`guarantee/guarantee_view.dart` — dùng lại cho HĐ nhập GĐ4) |
| HĐ bán | Tab Bảo hành / thiết bị / serial bàn giao (quét mã, linh kiện) | GĐ3 | ☑ (`features/contracts/warranty/`; 4 tab con theo `co.warranty.*.view`; không có nhập Excel / xuất serial bàn giao) |
| HĐ nhập | Danh sách trong HĐ bán · Tạo/sửa · Thông tin + nhập cho nhiều HĐ bán | GĐ4 | ☑ (`features/contracts/contract_in/`; deep link `inId`/`inTab`) |
| HĐ nhập | Tab Bảng giá · Serial · Giao hàng · Logistics · Hải quan | GĐ4 | ☑ (Bảng giá có "Nhập cho" đầu bán; Serial có "Gửi lệnh nhập serial"; nhập/xuất Excel ⛔) |
| HĐ nhập | Tab Phải trả / Thanh toán 2 tầng · Bảo lãnh · Bảo hành NCC · Tiến độ | GĐ4 | ☑ (Thanh toán: đợt TT nằm trong khoản + mục "chưa gắn khoản"; Bảo hành NCC: khởi tạo từ nhận hàng, nhập nhanh nhiều dòng, claim) |
| Công việc phòng | TaskBoard · TaskDetailDrawer + dòng thời gian · Bàn giao · Nhật ký · Báo cáo năng lực · Thống kê theo năm (quản lý) · tìm kiếm + lọc kỳ · việc cha/con 3 cấp (`dw_tree.dart`, `parent_id` — migration 113) · ☐ Báo cáo theo kỳ (ReportView) | GĐ5 | ☑ (còn Báo cáo theo kỳ) |
| Công việc Ban Kỹ thuật | Module riêng, bản sao của Công việc phòng (`features/techwork/`, web `src/components/techwork/`, quyền `module.techwork.view`, migration 114) · ☐ Báo cáo theo kỳ (ReportView) | GĐ5 | ☑ (còn Báo cáo theo kỳ; cần phát hành bản app mới) |
| Đề xuất | Hộp duyệt · Tạo/xem đề xuất · Danh sách · Quản trị biểu mẫu & quy trình | GĐ5 | ☑ |
| Đấu thầu | Danh sách · Thông tin · Lô + nhà thầu · Checklist + drawer · Review · Kết quả · Hoạt động · Báo cáo · Mẫu checklist · Việc thầu của tôi | GĐ5 | ☑ (Excel ⛔; mục "Việc thầu của tôi" mở qua `/viec-dau-thau/:itemId`) |
| Kế toán | Cảnh báo nợ · Tổng hợp công nợ · Phải thu · Phải trả · Doanh thu hóa đơn · Tiến độ thu · Báo cáo bảo hành | GĐ6 | ☑ (`/ke-toan/:report`, chip chuyển báo cáo; Excel ⛔) |
| Bảo hành | Tra cứu bảo hành (quét serial) | GĐ6 | ☑ (`/tracuu`, gồm thay thế serial 2 phía) |
| Quản trị | Người dùng (nghỉ việc) · Khách hàng · Nhà cung cấp · Phòng ban · Chức danh · Loại biên bản | GĐ7 | ☑ |
| Quản trị | Phân quyền (ma trận vị trí/phòng ban/vai trò HĐ, ghi đè người dùng) — app: chọn 1 cột → danh sách quyền tick | GĐ7 | ☑ |
| Quản trị | Nhật ký thay đổi · Chẩn đoán hiệu năng · Nhật ký Telegram · Góp ý · Sao lưu/Khôi phục | GĐ7 | ☑ |
| Tài khoản | Cài đặt → Đổi mật khẩu · Telegram Chat ID (gửi thử) | GĐ7 | ☑ |
| Hướng dẫn | Nội dung Hướng dẫn sử dụng cho app + nhóm "Ứng dụng di động" | GĐ8 | ☑ nội dung app ở `features/help/topics/*` (viết riêng cho chạm/ấn giữ, không Excel); web thêm nhóm `topics/mobileApp.js` (cài đặt, push, khác biệt với web) |

## Endpoint API

### Hệ thống / Tài khoản / Quản trị — GĐ1·GĐ7 (`index.js`, 38)

| Method | Path | Trạng thái |
|---|---|---|
| POST | `/api/auth/login` | ☑ |
| POST | `/api/auth/logout` | ☑ |
| GET | `/api/auth/me` | ☑ |
| POST | `/api/devices` | ☑ |
| DELETE | `/api/devices` | ☑ |
| GET | `/api/users` | ☑ |
| GET | `/api/users/:id` | ⛔ (web không gọi — danh sách đã đủ trường) |
| GET | `/api/me/:id` | ⛔ (web không gọi — danh sách đã đủ trường) |
| POST | `/api/users` | ☑ |
| PUT | `/api/users/:id/change-password` | ☑ |
| PUT | `/api/users/:id/telegram` | ☑ |
| POST | `/api/users/:id/test-telegram` | ☑ |
| PUT | `/api/users/:id` | ☑ |
| POST | `/api/users/check-email` | ☑ |
| POST | `/api/users/check-username` | ☑ |
| POST | `/api/users/check-employee-code` | ☑ |
| POST | `/api/users/test-telegram` | ☑ |
| GET | `/api/telegram-logs` | ☑ |
| GET | `/api/admin/backup` | ☑ |
| POST | `/api/admin/restore` | ☑ |
| POST | `/api/admin/uploads-backup` | ☑ |
| GET | `/api/admin/uploads-backup/status` | ☑ |
| GET | `/api/admin/uploads-backups` | ☑ |
| GET | `/api/admin/uploads-backups/download` | ⛔ (tệp .tar hàng chục GB — tải trên máy tính; app chỉ gói/xoá/khôi phục) |
| DELETE | `/api/admin/uploads-backups` | ☑ |
| POST | `/api/admin/uploads-restore` | ☑ |
| GET | `/api/feedback` | ☑ |
| POST | `/api/feedback` | ☑ |
| POST | `/api/feedback/:id/images` | ☑ |
| PUT | `/api/feedback/:id` | ☑ |
| DELETE | `/api/feedback/:id` | ☑ |
| GET | `/api/departments` | ☑ |
| POST | `/api/departments` | ☑ |
| PUT | `/api/departments/:id` | ☑ |
| GET | `/api/positions` | ☑ |
| POST | `/api/positions` | ☑ |
| PUT | `/api/positions/:id` | ☑ |
| GET | `/api/managers` | ☑ |

### Cảnh báo realtime (long-poll) — GĐ2 (`liveRoutes.js`, 1)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/live/poll` | ☑ |

### Dashboard — GĐ2 (`pmDashboardRoutes.js`, 5)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/pm/:userId/dashboard` | ☑ |
| GET | `/api/pm/:userId/assigned-tasks` | ☑ |
| PUT | `/api/pm/:userId/tracking` | ☑ |
| GET | `/api/pm/:userId/unread-inbox` | ☑ |
| GET | `/api/dept/:userId/work-dashboard` | ☑ |

### Kế toán & báo cáo — GĐ2·GĐ6 (`reportRoutes.js`, 12)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/reports/cashflow-summary` | ☑ |
| GET | `/api/reports/invoice-revenue` | ☑ |
| GET | `/api/reports/overdue-receivables` | ☑ |
| GET | `/api/reports/receivables` | ☑ |
| GET | `/api/reports/payables` | ☑ |
| GET | `/api/reports/progress-collection` | ☑ |
| GET | `/api/reports/debt-by-contract` | ☑ |
| GET | `/api/reports/debt-by-customer` | ☑ |
| GET | `/api/reports/warranty` | ☑ |
| GET | `/api/reports/overdue-tasks` | ☑ |
| GET | `/api/reports/contracts-asof` | ☑ |
| GET | `/api/reports/tender-overview` | ☑ |

### HĐ bán — chung — GĐ3 (`contractRoutes.js`, 8)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contracts` | ☑ |
| GET | `/api/contracts/search-items` | ☑ |
| GET | `/api/contracts/:id/my-permissions` | ☑ |
| GET | `/api/contracts/:id` | ☑ |
| POST | `/api/contracts/check-contract-no` | ☑ |
| POST | `/api/contracts` | ☑ |
| PUT | `/api/contracts/:id` | ☑ |
| PATCH | `/api/contracts/:id/status` | ☑ |

### Khách hàng — GĐ3·GĐ7 (`customerRoutes.js`, 5)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/customers` | ☑ |
| GET | `/api/customers/:id` | ⛔ (web không gọi — danh sách đã đủ trường) |
| POST | `/api/customers` | ☑ |
| PUT | `/api/customers/:id` | ☑ |
| POST | `/api/customers/check-code` | ⛔ (web không gọi) |

### Tài liệu (dùng chung HĐ bán/nhập/thầu) — GĐ3 (`documentRoutes.js`, 15)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contracts/:contractId/folders` | ☑ |
| POST | `/api/contracts/:contractId/folders` | ☑ |
| PUT | `/api/folders/:folderId` | ☑ |
| DELETE | `/api/folders/:folderId` | ☑ |
| GET | `/api/contracts/:contractId/files` | ☑ |
| GET | `/api/folders/:folderId/files` | ☑ |
| GET | `/api/folders/:folderId/download` | ☑ |
| POST | `/api/contracts/:contractId/files/upload` | ☑ |
| GET | `/api/files/:fileId/download` | ☑ (app mở/tải qua `/view`) |
| GET | `/api/files/:fileId/view` | ☑ |
| DELETE | `/api/files/:fileId` | ☑ |
| GET | `/api/contract-ins/:contractInId/folders` | ☑ |
| POST | `/api/contract-ins/:contractInId/folders` | ☑ |
| GET | `/api/contract-ins/:contractInId/files` | ☑ |
| POST | `/api/contract-ins/:contractInId/files/upload` | ☑ |

### HĐ bán — Bảng giá — GĐ3 (`boqRoutes.js`, 12)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/boq/template` | ⛔ Excel — không làm |
| GET | `/api/contracts/:contractId/boq` | ☑ |
| POST | `/api/contracts/:contractId/boq` | ☑ |
| POST | `/api/contracts/:contractId/boq/after/:refId` | ☑ |
| POST | `/api/contracts/:contractId/boq/reorder` | ☑ |
| POST | `/api/contracts/:contractId/boq/import` | ⛔ Excel — không làm |
| POST | `/api/contracts/:contractId/boq/save-import` | ⛔ Excel — không làm |
| PATCH | `/api/contracts/:contractId/boq-lock` | ☑ |
| PATCH | `/api/contracts/:contractId/boq-warranty-default` | ☑ |
| POST | `/api/boq/bulk-delete` | ☑ |
| PUT | `/api/boq/:id` | ☑ |
| DELETE | `/api/boq/:id` | ☑ |

### HĐ bán — Theo dõi nhập hàng — GĐ3 (`supplyCoverageRoutes.js`, 7)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contracts/:contractId/supply-coverage` | ☑ |
| GET | `/api/contracts/:contractId/supply-coverage/summary` | ☑ |
| PUT | `/api/boq/:id/no-import-needed` | ☑ |
| POST | `/api/contracts/:contractId/supply-slots` | ☑ |
| POST | `/api/contracts/:contractId/supply-slots/reorder` | — web cũng chưa dùng (chưa cần) |
| PUT | `/api/supply-slots/:id` | ☑ |
| DELETE | `/api/supply-slots/:id` | ☑ |

### HĐ bán — Tiến độ/biên bản — GĐ3 (`progressRoutes.js`, 12)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/bb-types` | ☑ |
| POST | `/api/bb-types` | ☑ |
| PUT | `/api/bb-types/:id` | ☑ |
| DELETE | `/api/bb-types/:id` | ☑ |
| GET | `/api/contracts/:contractId/progress` | ☑ |
| POST | `/api/contracts/:contractId/progress` | ☑ |
| PUT | `/api/progress/:id` | ☑ |
| DELETE | `/api/progress/:id` | ☑ |
| GET | `/api/contract-ins/:contractInId/progress` | ☑ |
| POST | `/api/contract-ins/:contractInId/progress` | ☑ |
| PUT | `/api/progress-in/:id` | ☑ |
| DELETE | `/api/progress-in/:id` | ☑ |

### HĐ bán — Công nợ — GĐ3 (`receivableRoutes.js`, 8)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contracts/:contractId/receivable` | ☑ |
| POST | `/api/contracts/:contractId/receivable` | ☑ |
| PUT | `/api/receivable/:id` | ☑ |
| DELETE | `/api/receivable/:id` | ☑ |
| GET | `/api/contracts/:contractId/receivable-payments` | ☑ |
| POST | `/api/contracts/:contractId/receivable-payments` | ☑ |
| PUT | `/api/receivable-payments/:id` | ☑ |
| DELETE | `/api/receivable-payments/:id` | ☑ |

### HĐ bán — Xuất hóa đơn — GĐ3 (`invoiceRoutes.js`, 6)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contracts/:id/invoices` | ☑ |
| GET | `/api/contracts/:id/invoice-summary` | ☑ |
| POST | `/api/contracts/:id/invoices` | ☑ |
| PUT | `/api/invoices/:id` | ☑ |
| DELETE | `/api/invoices/:id` | ☑ |
| PATCH | `/api/invoices/:id/lock` | ☑ |

### HĐ bán — Bảo lãnh — GĐ3 (`guaranteeRoutes.js`, 4)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contracts/:id/guarantees` | ☑ |
| POST | `/api/contracts/:id/guarantees` | ☑ |
| PUT | `/api/guarantees/:id` | ☑ |
| DELETE | `/api/guarantees/:id` | ☑ |

### HĐ bán — Công việc — GĐ3 (`taskRoutes.js`, 19)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contracts/:id/tasks` | ☑ |
| POST | `/api/contracts/:id/tasks` | ☑ |
| PUT | `/api/contracts/:id/tasks/reorder` | ☑ |
| PUT | `/api/tasks/:id` | ☑ |
| PUT | `/api/tasks/:id/transfer` | ☑ |
| GET | `/api/tasks/:id/assignment-log` | ☑ |
| DELETE | `/api/tasks/:id` | ☑ |
| PATCH | `/api/tasks/:id/status` | ☑ |
| POST | `/api/tasks/:id/completion/confirm` | ☑ |
| POST | `/api/tasks/:id/completion/reject` | ☑ |
| GET | `/api/tasks/:taskId/attachments` | ☑ |
| POST | `/api/tasks/:taskId/attachments` | ☑ |
| DELETE | `/api/task-attachments/:id` | ☑ |
| GET | `/api/contract-tasks/unread-count` | — (app dùng `unread_count` có sẵn trong danh sách việc) |
| GET | `/api/tasks/:taskId/entries` | ☑ |
| POST | `/api/tasks/:taskId/entries` | ☑ |
| DELETE | `/api/task-entries/:id` | ☑ |
| POST | `/api/task-entries/:id/attachments` | ☑ |
| POST | `/api/task-entries/:id/images` | — (bí danh cũ; app dùng `/attachments`) |

### HĐ bán — Bảo hành / serial bàn giao — GĐ3 (`warrantyRoutes.js`, 33)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/warranty-lookup` | ☑ |
| GET | `/api/contracts/:id/deliveries` | ☑ |
| POST | `/api/contracts/:id/deliveries` | ☑ |
| PUT | `/api/out-deliveries/:id` | ☑ |
| DELETE | `/api/out-deliveries/:id` | ☑ |
| GET | `/api/contracts/:id/equipment` | ☑ |
| POST | `/api/contracts/:id/equipment` | ☑ |
| POST | `/api/contracts/:id/equipment/import` | ⛔ Excel — không làm |
| PUT | `/api/equipment/bulk-warranty` | ☑ |
| PUT | `/api/equipment/:id` | ☑ |
| DELETE | `/api/equipment/:id` | ☑ |
| POST | `/api/serials/check-import` | ☑ (cảnh báo serial chưa có ở phía nhập trước khi thêm) |
| GET | `/api/equipment/:id/serials` | — (app lấy serial kèm danh sách thiết bị) |
| GET | `/api/serials/:id/components` | ☑ |
| POST | `/api/equipment/:id/serials` | ☑ |
| POST | `/api/contracts/:id/serials/import` | ☑ (form "Thêm linh kiện" — dán/quét nhiều serial) |
| PUT | `/api/serials/bulk-warranty` | ☑ |
| POST | `/api/serials/bulk-delete` | ☑ |
| POST | `/api/serials/:id/replace` | ☑ |
| POST | `/api/delivery-serials/:id/replace` | ☑ (dùng từ tab Serial HĐ nhập) |
| PUT | `/api/serials/:id` | ☑ |
| DELETE | `/api/serials/:id` | ☑ |
| GET | `/api/contracts/:id/warranty-cases` | ☑ |
| POST | `/api/contracts/:id/warranty-cases` | ☑ |
| PUT | `/api/warranty-cases/:id` | ☑ |
| DELETE | `/api/warranty-cases/:id` | ☑ |
| GET | `/api/warranty-cases/:id/equipment` | ☑ |
| POST | `/api/warranty-cases/:id/equipment` | ☑ |
| DELETE | `/api/warranty-case-equipment/:id` | ☑ |
| GET | `/api/warranty-cases/:id/activities` | ☑ |
| POST | `/api/warranty-cases/:id/activities` | ☑ |
| DELETE | `/api/warranty-activities/:id` | ☑ |
| GET | `/api/contracts/:id/warranty-activities` | ☑ |

### HĐ nhập — chung — GĐ4 (`contractInRoutes.js`, 4)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contracts/:id/contract-ins` | ☑ |
| POST | `/api/contracts/:id/contract-ins` | ☑ |
| PUT | `/api/contract-ins/:id` | ☑ |
| DELETE | `/api/contract-ins/:id` | ☑ |

### HĐ nhập — Bảng giá — GĐ4 (`contractInBOQRoutes.js`, 17)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/purchase-boq/template` | ⛔ Excel — không làm |
| GET | `/api/contract-ins/:contractInId/boq` | ☑ |
| POST | `/api/contract-ins/:contractInId/boq` | ☑ |
| POST | `/api/contract-ins/:contractInId/boq/after/:refId` | ☑ |
| POST | `/api/contract-ins/:contractInId/boq/import` | ⛔ Excel — không làm |
| POST | `/api/contract-ins/:contractInId/boq/save-import` | ⛔ Excel — không làm |
| POST | `/api/contract-ins/:contractInId/boq/reorder` | ☑ |
| PATCH | `/api/contract-ins/:contractInId/boq-warranty-default` | ☑ |
| POST | `/api/purchase-boq/bulk-delete` | ☑ |
| PUT | `/api/purchase-boq/:id` | ☑ |
| DELETE | `/api/purchase-boq/:id` | ☑ |
| GET | `/api/contract-ins/:contractInId/supply-targets` | ☑ |
| PUT | `/api/purchase-boq/:id/supply-links` | ☑ |
| GET | `/api/contract-ins/:contractInId/targets` | ☑ |
| GET | `/api/contract-ins/:contractInId/target-candidates` | ☑ |
| POST | `/api/contract-ins/:contractInId/targets` | ☑ |
| DELETE | `/api/contract-ins/:contractInId/targets/:contractOutId` | ☑ |

### HĐ nhập — Giao hàng / serial — GĐ4 (`contractInDeliveryRoutes.js`, 24)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contract-ins/:contractInId/deliveries` | ☑ |
| POST | `/api/contract-ins/:contractInId/deliveries` | ☑ |
| PUT | `/api/deliveries/:id` | ☑ |
| DELETE | `/api/deliveries/:id` | ☑ |
| PATCH | `/api/deliveries/:id/lock` | ☑ |
| GET | `/api/deliveries/:deliveryId/items` | ☑ |
| POST | `/api/deliveries/:deliveryId/items` | ☑ |
| PUT | `/api/delivery-items/:id` | ☑ |
| DELETE | `/api/delivery-items/:id` | ☑ |
| POST | `/api/deliveries/:deliveryId/scan-batch` | ☑ |
| POST | `/api/deliveries/:deliveryId/scan-standalone` | ☑ |
| GET | `/api/delivery-items/:itemId/serials` | ☑ |
| GET | `/api/delivery-items/:itemId/export-serials` | ⛔ Excel — không làm |
| GET | `/api/delivery-serials/:id/components` | ☑ |
| POST | `/api/delivery-items/:itemId/serials` | ☑ |
| POST | `/api/delivery-items/:itemId/serials/import` | ⛔ Excel — không làm |
| DELETE | `/api/delivery-serials/:id` | ☑ |
| GET | `/api/contract-ins/:contractInId/all-serials` | ☑ |
| GET | `/api/contract-ins/:contractInId/all-items` | ☑ |
| POST | `/api/delivery-serials/bulk-delete` | ☑ |
| PUT | `/api/delivery-serials/:id` | ☑ |
| POST | `/api/delivery-serials/:id/replace` | ☑ |
| GET | `/api/serial-order-candidates` | ☑ |
| POST | `/api/contract-ins/:contractInId/serial-order` | ☑ |

### HĐ nhập — Phải trả / thanh toán — GĐ4 (`contractInPayableRoutes.js`, 8)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contract-ins/:contractInId/payables` | ☑ |
| POST | `/api/contract-ins/:contractInId/payables` | ☑ |
| PUT | `/api/payables/:id` | ☑ |
| DELETE | `/api/payables/:id` | ☑ |
| GET | `/api/contract-ins/:contractInId/payments` | ☑ |
| POST | `/api/contract-ins/:contractInId/payments` | ☑ |
| PUT | `/api/payments/:id` | ☑ |
| DELETE | `/api/payments/:id` | ☑ |

### HĐ nhập — Bảo lãnh — GĐ4 (`contractInGuaranteeRoutes.js`, 4)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contract-ins/:contractInId/guarantees` | ☑ |
| POST | `/api/contract-ins/:contractInId/guarantees` | ☑ |
| PUT | `/api/contract-in-guarantees/:id` | ☑ |
| DELETE | `/api/contract-in-guarantees/:id` | ☑ |

### HĐ nhập — Hải quan — GĐ4 (`contractInCustomsRoutes.js`, 4)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contract-ins/:contractInId/customs` | ☑ |
| POST | `/api/contract-ins/:contractInId/customs` | ☑ |
| PUT | `/api/contract-in-customs/:id` | ☑ |
| DELETE | `/api/contract-in-customs/:id` | ☑ |

### HĐ nhập — Logistics — GĐ4 (`contractInLogisticsRoutes.js`, 7)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contract-ins/:contractInId/logistics` | ☑ |
| POST | `/api/contract-ins/:contractInId/logistics` | ☑ |
| PUT | `/api/contract-in-logistics/:id` | ☑ |
| DELETE | `/api/contract-in-logistics/:id` | ☑ |
| GET | `/api/contract-in-logistics/:id/updates` | ☑ |
| POST | `/api/contract-in-logistics/:id/updates` | ☑ |
| DELETE | `/api/contract-in-logistics-updates/:id` | ☑ |

### HĐ nhập — Bảo hành NCC — GĐ4 (`supplierWarrantyRoutes.js`, 10)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/contract-ins/:contractInId/supplier-warranty` | ☑ |
| POST | `/api/contract-ins/:contractInId/supplier-warranty` | ☑ |
| POST | `/api/contract-ins/:contractInId/supplier-warranty/init` | ☑ |
| POST | `/api/contract-ins/:contractInId/supplier-warranty/bulk-update` | ☑ |
| PUT | `/api/supplier-warranty/:id` | ☑ |
| DELETE | `/api/supplier-warranty/:id` | ☑ |
| GET | `/api/contract-ins/:contractInId/warranty-claims` | ☑ |
| POST | `/api/contract-ins/:contractInId/warranty-claims` | ☑ |
| PUT | `/api/warranty-claims/:id` | ☑ |
| DELETE | `/api/warranty-claims/:id` | ☑ |

### Nhà cung cấp — GĐ4·GĐ7 (`supplierRoutes.js`, 5)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/suppliers` | ☑ (ô chọn NCC khi tạo/sửa HĐ nhập; quản trị NCC — GĐ7) |
| GET | `/api/suppliers/:id` | ⛔ (web không gọi — danh sách đã đủ trường) |
| POST | `/api/suppliers` | ☑ |
| PUT | `/api/suppliers/:id` | ☑ |
| POST | `/api/suppliers/check-code` | ⛔ (web không gọi) |

### Công việc phòng ban — GĐ5 (`deptWorkRoutes.js`, 30)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/dept-work/teams` | ☑ |
| GET | `/api/dept-work/members` | ☑ |
| GET | `/api/dept-work/tasks` | ☑ |
| GET | `/api/dept-work/tasks/:id` | ☑ |
| POST | `/api/dept-work/tasks` | ☑ |
| PUT | `/api/dept-work/tasks/:id` | ☑ |
| PUT | `/api/dept-work/tasks/:id/status` | ☑ |
| POST | `/api/dept-work/tasks/:id/completion/confirm` | ☑ |
| POST | `/api/dept-work/tasks/:id/completion/reject` | ☑ |
| DELETE | `/api/dept-work/tasks/:id` | ☑ |
| GET | `/api/dept-work/tasks/:taskId/attachments` | ☑ |
| POST | `/api/dept-work/tasks/:taskId/attachments` | ☑ |
| DELETE | `/api/dept-work/task-attachments/:id` | ☑ |
| POST | `/api/dept-work/assignments/:id/handoff` | ☑ |
| POST | `/api/dept-work/assignments/:id/accept` | ☑ |
| POST | `/api/dept-work/assignments/:id/reject` | ☑ |
| POST | `/api/dept-work/tasks/:id/escalate` | ☑ |
| POST | `/api/dept-work/tasks/:id/escalate-resolve` | ☑ |
| GET | `/api/dept-work/unread-count` | — (badge qua /live/poll) |
| GET | `/api/dept-work/tasks/:taskId/entries` | ☑ |
| POST | `/api/dept-work/tasks/:taskId/entries` | ☑ |
| DELETE | `/api/dept-work/entries/:id` | ☑ |
| POST | `/api/dept-work/entries/:id/images` | ☑ |
| GET | `/api/dept-work/logs` | ☑ |
| POST | `/api/dept-work/logs` | ☑ |
| PUT | `/api/dept-work/logs/:id` | ☑ |
| DELETE | `/api/dept-work/logs/:id` | ☑ |
| GET | `/api/dept-work/capacity` | ☑ |
| GET | `/api/dept-work/stats` | ☑ (chỉ Trưởng/Phó ban + admin) |
| GET | `/api/dept-work/report-entries?from&to` | ☐ (màn Báo cáo theo kỳ; web: `ReportView.jsx` + `deptWorkReport.js`, bỏ xuất Excel) |

### Công việc Ban Kỹ thuật — GĐ5 (`techWorkRoutes.js`, 30)

Tách độc lập với `/api/dept-work/*` để sửa riêng từng ban. `/api/live/poll` có thêm số `tw`; app cũ không gửi `tw` thì server bỏ qua khi so.

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/tech-work/teams` | ☑ |
| GET | `/api/tech-work/members` | ☑ |
| GET | `/api/tech-work/tasks` | ☑ |
| GET | `/api/tech-work/tasks/:id` | ☑ |
| POST | `/api/tech-work/tasks` | ☑ |
| PUT | `/api/tech-work/tasks/:id` | ☑ |
| PUT | `/api/tech-work/tasks/:id/status` | ☑ |
| POST | `/api/tech-work/tasks/:id/completion/confirm` | ☑ |
| POST | `/api/tech-work/tasks/:id/completion/reject` | ☑ |
| DELETE | `/api/tech-work/tasks/:id` | ☑ |
| GET | `/api/tech-work/tasks/:taskId/attachments` | ☑ |
| POST | `/api/tech-work/tasks/:taskId/attachments` | ☑ |
| DELETE | `/api/tech-work/task-attachments/:id` | ☑ |
| POST | `/api/tech-work/assignments/:id/handoff` | ☑ |
| POST | `/api/tech-work/assignments/:id/accept` | ☑ |
| POST | `/api/tech-work/assignments/:id/reject` | ☑ |
| POST | `/api/tech-work/tasks/:id/escalate` | ☑ |
| POST | `/api/tech-work/tasks/:id/escalate-resolve` | ☑ |
| GET | `/api/tech-work/unread-count` | — (badge qua /live/poll) |
| GET | `/api/tech-work/tasks/:taskId/entries` | ☑ |
| POST | `/api/tech-work/tasks/:taskId/entries` | ☑ |
| DELETE | `/api/tech-work/entries/:id` | ☑ |
| POST | `/api/tech-work/entries/:id/images` | ☑ |
| GET | `/api/tech-work/logs` | ☑ |
| POST | `/api/tech-work/logs` | ☑ |
| PUT | `/api/tech-work/logs/:id` | ☑ |
| DELETE | `/api/tech-work/logs/:id` | ☑ |
| GET | `/api/tech-work/capacity` | ☑ |
| GET | `/api/tech-work/stats` | ☑ (chỉ Trưởng/Phó ban + admin) |
| GET | `/api/tech-work/report-entries?from&to` | ☐ (màn Báo cáo theo kỳ; web: `ReportView.jsx` + `techWorkReport.js`, bỏ xuất Excel) |

### Đề xuất / Phê duyệt — GĐ5 (`approvalRoutes.js`, 32)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/approvals/user-options` | ☑ |
| GET | `/api/approvals/form-options` | ☑ |
| GET | `/api/approvals/forms/:id/schema` | ☑ |
| GET | `/api/approvals/forms/:id/preview-chain` | ☑ |
| GET | `/api/approvals/forms` | ☑ |
| POST | `/api/approvals/forms` | ☑ |
| GET | `/api/approvals/forms/:id` | ☑ |
| GET | `/api/approvals/forms/:id/export` | ⛔ Excel — không làm |
| PUT | `/api/approvals/forms/:id` | ☑ |
| DELETE | `/api/approvals/forms/:id` | ☑ |
| PUT | `/api/approvals/forms/:id/fields` | ☑ |
| PUT | `/api/approvals/forms/:id/steps` | ☑ |
| PUT | `/api/approvals/forms/:id/followers` | ☑ |
| PUT | `/api/approvals/forms/:id/departments` | ☑ |
| GET | `/api/approvals/requests/my` | ☑ |
| GET | `/api/approvals/requests/inbox` | ☑ |
| GET | `/api/approvals/requests/upcoming` | ☑ |
| GET | `/api/approvals/requests/following` | ☑ |
| GET | `/api/approvals/requests/all` | ☑ |
| POST | `/api/approvals/requests` | ☑ |
| GET | `/api/approvals/requests/:id` | ☑ |
| PUT | `/api/approvals/requests/:id` | ☑ |
| DELETE | `/api/approvals/requests/:id` | ☑ |
| POST | `/api/approvals/requests/:id/submit` | ☑ |
| POST | `/api/approvals/requests/:id/cancel` | ☑ |
| POST | `/api/approvals/requests/:id/approve` | ☑ |
| POST | `/api/approvals/requests/:id/reject` | ☑ |
| POST | `/api/approvals/requests/:id/admin-delete` | ☑ |
| POST | `/api/approvals/requests/:id/restore` | ☑ |
| GET | `/api/approvals/requests/:requestId/attachments` | ☑ |
| POST | `/api/approvals/requests/:requestId/attachments` | ☑ |
| DELETE | `/api/approvals/request-attachments/:id` | ☑ |

### Đấu thầu — GĐ5 (`tenderRoutes.js`, 61)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/tender/members` | ☑ |
| GET | `/api/tender/my` | ☑ |
| GET | `/api/tender/reports` | ☑ |
| GET | `/api/tender/checklist-template` | ☑ |
| POST | `/api/tender/checklist-template` | ☑ |
| PUT | `/api/tender/checklist-template/:itemId` | ☑ |
| DELETE | `/api/tender/checklist-template/:itemId` | ☑ |
| GET | `/api/tender` | ☑ |
| POST | `/api/tender` | ☑ |
| GET | `/api/tender/:id` | ☑ |
| PUT | `/api/tender/:id` | ☑ |
| DELETE | `/api/tender/:id` | ⛔ (web không có nút xóa gói thầu) |
| PUT | `/api/tender/:id/status` | ☑ |
| GET | `/api/tender/:id/activity` | ☑ |
| GET | `/api/tender/:id/lots` | ☑ |
| POST | `/api/tender/:id/lots` | ☑ |
| PUT | `/api/tender/lots/:lotId` | ☑ |
| DELETE | `/api/tender/lots/:lotId` | ☑ |
| POST | `/api/tender/lots/:lotId/bidders` | ☑ |
| PUT | `/api/tender/bidders/:bidderId` | ☑ |
| DELETE | `/api/tender/bidders/:bidderId` | ☑ |
| GET | `/api/tender/:id/checklist` | ☑ |
| POST | `/api/tender/:id/checklist/apply-template` | ☑ |
| POST | `/api/tender/:id/checklist` | ☑ |
| PUT | `/api/tender/checklist/:itemId` | ☑ |
| PUT | `/api/tender/checklist/:itemId/status` | ☑ |
| DELETE | `/api/tender/checklist/:itemId` | ☑ |
| GET | `/api/tender/checklist/:itemId/entries` | ☑ |
| POST | `/api/tender/checklist/:itemId/entries` | ☑ |
| POST | `/api/tender/checklist-entries/:id/images` | ☑ |
| DELETE | `/api/tender/checklist-entries/:id` | ☑ |
| GET | `/api/tender/my-task/:itemId` | ☑ |
| GET | `/api/tender/my-task/:itemId/docs/folders` | ☑ |
| POST | `/api/tender/my-task/:itemId/docs/folders` | ☑ |
| GET | `/api/tender/my-task/:itemId/docs/files` | ☑ |
| POST | `/api/tender/my-task/:itemId/docs/files/upload` | ☑ |
| GET | `/api/tender/my-task/:itemId/invitation/folders` | ☑ |
| GET | `/api/tender/my-task/:itemId/invitation/files` | ☑ |
| GET | `/api/tender/checklist/:itemId/docs/folders` | ☑ |
| POST | `/api/tender/checklist/:itemId/docs/folders` | ☑ |
| GET | `/api/tender/checklist/:itemId/docs/files` | ☑ |
| POST | `/api/tender/checklist/:itemId/docs/files/upload` | ☑ |
| GET | `/api/tenders/:tenderId/folders` | ☑ |
| POST | `/api/tenders/:tenderId/folders` | ☑ |
| GET | `/api/tenders/:tenderId/files` | ☑ |
| POST | `/api/tenders/:tenderId/files/upload` | ☑ |
| GET | `/api/tender/:id/summary` | ⛔ (TenderSummaryTab không được web gắn vào màn nào) |
| POST | `/api/tender/:id/summary` | ⛔ (TenderSummaryTab không được web gắn vào màn nào) |
| DELETE | `/api/tender/summary/:id` | ⛔ (TenderSummaryTab không được web gắn vào màn nào) |
| GET | `/api/tender/:id/review` | ☑ |
| POST | `/api/tender/checklist/:itemId/review/submit` | ☑ |
| POST | `/api/tender/checklist/:itemId/review/decide` | ☑ |
| POST | `/api/tender/checklist/:itemId/review/reopen` | ☑ |
| PUT | `/api/tender/checklist/file/:fileId/review-exclude` | ☑ |
| PUT | `/api/tender/checklist/folder/:folderId/review-exclude` | ☑ |
| POST | `/api/tender/checklist/:itemId/review/replacement` | ☑ |
| DELETE | `/api/tender/checklist/file/:fileId/replacement` | ☑ |
| GET | `/api/tender-files/attachment/:id/view` | ⛔ (chỉ TenderSummaryTab/TenderFilePreview dùng — web không gắn) |
| GET | `/api/tender-files/attachment/:id/download` | ⛔ (chỉ TenderSummaryTab/TenderFilePreview dùng — web không gắn) |
| GET | `/api/tender-files/summary/:id/view` | ⛔ (chỉ TenderSummaryTab/TenderFilePreview dùng — web không gắn) |
| GET | `/api/tender-files/summary/:id/download` | ⛔ (chỉ TenderSummaryTab/TenderFilePreview dùng — web không gắn) |

### Phân quyền — GĐ7 (`permissionRoutes.js`, 13)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/permissions/catalog` | ☑ |
| GET | `/api/permissions/for-page` | ⛔ (panel Ctrl+Shift+Q theo trang — app dùng trang Phân quyền đầy đủ) |
| GET | `/api/permissions/global-matrix` | ☑ |
| PUT | `/api/permissions/global-matrix` | ☑ |
| GET | `/api/permissions/department-matrix` | ☑ |
| PUT | `/api/permissions/department-matrix` | ☑ |
| GET | `/api/permissions/position-members` | ☑ |
| POST | `/api/permissions/position-members` | ☑ |
| DELETE | `/api/permissions/position-members` | ☑ |
| GET | `/api/permissions/contract-matrix` | ☑ |
| PUT | `/api/permissions/contract-matrix` | ☑ |
| GET | `/api/permissions/user-overrides` | ☑ |
| PUT | `/api/permissions/user-overrides` | ☑ |

### Nhật ký thay đổi — GĐ7 (`auditRoutes.js`, 4)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/audit/changes` | ☑ |
| GET | `/api/audit/options` | ☑ |
| GET | `/api/audit/contract/:contractId` | ⛔ (web không gắn) |
| GET | `/api/audit/row/:tableName/:rowId` | ⛔ (công cụ phím tắt Ctrl+Shift+H của web) |

### Chẩn đoán hiệu năng — GĐ7 (`cacheHintRoutes.js`, 5)

| Method | Path | Trạng thái |
|---|---|---|
| GET | `/api/admin/cache-hints` | ☑ |
| POST | `/api/admin/cache-hints/reset` | ☑ |
| POST | `/api/admin/cache/flush` | ☑ |
| GET | `/api/admin/slow-queries` | ☑ |
| GET | `/api/admin/system-health` | ☑ |
