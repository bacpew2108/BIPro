# Research: Phase J — Chỉnh giao diện

Ngày 2026-11-26. Quan sát gốc ghi ở mục "Quan sát Power BI" của `spec.md` (ảnh `docs/phase-j-evidence/vm-j/`, `docs/phase-j-evidence/dbdiagram/`). File này chốt cách làm.

## R1. Khi nào hiện "Add data to your report" (US1)

- **Quyết định**: `AddDataPanel.isShown` = mô hình chưa có bảng người dùng **và** trang hiện tại chưa có visual nào. Thêm `NeedDataBanner` (dải thông tin trên canvas, nút ✕) khi trang có visual mà mô hình chưa có bảng; trạng thái "đã đóng" giữ trong `DocumentState` (không lưu tệp).
- **Lý do**: đúng quan sát VM (`01`, `02`): thêm visual là màn biến mất, xoá visual là hiện lại; Power BI hiện dải "You need data to build a visual".
- **Phương án bỏ**: ẩn vĩnh viễn sau lần thêm đầu (khác Power BI).

## R2. Viền xám cho visual mới (US1)

- **Quyết định**: `PBIRNewVisual.makeJSON` thêm `visualContainerObjects.border` = `show: true`, `color: '#B3B3B3'` (Literal) cho visual dữ liệu và slicer; **không** thêm cho `textbox`, `shape`, `image`, `actionButton`, `pageNavigator`, `bookmarkNavigator` (chúng có viền/outline riêng). Bộ vẽ đã đọc `border.show/color/width/radius` (`ReportCanvas.swift` ~dòng 242), Format pane đã có nhóm Visual border nên không phải viết thêm UI.
- **Lý do**: người dùng chọn "thuộc tính viền thật" (lưu `.pbix`, Power BI cũng thấy). Power BI mặc định không viền (`05`), đây là khác biệt chủ ý. Màu `#B3B3B3` đủ thấy trên nền trắng mà không nặng như đen. **Cổng VM (T013, 2026-11-26)**: Desktop đọc đúng `show/color`, tự bo góc 8 px khi thiếu `radius`, dày 1 px; BI Pro vẽ góc vuông khi thiếu, nên visual mới ghi hẳn `radius: 8D` và mở lại trên Desktop thấy đúng (`docs/phase-j-evidence/vm-j/gate-border.png`).
- **Kiểm**: unit test JSON (có `border.show = true`, tệp đọc lại được); cổng VM: mở tệp lưu từ BI Pro trong Power BI Desktop thấy viền và Format ▸ Visual border = On.
- **Phương án bỏ**: viền vẽ riêng ở edit mode (người dùng không chọn).

## R3. Kích thước Power Query Editor (US2)

- **Quyết định**: `ShellView` đọc cỡ cửa sổ chính (`GeometryReader` ở gốc, lưu vào `state.windowSize`), sheet Power Query đặt `.frame(width: max(1067, 0.97·W), height: max(660, 0.97·H))` (người dùng yêu cầu phóng to hơn 90% sau khi dùng thử, 2026-11-26; sàn = 97% cỡ nhỏ nhất 1100 × 680). Sheet không chạy theo khi cửa sổ chính đổi cỡ lúc đang mở (Power BI cũng là cửa sổ độc lập); không thêm viền đổi cỡ cho sheet (spec cho phép).
- **Lý do**: hiện sheet dùng `idealWidth 1280 × 800` nên trên màn 1600×1000 chỉ ~80% rộng, và bé hơn hẳn khi cửa sổ lớn.
- **Phương án bỏ**: mở cửa sổ `NSWindow` riêng (phá luồng `interactiveDismissDisabled`, đóng/áp dụng, test hiện có).

## R4. Ribbon Power Query 6 tab (US2)

- **Quyết định**: thêm `.tools`, `.help` vào `QueryRibbonTab`; viết lại `QueryRibbonView` theo đúng nhóm/thứ tự quan sát (spec). Mỗi nút là một mục khai báo `PQRibbonItem(id, title vi/en, symbol, size: large|small, menu: Bool, action: QueryRibbonCommand?, disabledReason)`; nút có `action` gọi lệnh BI Pro sẵn có, nút không có `action` thì xám + tooltip song ngữ. Bảng ánh xạ lệnh cũ → vị trí mới ở `data-model.md` (không mất lệnh nào; lệnh BI Pro có mà Power BI không có thì giữ ở nhóm gần nghĩa nhất và ghi lại).
- Bố cục khung: Queries `[n]` có nút `<` thu gọn; thanh công thức ✕ ✓ *fx* + `⌄` mở rộng (đã có `FormulaBarView`, thêm nút); lưới có biểu tượng kiểu ở tiêu đề + số dòng (kiểm `PreviewGridView`, bổ sung phần thiếu); Query Settings có ✕; thanh trạng thái "N COLUMNS, M ROWS · Column profiling based on top 1000 rows" và "PREVIEW DOWNLOADED AT <giờ>".
- Tab View: Query Settings, Formula Bar, Column quality/distribution/profile nối với toggle sẵn có; Monospaced, Show whitespace, Always allow, Go to Column [vô hiệu nếu chưa có] — chốt ở tasks theo khả năng của `PreviewGridView`.
- **Mã định danh**: `bipro.pq.tab.<tab>`, `bipro.pq.cmd.<id>`; mỗi nút một dòng sổ phủ kind `pqribbon`.

- **Co giãn (phản hồi 2026-11-26)**: không cuộn ngang. `PQRibbonDensity { regular, compact, mixed, iconOnly }`, mức co đặt **theo từng nhóm** và thu lần lượt từ phải sang trái (`QueryRibbonView.layouts`), chọn bằng `FittingVariants` (R9): tất cả đầy đủ → tất cả `compact` (biểu tượng, chữ nhỏ) → từng nhóm `mixed` (nút nhỏ chỉ còn biểu tượng) → từng nhóm `iconOnly` (mọi nút chỉ biểu tượng xếp ba hàng; Close & Apply giữ chữ). Thu cả tab một lúc bỏ chữ quá sớm nên đã bỏ. Chữ ẩn thì tên nằm trong tooltip và `accessibilityLabel`. Ribbon chính (US6) theo cùng nguyên tắc.

## R5. Chữ giữa dòng ở Table view (US3)

- **Quyết định**: `GridTableView` dùng `NSTextFieldCell` (cell-based). Thêm lớp `VCenteredTextFieldCell: NSTextFieldCell` ghi đè `titleRect(forBounds:)` (và `drawInterior`, `select/edit` cho ô đang sửa nếu có) để dời chữ xuống `(bounds.height − cellSize.height)/2`. Áp dụng cho cột số dòng và mọi cột dữ liệu.
- **Kiểm**: unit test đo `titleRect` của cell trong khung 24 pt cho chữ 12 pt: lệch trên/dưới ≤ 1 pt; UI test chụp ô (XCUITest) so khung chữ (không cần vì unit test đủ, giữ 1 ca hồi quy hình nếu rẻ).

## R6. Hover nhất quán (US4)

Quan sát Power BI: Ribbon = nền xám nhạt bo góc (`03`); ô visual = khung vuông xám 1 px (`04`); visual trên canvas = viền rất nhạt + thanh tiêu đề visual (`06`).

- **Quyết định**: thêm vào DesignSystem:
  - `DS.Palette.hoverFill` (Light: đen 6%, Dark: trắng 8%), `DS.Palette.hoverStroke` (xám 1 px).
  - `HoverHighlight` (ViewModifier, `.onHover` + `@Environment(\.isEnabled)`: không hover khi vô hiệu) với kiểu `.fill(radius)`, `.outline`, `.row`.
  - ButtonStyle `BIPlainButtonStyle(hover: .fill/.outline/.row)` thay `.buttonStyle(.plain)` / `.borderless` ở **175 chỗ / 60 tệp**; `onTapGesture` bấm được (50 chỗ) thêm `.biHover(...)`.
  - Canvas: visual không chọn khi rê → viền xám 1 px mờ + hiện thanh tiêu đề visual (đã có cho visual đang chọn; kiểm `ReportCanvas`/`EditCanvasOverlay`).
- **Phạm vi**: phần tử tự vẽ (plain/borderless/onTapGesture, ô danh sách, tab, Rail, tab trang, thanh đáy, pane). Điều khiển chuẩn macOS (nút bordered trong hộp thoại, Toggle, Picker, Stepper, ô chọn) giữ giao diện hệ thống, vì macOS tự phản hồi khi bấm và thêm nền hover sẽ lệch chuẩn Apple — **người dùng xác nhận ở cổng 2**.
- **Kiểm (SC-005)**: test nguồn `HoverCoverageTests` (swift test) đếm `.buttonStyle(.plain)`, `.buttonStyle(.borderless)`, `.onTapGesture` không đi kèm `biHover`/`BIPlainButtonStyle` trong `Sources/BIPro` → phải bằng 0 (danh sách ngoại lệ có lý do, ví dụ nền canvas bắt cú bấm bỏ chọn). Thêm UI test rê chuột lấy ảnh nút trước/sau (khác pixel).

## R7. Sơ đồ quan hệ kiểu dbdiagram (US5)

Theo quan sát dbdiagram (`docs/phase-j-evidence/dbdiagram/`), người dùng chọn "theo hẳn dbdiagram":

- **Thẻ bảng**: đầu thẻ 32 pt màu `DS.Palette.diagramHeader` (chàm đậm từ màu nhấn BI Pro, không dùng xanh của dbdiagram để giữ nhận diện; Dark: chàm sáng hơn), biểu tượng bảng + tên chữ trắng đậm, menu `…` giữ. Thân nền `canvas` xám nhạt, dòng 28 pt: tên (cột khoá in đậm + biểu tượng `key` khi là đầu "một", `link` khi là đầu "nhiều"), kiểu dữ liệu bên phải chữ đơn cách `secondaryLabel` theo tên TMDL (`int64`, `double`, `decimal`, `string`, `dateTime`, `boolean`), nhãn `DAX` cho cột tính toán; measure ở cuối sau đường kẻ, biểu tượng `function`. Bóng đổ nhẹ, bo 4 pt.
- **Đường nối**: lộ trình vuông góc bo góc 4 pt: ra cạnh phải dòng cột nguồn → đoạn ngang 24 pt → trục dọc → đoạn ngang vào cạnh trái dòng cột đích (đổi phía khi bảng đích nằm bên trái; hai bảng chồng theo chiều ngang thì vòng ra cùng phía). Các đường chung một cột nguồn dùng chung trục. Nét xám 1 pt; không hoạt động = nét đứt.
- **Ký hiệu**: đầu "một" = vạch `|`; đầu "nhiều" = vòng tròn + chân chim `o<` (vẽ bằng `Path`). Một-một: vạch hai đầu; nhiều-nhiều: chân chim hai đầu.
- **Lọc hai chiều**: dbdiagram không có khái niệm này; vẽ huy hiệu tròn nhỏ `⇄` giữa trục đường nối khi lọc hai chiều, không có huy hiệu khi một chiều; tooltip ghi rõ chiều lọc (giữ tooltip hiện có). Bỏ mũi tên tam giác cũ.
- **Hover/chọn**: rê thẻ → viền thẻ màu nhấn, dòng đang rê nền `selectionSoft`; rê đường nối → đường màu nhấn 2 pt, nhãn `1` / `0..*` ở hai đầu, hai dòng cột nền `selectionSoft`; chọn → giữ trạng thái hover + mở bảng thuộc tính như hiện nay. Chấm chạy dọc đường và núm kéo đổi lộ trình của dbdiagram: **không làm** (trang trí/đổi lộ trình tay ngoài phạm vi).
- **Giữ**: kéo thẻ, kéo cột tạo quan hệ, sửa/xoá, bố cục, ẩn bảng, zoom, mã `bipro.model.*` hiện có.
- **Tách code**: `ModelWorkspace.swift` (TableCard, RelationshipLine) tách ra `Model/Diagram/DiagramTableCard.swift`, `Model/Diagram/DiagramRoute.swift` (hàm thuần tính lộ trình, test được), `Model/Diagram/DiagramLine.swift`.

## R8. Con trỏ đổi cỡ ở viền cửa sổ (US6, FR-017)

- Hiện trạng: cửa sổ `DocumentGroup` + `.windowStyle(.hiddenTitleBar)` (`App.swift`), styleMask có `.resizable`; thanh tiêu đề tự vẽ gắn `WindowDragGesture()` (`TitleBar.swift`); Rail sát mép trái, pane sát mép phải, thanh trạng thái sát mép dưới.
- Giả thuyết (kiểm bằng `/diagnosing-bugs` ở task đầu US6, ghi kết quả vào đây): (a) view SwiftUI/AppKit sát mép (NSTableView, `NSHostingView` có cursor rect, `NSCursor.set()` của canvas) đặt lại con trỏ mũi tên đè vùng đổi cỡ; (b) `WindowDragGesture` chiếm mép trên; (c) cửa sổ đang ở trạng thái `fullScreen`/zoom khiến không đổi cỡ được. Cách tái hiện: `cliclick m:` tới mép, `screencapture -C` vùng nhỏ quanh con trỏ, so hình con trỏ.
- **Quyết định**: sửa đúng nguyên nhân; nếu là (a) thì chừa dải 4 pt sát mép không đặt cursor rect / không `NSCursor.set()`. Không tự vẽ vùng đổi cỡ trừ khi macOS không làm được. Người dùng xác nhận bằng tay (XCUITest không đọc được con trỏ).

### Kết quả chẩn đoán (T036, 2026-11-26): chưa tái hiện được

Cách đo: rê chuột thật (cliclick) tới viền rồi đọc con trỏ hệ thống (`NSCursor.currentSystem`, mã băm ảnh), không chụp màn hình.
Cửa sổ tài liệu (Report, Table view, Model view, tệp Nhom6), cửa sổ Màn hình Khởi động, và sau khi rê trên visual: **viền trái/phải/trên/dưới
và góc đều đổi sang con trỏ đổi cỡ** trong dải khoảng ±3 pt quanh viền (ngoài dải là mũi tên thường). Cửa sổ phủ kín màn hình: con trỏ vẫn
đổi (chỉ chiều thu nhỏ). Giả thuyết (a), (b) bị loại. Còn lại: chế độ toàn màn hình (nút xanh của macOS; không đổi cỡ được theo thiết kế
của macOS) hoặc dải bắt chuột ~3 pt quá hẹp so với kỳ vọng.

### Quyết định và sửa (T037, 2026-11-26)

Người dùng chọn nới vùng bắt chuột (thay quyết định "không tự vẽ vùng đổi cỡ" ở trên, vì macOS không có API nới dải của nó).
`Shell/WindowEdgeResize.swift`: view trong suốt gắn vào khung cửa sổ (`contentView.superview`, trên cả thanh tiêu đề), chỉ nhận
chuột ở dải 6 pt phía trong viền (góc dài 14 pt, tránh nút đỏ/vàng/xanh), đặt cursor rect `NSCursor.frameResize` và tự
`setFrame` khi kéo, kẹp theo `minSize`/`contentMinSize`. Tắt khi toàn màn hình, cửa sổ không đổi cỡ được hoặc có sheet.
XCUITest đọc được `NSCursor.currentSystem` nên `window-resize-cursor` chuyển từ `exempt` sang có ca (UI-J-042, UI-J-043).

## R9. Bố cục khi đổi cỡ (US6, FR-018)

Quan sát Power BI (`07`): Ribbon có 3 mức: nút lớn → nút nhỏ biểu tượng + chữ (3 hàng) → chỉ biểu tượng; nhóm không vừa đẩy ra ngoài; thanh tiêu đề ẩn tài khoản, Search co lại; canvas tự thu.

- **Quyết định**:
  - Ribbon: mức co `RibbonDensity { regular, compact, mixed, iconOnly }` đặt theo từng nhóm, thu lần lượt từ phải sang trái; không cuộn ngang (phản hồi 2026-11-26). Chọn phương án bằng `DesignSystem/FittingVariants.swift`: chỉ dựng **một** phương án, đo bề rộng, tràn thì chuyển phương án kế. Đã bỏ `ViewThatFits`: nó dựng mọi phương án, làm dựng Ribbon chậm khoảng 25 lần (≈ 1,8 s một lần ở bản debug; bộ khói UI 194 s → 358 s).
  - Thanh tiêu đề: Search `frame(minWidth: 160, idealWidth: 340, maxWidth: 340)`; tên tệp + trạng thái lưu `lineLimit(1)` + `truncationMode(.middle)`, có `layoutPriority`; ẩn chữ "Unsaved changes" khi hẹp (giữ chấm).
  - Pane, tab trang, thanh trạng thái, thẻ AddDataPanel, header các pane: rà `lineLimit(1)` + co giãn; `AddDataPanel` 4 ô co theo bề rộng (Power BI thu nhỏ cả cụm).
  - Cỡ tối thiểu giữ 1100 × 680 (DocumentGroup); bỏ khai báo trùng `minWidth: 1000` ở `ShellView` để chỉ còn một nguồn.
- **Kiểm (SC-007)**: XCUITest `WindowSizeLayoutTests` đặt cửa sổ 1100×680, 1440×900, toàn màn hình; mỗi workspace × 2 ngôn ngữ: lấy khung mọi phần tử con của `bipro.ribbon.panel` và thanh tiêu đề, kiểm không giao nhau và nằm trong khung cha; chụp ảnh lưu bằng chứng. Người dùng duyệt ảnh.

## R10. Kiểm thử và sổ phủ

- Mỗi US có ca XCUITest mới trong `UITests/BIProUITests/Areas/PhaseJ*.swift`, nhóm `phasej` trong `UITests/groups.txt`; ca nhẹ của US1, US2 vào bộ khói.
- Sổ phủ: thêm dòng `pqribbon` cho mọi nút Power Query (bật: `covered` bằng ca bấm; vô hiệu: `disabled-by-design` kiểm tooltip), dòng `area` cho hover, diagram, window-resize (con trỏ: `exempt` có lý do "XCUITest không đọc con trỏ", người dùng kiểm tay).
- Không đổi byte `.pbix` khi mở-lưu không sửa (`RoundTripUnchangedTests` giữ qua); chuỗi mới qua `bi()`/`biN()`, `RibbonBilingualTests` mở rộng cho Ribbon Power Query.
