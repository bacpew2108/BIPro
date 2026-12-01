# Đặc tả Tính năng: Phase P — BI Pro `0.5 Beta` (4 Hướng Nâng cấp)

- **Feature ID:** `021-p-nang-cap-05-beta`
- **Mục tiêu phiên bản:** `0.5 Beta` (`0.5.0`, build `150`, **không đóng gói `.dmg`**)
- **Tài liệu liên quan:** `docs/PHASE_P_PLAN.md`, `docs/PHASE_P_TASKS.md`, `specs/021-p-nang-cap-05-beta/contracts/phase-p-contracts.md`

## User Stories

### US1 (P1): SQL Query Folding, View Native Query & Incremental Refresh
- Là người dùng phân tích dữ liệu SQL (PostgreSQL, MySQL, SQL Server, SQLite), tôi muốn Power Query tự động đẩy các phép lọc, chọn/đổi tên cột, sắp xếp, nhóm và lấy Top N thành câu SQL gốc (`View Native Query`) để xem trước nhanh và giảm tải RAM.
- Tôi muốn cấu hình **Incremental Refresh** (`RangeStart` / `RangeEnd`) cho bảng ngày giờ để chỉ làm mới dữ liệu gần nhất thay vì đọc lại toàn bộ lịch sử.
- Tôi muốn nạp bảng HTML qua `Web.Page(Web.Contents(...))` và xác thực API hiện đại bằng **OAuth2 PKCE** lưu token an toàn trong Keychain.

### US2 (P2): Performance Analyzer 3 Pha, DirectQuery Thực & DAX Auto-Formatter
- Là người xây dựng báo cáo, tôi muốn xem tách bạch thời gian **DAX Query / Visual Display / Other** trong Performance Analyzer, sao chép hoặc chạy thẳng câu DAX sang DAX Query View và xuất tệp JSON chia sẻ.
- Tôi muốn kết nối bảng ở chế độ **DirectQuery** để truy vấn trực tiếp CSDL SQL mà không cần nạp toàn bộ vào VertiPaq, kèm cấu hình trong `Options ▸ DirectQuery`.
- Tôi muốn bấm **Format DAX (`⇧⌥F`)** để tự động căn lề đẹp công thức DAX dài mà không làm sai ngữ nghĩa hay mất chú thích.

### US3 (P3): Custom Visuals `.pbiviz`, Xuất `.pptx` & `.pbip` Native Live Sync
- Là người thiết kế báo cáo, tôi muốn nhập tệp **`.pbiviz`** cục bộ chạy trong môi trường web cô lập (chặn mạng ngoài, hỏi tin cậy opt-in) và tương tác lọc chéo với các visual khác.
- Tôi muốn xuất báo cáo sang **PowerPoint (`.pptx`)** widescreen `16:9` thuần native macOS để thuyết trình ngay.
- Là kỹ sư làm việc với Git, tôi muốn mở và bấm **⌘S** lưu trực tiếp dự án **`.pbip`** mà không qua tệp `.pbix` trung gian, đồng thời nhận thông báo tải lại khi tệp `.tmdl`/`.json` thay đổi từ bên ngoài.

### US4 (P4): PBIT Parameter Prompt, Quy mô 1M–10M dòng & Phát hành `0.5 Beta`
- Khi mở tệp mẫu `.pbit` có Power Query Parameters, tôi muốn được hỏi giá trị tham số trong hộp thoại rõ ràng rồi ứng dụng tự chạy làm mới dữ liệu.
- Tôi muốn các phép tính DAX/VertiPaq và lưu tệp trên bảng ≥ 1 triệu dòng khai thác đa nhân Apple Silicon mượt mà, cùng bản dựng `0.5 Beta` đạt **0 cảnh báo trình biên dịch** và 100% kiểm thử xanh.
