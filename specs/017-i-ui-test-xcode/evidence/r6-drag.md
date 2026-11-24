# R6 — kéo thả trong XCUITest (T019), 2026-11-24

Ca thăm dò `DragProbeTests` (đã xoá): mở bản sao Nhom6 (từ thư mục tạm của runner, app đọc được), chọn thẻ KPI
`Card: Tổng khách hàng`, kéo 60×40 điểm bằng hai cách, mỗi cách một ca với app mở mới; đo bằng khung AX của chính thẻ
và bằng số điểm ảnh đổi trong vùng cũ của thẻ.

| Cách | Khung trước → sau | dx, dy | Điểm ảnh đổi ở vùng cũ |
|---|---|---|---|
| (a) `XCUICoordinate.click(forDuration:thenDragTo:)` | (170,477) → (232,518) | **+61,4 / +41,0** | 4535 / 34197 |
| (b) chuỗi `CGEvent` (`.cghidEventTap`) từ tiến trình test | không đổi | 0 / 0 | 0 |

Kết luận:
- Cách (a) **hoạt động**: dời đúng quãng kéo (theo tỉ lệ thu phóng của trang) và vùng cũ đổi nội dung → `DragGesture` của SwiftUI nhận đủ sự kiện. Đây là cách mặc định (`EventDriver.drag`).
- Cách (b) **không dùng được**: runner chạy trong sandbox nên sự kiện `CGEvent` không tới app. Đã gỡ khỏi `EventDriver`.
- Giữ chuột giữa lúc kéo (BUG-06) dùng `press(forDuration:thenDragTo:withVelocity:thenHoldForDuration:)`; cách đọc trạng thái trong lúc giữ sẽ làm ở T031.
- Liệt kê hơn 1500 phần tử để tìm visual mất ~200 s: ca thật phải tìm phần tử theo mã định danh/nhãn qua predicate (T029).
