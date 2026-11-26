# Hợp đồng giao diện: Phase J

## 1. Mã định danh mới (`AXID`, cùng chép vào `UITests/BIProUITests/Support/IDs.swift` và `specs/017-i-ui-test-xcode/contracts/accessibility-identifiers.md`)

| Mã | Phần tử |
|---|---|
| `bipro.report.needDataBanner` | dải "Cần dữ liệu để dựng visual" |
| `bipro.report.needDataBanner.close` | nút ✕ của dải |
| `bipro.pq.tab.<home\|transform\|addColumn\|view\|tools\|help>` | tab Ribbon Power Query |
| `bipro.pq.cmd.<id>` | nút Ribbon Power Query (`id` theo `PQRibbonItem.id`) |
| `bipro.pq.queries.collapse` | nút `<` thu gọn khung Queries |
| `bipro.pq.settings.close` | nút ✕ của Query Settings |
| `bipro.pq.formulabar.expand` | nút `⌄` mở rộng thanh công thức |
| `bipro.pq.status.left` / `bipro.pq.status.right` | hai đầu thanh trạng thái |
| `bipro.model.line.<from>.<fromCol>.<to>.<toCol>` | đường nối quan hệ (đã có dạng tương tự thì giữ) |
| `bipro.model.card.<table>.row.<column>` | dòng cột trong thẻ bảng |

Mã cũ giữ nguyên (`bipro.ribbon.*`, `bipro.model.table.*`, `bipro.vis.gallery.*`…).

## 2. Hover (DesignSystem)

```swift
enum HoverStyle { case fill(radius: CGFloat), outline, row }
extension View { func biHover(_ style: HoverStyle = .fill(radius: 4)) -> some View }
struct BIPlainButtonStyle: ButtonStyle { init(hover: HoverStyle = .fill(radius: 4)) }
```

- Không hover khi `isEnabled == false`.
- Màu: `DS.Palette.hoverFill`, `DS.Palette.hoverStroke` (động Light/Dark).
- Ánh xạ: nút Ribbon/Rail/thanh tiêu đề/thanh đáy = `.fill`; ô visual pane Visualizations và ô "More visuals" = `.outline`; mục danh sách (Data pane, Queries, Applied Steps, Backstage, Recent) = `.row`; tab trang = `.fill(radius: 0)`.
- Lối thoát duy nhất: `// biHover-exempt: <lý do>` trên cùng dòng (được `HoverCoverageTests` chấp nhận).

## 3. Ribbon co giãn

```swift
enum RibbonDensity { case regular, compact, mixed, iconOnly }   // dùng chung Ribbon chính và Power Query
```

Mức co đặt theo từng nhóm, thu lần lượt từ phải sang trái (`layouts`), chọn phương án rộng nhất vừa bề ngang (`ViewThatFits`); không cuộn ngang (phản hồi người dùng 2026-11-26). Mã `bipro.ribbon.cmd.*` không đổi giữa các mức (UI test tìm được ở mọi mức). Nhãn ở mức `iconOnly` chuyển thành tooltip và `accessibilityLabel`.

## 4. Sổ phủ (`docs/ui-test/COVERAGE.tsv`)

- kind mới `pqribbon`, `id` = `PQRibbonItem.id`, `context` = `<tab>`.
- `area`: `need-data-banner`, `visual-border-default`, `table-cell-vcenter`, `hover`, `model-diagram`, `window-resize-cursor` (`exempt`: XCUITest không đọc con trỏ), `window-layout-sizes`.
