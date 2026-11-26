# Quickstart: kiểm Phase J

## Tự động

```sh
swift build
swift test --no-parallel                       # gồm PQRibbonCatalogTests, HoverCoverageTests, DiagramRouteTests, VCenteredCellTests, NewVisualBorderTests
zsh scripts/build-app.sh
zsh scripts/ui-test.sh --group phasej          # ca XCUITest của 6 story
zsh scripts/ui-test.sh --smoke                 # bộ khói vẫn < 5 phút
zsh scripts/ui-test.sh --full                  # không hồi quy
python3 scripts/ui_coverage.py check --final
```

Kết quả mong đợi: tất cả qua; `check --final` không còn `pending`.

## Kiểm tay (người dùng)

| # | Bước | Mong đợi |
|---|---|---|
| 1 | Start ▸ Blank report, bấm ô biểu đồ cột | visual hiện với viền xám; màn "Add data" ẩn; dải "Cần dữ liệu…" có ✕ |
| 2 | Xoá visual | màn "Add data" hiện lại |
| 3 | Mở Nhom6 ▸ Transform data | Power Query Editor ~97% cửa sổ, 6 tab như ảnh Power BI |
| 4 | Table view một bảng bất kỳ | chữ nằm giữa dòng |
| 5 | Rê chuột qua Ribbon, ô visual, visual trên canvas, Rail, tab trang | có hover; nút xám thì không |
| 6 | Model view Nhom6 | thẻ kiểu dbdiagram, đường gấp khúc, chân chim; rê đường nối thấy `1`/`0..*` |
| 7 | Rê chuột vào 4 viền + 4 góc cửa sổ chính (cả khoảng 5 pt phía trong) | con trỏ mũi tên đổi cỡ, kéo được; ca UI-J-042, UI-J-043 |
| 8 | Kéo cửa sổ về cỡ nhỏ nhất, xem 5 workspace, đổi Việt/Anh | không chữ/nút đè nhau |

## Cổng Power BI Desktop (VM)

Lưu tệp từ bước 1 (sau khi thêm một bảng Enter Data và gán trường), mở trong Power BI Desktop trên VM: visual có viền, Format ▸ General ▸ Effects ▸ Visual border = On. Ghi ảnh (đã cắt tài khoản) vào `docs/phase-j-evidence/vm-j/gate-*.png`.
