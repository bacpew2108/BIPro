# Hợp đồng: Mã định danh phần tử (`accessibilityIdentifier`)

Nguồn sự thật cho mã mà code app gắn và test tìm. Mã đổi ở đây trước, rồi mới đổi ở code và test.

## Quy ước đặt tên

- Dạng: `bipro.<khu-vực>.<đối-tượng>[.<biến-thể>]`, chữ thường, tiếng Anh không dấu, dấu chấm ngăn cấp, gạch ngang trong từ ghép.
- **Không phụ thuộc ngôn ngữ giao diện** (Việt/Anh) và không phụ thuộc nhãn hiển thị.
- Gắn bằng `.accessibilityIdentifier(_:)`; **không đổi** `accessibilityLabel`/`Value`/`Hint` đang có cho VoiceOver, không đổi bố cục hay hành vi.
- Phần tử lặp theo dữ liệu mang mã ổn định lấy từ dữ liệu, không lấy chỉ số vị trí: visual dùng `id` trong `visual.json`, trường dùng `<bảng>.<cột>`.
- Mỗi mã chỉ gắn **một** phần tử trong một màn hình tại một thời điểm.
- **Container và phần tử lá khác nhau (đã đo 2026-11-24):** mã đặt bằng `.axID` trên một *container* (cửa sổ, danh sách, nhóm) **ghi đè mã của mọi phần tử con** (mọi nút trong Settings mang mã của cửa sổ). Container (cửa sổ, `bipro.*.list`, `bipro.filters.pane`, `bipro.canvas.page`…) phải dùng `.axContainerID` (`accessibilityElement(children: .contain)`); `.axID` chỉ cho phần tử lá (nút, ô, chữ).

## Danh mục đợt đầu

| Mã | Phần tử | Dùng bởi |
|---|---|---|
| `bipro.window.main` | Cửa sổ tài liệu | mọi ca |
| `bipro.titlebar.save` / `.undo` / `.redo` | Nút trên thanh tiêu đề | CANVAS |
| `bipro.titlebar.settings` | Bánh răng Cài đặt | SETTINGS |
| `bipro.titlebar.theme` | Menu Sáng/Tối/Theo hệ thống | SETTINGS |
| `bipro.ribbon.tab.<file\|home\|insert\|modeling\|design\|view\|optimize\|help>` | Tab Ribbon | SHELL |
| `bipro.ribbon.panel` | Container vùng nội dung Ribbon (UI test tìm nút trong riêng vùng này) | SHELL |
| `bipro.ribbon.cmd.<commandID>` | Nút Ribbon, `commandID` = `RibbonCommandID` (`newVisual`, `getData`, `refresh`…) | SHELL |
| `bipro.rail.<report\|table\|model\|dax\|tmdl>` | Nút workspace ở Rail | SHELL |
| `bipro.start.card.<blank\|onelake\|excel\|sql\|sample\|other>` | 6 thẻ Màn hình Khởi động (`onelake` và `sample` vô hiệu) | BOOT |
| `bipro.start.recent.list` / `bipro.start.recent.item.<n>` | Danh sách gần đây | REG (BUG-01) |
| `bipro.backstage.item.<home\|open\|save\|saveas\|getdata\|export\|options\|about>` | Mục File Backstage | SHELL |
| `bipro.backstage.recent.list` / `bipro.backstage.recent.item.<n>` | Danh sách Recent trong Backstage | REG (BUG-01) |
| `bipro.options.section.<datalod\|regional\|report>` | Mục trong hộp Options | SETTINGS |
| `bipro.settings.window` | Cửa sổ Cài đặt `⌘,` | SETTINGS |
| `bipro.settings.appearance.<system\|light\|dark>` | Lựa chọn giao diện | SETTINGS, REG (BUG-04) |
| `bipro.settings.language.<system\|vi\|en>` | Lựa chọn ngôn ngữ | SETTINGS, REG (BUG-02/03) |
| `bipro.canvas.page` | Vùng trang báo cáo | CANVAS |
| `bipro.canvas.visual.<visualID>` | Từng visual | CANVAS, REG (BUG-05/06) |
| `bipro.canvas.handle.<n\|s\|e\|w\|ne\|nw\|se\|sw>` | Tay nắm đổi cỡ của visual đang chọn | REG (BUG-06) |
| `bipro.pages.tab.<pageID>` | Tab trang | CANVAS |
| `bipro.datapane.table.<bảng>` | Hàng bảng | DATA |
| `bipro.datapane.field.<bảng>.<cột>` | Hàng trường (gồm ô tích; xem R5 trong `research.md`) | DATA |
| `bipro.datapane.search` | Ô tìm trong Data pane (tìm thì các bảng và thư mục tự mở) | DATA |
| `bipro.datapane.measure.<bảng>.<tên>` | Dòng measure trong Data pane | DATA, MODEL |
| `bipro.datapane.hierarchy.<bảng>.<tên>` | Dòng phân cấp (hierarchy) trong Data pane | DRILL |
| `bipro.buildpane.well.<tên-well>` | Ô Fields/Axis/Values của visual đang chọn | REG (BUG-03), DATA |
| `bipro.buildpane.field.<tên-well>.<thứ tự>` | Dòng một trường trong ô (menu chuột phải: đổi tên cho visual, chuyển ô, bỏ) | MODEL |
| `bipro.filters.pane` | Pane Filters | CANVAS |
| `bipro.dax.editor` / `.run` / `.results` | Trình soạn, nút Run, bảng kết quả DAX | DAX |
| `bipro.empty.card.<excel\|sql\|paste\|sample>` | Thẻ trạng thái trống "Add data" | REG (BUG-02) |
| `bipro.vis.gallery.<loại>` | Ô loại visual trong Visualizations (`loại` = tên loại ở `VisualTypes`, ví dụ `clusteredColumnChart`) | VIS (40 loại) |
| `bipro.vis.more.<loại>` | Ô trong popover More visuals (Insert) cho loại không có ô ở Visualizations (`textbox`, `image`, `slicer` dạng khác…) | VIS |
| `bipro.canvas.interaction.<visualId>.<filter\|highlight\|none>` | Nút Filter/Highlight/None trên visual đích khi bật Edit interactions | INTERACT |
| `bipro.filters.add.<visual\|page\|report>` / `bipro.filters.card.<nhãn>` / `bipro.filters.remove.<nhãn>` | Nút thêm bộ lọc, thẻ bộ lọc, nút bỏ thẻ | FILTER |
| `bipro.bookmarks.add` / `bipro.bookmarks.row.<id>` | Nút + và từng hàng trong Bookmarks pane | BOOKMARK |
| `bipro.table.grid` / `bipro.table.filter` | Lưới dữ liệu và ô lọc theo cột của Table view | TABLE |
| `bipro.format.card.<tên>` / `bipro.format.search` | Thẻ và ô tìm của Format pane | FMT |
| `bipro.analytics.<đường>` | Mục trong Analytics pane | FMT |
| `bipro.model.relationship.<id>` / `bipro.model.table.<bảng>` | Quan hệ và bảng trên sơ đồ Model | MODEL |
| `bipro.dialog.<tên>.<default\|cancel\|close>` | Nút mặc định/huỷ/đóng của từng hộp thoại và sheet | KEY (Enter/Esc), mọi hộp |
| `bipro.table.cell` / `bipro.table.header.<cột>` | Lưới Table view | TABLE |
| `bipro.pq.step.<n>` / `bipro.pq.advanced.<done\|editor>` | Bước áp dụng và Advanced Editor | PQ |
| `bipro.getdata.connector.<csv\|excel\|json\|sqlite\|parquet\|postgres>` | Thẻ connector Get Data | GETDATA |
| `bipro.export.<pdf\|png\|csv>` | Lựa chọn trong hộp Export | EXPORT |
| `bipro.report.needDataBanner` / `bipro.report.needDataBanner.close` | Dải "Cần dữ liệu để dựng visual" và nút ✕ (Phase J) | UI-J-001 |
| `bipro.pq.tab.<home\|transform\|addColumn\|view\|tools\|help>` / `bipro.pq.cmd.<id>` | Tab và nút Ribbon Power Query (Phase J) | UI-J-010… |
| `bipro.pq.queries.collapse` / `bipro.pq.settings.close` / `bipro.pq.formulabar.expand` | Nút thu gọn Queries, đóng Query Settings, mở rộng thanh công thức (Phase J) | UI-J-013 |
| `bipro.pq.status.<left\|right>` | Hai đầu thanh trạng thái Power Query (Phase J) | UI-J-013 |
| `bipro.model.card.<bảng>.row.<cột>` | Dòng cột trong thẻ bảng sơ đồ Model (Phase J) | UI-J-030 |
| `bipro.model.line.<từ>.<cột>.<đến>.<cột>` | Đường nối quan hệ trên sơ đồ Model, điểm giữa đường (Phase J) | UI-J-031 |
| `bipro.pagetabs.<desktopLayout\|mobileLayout>` | Nút chuyển bố cục Desktop / Mobile trên thanh PageTabs (Phase O) | PHASE-O |
| `bipro.qna.convertToVisual` | Nút chuyển Q&A thành visual chuẩn (Phase O) | PHASE-O |
| `bipro.pq.runScript.<editor\|ok\|trustConfirm>` | Hộp thoại Run Python / R script trong Power Query (Phase O) | PHASE-O |
| `bipro.tmdl.<previewDiff\|diff.apply\|newScript>` | Nút Preview Diff, Áp dụng Diff, New TMDL script (Phase O) | PHASE-O |
| `bipro.report.upgradeLegacyPBIR` | Nút nâng cấp báo cáo legacy `Report/Layout` sang PBIR (Phase O) | PHASE-O |
| `bipro.azureMap.baseStyle.<vector\|mapkit>` | Chuyển nền Vector ngoại tuyến / Apple MapKit trên Azure Map (Phase O) | PHASE-O |
| `bipro.export.xlsx` | Tuỳ chọn xuất Excel `.xlsx` (Phase O) | PHASE-O |
| `bipro.pq.step.folding.<n>` / `bipro.pq.viewNativeQuery` | Chỉ báo SQL Folding và sheet Xem truy vấn gốc (Phase P) | PHASE-P |
| `bipro.perf.<copyQuery\|runInDax\|exportJson>` | Hành động Copy query, Run in DAX query view, Export JSON của Performance Analyzer (Phase P) | PHASE-P |
| `bipro.dax.format` | Nút định dạng DAX tự động (Phase P) | PHASE-P |
| `bipro.vis.importPbiviz` | Mục nhập tệp Custom Visual `.pbiviz` (Phase P) | PHASE-P |
| `bipro.export.pptx` | Tuỳ chọn xuất PowerPoint `.pptx` (Phase P) | PHASE-P |
| `bipro.pbip.reloadBanner` | Thanh thông báo tải lại dự án `.pbip` thay đổi từ bên ngoài (Phase P) | PHASE-P |
| `bipro.pbit.parameterPrompt` | Hộp thoại nhập tham số khi mở `.pbit` (Phase P) | PHASE-P |
| `bipro.ribbon.cmd.moreVisuals.fromFile` | Mục "From my files" trong menu More visuals (hoàn thiện Phase P, specs/022) | PHASE-P2 |
| `bipro.cv.caution` / `bipro.cv.caution.<import\|cancel\|dontShow>` | Hộp cảnh báo trước khi nhập custom visual | PHASE-P2 |
| `bipro.cv.importSuccess` | Thông báo nhập custom visual thành công | PHASE-P2 |
| `bipro.cv.reimport` / `bipro.cv.reimport.<update\|cancel>` | Hộp "Visual already exists" khi nhập lại gói cùng guid | PHASE-P2 |
| `bipro.pbip.saveConflict` / `bipro.pbip.saveConflict.<overwrite\|apply\|cancel>` | Hộp ⌘S khi thư mục dự án đã đổi bên ngoài | PHASE-P2 |
| `bipro.calcgroup.implicitPrompt` / `bipro.calcgroup.implicitPrompt.<yes\|cancel>` | Hộp hỏi bỏ implicit measures khi tạo nhóm tính toán đầu tiên | 025 |
| `bipro.pbip.openWarnings` / `bipro.pbip.openWarnings.close` | Hộp báo phần dự án `.pbip` chưa áp dụng được khi mở | PHASE-P2 |
| `bipro.pbip.rewrittenFiles` / `bipro.pbip.rewrittenFiles.close` | Hộp báo tệp TMDL không gộp được vào chữ dự án sau ⌘S | PHASE-P3 |
| `bipro.vis.custom.<guid>` | Biểu tượng custom visual đã nhập, hàng dưới thư viện visual | PHASE-P2 |
| `bipro.cv.host` / `bipro.cv.host.<trust\|error\|status>` | Khung custom visual, nút tin cậy, thông báo lỗi, trạng thái dữ liệu (số lần đã gửi DataView) | PHASE-P2 |
| `bipro.pbip.reloadBanner.<apply\|dismiss>` | Nút Áp dụng thay đổi bên ngoài / đóng banner `.pbip` | PHASE-P2 |
| `bipro.pbip.openError` | Khung báo lỗi trong cửa sổ khi dự án `.pbip` không mở được (thiếu thư mục, tệp hỏng) | PHASE-P2 |
| `bipro.pbit.parameterPrompt.<load\|cancel>` / `bipro.pbit.parameterPrompt.param.<tên>` | Nút Load/Cancel và ô từng tham số của hộp `.pbit` | PHASE-P2 |

## Quy tắc thay đổi

- Thêm mã: thêm dòng vào bảng này trong cùng lát việc.
- Đổi hoặc bỏ mã: cập nhật bảng, code app và mọi test dùng mã đó trong cùng lát việc; `scripts/ui-test.sh --check-ids` (nếu có ở plan) kiểm mọi mã trong bảng đều được code gắn.
- Cấm: mã chứa dữ liệu người dùng nhạy cảm, mã dựa vào thứ tự phần tử.
