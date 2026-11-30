# Phase L: Hoàn thiện Thanh Ribbon Chính

Dùng REA để triển khai, port thẳng sang mac, đường dẫn power bi trên VM là: C:\\ProgramFiles\\WindowsApps\\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe

Trạng thái: Đã chốt kế hoạch 2026-11-30 (chưa bắt đầu Đợt 1).

## 1. Mục tiêu

Hoàn thiện **100% thanh Ribbon chính** của BI Pro trên cả 5 chế độ làm việc (**Report, Table, Model, DAX Query, TMDL**):
- **Gỡ bỏ 25 mục đám mây / Windows / liên kết web ngoài** (tương tự quyết định đã áp dụng cho Power Query Ribbon ở Phase K) để thanh Ribbon sạch 100% nút dùng được ngoại tuyến.
- **Mở khóa toàn bộ 39 mục Ribbon cục bộ** (37 `.pending` + 2 cục bộ khả thi: `Mobile layout`, `Find anomalies`) **và 30 mục menu con đang tắt** (`Buttons ▾`, `Shapes ▾`, `Refresh ▾`), đảm bảo tương thích ngược lưu/mở `.pbix` (PBIR 2.14.0 & TOM/TMDL) với Power BI Desktop 2.160.

## 2. Kiểm kê hiện trạng (2026-11-30)

Rà trực tiếp mã nguồn `Sources/BIPro/Shell/Ribbon/` (`Catalog+*.swift`, `RibbonMenus.swift`, `RibbonActions.swift`, `RibbonItemViews.swift`):

| Nhóm trạng thái | Số lượng | Chi tiết |
|---|---:|---|
| **Đang hoạt động** (`.always` / `.when`) | **71** | Đã nối thật vào `DocumentState` / `LayoutEditor` / `RibbonActions` |
| **Đang chờ (`.pending`)** | **37** | Tính năng cục bộ khả thi nhưng đang bị khóa xám |
| **Ngoài phạm vi (`.unsupported`)** | **27** | Gồm **25** mục đám mây/Windows/web-link sẽ gỡ và **2** mục cục bộ khả thi (`Mobile layout`, `Find anomalies`) sẽ mở khóa |
| **Mục con trong menu thả xuống đang xám** | **30** | `Buttons ▾` (8), `Shapes ▾` (20), `Refresh ▾` (2) |

### 2.1 Danh sách 37 mục `.pending` + 2 mục cục bộ khả thi sẽ mở khóa (39 mục)

| Tab / Workspace | Số | Mục |
|---|---:|---|
| **Home (Report)** | 2 | `Recent sources`, `New visual calculation` |
| **Insert (Report)** | 4 | `Key influencers`, `Decomposition tree`, `Narrative`, `Add a sparkline` |
| **Modeling (Report)** | 2 | `New visual calculation`, `New parameter` |
| **Design (Report)** | 5 | `Theme gallery`, `Customize theme`, `Page size`, `Page background`, `Wallpaper` |
| **View (Report)** | 4 | `Gridlines`, `Lock objects`, `Sync slicers`, `Mobile layout` *(cục bộ)* |
| **Optimize (Report)** | 3 | `Pause visuals`, `Optimization presets`, `Apply all slicers button` |
| **Data / Drill (Report)** | 4 | `Switch to next level`, `Drill through`, `Groups`, `Find anomalies` *(cục bộ)* |
| **Home (Table)** | 3 | `Copy` *(mở khóa sao chép ô/dòng)*; `Cut` / `Paste` *(dọn bỏ vì lưới Table chỉ đọc)* |
| **Column tools (Table)** | 2 | `Decimal places`, `Data groups` *(+ hoàn thiện `Data type`)* |
| **Home (Model)** | 1 | `Calculation group` |
| **Home (DAX Query)** | 3 | `Find`, `Replace`, `Command palette` |
| **Home (TMDL)** | 6 | `Cut`, `Paste`, `Format`, `Find`, `Replace`, `Command palette` |

### 2.2 Danh sách 30 mục menu thả xuống đang tắt sẽ mở khóa

- **`Buttons ▾` (8 mục):** `Right arrow`, `Reset`, `Back`, `Information`, `Help`, `Bookmark`, `Apply all slicers`, `Clear all slicers`.
- **`Shapes ▾` (20 mục):**
  - Hình chữ nhật biến thể (5): `Rounded rectangle`, `Snip single corner rectangle`, `Snip same side corner rectangle`, `Round single corner rectangle`, `Round same side corner rectangle`.
  - Hình cơ bản (9): `Pill`, `Isosceles triangle`, `Right triangle`, `Parallelogram`, `Trapezoid`, `Pentagon`, `Hexagon`, `Octagon`, `Heart`, `Speech bubble`.
  - Mũi tên khối (6): `Right arrow`, `Left arrow`, `Up arrow`, `Down arrow`, `Pentagon arrow`, `Chevron arrow`.
- **`Refresh ▾` (2 mục):** `Schema`, `Data`.

## 3. Phần cố ý gỡ bỏ (25 mục đám mây / Windows / liên kết ngoài)

Người dùng đã chốt **gỡ khỏi thanh Ribbon** (giống đã gỡ tab Help của Power Query Editor) để không còn nút xám vô dụng:

- **Tab Help (gỡ toàn bộ tab):** 10 liên kết web (`Training videos`, `Documentation`, `Support`, `Power BI blog`, `Community`, `Power BI for developers`, `Submit an idea`, `Examples`, `Consulting services`) và `External tools` (Windows-only). Giữ **About** và **Guided learning** trong menu ứng dụng macOS `BI Pro` / thanh tiêu đề.
- **Home (Report):** `OneLake catalog`, `Dataverse`, `Sensitivity`, `Publish`, `Prep data for AI`, `Copilot`.
- **Insert (Report):** `Paginated report`, `Power Apps`, `Power Automate`.
- **Modeling (Report):** `Change detection`, `Q&A setup`, `Language`, `Linguistic schema`.
- **Design (Report):** `How to create a theme`.
- **DAX Query Home:** `Copilot`.

## 4. Lộ trình 6 Đợt

Chạy theo 6 đợt từ ROI cao nhất / rủi ro thấp nhất đến nâng cao. Công việc chi tiết và tiêu chí kiểm chứng từng đợt ở [PHASE_L_TASKS.md](PHASE_L_TASKS.md).

| Đợt | Trọng tâm | Khối lượng | Cỡ |
|---|---|---|---|
| **Đợt 1** | Dọn 25 mục đám mây/tab Help + Quick Wins (Home, View, Drill, Table/Column, DAX/TMDL) | Gỡ 25 + mở 17 pending | M |
| **Đợt 2** | Tab Design hoàn chỉnh (Page size, Page background, Wallpaper, Customize theme, Theme gallery) | 5 pending | M |
| **Đợt 3** | Đủ 8 Buttons + 20 Shapes + Tab Optimize (3) + Sync Slicers (1) | 30 menu + 4 pending | L |
| **Đợt 4** | Modeling nâng cao (Data groups/Binning, Parameters What-if & Fields, Calculation groups, Refresh Schema/Data) | 4 pending + 2 menu | L |
| **Đợt 5** | Visuals nâng cao & cục bộ (Sparkline, Visual Calculations, Decomposition tree, Narrative, Key influencers, Mobile layout, Find anomalies) | 8 mục | L |
| **Đợt 6** | Cổng Power BI Desktop 2.160, XCUITest `RibbonCompletionTests`, `COVERAGE.tsv` 100%, đóng gói release | Kiểm chứng toàn bộ | M |

## 5. Luật kỹ thuật xuyên suốt

- Native macOS 100% (SwiftUI + AppKit + Swift Charts), không thêm thư viện ngoài.
- Đối chiếu định dạng PBIR 2.14.0 / TOM / TMDL với Power BI Desktop 2.160 (dùng REA khi cần kiểm chứng schema thực tế); mọi chi tiết chưa quan sát ghi `[SUY ĐOÁN]`.
- Song ngữ Việt/Anh (`bi()`/`biN()`/`Bilingual`), Dark Mode + Light Mode, giữ bất biến byte `.pbix` với các tuỳ chọn giao diện cục bộ (như `Gridlines`).
- Mọi điều khiển bấm được tuân thủ `HoverCoverageTests` (`.biHover()`/`.biPlain` hoặc `// biHover-exempt:`), nút vô hiệu không gắn `onHover` và có tooltip lý do, điều khiển mới gắn `accessibilityIdentifier` chuẩn `bipro.*`.
- Không `try!`, không `fatalError`, không lập chỉ mục chưa kiểm biên; không commit/push khi chưa được yêu cầu.
