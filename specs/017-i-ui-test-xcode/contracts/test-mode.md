# Hợp đồng: Chế độ test của app

Chế độ này chỉ dành cho UI test. App bình thường (không có biến môi trường) **không đổi hành vi** nào.

## Kích hoạt

Bật khi biến môi trường `BIPRO_UITEST_SUITE` có giá trị (tên suite, dạng `bipro.uitest.<runID>`). Không có biến → chế độ bình thường.

## Hành vi trong chế độ test

| Hạng mục | Hành vi |
|---|---|
| Cài đặt (`UserDefaults`) | Mọi chỗ đọc/ghi dùng `UserDefaults(suiteName:)` đó qua một điểm duy nhất `AppDefaults.store`, thay cho `.standard`. Cài đặt thật của người dùng không bị đọc cho khoá `bipro.*`/`lastWorkspace`/`RecentFiles`/`SQLiteODBC`, và không bị ghi. |
| Gieo giá trị đầu | Khi khởi động, các khoá `bipro.*` và `lastWorkspace` có trong argument domain (`-bipro.language en`) được chép vào suite. Có tham số khác thì bỏ qua. |
| Danh sách Recent | Mặc định app **không** gọi `noteNewRecentDocumentURL` cho tài liệu mở trong lúc test (để fixture không làm bẩn Recent hệ thống của người dùng) và không ghi `RecentFiles` ngoài suite. Chế độ test **không** sửa BUG-01: việc loại `Untitled.pbix` tạm khỏi Recent là sửa lỗi ở chế độ thường (tác vụ T035). Cờ `-bipro.uitest.recentSystem YES` bật lại việc ghi/đọc Recent hệ thống **chỉ cho ca BUG-01** (T034) để tái hiện lỗi thật; ca đó phải dọn các mục nó thêm vào Recent hệ thống khi kết thúc. |
| Hướng dẫn lần đầu (Onboarding, hộp giới thiệu TMDL) | Không tự hiện, để test không bị chắn; test về hướng dẫn tự bật lại qua cài đặt. |
| Tín hiệu hiệu năng | `os_signpost` category `UITestPerf` luôn phát (rất rẻ), test hiệu năng thu qua `XCTOSSignpostMetric`. |
| Thoát | App không khôi phục cửa sổ (`-ApplePersistenceIgnoreState YES` do test truyền). |

## Không được làm

- Không đổi dữ liệu `.pbix`, định dạng lưu, số liệu hay bố cục người dùng nhìn thấy.
- Không mở cổng mạng, không ghi nhật ký ra ngoài.
- Không có đường tắt bỏ qua kiểm tra, không có lệnh "ẩn" mà người dùng bình thường bấm được.

## Kiểm thử của chế độ này

- Test đơn vị (`swift test`): `AppDefaults.store` trả `.standard` khi không có biến, trả suite khi có; việc chép argument domain.
- UI test (SC-007): chạy một ca đổi giao diện và ngôn ngữ rồi băm `local.bipro.app.plist` trước/sau, phải bằng nhau.
