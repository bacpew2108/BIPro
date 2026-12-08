# Feature Specification: Hoàn thiện Phase P — custom visual, dự án .pbip, mẫu .pbit (0.5.1 Beta)

**Feature Branch**: `022-p-hoan-thien-phase-p`

**Created**: 2026-12-07

**Status**: Draft

**Input**: User description: "Hoàn thiện Phase P (bản 0.5.1 Beta): làm cho ba tính năng Phase P đã đánh dấu xong nhưng chưa dùng được trở thành dùng được thật và khớp Power BI Desktop 2.160, dựa trên quan sát ở docs/phase-p-evidence/QUAN-SAT.md. (1) Custom visual .pbiviz … (2) Dự án .pbip như tài liệu gốc … (3) Mở .pbit có tham số do Desktop tạo … Bao gồm cổng thử thật trên Desktop 2.160 và PowerPoint cho .pptx đã sửa."

## Bối cảnh

Kiểm 2026-12-07 cho thấy Phase P (`specs/021`, bản 0.5 Beta) đánh dấu xong cả bốn hướng, nhưng ba tính năng không dùng được từ giao diện: custom visual `.pbiviz` không có lối nhập, không vẽ được visual thật và không được lưu; lưu thẳng vào dự án `.pbip` và banner thay đổi ngoài chỉ chạy trong test; mở `.pbit` do Desktop tạo thì hộp hỏi tham số điền sai giá trị. Lỗi `.pptx` (PowerPoint đòi Repair) đã sửa trước đợt này. Đợt này làm cho ba tính năng chạy thật, khớp Desktop, và qua cổng thử thật.

## Quan sát Power BI *(bắt buộc theo constitution)*

Nguồn: `docs/phase-p-evidence/QUAN-SAT.md` (Desktop `2.160.1151.0`, VM Windows 11, 2026-12-07). Người dùng cho phép agent điều khiển VM cho buổi quan sát và cổng thử của đợt này (2026-12-07). Tệp mẫu do Desktop lưu: `docs/phase-p-evidence/vm/cv_file.pbix`, `vm/pbip-desktop/`, `vm/dot4-desktop.pbit`; gói mẫu `docs/phase-p-evidence/pbiviz/biproProbe.pbiviz`.

- **Nhập custom visual:** Home ▸ More visuals ▾ ▸ From AppSource | From my files. From my files → hộp "Caution: Import custom visual" (Import/Cancel, ô "Don't show this dialog again") → chọn `*.pbiviz` → "Import successful". Biểu tượng mới ở hàng riêng dưới thư viện visual, tooltip là tên hiển thị. Thêm vào trang 300×300; pane Build hiện các ô theo vai trò dữ liệu của visual.
- **Lưu custom visual trong `.pbix`:** gói nhúng ở `Report/CustomVisuals/<guid>/` (`package.json` + `resources/<guid>.pbiviz.json` giữ nguyên byte); `report.json` thêm gói tài nguyên loại `CustomVisual` với một mục `CustomVisualMetadata`; visual có kiểu là `<guid>` và truy vấn đặt theo tên vai trò dữ liệu.
- **Chạy visual:** mã của visual tự đăng ký vào host Power BI lúc nạp, host tạo visual rồi gọi cập nhật với dữ liệu theo cấu trúc chuẩn Power BI.
- **Dự án `.pbip`:** Save as có kiểu `.pbip`; tiêu đề cửa sổ thêm "(Power BI Project)"; Desktop ghi `.gitignore`, `.platform`, thư mục `.pbi/` (cache dữ liệu, cài đặt), `definition.pbism` phiên bản 4.2, không ghi `$schema`, TMDL tách tệp (database, model, relationships, cultures, tables), custom visual nằm trong thư mục báo cáo.
- **Thay đổi từ bên ngoài:** khi tệp dự án bị sửa từ bên ngoài, trong khoảng 10 giây Desktop hiện banner "This project's files were changed externally. Apply to view the latest changes." kèm nút "Apply external changes" và nút đóng. `[SUY ĐOÁN]` Apply tải lại báo cáo từ thư mục.
- **Mẫu `.pbit`:** Save as kiểu `.pbit` hỏi "Template description". Trong mẫu, giá trị hiện tại của tham số là `null`, giá trị mặc định nằm ở thuộc tính `DefaultValue`, có thể có `List`, `Type`, `IsParameterQueryRequired`, mô tả. Mở mẫu → hộp hỏi: tiêu đề = tên mẫu, mỗi tham số một dòng (nhãn + ⓘ mô tả), tham số có `List` là danh sách chọn điền sẵn mặc định, không có mặc định thì ô trống, nút Load (nút tách) và Cancel.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Dùng custom visual từ tệp `.pbiviz` (Priority: P1)

Người làm báo cáo có tệp `.pbiviz` (tự viết hoặc được chia sẻ). Họ nhập tệp vào báo cáo, đặt visual lên trang, kéo trường vào các ô của visual, thấy visual vẽ dữ liệu thật, lưu `.pbix`, và đồng nghiệp mở tệp đó bằng Power BI Desktop vẫn thấy đúng visual.

**Why this priority**: Đây là tính năng thiếu nhiều nhất (chưa có lối vào, không vẽ được, không lưu được) và là phần trao đổi tệp với Desktop.

**Independent Test**: Nhập `biproProbe.pbiviz` vào một báo cáo có dữ liệu, gán Country và Sales, lưu; mở lại bằng BI Pro và bằng Desktop 2.160.

**Acceptance Scenarios**:

1. **Given** một báo cáo đang ở chế độ sửa, **When** người dùng chọn Home ▸ More visuals ▸ From my files, **Then** hộp cảnh báo tin cậy hiện ra trước hộp chọn tệp, và Cancel không thay đổi gì.
2. **Given** người dùng đã đồng ý và chọn một `.pbiviz` hợp lệ, **When** nhập xong, **Then** có thông báo nhập thành công và biểu tượng visual hiện ở hàng riêng dưới thư viện visual, tooltip là tên hiển thị.
3. **Given** visual đã nhập, **When** người dùng bấm biểu tượng, **Then** một visual mới được thêm vào trang và pane Build hiện một ô cho mỗi vai trò dữ liệu, đúng tên hiển thị của vai trò.
4. **Given** visual đã gán trường, **When** trang hiển thị, **Then** visual vẽ bằng mã của chính nó với dữ liệu của báo cáo (visual mẫu hiện "Update count: N" với N ≥ 1), và không truy cập được mạng ngoài.
5. **Given** báo cáo có custom visual, **When** lưu `.pbix` rồi mở lại trong BI Pro, **Then** visual còn nguyên (gói, vị trí, trường) mà không phải nhập lại.
6. **Given** tệp đó, **When** mở bằng Power BI Desktop 2.160, **Then** Desktop mở không lỗi và vẽ visual với đúng trường.
7. **Given** người dùng mở `vm/cv_file.pbix` do Desktop lưu, **When** BI Pro hiển thị trang, **Then** custom visual được nhận ra và vẽ được sau khi người dùng xác nhận tin cậy.

---

### User Story 2 - Làm việc trực tiếp trên dự án `.pbip` (Priority: P2)

Người làm báo cáo quản lý báo cáo bằng Git dưới dạng dự án `.pbip`. Họ mở dự án trong BI Pro, sửa, nhấn ⌘S để ghi thẳng về thư mục dự án; khi đồng nghiệp kéo thay đổi mới về (hoặc sửa bằng trình soạn thảo khác), BI Pro báo và cho áp dụng thay đổi.

**Why this priority**: Đây là quy trình làm việc chính của dự án `.pbip`; hiện mở dự án làm mất mô hình và lưu không ghi về thư mục.

**Independent Test**: Mở `vm/pbip-desktop/cvproj.pbip`, đổi tên một trang, ⌘S, kiểm thư mục; sửa `page.json` từ bên ngoài, kiểm banner và Apply; mở lại thư mục trong Desktop.

**Acceptance Scenarios**:

1. **Given** một dự án `.pbip` do Desktop tạo, **When** mở trong BI Pro, **Then** báo cáo và mô hình (bảng, cột, measure, quan hệ) hiện đầy đủ, và tiêu đề cửa sổ cho biết đây là dự án.
2. **Given** dự án đang mở, **When** người dùng sửa và nhấn ⌘S, **Then** thay đổi được ghi vào đúng thư mục dự án (không hỏi nơi lưu, không tạo `.pbix`), cấu trúc theo kiểu Desktop.
3. **Given** dự án đang mở, **When** một tệp trong dự án bị sửa từ bên ngoài, **Then** trong vòng 10 giây BI Pro hiện banner báo thay đổi ngoài với nút "Áp dụng thay đổi bên ngoài" và nút đóng; BI Pro tự lưu không gây banner.
4. **Given** banner đang hiện, **When** người dùng bấm Áp dụng, **Then** báo cáo được tải lại từ thư mục và thể hiện thay đổi bên ngoài.
5. **Given** BI Pro đã lưu dự án, **When** mở thư mục bằng Desktop 2.160, **Then** Desktop mở không lỗi, đúng báo cáo, mô hình và custom visual.

---

### User Story 3 - Mở mẫu `.pbit` có tham số (Priority: P3)

Người dùng nhận một mẫu `.pbit` có tham số Power Query do Desktop tạo. Khi mở trong BI Pro, họ được hỏi tham số như trong Desktop, chọn hoặc nhập giá trị, bấm Load và có báo cáo với dữ liệu đã nạp theo giá trị đó.

**Why this priority**: Hộp hỏi đã có, chỉ đọc sai và chưa nạp dữ liệu; phạm vi nhỏ hơn hai câu chuyện trên.

**Independent Test**: Mở `vm/dot4-desktop.pbit`, chọn `pMinAmount = 200`, nhập `pRegion = North`, Load; so số dòng và giá trị các bảng với Desktop khi nạp cùng giá trị.

**Acceptance Scenarios**:

1. **Given** mẫu `.pbit` có tham số do Desktop tạo, **When** mở trong BI Pro, **Then** hộp hỏi có tiêu đề là tên mẫu, một dòng cho mỗi tham số theo thứ tự trong mẫu, nhãn kèm biểu tượng mô tả.
2. **Given** tham số có danh sách giá trị, **When** hộp hiện, **Then** tham số đó là danh sách chọn, điền sẵn giá trị mặc định; tham số không có mặc định thì ô trống (không hiện chữ "null").
3. **Given** tham số bắt buộc còn trống, **When** người dùng bấm Load, **Then** BI Pro không nạp và chỉ ra tham số còn thiếu.
4. **Given** giá trị hợp lệ, **When** bấm Load, **Then** BI Pro chạy các truy vấn của mẫu với giá trị đó và mở báo cáo có dữ liệu; số liệu khớp Desktop khi nạp cùng giá trị.
5. **Given** hộp hỏi đang hiện, **When** bấm Cancel, **Then** không mở tài liệu nào.

---

### User Story 4 - Cổng thử thật cho bản 0.5.1 (Priority: P4)

Trước khi coi đợt này là xong, các tệp do BI Pro ghi (`.pbix` có custom visual, dự án `.pbip`, báo cáo nạp từ `.pbit`, `.pptx`) được mở bằng ứng dụng thật và đạt.

**Why this priority**: Phase P bị đánh dấu xong mà không có cổng thử thật; đợt này không lặp lại điều đó.

**Independent Test**: Chạy bộ sinh tệp cổng, mở từng tệp theo `CHECKLIST.md` trong Desktop 2.160 (VM) và PowerPoint, ghi kết quả.

**Acceptance Scenarios**:

1. **Given** bộ tệp cổng, **When** mở trong Desktop 2.160, **Then** mỗi tệp mở không lỗi và hiển thị đúng như mục kiểm.
2. **Given** tệp `.pptx` xuất từ báo cáo nhiều trang, **When** mở trong PowerPoint, **Then** không có hộp sửa tệp, đủ slide, có ghi chú.

### Edge Cases

- Tệp `.pbiviz` hỏng, thiếu `guid` hoặc không phải ZIP: báo lỗi rõ, không thêm gì vào báo cáo.
- Nhập lại visual cùng `guid` (cùng hoặc khác phiên bản): thay gói cũ, các visual đang dùng cập nhật theo gói mới. `[SUY ĐOÁN]` theo Desktop, cần kiểm ở cổng.
- Mã visual lỗi khi chạy hoặc vượt thời gian: khung visual hiện thông báo lỗi, phần còn lại của trang vẫn chạy.
- Visual cần truy cập mạng: bị chặn; visual tự xử lý lỗi của nó.
- `.pbix` có visual từ AppSource (chỉ có tên trong danh sách công khai, không nhúng gói): hiện khung giữ chỗ báo cần gói, giữ nguyên khi lưu.
- Xoá visual tuỳ biến cuối cùng dùng một gói: theo Desktop, `[SUY ĐOÁN]` gói vẫn nằm trong báo cáo cho tới khi gỡ khỏi pane; cần kiểm ở cổng.
- Dự án `.pbip` có thay đổi ngoài khi người dùng cũng đang có thay đổi chưa lưu: Áp dụng phải hỏi trước khi bỏ thay đổi chưa lưu.
- Dự án `.pbip` thiếu thư mục mô hình hoặc trỏ sai: báo lỗi, không mở nửa chừng.
- Mẫu `.pbit` có tham số kiểu ngày/giờ/số/logic: ô nhập theo kiểu; giá trị sai kiểu bị chặn trước khi nạp.
- Mẫu `.pbit` có nguồn dữ liệu không truy cập được từ máy Mac: báo lỗi nguồn theo từng bảng như khi làm mới bình thường.

## Requirements *(mandatory)*

### Functional Requirements

**Custom visual**

- **FR-001**: Ribbon Home MUST có nút "More visuals" mở menu với mục "From my files" (nhập từ tệp). Không có mục AppSource: constitution (Ràng buộc sản phẩm) gỡ mục đám mây khỏi Ribbon thay vì để vô hiệu.
- **FR-002**: Trước khi chọn tệp, BI Pro MUST hiện hộp cảnh báo tin cậy tương đương Desktop, có ô "Không hiện lại hộp này" (nhớ giữa các lần chạy).
- **FR-003**: Nhập thành công MUST hiện thông báo thành công; visual đã nhập MUST xuất hiện ở hàng riêng dưới thư viện visual trong pane Visualizations, tooltip là tên hiển thị.
- **FR-004**: Bấm biểu tượng MUST thêm visual vào trang; pane Build MUST hiện một ô cho mỗi vai trò dữ liệu, cho kéo/tích trường như visual có sẵn.
- **FR-005**: Visual MUST được vẽ bằng mã của chính gói, trong môi trường cô lập không truy cập mạng và không truy cập tệp; MUST nhận dữ liệu theo cấu trúc chuẩn Power BI cho các kiểu ánh xạ phân loại (categorical), giá trị đơn (single) và bảng (table); MUST được cập nhật khi dữ liệu, kích thước hoặc bộ lọc đổi.
- **FR-006**: Chọn điểm dữ liệu trong visual MUST lọc chéo các visual khác như visual có sẵn khi visual dùng dịch vụ chọn của host.
- **FR-007**: Lưu `.pbix` MUST nhúng gói như Desktop: thư mục `Report/CustomVisuals/<guid>/` với `package.json` và `resources/<guid>.pbiviz.json` (giữ nguyên byte tệp `.pbiviz.json`), gói tài nguyên `CustomVisual` có mục `CustomVisualMetadata` trong `report.json`, visual có kiểu `<guid>`, truy vấn đặt theo tên vai trò dữ liệu.
- **FR-008**: Mở `.pbix`/`.pbip` có custom visual nhúng (do BI Pro hoặc Desktop lưu) MUST nhận ra và vẽ được visual mà không cần nhập lại; lần đầu chạy một gói trên máy MUST hỏi xác nhận tin cậy.
- **FR-009**: Visual chỉ có tên trong danh sách AppSource (không nhúng gói) MUST hiện khung giữ chỗ và được giữ nguyên khi lưu.

**Dự án `.pbip`**

- **FR-010**: Mở `.pbip` MUST nạp cả báo cáo và mô hình (bảng, cột, measure, quan hệ, tham số, truy vấn) và gắn tài liệu với thư mục dự án; tiêu đề cửa sổ MUST cho biết đây là dự án.
- **FR-011**: Khi tài liệu gắn dự án, Lưu (⌘S) MUST ghi về thư mục dự án; "Lưu thành" MUST cho chọn giữa `.pbix`, `.pbit`, `.pbip`.
- **FR-012**: Ghi dự án MUST theo cấu trúc Desktop: `.gitignore` gốc, `.platform` cho báo cáo và mô hình (giữ `logicalId` sẵn có, tạo mới nếu chưa có), `definition.pbism` phiên bản 4.2, không ghi `$schema` vào `.pbip`/`definition.pbir`/`definition.pbism`, TMDL tách tệp, custom visual trong thư mục báo cáo; tệp do Desktop tạo mà BI Pro không quản lý (`.pbi/*`, `diagramLayout.json`, tài nguyên tĩnh) MUST được giữ nguyên.
- **FR-013**: Khi tệp trong dự án bị sửa từ bên ngoài, BI Pro MUST hiện banner (song ngữ) trong vòng 10 giây với nút "Áp dụng thay đổi bên ngoài" và nút đóng; lần lưu của chính BI Pro MUST không gây banner.
- **FR-014**: Áp dụng MUST tải lại báo cáo và mô hình từ thư mục; nếu có thay đổi chưa lưu, MUST hỏi trước khi bỏ chúng.

**Mẫu `.pbit`**

- **FR-015**: Đọc tham số của mẫu MUST lấy giá trị mặc định từ `DefaultValue` (không lấy giá trị hiện tại `null`), cùng danh sách giá trị, kiểu, bắt buộc, mô tả, theo thứ tự trong mẫu.
- **FR-016**: Hộp hỏi MUST có tiêu đề là tên mẫu, một dòng mỗi tham số (nhãn + biểu tượng mô tả), danh sách chọn cho tham số có danh sách, ô nhập theo kiểu cho tham số khác, nút Load và Cancel.
- **FR-017**: Load MUST chặn khi tham số bắt buộc trống hoặc sai kiểu; khi hợp lệ MUST chạy các truy vấn của mẫu với giá trị đã nhập và mở tài liệu mới có dữ liệu.
- **FR-018**: Tài liệu mở từ mẫu MUST là tài liệu mới chưa đặt tên (lưu lần đầu thì hỏi nơi lưu), như Desktop.

**Cổng và tài liệu**

- **FR-019**: MUST có bộ sinh tệp cổng ghi vào `build/p-out/gate/` và `CHECKLIST.md` cho Desktop 2.160 và PowerPoint; kết quả cổng ghi vào `docs/phase-p-evidence/`.
- **FR-020**: Mọi nút/hộp mới MUST song ngữ Việt/Anh, có mã `bipro.*` cho UI test, được ghi vào sổ phủ UI.

### Key Entities

- **Gói custom visual**: định danh (`guid`), tên, tên hiển thị, phiên bản, tác giả, vai trò dữ liệu, ánh xạ dữ liệu, mã chạy, kiểu dáng, biểu tượng; nằm trong báo cáo, không phụ thuộc máy.
- **Trạng thái tin cậy**: các gói người dùng đã đồng ý chạy trên máy này; không lưu vào tệp báo cáo.
- **Dự án `.pbip`**: thư mục gồm tệp `.pbip`, thư mục báo cáo, thư mục mô hình, tệp phụ của Desktop; tài liệu đang mở có thể gắn với một dự án.
- **Tham số mẫu**: tên, mô tả, kiểu, bắt buộc, giá trị mặc định, danh sách giá trị.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Từ lúc chọn "From my files" tới khi visual mẫu vẽ dữ liệu trên trang, người dùng làm được trong dưới 1 phút, không cần thao tác ngoài BI Pro.
- **SC-002**: 100% tệp trong bộ cổng mở được trong Power BI Desktop 2.160 không có thông báo lỗi; custom visual hiện đúng trường; báo cáo và mô hình của dự án khớp với BI Pro.
- **SC-003** *(golden)*: Ba tệp do Desktop lưu (`cv_file.pbix`, `pbip-desktop/`, `dot4-desktop.pbit`) mở được trong BI Pro; custom visual vẽ được; mô hình dự án đủ 100% bảng/cột/measure/quan hệ so với TMDL gốc.
- **SC-004** *(golden)*: Lưu `.pbix` có custom visual: tệp `resources/<guid>.pbiviz.json` trùng từng byte với gói nhập; mục tài nguyên và kiểu visual trùng cấu trúc của `cv_file.pbix`.
- **SC-005** *(golden)*: Mở `dot4-desktop.pbit` với `pMinAmount = 200`, `pRegion = North`: số dòng và từng giá trị của 3 bảng khớp kết quả Desktop nạp cùng giá trị.
- **SC-006**: Banner thay đổi ngoài hiện trong ≤ 10 giây sau khi tệp dự án bị sửa từ bên ngoài, 0 lần báo nhầm sau khi BI Pro tự lưu (kiểm 10 lần lưu liên tiếp).
- **SC-007**: Hộp hỏi tham số không bao giờ hiện chữ "null" cho tham số không có mặc định (kiểm trên mẫu Desktop).
- **SC-008**: `.pptx` xuất từ báo cáo nhiều trang mở trong PowerPoint không có hộp sửa tệp.
- **SC-009**: Không giảm chất lượng: toàn bộ test thường qua, golden nặng khớp, 0 cảnh báo biên dịch, sổ phủ UI 0 mục chờ.

## Assumptions

- Chỉ hỗ trợ nhập từ tệp; AppSource cần đăng nhập và mạng nên ngoài phạm vi (giữ khung chỗ cho visual AppSource).
- Kiểu ánh xạ dữ liệu ma trận (matrix) của custom visual và hộp thoại modal của visual ngoài phạm vi đợt này; visual chỉ dùng các kiểu đó sẽ hiện thông báo chưa hỗ trợ.
- Trạng thái tin cậy lưu theo máy (như cài đặt ứng dụng), không theo tệp; "Không hiện lại hộp cảnh báo" là cài đặt ứng dụng.
- ~~Không tạo `cache.abf` cho dự án `.pbip`~~ → thay sau cổng T059: lưu dự án ghi `cache.abf` từ mô hình đang có (research R10; Desktop 2.160 đọc được).
- Nút mũi tên phụ của Load (Desktop) được làm như "Sửa" mở Power Query Editor với giá trị tham số đã nhập `[SUY ĐOÁN]`; nếu cổng cho thấy khác thì theo Desktop.
- Phiên bản sau đợt này là `0.5.1 Beta`, vẫn không đóng gói `.dmg`.
- Người dùng cho phép agent điều khiển VM cho quan sát và cổng thử của đợt này (2026-12-07); ảnh cắt che tài khoản, dọn thư mục VM sau mỗi buổi.
- Công cụ `powerbi-visuals-tools` chỉ được dùng ngoài dự án để tạo gói mẫu (đã dùng một lần, xem QUAN-SAT §4); BI Pro không phụ thuộc nó.
