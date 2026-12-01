# Đặc tả: Phase O — Hoàn thiện Toàn diện Ứng dụng (`0.4 Beta`)

**Thư mục**: `specs/020-o-hoan-thien-04-beta`

**Ngày tạo**: 2026-11-30

**Trạng thái**: Sẵn sàng duyệt triển khai (2026-11-30)

**Đầu vào**:
- Kế hoạch cấp trên: `docs/PHASE_O_COMPLETION_PLAN.md` và `docs/PHASE_O_TASKS.md`.
- Hiện trạng codebase tại commit `92b1f0d` (sau Phase L, M, N và 5 đợt Visuals REA — 58 loại visual, 10 loại nguồn dữ liệu, 0 pending trong `COVERAGE.tsv`).
- Chỉ dẫn người dùng (2026-11-30): Hoàn thiện toàn bộ 4 nhóm còn lại bằng REA khi cần đối chiếu Power BI Desktop `2.160.1151.0`; **giữ phiên bản đích `0.4 Beta`** (`0.4.0`) và **bỏ phần đóng gói `.dmg`**.

---

## Làm rõ

### Phiên 2026-11-30 (đã chốt với người dùng)

- **Q1**: Sau khi hoàn tất 4 nhóm, có nâng lên `1.0.0` và đóng gói bộ cài `.dmg` không?
  - **A**: **Không.** Bỏ phần đóng gói `.dmg` (`scripts/build-dmg.sh`), giữ bản phát hành đích ở **`0.4 Beta`** (`0.4.0`, đóng gói `build/BI Pro.app` + 2 Quick Look extensions bằng `scripts/build-app.sh release`) để người dùng kiểm thử thực tế trước khi lên `1.0.0`.
- **Q2**: Có triển khai lại Window DAX (`WINDOW`/`OFFSET`/`INDEX`) hay Time Intelligence (`SAMEPERIODLASTYEAR`, `TOTALYTD`, ...) không?
  - **A**: **Không.** Rà codebase xác nhận `DAXEngine` đã cài sẵn ở `Sources/DAXEngine/Functions/WindowFns.swift` và `Sources/DAXEngine/Functions/TimeIntel.swift`.
- **Q3**: Phạm vi các tính năng đám mây (OneLake, Publish, Share, Copilot, Power Apps, DirectQuery cloud, Updates/Telemetry)?
  - **A**: **Giữ ngoài phạm vi** theo Hiến pháp (`constitution.md` v1.4.0). Các mục thuần đám mây/Windows trong `OptionsDialog` hoặc `AddDataPanel` giữ trạng thái vô hiệu kèm lý do rõ ràng.

---

## Quan sát Power BI & Chiến lược REA

**Nguồn REA đã trích xuất và lưu sẵn cục bộ (không cần bật lại VM ở giai đoạn lập kế hoạch)**:
- `build/l-out/rea/`: `Microsoft.PowerBI.Client.Windows.dll`, `Microsoft.PowerBI.ClientResources.dll`, `Microsoft.PowerBI.Client.Windows.Themes.dll`, `Microsoft.PowerBI.Tabular.dll`, `pbi-windows-artifact.json`, `themes-artifact.json`, `schemas/*.json`.
- `build/visuals-rea/`: `desktop.min.js`, `desktop.reportThemeSchema.json.min.js`, `reportThemeSchema.json`, `desktop.export-pbip-dialog.min.js`, `Strings.vi.resjson`, `rea-js-evidence.json`.

**Quan sát đã xác nhận từ REA**:
1. **Bộ dữ liệu mẫu Desktop (`Nhóm 1`):** Power BI Desktop `2.160.1151.0` phân phối `SampleData\Financial Sample.xlsx` gồm đúng **16 cột**: `Segment`, `Country`, `Product`, `Discount Band`, `Units Sold`, `Manufacturing Price`, `Sale Price`, `Gross Sales`, `Discounts`, `Sales`, `COGS`, `Profit`, `Date`, `Month Number`, `Month Name`, `Year`.
2. **Hộp thoại Options (`Nhóm 2`):** `Microsoft.PowerBI.Client.Windows.dll` định nghĩa đầy đủ các nhóm mẫu cấu hình cục bộ: `pythonconfig`, `rconfig`, `queryreduction`, `autorecovery`, `savesettings`, `security`, `reportsettings`.
3. **31 thuộc tính Format Pane (`Nhóm 3`):** Toàn bộ tên đối tượng và thuộc tính (`subTitle`, `divider`, `dropShadow`, `padding`, `visualHeader`, `valueAxis`, `categoryAxis`, `zoom`, `lineStyles.areaShow`, `grid`, `rowHeaders.unfrozen`, `general.layout`) đã đối chiếu khớp `reportThemeSchema.json` của Desktop `2.160.1151.0`.

**Điểm đánh dấu `[SUY ĐOÁN]` cần xác minh REA nhanh trước khi viết code từng nhóm**:
- **Nhóm 1 (`O1-05`)**: `[SUY ĐOÁN]` Xác nhận chính xác chữ ký hàm M của `Python.Execute` và `R.Execute` (tên tham số đầu vào `dataset`, cách lọc bảng kết quả `{[Name="..."]}[Value]`) từ `Microsoft.Mashup.Client.UI.dll` / `Microsoft.Mashup.Engine*.dll` và lưu bằng chứng vào `docs/phase-o-evidence/nhom1/QUAN-SAT.md`.
- **Nhóm 2 (`O2-03`)**: `[SUY ĐOÁN]` Xác nhận cấu trúc JSON `explorationState` khi Bookmark lưu trạng thái bộ lọc/slicer (`suppressData == false`) trong `desktop.min.js` (`captureExplorationObjects`, `bookmark_2.2.0`) và lưu vào `docs/phase-o-evidence/nhom2/QUAN-SAT.md`.
- **Nhóm 4 (`O4-01`)**: `[SUY ĐOÁN]` Xác nhận cấu trúc manifest tệp `.pbip` (`version`, `artifacts`, `settings`) từ `desktop.export-pbip-dialog.min.js` và cấu trúc ZIP `.pbit` (`DataModelSchema` UTF-16LE JSON, không chứa `DataModel`) rồi lưu vào `docs/phase-o-evidence/nhom4/QUAN-SAT.md`.

---

## Kịch bản người dùng và kiểm thử *(bắt buộc)*

### User Story 1 — Mở khoá Quick Wins trên giao diện Báo cáo, Dữ liệu mẫu & Lưu trạng thái Visual mới (P1)

Người dùng mở một báo cáo trống hoặc báo cáo hiện có có thể chuyển ngay sang bố cục di động từ thanh tab trang, kết nối trực tiếp SQL Server hoặc nạp ngay bộ dữ liệu mẫu `Financials` để thực hành, đồng thời mọi chỉnh sửa trên các visual mới (`Narrative`, `Scorecard`, `Script visual`) được lưu bền vững vào `.pbix` kèm Hoàn tác/Làm lại, và visual `Q&A` chuyển đổi trực tiếp thành biểu đồ chuẩn mà không mất các trường đã hỏi.

**Vì sao P1**: Toàn bộ hạ tầng backend đã hoàn chỉnh ở các phase trước; gỡ các điểm khoá/callback rỗng mang lại giá trị tức thì với rủi ro thấp nhất.

**Kiểm độc lập**: Mở báo cáo trống → bấm thẻ `Dùng dữ liệu mẫu` → nạp bảng `Financials` → chèn `Q&A`, `Scorecard`, `Narrative`, `Script visual` → chỉnh sửa nội dung, bấm chuyển đổi Q&A sang biểu đồ chuẩn, bật chế độ Phone ở thanh tab trang → lưu `.pbix` rồi mở lại xác nhận không mất trạng thái.

**Kịch bản chấp nhận**:
1. **Given** tài liệu đang ở chế độ Sửa trong Report view, **When** bấm biểu tượng điện thoại trên thanh `PageTabs`, **Then** giao diện chuyển sang khung bố cục di động `320×568` (đồng bộ với `View ▸ Mobile layout`), gạch chân sáng chuyển sang nút điện thoại và bấm lại nút máy tính sẽ quay về bố cục Desktop.
2. **Given** báo cáo chưa có dữ liệu đang hiện `AddDataPanel`, **When** bấm thẻ `SQL Server`, **Then** hộp thoại kết nối SQL Server mở ra ngay.
3. **Given** màn hình khởi động `StartScreen` hoặc `AddDataPanel`, **When** bấm `Dùng dữ liệu mẫu`, **Then** bảng `Financials` (16 cột chuẩn, dữ liệu bán hàng nhiều năm) cùng 3 measure mẫu (`Total Sales`, `Total Profit`, `Profit Margin %`) được nạp vào mô hình và sẵn sàng vẽ biểu đồ.
4. **Given** người dùng chỉnh sửa công thức/mục tiêu/mã trên `NarrativeVisual`, `ScorecardVisual` hoặc `ScriptVisual`, **When** lưu báo cáo và mở lại, **Then** mọi thay đổi còn nguyên vẹn và có thể hoàn tác bằng `⌘Z`.
5. **Given** người dùng nhập câu hỏi trên `QnAVisual` và ra kết quả biểu đồ, **When** bấm nút *Chuyển thành visual chuẩn*, **Then** visual đổi sang đúng loại biểu đồ tương ứng kèm đầy đủ trường đã gán vào các ô trục/giá trị.

---

### User Story 2 — Chạy kịch bản R & Python trong Power Query Editor (P1)

Nhà phân tích dữ liệu dùng Power Query Editor có thể chạy mã Python hoặc R cục bộ ngay như một bước biến đổi bảng, với cơ chế hỏi xác nhận tin cậy rõ ràng trước khi thực thi và không còn bất kỳ nút xám `disabled-by-design` nào trên toàn bộ Power Query Ribbon.

**Vì sao P1**: Đây là 2 nút bị khoá cuối cùng trên Power Query Ribbon; mở khoá giúp Power Query Editor đạt 100% nút hoạt động ngoại tuyến.

**Kiểm độc lập**: Mở Power Query Editor → chọn tab `Transform` → bấm `Run Python script` (hoặc `Run R script`) → nhập mã biến đổi `dataset` → xác nhận tin cậy → kiểm tra bảng kết quả và mã M sinh ra.

**Kịch bản chấp nhận**:
1. **Given** Power Query Editor đang mở với một truy vấn có dữ liệu, **When** bấm `Transform ▸ Run Python script` (hoặc `Run R script`), **Then** hộp thoại soạn thảo kịch bản mở ra và chèn bước `Python.Execute(...)` (hoặc `R.Execute(...)`) hợp lệ.
2. **Given** bước `Python.Execute` / `R.Execute` chưa được tin cậy trong phiên hiện tại, **When** Power Query đánh giá bước này, **Then** ứng dụng dừng lại và yêu cầu người dùng xác nhận tin cậy trước khi gọi trình thông dịch cục bộ.
3. **Given** kịch bản chạy vượt quá 15 giây hoặc trình thông dịch chưa cài đặt, **When** thực thi, **Then** ứng dụng dừng tiến trình an toàn, dọn tệp tạm và hiển thị thông báo lỗi rõ ràng song ngữ, không treo giao diện.

---

### User Story 3 — Hộp thoại Tuỳ chọn (`Options`) đầy đủ & Tự động khôi phục (`AutoRecovery`) (P1)

Người dùng cấu hình được đường dẫn trình thông dịch Python/R, tuỳ chọn Power Query Editor, chính sách bảo mật Script/TLS, chế độ tối ưu giảm truy vấn, định dạng vùng tệp, và bật tự động sao lưu khôi phục để không mất bài làm khi ứng dụng tắt đột ngột.

**Vì sao P1**: Hộp thoại Options hiện chỉ bật 4/22 mục, gây hạn chế cho người dùng chỉnh môi trường cục bộ và dễ mất dữ liệu nếu quên lưu.

**Kiểm độc lập**: Mở `Options`, cấu hình đường dẫn Python/R và bấm kiểm tra phiên bản, đổi số dòng preview Power Query, bật AutoRecovery chu kỳ 1 phút → tạo thay đổi chưa lưu → giả lập khởi động lại khi còn tệp khôi phục → chọn Khôi phục để lấy lại bản nháp.

**Kịch bản chấp nhận**:
1. **Given** hộp thoại `Options` đang mở, **When** duyệt danh mục bên trái, **Then** tối thiểu **13/22 mục cục bộ** hoạt động đầy đủ; 9 mục thuần đám mây/Windows còn lại hiển thị trạng thái vô hiệu kèm lý do rõ ràng.
2. **Given** người dùng chọn đường dẫn `python3` hoặc `Rscript` trong `Options`, **When** bấm *Kiểm tra*, **Then** ứng dụng hiển thị phiên bản cài đặt hoặc thông báo không tìm thấy mà không treo UI; đường dẫn này được `ScriptVisualRunner` và Power Query sử dụng.
3. **Given** `AutoRecovery` đang bật và tài liệu có thay đổi chưa lưu, **When** hết chu kỳ cấu hình, **Then** bản sao phục hồi được lưu tự động vào thư mục `Application Support/BIPro/AutoRecovery/` (không chứa mật khẩu/token) và được đề nghị khôi phục ở lần mở sau nếu đóng bất thường.

---

### User Story 4 — TMDL View: Xem trước khác biệt (`Preview Diff`) & Kịch bản rời (`New TMDL script`) (P2)

Người dùng chỉnh sửa mô hình bằng TMDL có thể xem trực quan từng dòng thêm/xoá trước khi áp dụng vào mô hình, và mở nhiều tab kịch bản TMDL rời để chạy các đoạn `createOrReplace` cho measure, calculation group hoặc vai trò bảo mật RLS.

**Vì sao P2**: Tránh áp dụng nhầm khi chỉnh tay mô hình lớn bằng TMDL và hỗ trợ quy trình làm việc giống Power BI Desktop TMDL View.

**Kiểm độc lập**: Mở TMDL view → sửa 1 measure → bấm `Preview Diff` thấy dòng đỏ/xanh chính xác → bấm `Áp dụng` từ cửa sổ Diff → bấm `New TMDL script` mở tab `Script 1`, dán một định nghĩa measure `createOrReplace` và áp dụng thành công vào mô hình.

**Kịch bản chấp nhận**:
1. **Given** người dùng đã sửa văn bản TMDL nhưng chưa áp dụng, **When** bấm `Preview Diff`, **Then** hộp thoại so sánh hiện đúng các dòng thêm (`+`), xoá (`-`) và dòng ngữ cảnh so với mô hình hiện tại, kèm nút `Áp dụng` và `Đóng`.
2. **Given** TMDL view đang mở, **When** bấm `New TMDL script`, **Then** một tab mới (`Script 1`, `Script 2`, …) mở ra với mẫu `createOrReplace` sẵn sàng chỉnh sửa, chạy độc lập và cập nhật mô hình khi bấm Áp dụng (có hỗ trợ Hoàn tác).

---

### User Story 5 — Bookmark khôi phục Bộ lọc/Slicer, `Value.NativeQuery` có tham số & Đổi tên bảng tính toán (P2)

Người dùng chuyển giữa các Bookmark dữ liệu thấy bộ lọc và slicer quay về đúng trạng thái đã chụp; người dùng truy vấn SQL gốc trong Power Query truyền được tham số an toàn chống SQL injection; và người dùng đổi tên bảng tính toán trực tiếp ngay trên thanh công thức DAX.

**Vì sao P2**: Giải quyết 3 thiếu hụt chức năng quan trọng còn ghi chú trực tiếp trong codebase hiện tại.

**Kiểm độc lập**: Chọn giá trị trên 2 slicer và 1 bộ lọc trang → tạo Bookmark (`suppressData == false`) → đổi slicer sang giá trị khác → bấm Bookmark xác nhận slicer và visual quay về đúng giá trị cũ; chạy `Value.NativeQuery` có tham số vị trí & tên; đổi tên vế trái công thức bảng tính toán và xác nhận visual liên quan tự cập nhật tên bảng.

**Kịch bản chấp nhận**:
1. **Given** một Bookmark tạo với `suppressData == false` khi đang áp slicer và bộ lọc trang, **When** người dùng thay đổi slicer/bộ lọc rồi kích hoạt lại Bookmark, **Then** toàn bộ slicer, bộ lọc người dùng và trạng thái chọn được khôi phục chính xác (và hoàn tác được bằng `⌘Z`).
2. **Given** một Bookmark có `suppressData == true`, **When** kích hoạt, **Then** chỉ đổi trang/ẩn hiện visual mà không ghi đè slicer hay bộ lọc đang chọn.
3. **Given** truy vấn Power Query dùng `Value.NativeQuery(source, sql, parameters)` với danh sách `{...}` hoặc bản ghi `[...]`, **When** đánh giá trên SQLite, PostgreSQL, MySQL hoặc SQL Server, **Then** tham số được ràng buộc/escape an toàn theo đúng cú pháp từng CSDL (`?`, `$1`, `@p1`) và trả đúng kết quả.
4. **Given** một bảng tính toán DAX đang mở trên thanh công thức, **When** người dùng sửa tên vế trái trước dấu `=` và xác nhận, **Then** bảng được đổi tên an toàn qua cơ chế Cascade Rename cập nhật toàn bộ tham chiếu trong mô hình và visual.

---

### User Story 6 — Vẽ thực tế 31 thuộc tính Format Pane & Chiều sâu 3 Visual mới (P1)

Người dùng chỉnh bất kỳ thuộc tính định dạng nào trong Format Pane đều thấy kết quả thay đổi thật trên canvas (phụ đề, đường chia, đổ bóng có góc/khoảng cách, lề trong, ẩn thanh công cụ visual, đảo trục, thanh thu phóng Zoom Slider, tô vùng dưới đường, kẻ lưới ma trận, cuộn không cố định tiêu đề hàng, 3 bố cục ma trận Compact/Outline/Tabular, định dạng nút bấm); đồng thời Report Page Tooltip hiển thị số liệu DAX lọc sống, Azure Map cho phép chuyển sang nền Apple MapKit, và Card v2 hiển thị Reference Labels & Mini Sparkline.

**Vì sao P1**: Loại bỏ hoàn toàn tình trạng thuộc tính đã chỉnh trong Format Pane nhưng không thay đổi hình ảnh trên canvas.

**Kiểm độc lập**: Bật từng thuộc tính trong 31 thuộc tính mới trên biểu đồ trục, ma trận và khung visual → quan sát thay đổi tức thời; di chuột lên cột của biểu đồ gắn trang Tooltip thấy số liệu lọc theo điểm dữ liệu; chuyển Azure Map sang chế độ MapKit; cấu hình Reference Label trên Card v2.

**Kịch bản chấp nhận**:
1. **Given** bất kỳ visual nào trên canvas, **When** bật/chỉnh `SubTitle`, `Divider`, `Drop shadow` (màu, mờ, góc, khoảng cách, độ trong suốt), `Padding` hoặc tắt `Visual header`, **Then** khung visual cập nhật hiển thị đúng theo tham số và giữ nguyên khi lưu/mở `.pbix`.
2. **Given** biểu đồ trục (`CartesianChart`), **When** bật/tắt `Axis show`, `Axis title`, `Invert axis`, `Zoom slider` hoặc `Area shading`, **Then** biểu đồ vẽ đúng trạng thái; kéo hai đầu `Zoom slider` thu phóng trực tiếp khoảng hiển thị trên canvas.
3. **Given** `MatrixVisual`, **When** bật/tắt kẻ ngang/dọc, `Unfrozen row headers` hoặc chuyển đổi `Compact` / `Outline` / `Tabular`, **Then** ma trận thay đổi bố cục tương ứng chính xác.
4. **Given** `actionButton` vừa chèn, **When** mở Format Pane, **Then** người dùng tuỳ chỉnh được ngay `Text`, `Fill` và `Outline`.
5. **Given** visual gắn Report Page Tooltip, **When** di chuột qua từng điểm dữ liệu, **Then** tooltip hiển thị khung xem trước tức thì rồi cập nhật số liệu DAX lọc theo điểm đang trỏ (debounce 120ms, cache mượt mà, không giật khung hình).
6. **Given** `AzureMapVisual`, **When** bật công tắc chuyển nền **Apple MapKit**, **Then** bản đồ chuyển từ nền vector ngoại tuyến sang nền `MapKit` và giữ nguyên vị trí các lớp Bubble/HeatMap/3D Columns/Tuyến đường.
7. **Given** `CardVisual` v2 có cấu hình nhãn tham chiếu hoặc chuỗi thời gian, **When** hiển thị trên canvas, **Then** nhãn tham chiếu và mini sparkline hiển thị rõ ràng, sắc nét ở cả Light và Dark Mode.

---

### User Story 7 — Nâng cấp `.pbix` định dạng cũ (`Report/Layout`) lên PBIR & Vệ sinh kỹ thuật (P2)

Người dùng mở tệp `.pbix` tạo bằng định dạng cũ (`Report/Layout`) có thể bấm một nút để nâng cấp an toàn sang định dạng PBIR mới mà không làm hỏng `DataModel`, cho phép chỉnh sửa đầy đủ mọi tính năng hiện đại; đồng thời mã nguồn sạch hoàn toàn không còn tệp chết hay cảnh báo biên dịch.

**Vì sao P2**: Nhiều tệp `.pbix` thực tế của người dùng vẫn ở định dạng legacy `Report/Layout`.

**Kiểm độc lập**: Mở một tệp `.pbix` dùng `Report/Layout` cũ → thấy dải thông báo nâng cấp PBIR → bấm *Nâng cấp sang PBIR* → kiểm tra trang, visual, bộ lọc còn nguyên vẹn, `DataModel` giữ nguyên byte, chỉnh sửa và lưu lại thành công.

**Kịch bản chấp nhận**:
1. **Given** tệp `.pbix` mở lên chứa `Report/Layout` legacy (chưa có `Report/definition/`), **When** người dùng bấm *Nâng cấp sang PBIR*, **Then** toàn bộ trang, visual và bộ lọc được chuyển sang `Report/definition/**` chuẩn PBIR, `DataModel` ABF không bị thay đổi, và tệp cho phép chỉnh sửa đầy đủ.
2. **Given** biên dịch dự án bằng `swift build` / `swift test`, **When** chạy lệnh, **Then** không còn tệp mã chết `QueryToolbar.swift`, không còn dòng `exempt` thừa trong `COVERAGE.tsv`, và **0 cảnh báo SwiftPM / Swift 6**.

---

### User Story 8 — Hỗ trợ `.pbip`, `.pbit`, `OData.Feed`, `List.Generate`, Xuất `.xlsx` & Đóng gói `0.4 Beta` (P2)

Người dùng chuyên nghiệp có thể mở/lưu dự án Power BI dạng thư mục `.pbip` thân thiện với Git, nhập/xuất mẫu báo cáo `.pbit`, lấy dữ liệu từ dịch vụ OData v3/v4, phân trang REST API linh hoạt bằng `List.Generate`, xuất bảng dữ liệu trực tiếp ra tệp Excel `.xlsx`, và nhận bản dựng `BI Pro.app` **`0.4 Beta`** đã qua cổng kiểm thử toàn diện (không bao gồm `.dmg`).

**Vì sao P2**: Hoàn thiện bộ công cụ trao đổi tệp chuẩn hệ sinh thái Power BI và sẵn sàng cho người dùng kiểm thử bản `0.4 Beta`.

**Kiểm độc lập**: Lưu báo cáo hiện tại sang `.pbip` và mở lại từ thư mục; xuất sang `.pbit` rồi nhập lại (hỏi tham số nếu có); nạp thử một endpoint OData giả lập cục bộ có `@odata.nextLink`; chạy truy vấn M dùng `List.Generate`; xuất một visual và một truy vấn Power Query ra `.xlsx` và đọc lại kiểm tra đúng dữ liệu.

**Kịch bản chấp nhận**:
1. **Given** báo cáo PBIR + mô hình TMDL, **When** chọn `File ▸ Save as ▸ Power BI Project (.pbip)` rồi mở lại tệp `.pbip`, **Then** toàn bộ trang báo cáo và định nghĩa mô hình được đọc/ghi chính xác, mở không lỗi trên Power BI Desktop `2.160.1151.0`.
2. **Given** một báo cáo hiện có, **When** chọn `File ▸ Export ▸ Power BI Template (.pbit)`, **Then** tệp `.pbit` tạo ra không chứa dữ liệu nhị phân `DataModel` (chỉ có `DataModelSchema` + báo cáo); khi mở lại bằng `File ▸ Import ▸ Power BI Template (.pbit)`, ứng dụng hỏi giá trị tham số (nếu có) và chạy nạp dữ liệu.
3. **Given** URL dịch vụ OData v3/v4, **When** chọn kết nối **OData Feed** trong `Get Data` hoặc gọi `OData.Feed(...)` trong Power Query, **Then** Navigator liệt kê đúng các `EntitySet` từ `$metadata` và tự động theo `@odata.nextLink` để lấy đủ trang dữ liệu.
4. **Given** biểu thức Power Query dùng `List.Generate(initial, condition, next, selector)`, **When** đánh giá trong `MEngine`, **Then** kết quả khớp chính xác ngữ nghĩa M chuẩn và chặn vòng lặp vô hạn bằng giới hạn an toàn.
5. **Given** một visual có dữ liệu hoặc bảng kết quả Power Query, **When** chọn *Xuất ra Excel (.xlsx)…*, **Then** tệp `.xlsx` sinh ra chuẩn OOXML mở sạch trên Apple Numbers, Microsoft Excel và chính bộ đọc Excel của BI Pro.
6. **Given** hoàn tất Nhóm 1–4, **When** chạy cổng phát hành `0.4 Beta`, **Then** toàn bộ unit tests (~3.000+ ca), benchmark nặng, `COVERAGE.tsv` (0 pending), XCUITest và cổng Power BI Desktop `2.160.1151.0` đạt; `build/BI Pro.app` mang phiên bản **`0.4 Beta`** (`0.4.0`) và qua `codesign --verify --deep --strict` (không tạo `.dmg`).

---

## Trường hợp biên (Edge Cases)

- **Script cục bộ (`Python.Execute`, `R.Execute`, `ScriptVisual`):** Không có `python3`/`Rscript`, mã có lỗi cú pháp, mã lặp vô hạn (> 15s), dữ liệu chứa dấu phẩy/xuống dòng/ký tự Unicode tiếng Việt, hoặc mã không tạo ra bảng đầu ra → báo lỗi an toàn, luôn dọn thư mục tạm trong `/tmp`.
- **AutoRecovery:** Ổ đĩa đầy, tệp gốc nằm ở vị trí chỉ đọc (`~/Downloads`), hoặc tài liệu có mật khẩu kết nối CSDL → chỉ lưu cấu trúc/trạng thái báo cáo, tuyệt đối không ghi mật khẩu/token ra tệp khôi phục; lỗi ghi không làm sập phiên làm việc chính.
- **TMDL Diff:** Tệp TMDL dài hàng nghìn dòng hoặc có khối DAX đa dòng → thuật toán diff chạy mượt không đóng băng main thread (giới hạn/chia đoạn thông minh khi quá lớn).
- **Bookmark `explorationState`:** Slicer hoặc cột đã bị đổi tên/xoá sau khi tạo Bookmark → bỏ qua điều kiện không còn tồn tại một cách êm ái thay vì báo lỗi.
- **Report Page Tooltip DAX sống:** Người dùng rê chuột nhanh liên tục qua nhiều cột → huỷ tác vụ DAX cũ (cancellation) và chỉ chạy sau 120ms debounce, không gây nghẽn `DAXEngine`.
- **Legacy `Report/Layout` → PBIR:** Tệp legacy có visual tuỳ biến không nhận diện được → bảo toàn nguyên cấu trúc tối thiểu/cảnh báo nhẹ, không làm mất các trang và visual hợp lệ khác; luôn giữ bản sao hoặc hỗ trợ `Save As` trước khi ghi đè tệp gốc.
- **`.pbip` / `.pbit` / `.xlsx`:** Tên tệp/bảng chứa ký tự đặc biệt tiếng Việt hoặc dấu cách; bảng `.xlsx` có ô trống, số âm, ngày tháng, chuỗi chứa ký tự XML `<>&"`; OData trả về `@odata.nextLink` vòng lặp (giới hạn tối đa số trang để tránh lặp vô hạn).

---

## Yêu cầu chức năng (Functional Requirements)

- **FR-001 (O1-01):** Mở khoá nút Phone trên thanh `PageTabs` của `ReportWorkspace`, đồng bộ 2 chiều với `state.isMobileLayout`.
- **FR-002 (O1-02):** Mở khoá thẻ `SQL Server` trên `AddDataPanel` nối tới `state.showGetData(kind: .sqlServer)`.
- **FR-003 (O1-03):** Truyền đầy đủ `onSaveAnnotation` và `onChangeVisualType` cho `NarrativeVisualView`, `ScorecardVisualView`, `ScriptVisualView` và `QnAVisualView`.
- **FR-004 (O1-04):** Xây dựng `SampleDatasetBuilder` tạo bảng `Financials` 16 cột chuẩn Desktop + 3 measure mẫu và mở khoá thẻ Sample ở `AddDataPanel` & `StartScreen`.
- **FR-005 (O1-05):** Cài `Python.Execute` và `R.Execute` trong `MEngine` (opt-in trust, cô lập, timeout 15s), thêm `RunScriptDialog` và mở khoá `transform.runRScript` / `transform.runPythonScript` (0 nút `disabled-by-design` trên PQ Ribbon).
- **FR-006 (O2-01):** Mở rộng `AppPreferences` & `OptionsDialog` lên tối thiểu 13/22 mục cục bộ hoạt động (Python, R, PQ Editor, Security, Save/AutoRecovery, Query Reduction, Regional, Report Settings).
- **FR-007 (O2-01):** Cài `AutoRecoveryManager` tự lưu nháp theo chu kỳ và hỏi khôi phục khi khởi động lại sau tắt đột ngột.
- **FR-008 (O2-02):** Cài `TMDLDiffSheet` (LCS diff theo dòng + Áp dụng) và mở khoá nút `Preview Diff` cùng tạo tab `New TMDL script` rời.
- **FR-009 (O2-03):** Lưu và khôi phục trạng thái `slicers`, `userFilters` và `selection` khi Bookmark có `suppressData == false`, có hỗ trợ Undo/Redo.
- **FR-010 (O2-04):** Hỗ trợ tham số vị trí (`{...}`) và tham số đặt tên (`[...]`) an toàn cho `Value.NativeQuery` trên SQLite, PostgreSQL, MySQL, SQL Server.
- **FR-011 (O2-04):** Hỗ trợ đổi tên bảng tính toán trực tiếp trên thanh công thức DAX thông qua cơ chế Cascade Rename.
- **FR-012 (O3-01):** Vẽ thật toàn bộ 31 thuộc tính Format Pane đang đánh dấu `rendered: false` trên `VisualFrame`, `CartesianChart`, `MatrixVisual`, bật `addable: true` cho `actionButton` và cập nhật `rendered: true` trong `FormatCatalog`.
- **FR-013 (O3-02):** Nâng cấp `ReportPageTooltipView` hỗ trợ chạy DAX lọc sống bất đồng bộ (debounce 120ms, cache LRU, tối đa 4 visual, huỷ tác vụ cũ).
- **FR-014 (O3-02):** Thêm chế độ nền Apple `MapKit` tuỳ chọn cho `AzureMapVisual` bên cạnh nền Vector ngoại tuyến mặc định.
- **FR-015 (O3-02):** Bổ sung Reference Labels và Mini Sparkline cho `CardVisual` v2.
- **FR-016 (O3-03):** Tạo `LegacyToPBIRConverter` chuyển `Report/Layout` sang `Report/definition/**` mà giữ nguyên `DataModel` ABF, gắn nút nâng cấp lên UI khi mở tệp legacy.
- **FR-017 (O3-04):** Xoá tệp chết `QueryToolbar.swift`, dọn 2 dòng exempt thừa trong `COVERAGE.tsv`, và xử lý tài nguyên `usa.states.topo.json` trong `Package.swift` đạt 0 cảnh báo SwiftPM.
- **FR-018 (O4-01):** Hỗ trợ đọc/ghi thư mục `.pbip` (`<Name>.pbip` + `.Report/definition/**` + `.SemanticModel/definition/*.tmdl`) từ `File ▸ Open` / `Save as`.
- **FR-019 (O4-01):** Hỗ trợ Import/Export mẫu `.pbit` (ZIP + `DataModelSchema` JSON không chứa dữ liệu nhị phân, hỏi tham số khi mở và tự động Refresh).
- **FR-020 (O4-02):** Cài `ODataSource` (OData v3/v4 JSON, `$metadata`, `@odata.nextLink`), hàm M `OData.Feed` và tích hợp `GetDataDialog` / `ConnectorCatalog`.
- **FR-021 (O4-02):** Cài hàm M `List.Generate(initial, condition, next, selector)` trong `MEngine`.
- **FR-022 (O4-02):** Tạo `XLSXExporter` xuất tệp OOXML `.xlsx` thuần Swift gắn vào menu chuột phải visual và Power Query Editor.
- **FR-023 (O4-03):** Đạt cổng kiểm thử toàn diện (toàn bộ `swift test --no-parallel`, benchmark nặng `BIPRO_HEAVY=1`, `COVERAGE.tsv` 0 pending, XCUITest, cổng Power BI Desktop `2.160.1151.0` cho `.pbix`/`.pbit`/`.pbip`).
- **FR-024 (O4-03):** Cập nhật phiên bản bundle `0.3.0` → **`0.4.0` (`0.4 Beta`)** cho `BI Pro.app` & 2 Quick Look extensions, đóng gói qua `scripts/build-app.sh release` và `codesign --verify --deep --strict` (**không tạo `.dmg`**).

---

## Tiêu chí thành công (Success Criteria)

- **SC-001:** **0 nút `disabled-by-design`** trên toàn bộ thanh Ribbon chính và Power Query Ribbon; `ui_coverage.py check --final` đạt **0 mục `pending`**.
- **SC-002:** **0 thuộc tính `rendered: false`** trong `FormatCatalog.swift` đối với 31 thuộc tính thuộc phạm vi Nhóm 3.
- **SC-003:** Hộp thoại `Options` mở khoá đạt tối thiểu **13/22 mục** cục bộ hoạt động thực tế.
- **SC-004:** `swift build` và `swift test --no-parallel` đạt **100% PASS** (~3.000+ ca), **0 cảnh báo Swift 6**, **0 cảnh báo SwiftPM**.
- **SC-005:** `HoverCoverageTests` và `AXIDContractTests` đạt **100% PASS**; mọi chuỗi UI mới có đủ tiếng Việt và tiếng Anh.
- **SC-006:** Benchmark nặng (`BIPRO_HEAVY=1`) không suy giảm hiệu năng so với mốc `0.3 Beta`.
- **SC-007:** Bộ tệp kiểm chứng `.pbix` (gồm Bookmark, 31 Format props, Legacy-upgraded PBIR), `.pbit` và `.pbip` mở trên **Power BI Desktop `2.160.1151.0`** sạch **0 lỗi**.
- **SC-008:** Ứng dụng phát hành `build/BI Pro.app` hiển thị đúng phiên bản **`0.4 Beta`** (`0.4.0`), `codesign --verify --deep --strict` thành công (không phát sinh quy trình `.dmg`).

---

## Giả định & Ngoài phạm vi

- **Giả định:** Người dùng tự cài đặt `python3` / `Rscript` trên macOS nếu muốn chạy tính năng kịch bản R/Python; BI Pro không nhúng runtime Python/R vào app bundle.
- **Ngoài phạm vi:**
  - Các dịch vụ đám mây Power BI Service / Microsoft Fabric / OneLake / Copilot / Power Apps / Power Automate.
  - Đóng gói bộ cài `.dmg` và công chứng notarization Apple Developer ID.
  - Nâng bản lên `1.0.0` (chỉ giữ `0.4 Beta` cho tới khi người dùng kiểm thử tay hoàn chỉnh).
