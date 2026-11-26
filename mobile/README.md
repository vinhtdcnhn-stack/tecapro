# App mobile QLDA (Flutter)

App Android/iOS gọi chung REST API với bản web (`../server`). Mục tiêu: đủ mọi tính năng web
**trừ nhập/xuất Excel**, có thông báo đẩy về thiết bị, bố cục riêng cho điện thoại và tablet.
Tiến độ theo dõi ở [`../docs/mobile-parity.md`](../docs/mobile-parity.md).

## Môi trường (Windows)

- Flutter SDK `C:\src\flutter` (đã thêm `C:\src\flutter\bin` vào PATH user)
- JDK 17: `JAVA_HOME=C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot`
- Android SDK: `ANDROID_HOME=%LOCALAPPDATA%\Android\Sdk` (máy ảo `gstest_phone`, `gstest_tablet`)
- iOS: để giai đoạn cuối (cần Mac hoặc Codemagic).

## Chạy thử

```bash
# API local (thư mục gốc repo):  npm run dev:api   → http://localhost:5174
cd mobile
flutter run                # chọn máy ảo / điện thoại cắm USB
```

Trên màn **Chọn máy chủ** của máy ảo Android, nhập `http://10.0.2.2:5174` (10.0.2.2 = localhost
của máy tính). `http://` chỉ được phép ở bản debug.

```bash
flutter analyze            # phải sạch
flutter test               # unit test (test/)
flutter build apk --debug  # → build/app/outputs/flutter-apk/app-debug.apk
```

## Cấu trúc

```
lib/
  main.dart, app.dart       khởi động: khôi phục phiên, chứng chỉ mTLS, Firebase, theme theo brand
  core/
    api/                    dio + Bearer token, ApiException (401/403/409 xung đột/423 khóa)
    auth/                   AppUser (role là CHUỖI, dùng isAdmin / has(perm)), AuthController
    brand/                  nạp <server>/brand.json → tên, logo, màu
    config/                 địa chỉ máy chủ (mỗi doanh nghiệp một VPS)
    format/                 fmtDate dd/mm/yyyy, fmtMoney theo tiền tệ HĐ (VND nguyên, ngoại tệ 2 số lẻ)
    push/                   FCM: kênh "Cần xử lý"/"Thông tin", bấm thông báo → mở data.link
    router/                 go_router — ĐƯỜNG DẪN GIỐNG WEB (/qlda/:id, /de-xuat…) để link mở đúng màn
    security/               chứng chỉ máy khách .p12 (mTLS) qua HttpOverrides
    files/                  openServerFile: tải tệp kèm Bearer vào cache rồi mở bằng app mặc định
    data/                   provider dùng chung nhiều màn (contractsProvider = /contracts có ETag)
    live/                   long-poll /live/poll → LiveCounts (badge Trang chủ/Đề xuất + số trên icon app)
    ui/                     widget dùng chung (xem bảng dưới)
    version/                ép cập nhật theo minMobileVersion của /api/health
  features/                 mỗi module một thư mục (auth, setup, shell, home, settings, …)
```

### Widget dùng chung (`lib/core/ui/`) — màn mới PHẢI dùng, không tự chế lại

| Widget | Dùng cho |
|---|---|
| `Responsive` / `isTablet` | tách bố cục điện thoại / tablet (cạnh ngắn ≥ 600dp) |
| `AdaptiveTable` + `TableCol` | danh sách bản ghi: tablet = bảng, điện thoại = thẻ; `onRefresh` kéo để làm mới |
| `showRecordSheet` | sửa/xem một bản ghi: sheet đáy (điện thoại) / hộp thoại (tablet) |
| `CopyMenu` | ẤN GIỮ dòng → "Sao chép thông tin" + dòng 🔗 link (bắt buộc cho mọi danh sách) |
| `EditGuard` | chỉ hiện nút sửa khi có quyền; `locked` = HĐ Hoàn thành / bảng giá khóa → hiện mờ |
| `DateInput` | ô ngày dd/mm/yyyy, vào/ra chuỗi `yyyy-mm-dd` |
| `MoneyInput` | ô tiền 1.234.567,89 → chuỗi thô `1234567.89`; `integer: true` cho VND |
| `TimelineView` | dòng thời gian trao đổi (báo cáo/chỉ đạo/quyết định/trao đổi + tệp), luật xóa 3 phút |
| `AuthImage` | ảnh từ server có Bearer, chạm để phóng to |
| `scanSerials` | quét mã vạch/QR serial bằng camera (một hoặc nhiều) |
| `AsyncView`, `ErrorView`, `EmptyView`, `showApiError`, `confirm` | trạng thái tải/lỗi/rỗng, báo lỗi 409/423, hộp xác nhận |

Trang chủ (`features/home/`): `home_page.dart` chọn dashboard theo quyền `dashboard.*.view` (nhớ
lựa chọn); `tracking/` = bảng theo dõi mốc dùng chung cho Tiến độ dự án / Việc của tôi / Chưa đọc /
Việc của phòng (ghim, ngày nhắc, chạm mở đúng chỗ qua `targetUrl`); `exec/` = dashboard điều hành.
Sau thao tác làm đổi số chưa đọc / chờ duyệt (đọc việc, duyệt đơn…) gọi
`ref.read(liveCountsProvider.notifier).refresh()`.

API: `api.get(path, conditional: true)` bật ETag/304 (chỉ endpoint backend đã hỗ trợ — xem
`docs/etag-304-plan.md`); `api.upload(path, files: {...}, fields: {...})` gửi multipart.

Quy tắc: mỗi file ≤ 500 dòng; màn có bảng dữ liệu dựng qua `Responsive` (điện thoại: thẻ + sheet,
tablet: bảng); import Material qua `package:material_ui/material_ui.dart` (Flutter 3.50+).

## Thông báo đẩy (Firebase)

Chưa có Firebase thì push tự tắt, app vẫn chạy. Để bật:
1. Tạo Firebase project, thêm app Android package `vn.com.tecapro.qlda_mobile`.
2. Tải `google-services.json` vào `android/app/` (gradle tự áp plugin khi thấy file).
3. Server: tải service account JSON, đặt trên VPS, khai `FCM_SERVICE_ACCOUNT_FILE` trong `.env`.

## Ghi chú build trên Windows

- `android/gradle.properties` có `kotlin.incremental=false` — project ở ổ D: còn pub cache ở ổ C:
  làm Kotlin lỗi "Could not close incremental caches".
- `compileSdk ≥ 37` (flutter_local_notifications + androidx.core 1.19 yêu cầu).
