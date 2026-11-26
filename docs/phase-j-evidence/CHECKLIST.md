# Phase J — Checklist kiểm tay cho người dùng

Mở `build/BI Pro.app`. Ảnh "sau khi làm" chụp từ app thật ở `docs/phase-j-evidence/after/`.

| # | Bước | Mong đợi | Ảnh đối chiếu | Đạt? |
|---|---|---|---|---|
| 1 | Start ▸ Blank report, bấm ô biểu đồ cột | Visual có viền xám bo góc; màn "Add data" ẩn; dải "Cần dữ liệu…" có ✕ | `vm-j/gate-border.png` (Power BI mở tệp) | |
| 2 | Xoá visual | Màn "Add data" hiện lại | | |
| 3 | Mở một tệp ▸ Transform data | Power Query phủ gần hết cửa sổ, 6 tab, Ribbon hiện hết nút (không cuộn); khung bên hẹp | `after/power-query-*.png` | |
| 4 | Table view một bảng bất kỳ | Chữ nằm giữa dòng | | |
| 5 | Model view | Thẻ kiểu dbdiagram; đường vuông góc, chân chim; rê đường thấy `1` / `0..*`; kéo thẻ đi đúng quãng chuột | `after/model-diagram-*.png` — **cần bạn duyệt** (SC-006) | |
| 6 | Rê chuột qua Ribbon, tab, Rail, ô visual, visual trên canvas, danh sách, hộp thoại | Có hover; nút xám thì không; cả Sáng và Tối | | |
| 7 | Rê vào 4 viền và 4 góc cửa sổ chính (không ở toàn màn hình) | Con trỏ mũi tên đổi cỡ trong dải sát viền | Máy đo: đổi đúng ở mọi viền (research R8). **Nếu không thấy, hãy cho biết tình huống** (T037) | |
| 8 | Thu cửa sổ về cỡ nhỏ nhất, xem 5 không gian, đổi Việt/Anh | Không chữ/nút đè nhau; Ribbon thu dần từ nhóm bên phải | `after/layout-*.png` | |

Ghi chú:

- Thanh tiêu đề visual (Filter, Focus mode, More options) khi rê chuột **chưa làm** vì BI Pro chưa có các tính năng đó; chỉ có viền mờ.
- Power Query: 60 nút Power BI mà BI Pro chưa làm hiện xám kèm tooltip lý do.
- Ô "Show whitespace" ở Power Query: hành vi là suy đoán (chưa quan sát Power BI).
