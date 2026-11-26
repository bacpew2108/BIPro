# Plan: Phase J — Chỉnh giao diện theo phản hồi dùng thử

**Thư mục**: `specs/018-j-chinh-giao-dien` | **Ngày**: 2026-11-26 | **Spec**: [spec.md](spec.md)

## Tóm tắt

Sáu chỉnh sửa giao diện từ phản hồi dùng thử, làm theo quan sát Power BI Desktop 2.159 trên VM và dbdiagram.io (REA):

1. "Add data to your report" chỉ hiện khi chưa có bảng **và** trang chưa có visual; thêm dải "Cần dữ liệu để dựng visual"; visual mới có viền xám thật (`visualContainerObjects.border`) lưu trong `.pbix`.
2. Chữ giữa dòng ở lưới Table view (cell căn giữa dọc).
3. Hover cho mọi phần tử tự vẽ bấm được, qua một bộ modifier/ButtonStyle chung, có test nguồn chặn thiếu.
4. Sơ đồ Model view theo kiểu dbdiagram: thẻ đầu màu, cột + kiểu dữ liệu, đường gấp khúc vuông góc vào đúng dòng cột, ký hiệu `|` / `o<`, hover/chọn tô sáng.
5. Power Query Editor phủ 90% cửa sổ, Ribbon 6 tab đúng nhóm/thứ tự Power BI (nút chưa có thì xám + tooltip), khung Queries/thanh công thức/Query Settings/thanh trạng thái như ảnh.
6. Tìm và sửa nguyên nhân mất con trỏ đổi cỡ ở viền cửa sổ; Ribbon co giãn 3 mức như Power BI, thanh tiêu đề và pane co giãn không đè chữ.

Chi tiết quyết định: [research.md](research.md) (R1–R10).

## Bối cảnh kỹ thuật

**Ngôn ngữ**: Swift 6 / SwiftUI + AppKit, macOS 15 (Apple Silicon)
**Phụ thuộc**: không thêm thư viện. Quan sát dbdiagram dùng Chrome không đầu + CDP (chỉ đọc trang, không tải gói), đã xong ở bước này.
**Lưu trữ**: `.pbix` (PBIR `visual.json`): chỉ thêm khối `border` vào visual **mới tạo**; bất biến byte khi mở-lưu không sửa giữ nguyên.
**Kiểm thử**: XCTest (`swift test`), XCUITest (`scripts/ui-test.sh`, nhóm mới `phasej`), sổ phủ `docs/ui-test/COVERAGE.tsv`, cổng VM Power BI cho viền.
**Đích**: app desktop macOS `build/BI Pro.app`.
**Hiệu năng**: hover không làm chậm vẽ lại (onHover chỉ đổi trạng thái của chính phần tử); Ribbon chỉ dựng một phương án co giãn mỗi lần (`FittingVariants`, research R9); Model view vẫn mượt với Nhom6 (~20 bảng).
**Ràng buộc**: màu nhấn chàm BI Pro (không dùng xanh dbdiagram hay teal Power BI); song ngữ Việt/Anh; Light/Dark; mã `bipro.*` cũ giữ nguyên.
**Quy mô**: ~175 chỗ `.buttonStyle(.plain/.borderless)` trong 60 tệp + 50 `onTapGesture`; ~60 nút Ribbon Power Query (6 tab).

## Kiểm theo hiến pháp

| Nguyên tắc | Đánh giá |
|---|---|
| I. Quan sát Power BI trước | Đạt: quan sát VM 2026-11-26 (Add data, hover, cửa sổ hẹp), 6 ảnh Power Query của người dùng, dbdiagram bằng REA; ghi trong spec + `docs/phase-j-evidence/`. Phần chưa quan sát (khoá màu viền, Table view Power BI) ghi `[SUY ĐOÁN]`, có cổng VM. |
| II. Golden Power BI | Đạt: không đổi số liệu; viền kiểm bằng cổng VM mở tệp trong Desktop. |
| III. Native, không thư viện ngoài | Đạt: SwiftUI/AppKit. |
| IV. Ranh giới dữ liệu/mạng | Đạt: REA chỉ đọc trang dbdiagram công khai theo yêu cầu người dùng, không tải gói; ảnh VM đã cắt tên tài khoản; VM đã dọn (Desktop tắt). |
| V. Hợp đồng trước, mỗi file một chủ | Đạt: hợp đồng ở `contracts/ui-contracts.md` (AXID, HoverStyle, RibbonDensity); bảng sở hữu file bên dưới; các gói sửa tập file không giao nhau, riêng gói Hover chạm nhiều tệp nên làm **sau cùng**, tuần tự. |
| Ràng buộc sản phẩm: nút Power BI chưa làm hiện xám + tooltip | Đạt (Ribbon Power Query). |
| Lái VM | Người dùng cho phép cho Phase J (ghi ở spec, mục Giả định). |

Kiểm lại sau thiết kế: không vi phạm, không cần mục Complexity Tracking.

## Cấu trúc

### Tài liệu

```text
specs/018-j-chinh-giao-dien/
├── spec.md  plan.md  research.md  data-model.md  quickstart.md
├── contracts/ui-contracts.md
├── checklists/requirements.md
└── tasks.md            # bước /speckit-tasks
docs/phase-j-evidence/  # vm-j/ (Power BI), dbdiagram/ (REA), ảnh bằng chứng sau khi làm
```

### Mã nguồn (gói việc và file sở hữu)

| Gói | Story | File chính (sửa/thêm) |
|---|---|---|
| J1 Báo cáo trống + viền | US1 | `Report/AddDataPanel.swift`, `Report/ReportWorkspace.swift`, `Report/NeedDataBanner.swift` (mới), `PBIXKit/Writing/PBIRNewVisual.swift`, `DocumentState+Report.swift` |
| J2 Power Query | US2 | `Query/Editor/QueryRibbonCommand.swift`, `QueryRibbonView.swift` (viết lại), `PQRibbonCatalog.swift` (mới), `QueryEditorWindow.swift`, `FormulaBarView.swift`, `QueryListView.swift`, `PreviewGridView.swift`, `Shell/ShellView.swift` (cỡ sheet) |
| J3 Table view | US3 | `Table/TableWorkspace.swift`, `Table/VCenteredTextFieldCell.swift` (mới) |
| J4 Sơ đồ | US5 | `Model/ModelWorkspace.swift`, `Model/Diagram/DiagramTableCard.swift`, `DiagramRoute.swift`, `DiagramLine.swift` (mới) |
| J5 Cửa sổ + co giãn | US6 | `App.swift`, `Shell/TitleBar.swift`, `Shell/Ribbon/RibbonView.swift`, `Shell/Ribbon/RibbonItemViews.swift`, `Shell/ShellView.swift` (sau J2), `Shell/StatusBar*`, `Panes/*` header |
| J6 Hover | US4 | `DesignSystem/Hover.swift` (mới), `DesignSystem/Palette*`, rồi thay kiểu nút ở mọi tệp (làm sau J1–J5) |
| Chung | — | `DesignSystem/AccessibilityID.swift`, `UITests/BIProUITests/Support/IDs.swift`, `UITests/BIProUITests/Areas/PhaseJ*.swift`, `UITests/groups.txt`, `UITests/smoke.txt`, `docs/ui-test/COVERAGE.tsv`, `Tests/BIProTests/PhaseJ/*` |

Thứ tự: J1 (P1) → J2 (P1) → J3 → J4 → J5 → J6. J3 và J4 độc lập, làm song song được. J6 cuối vì chạm hầu hết tệp giao diện (tránh xung đột). Mỗi gói: test đỏ trước (`/tdd`), build, `swift test`, ca XCUITest của gói, cập nhật sổ phủ.

## Rủi ro

| Rủi ro | Xử lý |
|---|---|
| Khoá/định dạng màu viền khác Power BI → Desktop bỏ qua | Cổng VM ngay sau J1 (mở tệp trong Desktop); sửa theo cách Desktop tự lưu khi bật Visual border tay |
| Viết lại Ribbon Power Query làm mất lệnh | `PQRibbonCatalogTests` bắt mọi `QueryRibbonCommand` phải có chỗ; ca UI test Power Query cũ (UI-PQ-001…008) phải qua |
| Nguyên nhân mất con trỏ đổi cỡ không rõ | Task chẩn đoán riêng (`/diagnosing-bugs`) trước khi sửa; báo người dùng nếu là giới hạn macOS |
| `ViewThatFits` đo nhiều biến thể Ribbon làm chậm | Đã xảy ra (bộ khói 358 s); thay bằng `FittingVariants` chỉ dựng một phương án (research R9) |
| Thay 175 kiểu nút gây đổi hình ngoài ý muốn | Làm cuối; chạy `--full` + `--audit`; ảnh trước/sau các màn chính |
