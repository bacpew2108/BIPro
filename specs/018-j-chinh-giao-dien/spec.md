# Đặc tả: Phase J — Chỉnh giao diện theo phản hồi dùng thử

**Thư mục**: `specs/018-j-chinh-giao-dien`

**Ngày tạo**: 2026-11-26

**Trạng thái**: Nháp (chờ duyệt cổng 1)

**Đầu vào** (người dùng, 2026-11-26):

1. Mở blank report, bấm một visual: visual hiện ra thì phần "Add data to your report" phải ẩn. Mỗi visual mới thêm phải có viền đen hoặc xám.
2. Các dòng ở Table view phải căn giữa theo chiều dọc (hiện căn lên trên).
3. Các nút chức năng, visual khi di chuột vào phải có hover.
4. Sửa giao diện sơ đồ quan hệ (Model view), tham khảo dbdiagram.io (có thể dùng REA).
5. Sửa giao diện Power Query Editor như ảnh Power BI; cửa sổ Power Query Editor phủ khoảng 90% cửa sổ BI Pro (hiện quá bé).
6. Hiện mũi tên đổi cỡ khi rê chuột vào viền cửa sổ app (không cần cho Power Query Editor); cải thiện bố cục khi thu/phóng cửa sổ, không để nút hay chữ đè nhau.

## Làm rõ

### Phiên 2026-11-26

- Q: Viền của visual mới là gì? → A: Thuộc tính viền thật: bật *Format ▸ Visual border* màu xám cho mỗi visual mới, lưu vào `.pbix`, hiện cả khi xem/xuất, mở bằng Power BI cũng thấy, tắt được trong Format pane.
- Q: Chỗ nào cần hover? → A: Tất cả những gì bấm được (nút Ribbon của mọi workspace và Power Query, ô visual ở pane Visualizations, visual trên canvas, Rail, tab, nút trong pane, thanh đáy, hộp thoại).
- Q: Sơ đồ quan hệ theo dbdiagram tới mức nào? → A: Theo hẳn dbdiagram, kể cả ký hiệu đầu đường nối kiểu chân chim (crow's foot) thay cho `1`/`*` và mũi tên hướng lọc kiểu Power BI.
- Q: Nút Power BI có mà BI Pro chưa làm (tab Tools, Help, Run R/Python script, Diagnostics, Column From Examples…)? → A: Hiện nhưng vô hiệu, kèm tooltip lý do (quy ước Phase H).

### Phản hồi sau khi dùng thử US2 (2026-11-26)

- Power Query Editor phóng to hơn nữa (~97% cửa sổ thay vì 90%); thanh tiêu đề của nó thấp lại.
- Ribbon Power Query phải hiện hết nút: không cuộn ngang; thiếu chỗ thì thu nhỏ biểu tượng, rồi bỏ chữ.
- Khung Queries (trái) và Query Settings (phải) hẹp lại để lưới dữ liệu rộng hơn.

### Quyết định khi hoàn tất (2026-11-26)

- Con trỏ đổi cỡ: đo trên máy thấy macOS đã đổi con trỏ nhưng chỉ trong dải khoảng ±3 pt quanh viền (research R8). Người dùng chọn **nới vùng bắt chuột**: BI Pro thêm dải 6 pt phía trong viền và góc ở cửa sổ tài liệu và Màn hình Khởi động; toàn màn hình và cửa sổ đang có sheet giữ như macOS.
- Sơ đồ quan hệ kiểu dbdiagram (SC-006): người dùng đã duyệt.

## Quan sát Power BI

Nguồn: 6 ảnh Power Query Editor của Power BI Desktop 2.159 do người dùng chụp 2026-11-26 (`~/Documents/Record/Screenshot 2026-11-26 at 15.43.21–34.png`, tệp Marketing, 14 cột, 999+ dòng). Phần ghi `[SUY ĐOÁN]` cần quan sát thêm ở bước plan (VM Power BI hoặc REA).

**Power Query Editor**

- Cửa sổ riêng, mở đè lên Power BI Desktop, chiếm gần hết cửa sổ chính (trong ảnh: lề ~2% hai bên, đè cả Ribbon của Desktop). Thanh tiêu đề "Untitled - Power Query Editor" với nút thu nhỏ/phóng to/đóng.
- 6 tab: Home, Transform, Add Column, View, Tools, Help. Ribbon nền trắng bo góc, nhóm có nhãn ở đáy, đường kẻ dọc giữa nhóm; nút lớn (biểu tượng trên, chữ hai dòng dưới, `⌄` khi có menu) xen cột nút nhỏ ba hàng.
  - **Home**: Close (Close & Apply ⌄) · New Query (New Source ⌄, Recent Sources ⌄, Enter Data) · Data Sources (Data source settings) · Parameters (Manage Parameters ⌄) · Output Data (Export query results) · Query (Refresh Preview ⌄; Properties, Advanced Editor, Manage ⌄) · Manage Columns (Choose Columns ⌄, Remove Columns ⌄) · Reduce Rows (Keep Rows ⌄, Remove Rows ⌄) · Sort (A→Z, Z→A) · Transform (Split Column ⌄, Group By; Data Type: Date ⌄, Use First Row as Headers ⌄, Replace Values) · Combine (Merge Queries ⌄, Append Queries ⌄, Combine Files).
  - **Transform**: Table (Group By, Use First Row as Headers ⌄; Transpose, Reverse Rows, Count Rows) · Any Column (Data Type ⌄, Detect Data Type, Rename; Replace Values ⌄, Fill ⌄, Pivot Column; Unpivot Columns ⌄, Move ⌄, Convert to List) · Text Column (Split Column ⌄, Format ⌄; Merge Columns, Extract ⌄, Parse ⌄) · Number Column (Statistics ⌄, Standard ⌄, Scientific ⌄; Trigonometry ⌄, Rounding ⌄, Information ⌄) · Date & Time Column (Date ⌄, Time ⌄, Duration ⌄) · Scripts (Run R script, Run Python script).
  - **Add Column**: General (Column From Examples ⌄, Custom Column, Invoke Custom Function; Conditional Column, Index Column ⌄, Duplicate Column) · General (Format ⌄; Merge Columns, Extract ⌄, Parse ⌄) · From Number (Statistics ⌄, Standard ⌄, Scientific ⌄; Trigonometry ⌄, Rounding ⌄, Information ⌄) · From Date & Time (Date ⌄, Time ⌄, Duration ⌄).
  - **View**: Layout (☑ Query Settings, ☑ Formula Bar) · Data Preview (☐ Monospaced, ☑ Show whitespace, ☐ Column quality, ☐ Column distribution, ☐ Column profile) · Parameters (☐ Always allow) · Columns (Go to Column) · Advanced (Advanced Editor) · Dependencies (Query Dependencies).
  - **Tools**: Step Diagnostics (Diagnose Step ⌄) · Session Diagnostics (Start Diagnostics, Stop Diagnostics) · Diagnostic Options.
  - **Help**: Help (Guided Learning, Documentation, Training Videos, Support, About) · Community (Power BI Blog, Community, Power BI for developers, Samples, Community Galleries, Submit an Idea).
  - Nút không áp dụng được với cột đang chọn thì xám (vd. Merge Columns, Trigonometry khi chọn cột ngày).
- Dưới Ribbon: trái là "Queries [1]" có nút `<` thu gọn, danh sách truy vấn; giữa là thanh công thức (✕ ✓ *fx*, chữ màu theo cú pháp, `⌄` mở rộng) rồi lưới; phải là "Query Settings" (✕) gồm PROPERTIES (Name, All Properties) và APPLIED STEPS (bánh răng ở bước có cài đặt, ✕ ở bước đang chọn).
- Lưới: tiêu đề cột có biểu tượng kiểu (lịch, `1²3`, `A^B_C`, `1.2`) + tên + nút `⌄` lọc; cột đang chọn nền xám, gạch dưới tiêu đề màu teal; số thứ tự dòng bên trái; số căn phải, chữ căn trái; chữ nằm giữa dòng theo chiều dọc.
- Thanh trạng thái: trái "14 COLUMNS, 999+ ROWS · Column profiling based on top 1000 rows", phải "PREVIEW DOWNLOADED AT 3:43 PM".

**Report view**: quan sát trên VM 2026-11-26 (người dùng cho phép lái VM cho Phase J), ảnh ở `docs/phase-j-evidence/vm-j/`:

- Blank report, bấm ô biểu đồ cột: màn "Add data to your report" biến mất ngay, visual mặc định đặt góc trên trái, vẽ cột xám giả; trên canvas hiện dải thông tin "You need data to build a visual. Select Get Data to add some." có nút ✕. Xoá visual (Delete) thì màn "Add data" hiện lại (`01`, `02`).
- Visual mới **không có viền** khi không chọn (`05`); viền xám của BI Pro là quyết định của người dùng (mục Làm rõ), khác mặc định Power BI.
- Hover: nút Ribbon có nền xám nhạt bo góc (`03`); ô visual ở pane Visualizations có khung vuông xám đậm 1 px (`04`); visual trên canvas có viền xám rất nhạt và hiện thanh tiêu đề visual (Filter, Focus mode, More options) (`06`).
- Cửa sổ hẹp (~730 pt): Ribbon chuyển sang kiểu gọn: nút lớn thành nút nhỏ biểu tượng + chữ xếp 3 hàng, Clipboard chỉ còn biểu tượng, nhóm không vừa bị đẩy ra ngoài; thanh tiêu đề ẩn tên tài khoản, ô Search co lại; canvas tự thu (28%) (`07`).
- Table view: chưa chụp được (tệp thử trên VM đã xoá); lưới Power Query trong ảnh của người dùng cho thấy chữ nằm giữa dòng, dùng làm chuẩn.

**dbdiagram.io** (tham chiếu giao diện, không phải Power BI), quan sát bằng REA (Chrome không đầu, CDP) 2026-11-26, ảnh ở `docs/phase-j-evidence/dbdiagram/`:

- Thẻ bảng: đầu thẻ màu xanh đậm, biểu tượng bảng + tên bảng chữ trắng đậm; thân xám rất nhạt, dòng cao ~32 px; tên cột bên trái (khoá chính in đậm, kèm biểu tượng khoá; khoá ngoại kèm biểu tượng liên kết), kiểu dữ liệu bên phải chữ đơn cách xám nhạt, nhãn `NN` khi not null; bóng đổ nhẹ, không bo góc lớn.
- Đường nối: nét xám mảnh, gấp khúc vuông góc có bo góc nhỏ, ra từ cạnh phải dòng cột nguồn, vào cạnh trái dòng cột đích; nhiều đường từ cùng một cột chung một trục dọc. Đầu "một": vạch ngang `|`; đầu "nhiều": vòng tròn + chân chim `o<`.
- Hover thẻ: viền thẻ xanh, dòng đang rê nền xanh nhạt (`02`). Hover đường nối: đường xanh đậm hơn, có chấm chạy dọc đường, hiện nhãn `1` và `0..*` ở hai đầu, hai dòng cột hai đầu nền xanh nhạt (`03`). Chọn đường nối: thêm các núm tròn để kéo đổi lộ trình (`04`).

## Kịch bản người dùng và kiểm thử *(bắt buộc)*

### User Story 1 — Báo cáo trống: thêm visual là thấy visual, có viền (P1)

Người dùng mở Blank report, bấm một loại visual ở pane Visualizations. Visual mới xuất hiện trên trang với viền xám, và màn "Add data to your report" ẩn đi để không che visual.

**Vì sao P1**: đây là bước đầu tiên của mọi báo cáo mới; hiện màn thêm dữ liệu che visual vừa tạo.

**Kiểm độc lập**: mở Blank report, bấm biểu đồ cột → thấy khung visual có viền, không còn chữ "Add data to your report".

**Kịch bản chấp nhận**:

1. **Given** Blank report chưa có bảng và trang trống, **When** bấm một ô visual, **Then** visual mới hiện trên trang và màn "Add data to your report" ẩn.
2. **Given** Blank report vừa thêm visual mà chưa có bảng, **When** xem canvas, **Then** có dải thông tin "Cần dữ liệu để dựng visual. Chọn Lấy dữ liệu để thêm." đóng được bằng ✕ (như Power BI).
3. **Given** trang chỉ còn một visual, **When** xoá visual đó (hoặc ⌘Z bỏ thêm), **Then** màn "Add data to your report" hiện lại nếu mô hình vẫn chưa có bảng.
4. **Given** bất kỳ báo cáo nào, **When** thêm visual mới (từ pane Visualizations, Ribbon Insert, dán visual đã cắt từ trang khác không tính), **Then** visual có viền xám bật sẵn, Format ▸ Visual border hiện trạng thái bật và tắt được.
5. **Given** visual mới có viền, **When** lưu `.pbix` rồi mở lại (cả trong Power BI Desktop), **Then** viền vẫn còn; xuất PDF/PNG thấy viền.
6. **Given** visual có sẵn trong tệp mở ra (vd. Nhom6), **When** mở tệp, **Then** viền của chúng giữ như trong tệp (không tự thêm).

---

### User Story 2 — Power Query Editor lớn và giống Power BI (P1)

Người dùng bấm Transform data. Power Query Editor mở phủ khoảng 90% cửa sổ BI Pro, Ribbon 6 tab và bố cục giống ảnh Power BI, đủ chỗ xem lưới dữ liệu.

**Vì sao P1**: cửa sổ hiện quá bé để làm việc với dữ liệu thật; là chỗ người dùng dùng nhiều nhất khi nạp dữ liệu.

**Kiểm độc lập**: mở Nhom6, bấm Transform data → đo kích thước cửa sổ Power Query Editor so với cửa sổ chính; chuyển qua 6 tab, so từng tab với ảnh Power BI.

**Kịch bản chấp nhận**:

1. **Given** cửa sổ BI Pro ở bất kỳ kích thước nào ≥ tối thiểu, **When** mở Power Query Editor, **Then** nó rộng và cao khoảng 97% cửa sổ BI Pro (sai lệch ±2%), canh giữa.
2. **Given** Power Query Editor đang mở, **When** xem Ribbon, **Then** có đúng 6 tab Home, Transform, Add Column, View, Tools, Help, mỗi tab có các nhóm và nút theo thứ tự như mục Quan sát.
3. **Given** một nút Power BI có mà BI Pro chưa làm, **When** rê chuột vào, **Then** nút xám và tooltip nói lý do; bấm không làm gì.
4. **Given** các nút BI Pro đã có, **When** bấm từ vị trí mới, **Then** chúng chạy như trước (không mất lệnh nào đang có).
5. **Given** Power Query Editor, **When** xem khung, **Then** có Queries [n] thu gọn được bên trái, thanh công thức ✕ ✓ *fx* có `⌄` mở rộng, Query Settings (Properties + Applied Steps) bên phải, thanh trạng thái số cột/dòng và giờ tải bản xem trước.

---

### User Story 3 — Table view: chữ nằm giữa dòng (P2)

Người dùng xem bảng ở Table view: chữ trong mỗi ô nằm giữa dòng theo chiều dọc, như Power BI.

**Kiểm độc lập**: mở Nhom6, vào Table view, chụp một ô: khoảng trống trên và dưới chữ bằng nhau (lệch ≤ 1 pt).

**Kịch bản chấp nhận**:

1. **Given** Table view của bất kỳ bảng nào, **When** xem các dòng, **Then** chữ ở mọi cột (số, chữ, ngày, trống) nằm giữa dòng theo chiều dọc; căn ngang giữ như hiện tại.
2. **Given** chế độ Dark hay đổi cỡ chữ hệ thống, **When** xem lại, **Then** vẫn nằm giữa.

---

### User Story 4 — Hover trên mọi chỗ bấm được (P2)

Người dùng rê chuột lên bất kỳ thứ gì bấm được thì thấy phản hồi (nền sáng lên hay viền), biết chỗ đó bấm được.

**Kiểm độc lập**: rê chuột qua nút Ribbon, ô visual, visual trên canvas, Rail, tab trang, nút pane; mỗi chỗ đổi hình khi rê vào và trở lại khi rời.

**Kịch bản chấp nhận**:

1. **Given** nút bật trên Ribbon (5 workspace và Power Query), **When** rê chuột vào, **Then** nền nút sáng lên; rời ra thì trở lại.
2. **Given** nút vô hiệu, **When** rê chuột vào, **Then** không có hiệu ứng hover (chỉ tooltip).
3. **Given** ô visual ở pane Visualizations, **When** rê vào, **Then** ô có nền hover.
4. **Given** visual trên canvas đang không chọn, **When** rê vào, **Then** hiện viền mờ của visual (khác viền khi chọn).
5. **Given** Rail, tab Ribbon, tab trang, nút thu gọn pane, nút thanh đáy, nút trong hộp thoại và pane, mục danh sách bấm được, **When** rê vào, **Then** có hiệu ứng hover nhất quán trong cả app, ở cả Light và Dark.

---

### User Story 5 — Sơ đồ quan hệ kiểu dbdiagram (P2)

Người dùng mở Model view và thấy các bảng như thẻ của dbdiagram.io: đầu thẻ có màu với tên bảng, mỗi cột một dòng kèm kiểu dữ liệu, khoá có biểu tượng; đường nối gấp khúc đi vào đúng dòng cột, đầu đường nối dùng ký hiệu chân chim; rê chuột tô sáng đường nối và cột liên quan.

**Kiểm độc lập**: mở Nhom6, vào Model view, so ảnh chụp với ảnh dbdiagram.io đã quan sát; rê và bấm một quan hệ.

**Kịch bản chấp nhận**:

1. **Given** Model view có bảng, **When** xem, **Then** mỗi bảng là thẻ có đầu màu chứa tên bảng; mỗi cột một dòng gồm tên (trái) và kiểu dữ liệu (phải, chữ nhạt); cột khoá có biểu tượng khoá; measure tách nhóm cuối thẻ.
2. **Given** quan hệ giữa hai bảng, **When** xem, **Then** đường nối gấp khúc vuông góc nối từ dòng cột bên này sang dòng cột bên kia; đầu "nhiều" là chân chim, đầu "một" là vạch đơn; quan hệ không hoạt động là nét đứt.
3. **Given** quan hệ lọc hai chiều, **When** xem, **Then** vẫn phân biệt được với lọc một chiều (ký hiệu theo cách dbdiagram thể hiện, chốt ở bước plan sau khi quan sát), tooltip đường nối nói rõ chiều lọc.
4. **Given** rê chuột vào một thẻ bảng hay một đường nối, **When** rê, **Then** đường nối và hai dòng cột của nó tô sáng; bấm chọn thì giữ tô sáng và mở bảng thuộc tính quan hệ như hiện nay.
5. **Given** các thao tác hiện có (kéo thẻ, kéo cột tạo quan hệ, sửa/xoá quan hệ, bố cục, ẩn bảng, phóng to/thu nhỏ), **When** dùng, **Then** vẫn chạy như trước.
6. **Given** Dark mode, **When** xem, **Then** thẻ, chữ và đường nối đủ tương phản.

---

### User Story 6 — Đổi cỡ cửa sổ dễ và bố cục không vỡ (P2)

Người dùng rê chuột tới viền hay góc cửa sổ BI Pro thì thấy con trỏ mũi tên đổi cỡ và kéo được. Ở mọi cỡ cửa sổ từ tối thiểu tới toàn màn hình, nút và chữ không đè lên nhau.

**Kiểm độc lập**: kéo cửa sổ về cỡ tối thiểu, rồi các cỡ trung gian, rồi toàn màn hình; chụp từng workspace; không có chữ hay nút chồng lên nhau hoặc bị cắt dở.

**Kịch bản chấp nhận**:

1. **Given** cửa sổ chính, **When** rê chuột vào 4 viền và 4 góc, **Then** con trỏ đổi thành mũi tên đổi cỡ đúng hướng; kéo thì cửa sổ đổi cỡ. (Power Query Editor không bắt buộc.)
2. **Given** cửa sổ ở cỡ tối thiểu, **When** xem 5 workspace và Ribbon từng tab, **Then** không có nút/chữ chồng lên nhau; Ribbon thu nhóm không vừa thành nút có menu (hoặc cuộn ngang) thay vì đè.
3. **Given** đổi cỡ liên tục, **When** kéo, **Then** pane, thanh đáy, tab trang, thanh tiêu đề tự co giãn, chữ dài bị rút gọn bằng "…" chứ không tràn đè.
4. **Given** cửa sổ toàn màn hình, **When** xem, **Then** bố cục dùng hết chỗ, không có khoảng trống lạ.

### Trường hợp biên

- Blank report có visual rồi mới nạp bảng: màn "Add data" vẫn ẩn (vì đã có visual).
- Thêm visual bằng dán (⌘V) hay nhân bản: visual dán giữ nguyên viền của bản gốc, không ép bật.
- Hình khối, ảnh, nút, hộp chữ (không phải visual dữ liệu) có thêm viền không: theo mặc định của Power BI, chốt ở bước plan.
- Màn hình nhỏ (MacBook 13") với cửa sổ BI Pro nhỏ: 90% vẫn ≥ cỡ tối thiểu của Power Query Editor; nếu không thì dùng cỡ tối thiểu.
- Bảng có hàng trăm cột hay tên rất dài trong thẻ sơ đồ: cắt "…", có tooltip.
- Ngôn ngữ Việt (chữ dài hơn) ở Ribbon hẹp: vẫn không đè.

## Yêu cầu *(bắt buộc)*

### Yêu cầu chức năng

**Báo cáo trống, viền visual (US1)**

- **FR-001**: Màn "Add data to your report" MUST chỉ hiện khi mô hình chưa có bảng người dùng **và** trang hiện tại chưa có visual nào.
- **FR-001a**: Khi trang có visual mà mô hình chưa có bảng, canvas MUST hiện dải thông tin "Cần dữ liệu để dựng visual" có nút đóng (như Power BI); đóng rồi thì không hiện lại cho tới khi mở lại tệp.
- **FR-002**: Mỗi visual mới tạo (từ pane Visualizations, Ribbon Insert, Quick Insert) MUST có viền xám bật sẵn, lưu như thuộc tính *Visual border* trong `.pbix`; Format pane MUST hiện và tắt được. Màu và độ dày chốt theo quan sát.
- **FR-003**: Visual có sẵn trong tệp và visual dán/nhân bản MUST giữ viền như nguồn.
- **FR-004**: Tệp lưu ra MUST mở được trong Power BI Desktop và hiện viền như BI Pro.

**Power Query Editor (US2)**

- **FR-005**: Power Query Editor MUST mở với kích thước khoảng 97% chiều rộng và chiều cao cửa sổ BI Pro hiện tại, canh giữa; thanh tiêu đề của nó thấp (≤ 30 pt).
- **FR-006a**: Ribbon Power Query MUST hiện đủ mọi nút của tab ở mọi bề rộng từ cỡ nhỏ nhất, không cuộn ngang: thiếu chỗ thì thu nhỏ biểu tượng và chữ, rồi chỉ còn biểu tượng (tên nút vẫn có trong tooltip và VoiceOver).
- **FR-006**: Ribbon Power Query MUST có 6 tab, nhóm và nút theo thứ tự như mục Quan sát; nút BI Pro đã làm giữ hành vi; nút chưa làm hiện xám kèm tooltip lý do song ngữ.
- **FR-007**: Bố cục Power Query Editor MUST gồm: Queries [n] thu gọn được, thanh công thức có nút mở rộng, lưới có biểu tượng kiểu ở tiêu đề cột và số dòng, Query Settings đóng được, thanh trạng thái hai đầu như Quan sát.
- **FR-008**: Các ô chọn ở tab View MUST điều khiển đúng phần tương ứng (ô BI Pro chưa hỗ trợ thì vô hiệu kèm tooltip).

**Table view (US3)**

- **FR-009**: Chữ trong mọi ô lưới Table view MUST nằm giữa dòng theo chiều dọc (lệch ≤ 1 pt), giữ căn ngang hiện có, ở cả Light/Dark.

**Hover (US4)**

- **FR-010**: Mọi phần tử bấm được đang bật MUST có trạng thái hover nhìn thấy được (nền hay viền), trở lại khi rời; phần tử vô hiệu MUST không có hover. Trừ điều khiển chuẩn macOS (nút bordered trong hộp thoại, Toggle, Picker, Stepper): giữ giao diện hệ thống (người dùng duyệt ở cổng 2, research R6).
- **FR-011**: Visual trên canvas không được chọn MUST hiện viền mờ khi rê chuột, khác viền khi chọn.
- **FR-012**: Hiệu ứng hover MUST nhất quán (một kiểu cho cùng loại phần tử) và đủ tương phản ở Light và Dark.

**Sơ đồ quan hệ (US5)**

- **FR-013**: Thẻ bảng MUST theo kiểu dbdiagram: đầu màu chứa tên bảng, dòng cột gồm tên + kiểu dữ liệu, biểu tượng khoá, measure tách nhóm.
- **FR-014**: Đường nối MUST gấp khúc vuông góc, gắn vào đúng dòng cột hai đầu, ký hiệu chân chim cho đầu nhiều và vạch cho đầu một; nét đứt khi không hoạt động; lọc hai chiều phân biệt được.
- **FR-015**: Rê chuột vào thẻ hay đường nối MUST tô sáng đường nối và các dòng cột liên quan; chọn giữ tô sáng.
- **FR-016**: Mọi thao tác Model view hiện có MUST giữ nguyên hành vi.

**Cửa sổ và bố cục (US6)**

- **FR-017**: Cửa sổ chính MUST hiện con trỏ đổi cỡ đúng hướng ở 4 viền và 4 góc và đổi cỡ được khi kéo, trong dải ít nhất 6 pt phía trong viền (không áp dụng khi toàn màn hình hoặc đang mở sheet).
- **FR-018**: Ở mọi cỡ từ tối thiểu tới toàn màn hình, trong cả 5 workspace, hai ngôn ngữ, không nút hay chữ nào MUST đè lên nhau; Ribbon MUST thu gọn nhóm không vừa (hoặc cuộn) thay vì đè; chữ dài MUST rút gọn bằng "…".

**Chung**

- **FR-019**: Mọi nút Ribbon mới (Power Query) MUST có dòng trong sổ phủ `docs/ui-test/COVERAGE.tsv` và mã `bipro.*`; mỗi user story MUST có ca UI test (XCUITest), trừ phần XCUITest không kiểm được (con trỏ chuột) thì người dùng kiểm tay theo danh sách.
- **FR-020**: Không đổi byte `.pbix` của tệp mở ra rồi lưu mà không sửa (bất biến hiện có); chuỗi mới song ngữ Việt/Anh.

### Thực thể chính

- **Visual border**: thuộc tính định dạng của khung visual (bật/tắt, màu, độ dày, bo góc), lưu trong tệp báo cáo.
- **Lệnh Ribbon Power Query**: tab, nhóm, nút (bật/vô hiệu + lý do, có menu hay không), gắn với lệnh BI Pro nếu đã có.

## Tiêu chí thành công *(bắt buộc)*

### Kết quả đo được

- **SC-001**: Blank report → bấm visual: màn "Add data" ẩn trong cùng lần vẽ; 100% visual mới có viền; tệp lưu mở trong Power BI Desktop thấy viền (kiểm trên VM).
- **SC-002a**: Ở cửa sổ nhỏ nhất và cỡ thường, mọi nút của cả 6 tab nằm trọn trong cửa sổ Power Query (không phải cuộn).
- **SC-002**: Power Query Editor chiếm 95–99% chiều rộng và chiều cao cửa sổ BI Pro ở 3 cỡ cửa sổ (tối thiểu, trung bình, toàn màn hình).
- **SC-003**: So từng tab Ribbon Power Query với ảnh Power BI: đủ 6 tab, 100% nhóm và nút có mặt đúng thứ tự; không mất lệnh BI Pro nào đang có (ca UI test cũ của Power Query vẫn qua).
- **SC-004**: Table view: chênh lệch khoảng trống trên/dưới chữ ≤ 1 pt ở mọi cột đo được.
- **SC-005**: Rà toàn app: 100% phần tử bấm được đang bật có hover (danh sách rà ghi ở bằng chứng); 0 phần tử vô hiệu có hover.
- **SC-006**: Model view Nhom6 đặt cạnh ảnh dbdiagram.io: người dùng duyệt là "giống kiểu dbdiagram"; mọi ca UI test Model view cũ vẫn qua.
- **SC-007**: Ở 3 cỡ cửa sổ × 5 workspace × 2 ngôn ngữ: 0 chỗ chồng chữ/nút (kiểm bằng ảnh chụp + kiểm khung phần tử không giao nhau ở Ribbon); người dùng xác nhận con trỏ đổi cỡ ở viền.
- **SC-008**: `swift test` và `ui-test.sh --full` qua; `ui_coverage.py check --final` qua sau khi thêm nút mới.

## Giả định

- Người dùng cho phép agent lái VM Power BI (chuột thật) cho Phase J (2026-11-26), theo hiến pháp; ảnh lưu đã che/cắt tên tài khoản, VM dọn sau mỗi buổi.
- "Thu phóng" ở mục 6 là đổi cỡ cửa sổ, không phải zoom trang báo cáo.
- Cỡ tối thiểu hiện tại của cửa sổ chính (1100 × 680 pt) giữ nguyên trừ khi plan thấy cần đổi.
- Power Query Editor vẫn là cửa sổ đè lên (sheet) gắn với cửa sổ chính; không cần đổi cỡ bằng viền.
- Tab Help của Power Query: các nút liên kết web Microsoft vô hiệu (BI Pro không mở trang Microsoft); "About" có thể mở hộp About của BI Pro nếu đã có.
- Kiểu ký hiệu và màu đầu thẻ lấy theo dbdiagram.io nhưng dùng màu của bảng màu BI Pro (không chép thương hiệu).
- Ngoài phạm vi: thêm tính năng Power Query mới (Diagnostics, R/Python, Column From Examples), đổi engine.
