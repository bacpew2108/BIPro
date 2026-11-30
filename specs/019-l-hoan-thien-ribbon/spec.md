# Đặc tả: Phase L — Hoàn thiện Thanh Ribbon Chính

**Thư mục**: `specs/019-l-hoan-thien-ribbon`

**Ngày tạo**: 2026-11-30

**Trạng thái**: Đã duyệt cổng 1 (2026-11-30)

**Đầu vào**:
- Kế hoạch cấp trên: `docs/PHASE_L_RIBBON_PLAN.md` và `docs/PHASE_L_TASKS.md` (người dùng đã chỉnh sửa và duyệt phạm vi ngày 2026-11-30).
- Chỉ dẫn triển khai: *"Dùng REA để triển khai, port thẳng sang mac, đường dẫn Power BI Desktop trên VM là `C:\ProgramFiles\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe`"*.
- Yêu cầu cốt lõi: Gỡ 25 mục đám mây / Windows / liên kết ngoài khỏi thanh Ribbon chính; mở khóa 100% **39 mục Ribbon cục bộ** (37 `.pending` + `Mobile layout` + `Find anomalies`) và **30 mục menu thả xuống** (`Buttons ▾`, `Shapes ▾`, `Refresh ▾`) trên cả 5 chế độ làm việc (**Report, Table, Model, DAX Query, TMDL**).

---

## Làm rõ

### Phiên 2026-11-30 (đã chốt với người dùng)

- **Q1**: Xử lý 27 mục `.unsupported` (đám mây / Fabric / Copilot / tab Help / liên kết web ngoài) như thế nào?
  - **A**: Chọn **Phương án A** — gỡ bỏ **25 mục** thuần đám mây / Windows / liên kết ngoài (bao gồm toàn bộ tab **Help** trên Ribbon; giữ **About BI Pro** và **Guided learning** trong menu ứng dụng macOS `BI Pro`) để thanh Ribbon sạch 100% nút dùng được, nhất quán với quyết định đã làm ở Power Query Ribbon (Phase K).
- **Q2**: Có đưa 2 mục cục bộ khả thi (`Mobile layout` trên tab View và `Find anomalies` trên tab Data/Drill) vào phạm vi Phase L không?
  - **A**: **Có** — đưa cả 2 tính năng vào Đợt 5.
- **Q3**: Cách đối chiếu với Power BI Desktop?
  - **A**: Dùng **REA** phân tích trực tiếp các gói nhị phân/tài nguyên của Power BI Desktop `2.160.1151.0` tại `C:\ProgramFiles\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe` (kết hợp tệp `.pbix` kiểm chứng mở trên Desktop 2.160) rồi port trực tiếp sang Swift/SwiftUI/AppKit thuần trên macOS.
- **Ghi chú Hiến pháp (`constitution.md` v1.3.0)**: Mục *Ràng buộc sản phẩm* từng quy định giữ các nút AI/cloud ở trạng thái vô hiệu cho Phase H. Quyết định mới của người dùng ngày 2026-11-30 cho Phase L là **gỡ 25 mục đám mây/link ngoài** khỏi Ribbon (cần cập nhật ghi chú `constitution.md` khi duyệt plan).

---

## Quan sát Power BI & Chiến lược REA

**Nguồn đối chiếu đã có trong repo**:
- Ảnh chụp 15 Ribbon & dropdown Power BI Desktop 2.159 (`docs/phase-ui-evidence/vm-ui/`, `docs/PHASE_H_UI_PARITY.md`).
- Schema PBIR 2.14.0 & 32 tệp JSON quan sát thực tế (`docs/phase-v11-evidence/vm-v11a/QUAN-SAT.md`, `vm-v11b/QUAN-SAT.md`).
- Các DLL Mashup đã trích xuất từ Desktop `2.160.1151.0` tại `build/k-out/dot2-rea/dlls/`.

**Nguồn REA bổ sung cho Phase L (trích trước từng đợt trong `plan.md` / `research.md`)**:
Từ thư mục cài đặt Power BI Desktop `2.160.1151.0` trên VM (`C:\ProgramFiles\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe\bin\`):
1. **UI / Report Authoring & Visuals (`WebView2` / JS bundles, `PowerBI.Client.*`, `Microsoft.PowerBI.Client.Windows.dll`)**:
   - Đợt 1–2: danh sách Preset `PageSize`, cấu trúc JSON `objects.background` / `objects.outspace`, schema `Theme` (`dataColors`, `textClasses`, `visualStyles`), quy tắc `switchToNextLevel` vs `expandNextLevel`, `TMDL` formatting rules.
   - Đợt 3: bảng ánh xạ chính xác `shape.tileShape` cho toàn bộ 23 hình khối, `icon.shapeType` + `visualLink.type` cho 10 nút `actionButton`, cấu trúc `syncGroup` của Sync Slicers, trạng thái `Pause visuals` & `Apply all slicers`.
   - Đợt 5: cấu trúc `sparkline` projection trên Table/Matrix, danh sách & ngữ nghĩa hàm cửa sổ Visual Calculations (`RUNNINGSUM`, `MOVINGAVERAGE`, `PREVIOUS`, `NEXT`, `FIRST`, `LAST`, `INDEX`, `RANGE`, `COLLAPSE`, `EXPAND`, `ISATLEVEL`), schema PBIR cho `decompositionTreeVisual`, `qnaVisual`/`narrative`, `keyExplainerVisual` (Key influencers), `mobileState` (Mobile layout), và `anomalies` object trên Line Chart.
2. **Engine / Modeling (`Microsoft.AnalysisServices.Tabular.dll`, `Microsoft.PowerBI.Modeling.*.dll`)**:
   - Đợt 4: cấu trúc TOM/TMDL của `ExtendedProperty` / `groupingBehavior` cho Data Groups & Binning, biểu thức DAX chuẩn sinh ra cho What-if (`GENERATESERIES`, `SELECTEDVALUE`) và Fields Parameter (`NAMEOF`), và cấu trúc `CalculationGroup` + `CalculationItem` + `SELECTEDMEASURE()`.

> Mọi chi tiết chưa trích xuất REA tại thời điểm viết spec đều được đánh dấu `[SUY ĐOÁN]` và PHẢI được thay bằng bằng chứng REA trước khi viết code từng đợt.

---

## Kịch bản người dùng và kiểm thử *(bắt buộc)*

### User Story 1 — Thanh Ribbon sạch 100% nút dùng được & Quick Wins trên cả 5 workspace (P1)

Người dùng làm việc trên Report, Table, Model, DAX Query và TMDL view thấy thanh Ribbon gọn gàng, không còn các nút đám mây/link web Microsoft vô dụng; đồng thời bấm được ngay các thao tác quen thuộc hàng ngày: mở nguồn gần đây, bật đường lưới, khoá đối tượng, chuyển cấp drill độc lập, chọn trang drill-through từ Ribbon, sao chép trong Table view, chỉnh số chữ số thập phân & kiểu dữ liệu cột, tìm/thay thế/định dạng trong DAX Query & TMDL view.

**Vì sao P1**: Loại bỏ ngay 25 nút xám gây nhiễu và mở khóa 17 công cụ dùng thường xuyên nhất với rủi ro gần như bằng 0 tới định dạng `.pbix`.

**Kiểm độc lập**: Chuyển lần lượt qua 5 workspace → không còn tab Help hay nút Copilot/Publish/OneLake/Power Apps; mở `Recent sources`, bật `Gridlines` & `Lock objects`, bấm `Switch to next level` / `Drill through`, đổi `Decimal places` trên Column tools, chạy `Find`/`Replace`/`TMDL Format`.

**Kịch bản chấp nhận**:
1. **Given** bất kỳ tài liệu nào ở 5 workspace, **When** duyệt toàn bộ các tab Ribbon, **Then** không còn tab `Help` và không còn 25 mục đám mây/link ngoài; **About BI Pro** và **Guided learning** truy cập được qua menu ứng dụng macOS `BI Pro`.
2. **Given** người dùng đã từng mở ít nhất 1 nguồn CSV/Excel/DB (từ Get Data hoặc Power Query), **When** bấm `Home ▸ Recent sources`, **Then** danh sách nguồn gần đây hiện ra và bấm một mục sẽ mở ngay luồng nạp dữ liệu tương ứng.
3. **Given** Report Canvas ở chế độ Sửa, **When** tích `View ▸ Gridlines`, **Then** lưới căn chỉnh mờ hiện trên canvas; xuất PNG/PDF hoặc lưu `.pbix` không làm thay đổi byte tài liệu gốc.
4. **Given** Report Canvas có visual, **When** tích `View ▸ Lock objects`, **Then** kéo/đổi cỡ/xoá visual bằng chuột bị chặn; bỏ tích thì chỉnh sửa lại bình thường.
5. **Given** visual có trục phân cấp nhiều cấp (vd. Năm ▸ Quý ▸ Tháng), **When** bấm `Data / Drill ▸ Switch to next level`, **Then** visual chuyển sang chỉ hiển thị cấp kế tiếp (khác với `Expand next level` ghép cả cấp cha và con).
6. **Given** visual/điểm dữ liệu khớp trường drill-through của ít nhất 1 trang đích, **When** bấm `Data / Drill ▸ Drill through`, **Then** menu liệt kê đúng các trang đích và chọn một trang sẽ chuyển sang trang đó kèm bộ lọc tương ứng.
7. **Given** Table view đang chọn ô/dòng và cột số, **When** bấm `Home ▸ Copy` thì giá trị được đưa vào clipboard; đổi `Column tools ▸ Decimal places` (`Auto`, `0`…`9`) hoặc `Data type` thì định dạng/kiểu cột cập nhật ngay và hoàn tác được bằng `⌘Z`.
8. **Given** DAX Query view hoặc TMDL view đang mở mã, **When** bấm `Find` (`⌘F`), `Replace` (`⌥⌘F`), `Command palette` (`⌘K`), `Cut/Copy/Paste` (TMDL) hoặc `Format` (TMDL), **Then** thao tác thực thi trực tiếp trên trình soạn thảo đang hoạt động.

---

### User Story 2 — Hoàn thiện Tab Design: Cỡ trang, Nền trang, Hình nền & Chủ đề (P1)

Người dùng chỉnh toàn bộ giao diện trang báo cáo và chủ đề trực tiếp từ tab **Design** mà không phải mò vào sâu trong `FormatPane`, đồng thời có thể tuỳ biến bảng màu/font trực quan và chọn từ thư viện chủ đề ngoại tuyến phong phú.

**Vì sao P1**: Tab Design hiện có 5/7 nút bị khoá xám dù hạ tầng `ThemeCatalog` và `FormatPane` đã sẵn sàng.

**Kiểm độc lập**: Mở tab `Design`, đổi `Page size` sang `4:3` rồi `Custom`, đổi `Page background` + `Wallpaper`, mở `Customize theme` đổi màu chính, lưu `.pbix` và mở lại (trên BI Pro và Power BI Desktop 2.160).

**Kịch bản chấp nhận**:
1. **Given** trang báo cáo đang mở ở chế độ Sửa, **When** chọn `Design ▸ Page size` (`16:9`, `4:3`, `Letter`, `Tooltip` hoặc `Custom W×H`), **Then** khung trang đổi kích thước ngay, hỗ trợ `⌘Z` và lưu đúng `width`/`height` trong PBIR.
2. **Given** trang báo cáo ở chế độ Sửa, **When** chỉnh màu/độ trong suốt/ảnh ở `Page background` hoặc `Wallpaper`, **Then** canvas cập nhật tức thời, đồng bộ 2 chiều với `FormatPane` và lưu đúng `objects.background` / `objects.outspace`.
3. **Given** người dùng bấm `Design ▸ Customize theme`, **When** đổi 8 màu dữ liệu, font hoặc kiểu chữ rồi bấm Áp dụng, **Then** toàn bộ visual cập nhật màu/font tức thời, hoàn tác được bằng `⌘Z` và lưu thành JSON theme chuẩn trong `.pbix`.
4. **Given** người dùng mở `Design ▸ Theme gallery`, **When** chọn một trong ≥ 16 chủ đề ngoại tuyến hoặc lưu chủ đề hiện tại vào **Chủ đề của tôi**, **Then** chủ đề áp dụng ngay và chủ đề đã lưu còn tồn tại sau khi khởi động lại ứng dụng.

---

### User Story 3 — Mở khóa đầy đủ 8 nút `Buttons ▾` và 20 hình khối `Shapes ▾` (P1)

Người dùng chèn bất kỳ nút tương tác hoặc hình khối nào trong danh sách chuẩn Power BI Desktop trên tab **Insert**; mọi hình vẽ đều sắc nét, tuỳ chỉnh được định dạng, nút có hành động thực sự và tệp lưu ra mở khớp 100% trên Power BI Desktop 2.160.

**Vì sao P1**: Menu `Buttons ▾` và `Shapes ▾` hiện có tới 28 mục xám, là điểm gây hụt hẫng rõ nhất khi thiết kế dashboard.

**Kiểm độc lập**: Chèn lần lượt 8 nút mới và 20 hình khối mới trên một trang báo cáo, kiểm bấm hành động nút (`Back`, `Bookmark`, `Apply/Clear all slicers`), lưu `.pbix` và mở kiểm trên Desktop 2.160.

**Kịch bản chấp nhận**:
1. **Given** chế độ Sửa trên Report view, **When** mở `Insert ▸ Buttons ▾`, **Then** toàn bộ 10 nút (2 cũ + 8 mới: `Right arrow`, `Reset`, `Back`, `Information`, `Help`, `Bookmark`, `Apply all slicers`, `Clear all slicers`) đều bật và chèn được `actionButton` với biểu tượng & hành động mặc định khớp Desktop.
2. **Given** nút `Back`, `Bookmark`, `Apply all slicers` hoặc `Clear all slicers` trên trang, **When** bấm nút (hoặc `⌘+Click` ở chế độ Sửa), **Then** hành động tương ứng chạy thật (quay lại trang trước, kích hoạt bookmark, áp dụng hoặc xoá mọi bộ lọc slicer).
3. **Given** chế độ Sửa trên Report view, **When** mở `Insert ▸ Shapes ▾`, **Then** toàn bộ 23 hình khối (3 cũ + 20 mới thuộc 3 nhóm: chữ nhật biến thể, hình cơ bản, mũi tên khối) đều bật, vẽ đúng hình học bằng SwiftUI `Path`, hỗ trợ Fill/Border/Rotation/Text và lưu đúng `shape.tileShape` chuẩn PBIR.

---

### User Story 4 — Tối ưu truy vấn (`Optimize`) & Đồng bộ slicer xuyên trang (`Sync slicers`) (P1)

Người dùng làm việc với báo cáo nhiều slicer và mô hình lớn có thể tạm dừng truy vấn visual trong lúc kéo thả trường, dùng nút **Apply all slicers** để gom lọc một lần, chọn preset tối ưu và đồng bộ/ẩn hiện slicer xuyên nhiều trang qua ngăn **Sync slicers**.

**Vì sao P1**: Toàn bộ tab `Optimize` (3 nút) và `Sync slicers` là công cụ thiết yếu cho báo cáo nhiều trang và dữ liệu hàng triệu dòng.

**Kiểm độc lập**: Tạo báo cáo 2 trang có slicer `Region`, bật `Sync slicers` đồng bộ trang 1 ↔ trang 2, bật `Pause visuals` kiểm không chạy DAX khi đổi slicer, chèn `Apply all slicers button` và kiểm lọc chỉ áp dụng khi bấm nút.

**Kịch bản chấp nhận**:
1. **Given** báo cáo có visual đang liên kết dữ liệu, **When** bấm `Optimize ▸ Pause visuals`, **Then** mọi truy vấn DAX mới bị tạm dừng, canvas hiện banner `"Visuals are paused"` có nút `Refresh visuals` và `Resume`; bấm `Resume` thì visual tính lại ngay.
2. **Given** trang có nút `Apply all slicers` (từ `Optimize ▸ Apply all slicers button` hoặc `Buttons ▾`), **When** người dùng chọn/bỏ chọn trên các slicer, **Then** visual chưa chạy lại truy vấn cho tới khi bấm nút **Apply all slicers** (và bấm **Clear all slicers** thì xoá mọi chọn lọc cùng lúc).
3. **Given** người dùng mở `Optimize ▸ Optimization presets`, **When** chọn `Query reduction`, `Interactivity` hoặc `Customize`, **Then** cấu hình cross-highlighting mặc định và tuỳ chọn áp dụng slicer thay đổi đúng theo preset.
4. **Given** báo cáo có ≥ 2 trang và đang chọn 1 slicer, **When** mở `View ▸ Sync slicers` và tick **Đồng bộ (Sync)** / **Hiển thị (Visible)** cho trang khác, **Then** thay đổi bộ lọc ở trang này tự đồng bộ sang slicer ở trang kia, và cấu hình `syncGroup` được lưu chuẩn PBIR.

---

### User Story 5 — Modeling nâng cao: Data Groups / Binning, Parameters, Calculation Groups & Refresh tách rời (P2)

Người dùng mô hình hóa dữ liệu có thể gom nhóm/phân khoảng giá trị cột (`Data groups` / `Groups`), tạo tham số What-if & Fields (`New parameter`), tạo nhóm tính toán dùng `SELECTEDMEASURE()` (`Calculation group`) và chọn làm mới riêng `Schema` hoặc `Data`.

**Vì sao P2**: Hoàn thiện toàn bộ nhóm tính năng phân tích mô hình chuyên sâu trên tab `Modeling`, `Column tools`, `Model Home` và `Refresh ▾`.

**Kiểm độc lập**: Tạo 1 cột Binning + 1 cột List Group, tạo 1 What-if parameter + 1 Fields parameter, tạo 1 Calculation Group (`YTD` / `MoM` dùng `SELECTEDMEASURE()`), kiểm số liệu DAX khớp golden Desktop 2.160 và lưu T2/T3 không lỗi.

**Kịch bản chấp nhận**:
1. **Given** đang chọn cột phân loại hoặc cột số/ngày (ở Column tools hoặc visual Data/Drill), **When** mở hộp thoại `Data groups` / `Groups` và tạo nhóm kiểu `List` (gồm tuỳ chọn `Include Other group`) hoặc kiểu `Bin` (theo `Size of bins` hoặc `Number of bins`), **Then** cột nhóm được thêm vào bảng, tính đúng giá trị trên visual và hoàn tác được.
2. **Given** người dùng bấm `Modeling ▸ New parameter ▸ Numeric range`, **When** nhập Min/Max/Increment/Default và bật thêm slicer, **Then** BI Pro tạo bảng `GENERATESERIES`, measure `SELECTEDVALUE` và chèn slicer hoạt động ngay trên trang.
3. **Given** người dùng bấm `Modeling ▸ New parameter ▸ Fields`, **When** chọn ≥ 2 cột/measure, **Then** BI Pro tạo bảng tham số dùng `NAMEOF(...)` và khi đặt vào trường visual + slicer, đổi lựa chọn trên slicer sẽ đổi trường hiển thị trên visual.
4. **Given** Model view đang mở, **When** bấm `Home ▸ Calculation group` và thêm các Calculation Item dùng `SELECTEDMEASURE()` (kèm `Ordinal`, `FormatStringExpression`), **Then** DAX Engine đánh giá chính xác biểu thức Calculation Item trên visual và lưu chuẩn TOM/TMDL/T2.
5. **Given** truy vấn có nguồn dữ liệu hợp lệ, **When** chọn `Refresh ▾ ▸ Schema` hoặc `Refresh ▾ ▸ Data`, **Then** `Schema` chỉ cập nhật cấu trúc cột mà không nạp lại dữ liệu lớn, còn `Data` nạp lại dữ liệu giữ nguyên lược đồ hiện tại.

---

### User Story 6 — Visuals nâng cao & Visual Calculations (P2)

Người dùng báo cáo có thể thêm đường/cột Sparkline trực tiếp trong bảng/ma trận, viết Visual Calculations chạy hàm cửa sổ trực tiếp trên kết quả visual, và chèn 3 visual phân tích thông minh chạy 100% ngoại tuyến (**Decomposition tree**, **Narrative**, **Key influencers**).

**Vì sao P2**: Mở khóa toàn bộ 6 mục còn lại trên `Home`, `Insert`, `Modeling` mà không cần bất kỳ dịch vụ đám mây nào.

**Kiểm độc lập**: Thêm sparkline vào Table/Matrix, tạo 1 Visual Calculation (`RUNNINGSUM`), chèn và tương tác lần lượt Decomposition tree, Narrative (có dynamic value) và Key influencers trên bộ dữ liệu mẫu.

**Kịch bản chấp nhận**:
1. **Given** đang chọn `Table` hoặc `Matrix`, **When** bấm `Insert ▸ Add a sparkline`, chọn Y-axis + X-axis và bấm Tạo, **Then** cột sparkline xuất hiện ngay trong bảng/ma trận (tối đa 5 sparkline/visual), vẽ đúng đường/cột mini và lưu chuẩn PBIR.
2. **Given** đang chọn một visual có dữ liệu, **When** bấm `New visual calculation` (trên Home hoặc Modeling) và viết công thức dùng hàm cửa sổ (`RUNNINGSUM`, `MOVINGAVERAGE`, `PREVIOUS`, `NEXT`, `FIRST`, `LAST`, `INDEX`, `RANGE`, `COLLAPSE`, `EXPAND`, `ISATLEVEL`), **Then** phép tính chạy trực tiếp trên `DataView` của visual, hiển thị tức thời và có thể sửa/xoá.
3. **Given** người dùng chèn `Decomposition tree` và gán Analyze + Explain by, **When** bấm dấu `+` tại một nút để phân rã theo chiều chọn tay hoặc `High value` / `Low value`, **Then** cây mở nhánh chính xác theo tỷ lệ và hỗ trợ chọn lọc tương tác.
4. **Given** người dùng chèn `Narrative` (Smart narrative), **When** mở trên trang có dữ liệu, **Then** visual tự sinh tóm tắt thống kê (tổng, trung bình, đỉnh/đáy, biến động) và cho phép chèn **Dynamic value** (biểu thức DAX đánh giá động theo bộ lọc trang).
5. **Given** người dùng chèn `Key influencers` và gán Analyze + Explain by, **When** chọn giá trị mục tiêu (Increase/Decrease hoặc giá trị phân loại), **Then** visual tính ngoại tuyến các yếu tố ảnh hưởng mạnh nhất, vẽ biểu đồ bong bóng bên trái và biểu đồ cột phân khúc bên phải.

---

### User Story 7 — Bố cục di động (`Mobile layout`) & Phát hiện ngoại lai (`Find anomalies`) (P2)

Người dùng có thể thiết kế riêng bố cục dọc cho màn hình điện thoại qua `View ▸ Mobile layout` mà không làm hỏng bố cục Desktop, và bật `Data / Drill ▸ Find anomalies` trên Line Chart để tự động phát hiện và giải thích các điểm bất thường bằng thống kê ngoại tuyến.

**Vì sao P2**: Là 2 tính năng cục bộ khả thi duy nhất trong nhóm `.unsupported` cũ mà người dùng yêu cầu giữ lại và hoàn thiện.

**Kiểm độc lập**: Bật `Mobile layout`, kéo 2 visual vào khung điện thoại `320×568`, tắt `Mobile layout` xác nhận bố cục Desktop không đổi, lưu/mở lại `.pbix`; mở 1 Line Chart theo chuỗi thời gian, bấm `Find anomalies`, chỉnh thanh Sensitivity và bấm vào điểm bất thường để xem giải thích.

**Kịch bản chấp nhận**:
1. **Given** trang báo cáo có các visual, **When** bấm `View ▸ Mobile layout`, **Then** canvas chuyển sang khung điện thoại dọc `320×568` có lưới kéo thả và cột phải liệt kê các visual trên trang; kéo thả/đổi cỡ trong chế độ di động không làm thay đổi vị trí visual ở bố cục Desktop.
2. **Given** bố cục di động đã sắp xếp, **When** lưu `.pbix` rồi mở lại (trên BI Pro và Desktop 2.160), **Then** `mobileState` được bảo toàn nguyên vẹn.
3. **Given** đang chọn `Line chart` có trục liên tục (thời gian/số) với chuỗi đủ điểm, **When** bấm `Data / Drill ▸ Find anomalies`, **Then** biểu đồ vẽ dải kỳ vọng (expected range band) và đánh dấu các điểm bất thường theo độ nhạy `Sensitivity (0–100%)` (Z-score / IQR ngoại tuyến); bấm một điểm bất thường hiện bảng giải thích giá trị thực tế vs khoảng kỳ vọng và các yếu tố đóng góp chính.

---

### Các trường hợp biên

- **Tệp `.pbix` chỉ đọc / không cho sửa mô hình (`modelEditingBlocker != nil`)**: Các lệnh sửa mô hình (`Data groups`, `New parameter`, `Calculation group`, `Data type`, `Decimal places`) MUST bị vô hiệu kèm tooltip lý do rõ ràng, không làm hỏng trạng thái.
- **Thu hẹp cửa sổ tối thiểu (1100×680 pt) ở cả tiếng Việt và tiếng Anh**: Thanh Ribbon ở mọi tab sau khi gỡ 25 mục đám mây và mở khóa 39 mục cục bộ MUST vẫn co gọn mượt theo `RibbonDensity` (`regular → compact → mixed → iconOnly`), không cuộn ngang, không đè chữ.
- **Nguồn trong `Recent sources` đã bị xoá/di chuyển trên đĩa**: Thông báo lỗi song ngữ rõ ràng kèm nút gỡ khỏi danh sách gần đây, không crash.
- **Biểu thức Visual Calculation / Calculation Item / Custom Binning sai cú pháp hoặc chia cho 0**: Hiển thị lỗi cục bộ tại visual/ô tương ứng, giữ nguyên mô hình, không làm sập ứng dụng.
- **Line chart quá ít điểm (< 4 điểm) hoặc toàn giá trị bằng nhau khi bật `Find anomalies`**: Hiển thị thông báo thân thiện thay vì chia cho độ lệch chuẩn `0` (`NaN`/`Inf`).
- **Tệp `.pbix` mở ra rồi lưu mà không chỉnh sửa gì**: Bất biến byte `.pbix` MUST được giữ nguyên (kể cả khi bật/tắt `Gridlines`).
- **Hoàn tác (`⌘Z`) và Làm lại (`⇧⌘Z`)**: Mọi thay đổi tài liệu (Page size, Background, Theme, Shapes/Buttons, Sync slicers, Groups, Parameters, Calculation group, Sparkline, Visual calc, Mobile layout) MUST đi qua ngăn xếp Undo/Redo.

---

## Yêu cầu *(bắt buộc)*

### Yêu cầu chức năng

**Dọn Ribbon & Quick Wins (US1)**
- **FR-001**: Thanh Ribbon chính MUST gỡ toàn bộ 25 mục đám mây/Windows/liên kết ngoài (bao gồm tab `Help`); `About BI Pro` và `Guided learning` MUST khả dụng trong menu ứng dụng macOS `BI Pro`.
- **FR-002**: Sau Phase L, thanh Ribbon chính trên cả 5 workspace MUST có **0 mục ở trạng thái `.pending` hoặc `.unsupported` cố định**; mọi nút trên Ribbon đều thực thi được khi ở đúng ngữ cảnh.
- **FR-003**: `Home ▸ Recent sources` MUST dùng chung kho lịch sử nguồn với Power Query (`RecentQuerySource`) và mở lại được nguồn dữ liệu chỉ bằng 1 bấm.
- **FR-004**: `View ▸ Gridlines` MUST bật/tắt lưới căn chỉnh trên `ReportCanvas` (lưu `AppPreferences`, không ghi vào `.pbix`, ẩn khi xuất PNG/PDF); `View ▸ Lock objects` MUST khoá kéo/đổi cỡ/xoá visual trên canvas.
- **FR-005**: `Data / Drill ▸ Switch to next level` MUST chuyển xuống cấp kế tiếp độc lập (không ghép nhãn cha); `Data / Drill ▸ Drill through` MUST mở menu các trang đích drill-through hợp lệ.
- **FR-006**: `Table Home ▸ Copy` MUST sao chép ô/hàng đang chọn vào clipboard (`Cut`/`Paste` được gỡ khỏi `Table Home` chỉ đọc); `Column tools ▸ Decimal places` và `Data type` MUST cập nhật đúng định dạng/kiểu cột có Undo.
- **FR-007**: `DAX Query` và `TMDL` Ribbon MUST kích hoạt đầy đủ `Find` (`⌘F`), `Replace` (`⌥⌘F`), `Command palette` (`⌘K`), `Cut`/`Copy`/`Paste` (TMDL) và `TMDL Format` (chuẩn hoá thụt lề TMDL).

**Tab Design (US2)**
- **FR-008**: `Design ▸ Page size`, `Page background`, `Wallpaper` MUST chỉnh được trực tiếp từ Ribbon, đồng bộ 2 chiều với `FormatPane`, hỗ trợ Undo và lưu đúng chuẩn PBIR `page.json`.
- **FR-009**: `Design ▸ Customize theme` MUST cho phép chỉnh màu, font, kiểu chữ, kiểu visual/trang trực quan và lưu JSON theme chuẩn vào `.pbix`; `Theme gallery` MUST cung cấp ≥ 16 chủ đề ngoại tuyến + lưu/xoá chủ đề cá nhân cục bộ.

**Buttons, Shapes, Optimize & Sync Slicers (US3, US4)**
- **FR-010**: `Insert ▸ Buttons ▾` MUST mở khóa đủ 10 nút (thêm 8 preset mới) với biểu tượng + hành động thật (`Back`, `Reset`, `Bookmark`, `Apply/Clear all slicers`, v.v.) và lưu chuẩn PBIR 2.14.0.
- **FR-011**: `Insert ▸ Shapes ▾` MUST mở khóa đủ 23 hình khối (thêm 20 hình mới) vẽ bằng `Path` chuẩn, hỗ trợ Fill/Border/Shadow/Rotation/Text và lưu đúng `shape.tileShape` chuẩn PBIR.
- **FR-012**: `Optimize ▸ Pause visuals` MUST tạm dừng chạy DAX trên canvas kèm banner khôi phục; `Apply all slicers button` MUST trì hoãn áp dụng bộ lọc slicer cho tới khi bấm nút áp dụng; `Optimization presets` MUST hỗ trợ 3 cấu hình (`Query reduction`, `Interactivity`, `Customize`).
- **FR-013**: `View ▸ Sync slicers` MUST cung cấp ngăn đồng bộ/ẩn hiện slicer theo trang, đồng bộ trạng thái lọc thật xuyên trang và lưu chuẩn `syncGroup` trong PBIR.

**Modeling nâng cao & Refresh tách rời (US5)**
- **FR-014**: `Data groups` / `Groups` MUST hỗ trợ tạo nhóm kiểu `List` (gồm nhóm `Other`) và `Bin` (theo kích thước hoặc số khoảng) cho cột phân loại/số/ngày và lưu chuẩn mô hình.
- **FR-015**: `Modeling ▸ New parameter` MUST hỗ trợ cả **Numeric range (What-if)** (`GENERATESERIES` + `SELECTEDVALUE` + slicer) và **Fields parameter** (`NAMEOF(...)` đổi trường động trên visual).
- **FR-016**: `Model Home ▸ Calculation group` MUST cho phép tạo/sửa Calculation Group & Calculation Items, bổ sung `SELECTEDMEASURE()`, `SELECTEDMEASURENAME()`, `ISSELECTEDMEASURE()` vào `DAXEngine` và lưu chuẩn TOM/TMDL/T2.
- **FR-017**: `Refresh ▾` MUST hỗ trợ làm mới tách rời `Schema` (chỉ cập nhật lược đồ) và `Data` (nạp lại dữ liệu giữ nguyên lược đồ).

**Visuals nâng cao, Visual Calculations, Mobile Layout & Find Anomalies (US6, US7)**
- **FR-018**: `Insert ▸ Add a sparkline` MUST vẽ được đường/cột sparkline ngay trong ô `Table`/`Matrix` (tối đa 5 sparkline/visual) và lưu chuẩn PBIR.
- **FR-019**: `New visual calculation` MUST cho phép viết và tính các hàm cửa sổ cốt lõi (`RUNNINGSUM`, `MOVINGAVERAGE`, `PREVIOUS`, `NEXT`, `FIRST`, `LAST`, `INDEX`, `RANGE`, `COLLAPSE`, `EXPAND`, `ISATLEVEL`) trực tiếp trên `DataView` của visual.
- **FR-020**: `Insert` MUST hỗ trợ 3 visual phân tích ngoại tuyến: `Decomposition tree`, `Narrative` (Smart narrative với dynamic values), và `Key influencers`.
- **FR-021**: `View ▸ Mobile layout` MUST cung cấp chế độ bố cục dọc `320×568` độc lập với bố cục Desktop và lưu chuẩn `mobileState` trong PBIR.
- **FR-022**: `Data / Drill ▸ Find anomalies` MUST phát hiện ngoại lai thống kê ngoại tuyến (Z-score / IQR) với thanh `Sensitivity (0–100%)`, vẽ dải kỳ vọng và bảng giải thích điểm bất thường trên `Line chart`.

**Chung & Chất lượng**
- **FR-023**: Mọi chi tiết hành vi & schema PBIR/TOM/TMDL của từng đợt MUST được đối chiếu trước bằng **REA** trên Power BI Desktop `2.160.1151.0` (chỗ chưa quan sát ghi `[SUY ĐOÁN]`).
- **FR-024**: Toàn bộ giao diện mới MUST song ngữ Việt/Anh (`bi()`/`biN()`/`Bilingual`), tương thích Dark/Light Mode, tuân thủ `HoverCoverageTests` và có mã trợ năng `bipro.*`.
- **FR-025**: Mọi lệnh Ribbon mới/sửa/gỡ MUST cập nhật đồng bộ sổ phủ `docs/ui-test/COVERAGE.tsv` (đạt `ui_coverage.py check --final`).

### Thực thể chính

- **RecentQuerySource (dùng chung)**: thông tin nguồn dữ liệu mở gần đây (loại nguồn, đường dẫn/máy chủ, nhãn hiển thị, thời điểm mở — không lưu mật khẩu).
- **PageAppearanceSpec**: cỡ trang (`width`, `height`, `displayOption`), nền trang (`background`), hình nền ngoài (`outspace`) ánh xạ PBIR `page.json`.
- **CustomThemeSpec**: bảng 8 màu dữ liệu, màu nền/chữ, font và cỡ chữ mặc định theo lớp, xuất/nhập JSON theme chuẩn PBIX.
- **ShapeSpec / ActionButtonSpec**: loại hình khối (`tileShape` 23 loại) và loại nút hành động (`icon.shapeType`, `visualLink.type` 10 loại).
- **SyncSlicerGroup**: tên nhóm `syncGroup` cùng bảng trạng thái `(pageID, sync, visible)` cho slicer.
- **DataGroupSpec**: cấu hình nhóm `List` (danh sách nhóm + `includeOther`) hoặc `Bin` (`binSize` / `binCount`, min, max).
- **ModelParameterSpec**: tham số What-if (`GENERATESERIES`) hoặc Fields (`NAMEOF` danh sách cột/measure).
- **CalculationGroupSpec**: bảng Calculation Group và danh sách `CalculationItem` (`name`, `ordinal`, `expression`, `formatStringExpression`).
- **SparklineSpec**: cấu hình Y-axis, phép gộp, X-axis, kiểu đường/cột và đánh dấu điểm trên Table/Matrix.
- **VisualCalculationSpec**: tên phép tính, biểu thức hàm cửa sổ và trạng thái ẩn/hiện trên visual.
- **MobileLayoutState**: tập toạ độ lưới `(x, y, width, height)` riêng cho màn hình dọc `320×568` của từng visual trên trang.
- **AnomalyDetectionConfig**: cờ bật/tắt, độ nhạy `sensitivity` (0–100%), dải kỳ vọng `(lower, upper)` và danh sách điểm bất thường.

---

## Tiêu chí thành công *(bắt buộc)*

### Kết quả đo được

- **SC-001 (Sạch 100% Ribbon)**: Toàn bộ 5 workspace có **0 nút `.pending`**, **0 nút `.unsupported`** và **0 mục menu con tắt cố định**; 100% nút hiển thị đều hoạt động khi đủ ngữ cảnh.
- **SC-002 (Đủ phạm vi)**: Đã gỡ đủ 25 mục đám mây/link ngoài, mở khóa đủ **39 mục Ribbon cục bộ + 30 mục menu con** đúng theo `docs/PHASE_L_RIBBON_PLAN.md`.
- **SC-003 (Khớp chuẩn Golden Power BI Desktop 2.160)**:
  - Số liệu DAX cho `Calculation group` (`SELECTEDMEASURE`), `What-if` / `Fields parameter`, `Data groups / Binning` và `Visual calculations` khớp 100% golden theo quy tắc so khớp `docs/PHASE_B_PLAN.md §5.3`.
  - Tệp `.pbix` tổng hợp chứa toàn bộ đối tượng mới (23 shapes, 10 buttons, custom theme, page size/bg, sync slicers, groups, parameters, calculation groups, sparklines, mobile layout) mở trên Power BI Desktop `2.160.1151.0` đạt **0 lỗi tương thích**.
- **SC-004 (Bất biến & hoàn tác)**: Tệp mở rồi lưu không sửa giữ nguyên byte 100%; mọi lệnh chỉnh sửa tài liệu của 5 đợt hỗ trợ Undo/Redo (`⌘Z` / `⇧⌘Z`).
- **SC-005 (Bố cục, Hover & Song ngữ)**: Ở 3 cỡ cửa sổ × 5 workspace × 2 ngôn ngữ (Việt/Anh) × 2 giao diện (Light/Dark): 0 chỗ chồng chữ/nút, `HoverCoverageTests` đạt 100%, `RibbonBilingualTests` đạt 100%.
- **SC-006 (Kiểm thử tự động & Sổ phủ)**: Toàn bộ `swift test --no-parallel` pass, bộ XCUITest `RibbonCompletionTests` pass trên `build/BI Pro.app`, `scripts/ui-coverage.sh` báo **0 mục pending**, và `codesign --verify --deep --strict "build/BI Pro.app"` đạt sạch.

---

## Giả định & Ràng buộc

- Đường dẫn Power BI Desktop `2.160.1151.0` trên VM (`C:\ProgramFiles\WindowsApps\Microsoft.MicrosoftPowerBIDesktop_2.160.1151.0_x64__8wekyb3d8bbwe`) chỉ dùng để trích xuất/quan sát bằng REA và kiểm chứng cổng `.pbix` (không chạy script tải mạng, không sửa tệp gốc trong `~/Downloads`).
- 3 visual phân tích (`Decomposition tree`, `Narrative`, `Key influencers`) và `Find anomalies` chạy 100% ngoại tuyến bằng thuật toán thống kê Swift thuần (không gọi API LLM/Azure/Microsoft cloud).
- Mọi phụ thuộc giữ 100% Apple native frameworks (SwiftUI, AppKit, Swift Charts, Accelerate nếu cần cho tính toán thống kê); không thêm thư viện/package ngoài.
- Thứ tự thực hiện theo Spec Kit: sau khi người dùng duyệt `spec.md` (cổng 1), sẽ lập `plan.md` + `research.md` (REA) + `contracts/` (cổng 2), sau đó lập `tasks.md` (cổng 3) rồi mới bắt đầu triển khai Đợt 1.
