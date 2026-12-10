# Feature Specification: Dự án .pbip — giữ trọn TMDL của Desktop khi sửa mô hình, theo dõi mô hình dùng chung

**Feature Branch**: `023-pbip-giu-tmdl-desktop`

**Created**: 2026-12-08

**Status**: Draft

**Input**: User description: "Sửa hai giới hạn còn lại của dự án .pbip sau BI Pro 0.5.1 (specs/022). (1) Giữ trọn TMDL của Desktop khi BI Pro sửa mô hình … chỉ phần BI Pro thật sự đổi được thay trong chữ TMDL gốc của dự án, mọi phần khác giữ nguyên từng byte như Desktop đã ghi; Desktop 2.160 mở lại không lỗi và không mất dữ liệu cache. (2) Theo dõi mô hình dùng chung ngoài thư mục dự án … banner trong 10 giây, 0 báo nhầm sau khi BI Pro tự lưu, ⌘S hỏi trước khi ghi đè. Golden: dự án docs/phase-p-evidence/vm/pbip-desktop (Desktop 2.160); quan sát Desktop với mô hình dùng chung trên VM nếu cần."

## Bối cảnh

BI Pro 0.5.1 (`specs/022`, PR #1) mở, sửa và lưu dự án `.pbip`. Khi lưu, tệp TMDL nào BI Pro không đổi thì giữ nguyên chữ của dự án. Nhưng tệp nào BI Pro đổi (ví dụ thêm một measure vào `tables/Financials.tmdl`) thì cả tệp bị thay bằng bản TMDL BI Pro tự dựng từ mô hình, nên mất những phần BI Pro không mang. Sau một lần sửa nhỏ, `git diff` của người dùng thấy cả tệp đổi, và Desktop mất cấu hình (ví dụ phân cấp ngày tự động trên cột Date).

Đợt 022 cũng cho đọc và lưu tại chỗ mô hình nằm ngoài thư mục dự án (`definition.pbir` trỏ `byPath` ra ngoài), nhưng việc theo dõi thay đổi ngoài chỉ nhìn thư mục dự án. Sửa mô hình dùng chung bằng công cụ khác thì BI Pro không biết, và ⌘S ghi đè lên thay đổi đó.

## Clarifications

### Session 2026-12-08

- Q: Agent có được điều khiển VM Windows 11 để quan sát hai điểm `[SUY ĐOÁN]` và chạy cổng SC-003 trên Desktop 2.160 không? → A: Được, cả quan sát (trước khi code) và cổng.
- Q: Desktop ghi đè lặng lẽ khi Ctrl+S lúc banner thay đổi ngoài đang hiện (QUAN-SAT §5); BI Pro giữ hộp hỏi hay làm theo Desktop? → A: Giữ hộp hỏi (FR-009), ghi rõ là cố ý khác Desktop để chống mất việc trên mô hình dùng chung; chọn Ghi đè thì tệp lưu ra như Desktop.

## Quan sát Power BI *(bắt buộc theo constitution)*

Nguồn: dự án do Desktop `2.160.1151.0` lưu, `docs/phase-p-evidence/vm/pbip-desktop/` (QUAN-SAT §2, §3b). So với TMDL BI Pro dựng từ cùng mô hình (đo 2026-12-08):

- **Định dạng tệp:** Desktop ghi TMDL bằng xuống dòng CRLF, thụt lề bằng tab; mỗi khối (measure, column, partition, variation) cách nhau một dòng trống. BI Pro dựng bằng LF.
- **`model.tmdl` của Desktop** có những phần BI Pro không mang: thuộc tính `sourceQueryCulture`, `valueFilterBehavior`, khối `dataAccessOptions` (`legacyRedirects`, `returnErrorValuesAsNull`), annotation `__PBI_TimeIntelligenceEnabled`, `PBI_QueryOrder`, `PBI_ProTooling = ["DevMode"]`, các dòng `ref table` (kể cả bảng ngày tự động `DateTableTemplate_…`, `LocalDateTable_…`), `ref cultureInfo`.
- **`database.tmdl`** (`compatibilityLevel: 1606`): BI Pro không dựng tệp này.
- **Bảng:** mọi bảng, cột, measure có `lineageTag` (GUID). Cột Date có khối `variation Variation` (`isDefault`, `relationship: <guid>`, `defaultHierarchy: LocalDateTable_….'Date Hierarchy'`) mà bản BI Pro dựng thiếu. Ngoài `variation` và dòng trống cuối tệp, `tables/Financials.tmdl` của BI Pro trùng bản Desktop.
- **Mô hình áp TMDL lên cache:** Desktop bỏ dữ liệu bảng nào trong `cache.abf` mà truy vấn hoặc tên lệch TMDL (QUAN-SAT §3b). Vì vậy TMDL lưu ra phải khớp mô hình trong cache.
- **Thay đổi ngoài:** khi tệp dự án bị sửa từ bên ngoài, trong khoảng 10 giây Desktop hiện banner "This project's files were changed externally…" với nút "Apply external changes" (QUAN-SAT §2.3).
- **Quan sát trên VM (T001, 2026-12-08; QUAN-SAT §5):**
  - Desktop mở được dự án có `byPath` trỏ ra ngoài thư mục gốc, ghi mô hình về đúng thư mục ngoài, giữ `byPath`.
  - Sửa mô hình ngoài từ bên ngoài: Desktop hiện cùng banner như với tệp trong dự án.
  - Desktop lưu TMDL tối thiểu: đổi `formatString` một measure thì chỉ một dòng đổi, mọi tệp khác trùng từng byte.
  - Measure mới nằm ngay sau measure cuối, trước cột đầu tiên, cách một dòng trống. Desktop không tự cấp `lineageTag` cho đối tượng thiếu nó và mở lại tệp đó không lỗi; measure tạo bằng giao diện Desktop luôn có `lineageTag`.
  - Ctrl+S khi banner thay đổi ngoài đang hiện: Desktop ghi đè lặng lẽ, không hỏi.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Sửa mô hình mà không làm hỏng TMDL của Desktop (Priority: P1)

Người dùng mở trong BI Pro một dự án `.pbip` do Desktop lưu, thêm hoặc sửa một measure (hoặc đổi định dạng một cột, thêm một quan hệ), rồi ⌘S. Trong Git chỉ thấy đúng những dòng thuộc thay đổi đó. Mở lại bằng Desktop 2.160 thì mọi thứ còn nguyên: bảng ngày tự động, phân cấp ngày trên cột Date, annotation, dữ liệu cache.

**Why this priority**: lý do chính để dùng `.pbip` là quản lý bằng Git và làm chung với Desktop. Một lần lưu mà đổi cả tệp và mất cấu hình Desktop thì người dùng không dám dùng BI Pro để sửa dự án.

**Independent Test**: chép `pbip-desktop`, mở trong BI Pro, thêm measure `Test = 1` vào Financials, lưu. So từng tệp với bản gốc: chỉ `tables/Financials.tmdl` đổi, và phần đổi chỉ là khối measure mới; mọi tệp khác trùng từng byte.

**Acceptance Scenarios**:

1. **Given** dự án `pbip-desktop` mở trong BI Pro, **When** thêm measure vào Financials rồi lưu, **Then** `tables/Financials.tmdl` giữ nguyên mọi dòng cũ (gồm `lineageTag`, `variation`, CRLF), chỉ có thêm khối measure mới; `model.tmdl`, `database.tmdl`, `relationships.tmdl`, `cultures/*`, bảng ngày tự động trùng từng byte.
2. **Given** cùng dự án, **When** sửa biểu thức hoặc `formatString` của measure `Total Sales` rồi lưu, **Then** chỉ dòng tương ứng của measure đó đổi; `lineageTag` của nó và các measure khác giữ nguyên.
3. **Given** cùng dự án, **When** xoá measure `Profit Margin %` rồi lưu, **Then** chỉ khối của measure đó (và dòng trống ngăn cách) biến mất.
4. **Given** dự án đã sửa trong BI Pro như trên, **When** mở lại bằng Desktop 2.160, **Then** không có thông báo lỗi, không có dải "cần làm mới", Financials vẫn có dữ liệu, cột Date vẫn có phân cấp ngày tự động, measure mới tính đúng.
5. **Given** cùng dự án, **When** lưu mà không sửa gì, **Then** không tệp TMDL nào đổi.

---

### User Story 2 - Biết khi mô hình dùng chung bị sửa bên ngoài (Priority: P2)

Người dùng có một mô hình dùng chung cho nhiều báo cáo, nằm ngoài thư mục dự án (`definition.pbir` trỏ `byPath` ra ngoài). Khi mô hình đó bị sửa bằng công cụ khác (một báo cáo khác, trình soạn thảo, `git pull`), BI Pro hiện banner "thay đổi bên ngoài" như khi tệp trong dự án đổi, và ⌘S hỏi trước khi ghi đè.

**Why this priority**: mô hình dùng chung ít gặp hơn dự án thường, nhưng ghi đè lặng lẽ làm mất việc của người khác.

**Independent Test**: dựng dự án có mô hình ngoài thư mục gốc, mở trong BI Pro, sửa một tệp TMDL của mô hình bằng tiến trình khác: banner hiện trong 10 giây; ⌘S hỏi Ghi đè / Áp dụng / Huỷ.

**Acceptance Scenarios**:

1. **Given** dự án mở trong BI Pro có mô hình ngoài thư mục gốc, **When** một tệp `.tmdl` của mô hình đó bị sửa từ bên ngoài, **Then** banner thay đổi ngoài hiện trong ≤ 10 giây.
2. **Given** banner đang hiện vì mô hình ngoài đổi, **When** bấm "Áp dụng thay đổi bên ngoài", **Then** mô hình được nạp lại với thay đổi mới.
3. **Given** mô hình ngoài đã đổi, **When** ⌘S, **Then** BI Pro hỏi Ghi đè / Áp dụng thay đổi bên ngoài / Huỷ, không ghi đè lặng lẽ.
4. **Given** dự án có mô hình ngoài, **When** BI Pro tự lưu 10 lần liên tiếp, **Then** banner không hiện lần nào.
5. **Given** dự án có mô hình ngoài, **When** một tệp khác trong thư mục chứa mô hình (không thuộc mô hình) bị sửa, **Then** banner không hiện.

---

### Edge Cases

- Đối tượng mới do BI Pro thêm (measure, quan hệ, cột tính toán): chèn vào đúng chỗ Desktop đặt loại đối tượng đó trong tệp (measure trước cột trong bảng, quan hệ trong `relationships.tmdl`), dùng CRLF/LF theo tệp đang có, có `lineageTag` mới.
- Tệp TMDL dùng LF (do công cụ khác hay BI Pro bản cũ ghi): giữ LF.
- Tệp có phần BI Pro chưa áp dụng được lúc mở (đợt 022 đã giữ nguyên tệp đó khi lưu): vẫn giữ nguyên. Nếu người dùng sửa đúng tệp đó trong BI Pro thì thay đổi được chèn vào chữ của dự án thay vì bị bỏ.
- Đối tượng bị đổi tên trong BI Pro (measure, bảng): khối được sửa tại chỗ, giữ `lineageTag`. Bảng đổi tên thì tệp `tables/<tên>.tmdl` đổi tên theo, như Desktop đặt tên tệp theo bảng.
- Sửa một phần mà BI Pro không tìm được chỗ tương ứng trong chữ gốc (ví dụ tệp viết tay khác cấu trúc Desktop): quay về ghi cả tệp bằng bản BI Pro dựng như 0.5.1, và báo người dùng tệp nào bị ghi lại.
- Mô hình ngoài thư mục bị xoá hoặc đổi chỗ khi đang mở: banner thay đổi ngoài hiện; áp dụng thì báo lỗi rõ đường dẫn thiếu như khi mở.
- Thư mục chứa mô hình ngoài có nhiều mô hình khác: chỉ theo dõi đúng thư mục mô hình được trỏ tới.

## Requirements *(mandatory)*

### Functional Requirements

**Giữ TMDL (US1)**

- **FR-001**: Lưu dự án MUST giữ nguyên từng byte mọi tệp TMDL mà BI Pro không thay đổi nội dung mô hình.
- **FR-002**: Với tệp TMDL có thay đổi, BI Pro MUST sửa trong chữ gốc của dự án: chỉ các dòng thuộc đối tượng hoặc thuộc tính bị đổi được thay, thêm hoặc xoá; mọi dòng khác (thuộc tính BI Pro không mang như `lineageTag`, `variation`, annotation, `ref`, chú thích, thứ tự, dòng trống) giữ nguyên.
- **FR-003**: Phạm vi FR-002 MUST phủ mọi loại sửa mô hình BI Pro hỗ trợ ghi vào `.pbip`: thêm/sửa/xoá measure; sửa thuộc tính cột (định dạng, tóm tắt, ẩn, mô tả, thư mục hiển thị, sắp xếp theo cột, phân loại dữ liệu); thêm/sửa/xoá quan hệ; thêm/sửa/xoá cột tính toán, bảng tính toán, phân cấp, bảng; đổi tên đối tượng; truy vấn và tham số; vai trò; nhóm tính toán; annotation mô hình.
- **FR-004**: Khối mới MUST theo cách Desktop viết: thụt lề tab, xuống dòng theo tệp đang có (CRLF khi tệp dùng CRLF), một dòng trống giữa các khối, đặt cùng chỗ Desktop đặt loại đối tượng đó, có `lineageTag` là GUID mới.
- **FR-005**: Khi không định vị được chỗ sửa trong chữ gốc, BI Pro MUST ghi cả tệp bằng bản tự dựng (như 0.5.1) và báo người dùng tên các tệp bị ghi lại sau khi lưu.
- **FR-006**: TMDL lưu ra MUST khớp mô hình trong `cache.abf` lưu cùng lần (Desktop không bỏ dữ liệu bảng nào khi mở lại).

**Theo dõi mô hình dùng chung (US2)**

- **FR-007**: Khi mô hình nằm ngoài thư mục dự án, BI Pro MUST theo dõi thay đổi ngoài trên thư mục mô hình đó như trên thư mục dự án: banner trong ≤ 10 giây, "Áp dụng thay đổi bên ngoài" nạp lại cả mô hình.
- **FR-008**: Lần lưu của chính BI Pro (gồm ghi vào mô hình ngoài) MUST không gây banner.
- **FR-009**: ⌘S khi mô hình ngoài đã đổi bên ngoài MUST hỏi Ghi đè / Áp dụng thay đổi bên ngoài / Huỷ, như với thư mục dự án (đợt 022). Cố ý khác Desktop (Desktop ghi đè lặng lẽ, QUAN-SAT §5), theo Clarifications 2026-12-08.
- **FR-010**: Với mô hình ngoài, chỉ tệp thuộc thư mục mô hình được trỏ tới mới tính là thay đổi, cùng phạm vi như mô hình nằm trong dự án (TMDL dưới `definition/`, `definition.pbism`; bỏ tệp và thư mục bắt đầu bằng `.` như `.pbi/`). Tệp khác ở thư mục chứa nó MUST không gây banner.

**Chung**

- **FR-011**: Thông báo mới (danh sách tệp bị ghi lại cả tệp) MUST song ngữ Việt/Anh, có mã `bipro.*` và có dòng trong sổ phủ UI.

### Key Entities

- **Tệp TMDL của dự án**: chữ gốc do Desktop (hay công cụ khác) ghi; nguồn sự thật cho mọi phần BI Pro không sửa.
- **Thay đổi mô hình trong phiên**: danh sách đối tượng/thuộc tính BI Pro đã thêm, sửa, xoá kể từ lần mở hoặc lưu gần nhất.
- **Mô hình dùng chung**: thư mục `<Tên>.SemanticModel` nằm ngoài thư mục dự án, được `definition.pbir` trỏ tới bằng `byPath`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** *(golden)*: Trên bản chép `pbip-desktop`, với mỗi thao tác ở US1 (thêm, sửa, xoá measure; đổi định dạng cột; thêm quan hệ): sau khi lưu, các tệp không liên quan trùng 100% từng byte bản Desktop, và trong tệp liên quan chỉ các dòng của đối tượng bị sửa thay đổi.
- **SC-002**: Lưu dự án Desktop không sửa gì: 0 tệp TMDL đổi.
- **SC-003** *(golden)*: Desktop 2.160 mở dự án đã sửa ở SC-001 không lỗi, không dải "cần làm mới", Financials có dữ liệu, cột Date còn phân cấp ngày tự động, measure mới cho cùng kết quả trong BI Pro và Desktop.
- **SC-004**: Mô hình dùng chung đổi từ bên ngoài: banner hiện ≤ 10 giây trong 10/10 lần thử; 0 lần báo nhầm sau 10 lần BI Pro tự lưu liên tiếp.
- **SC-005**: Không giảm chất lượng: toàn bộ test thường qua, golden nặng khớp, 0 cảnh báo biên dịch, sổ phủ UI 0 mục chờ.

## Assumptions

- Chỉ dự án `.pbip` được sửa theo kiểu giữ chữ gốc; `.pbix`/`.pbit` không đổi cách lưu.
- Thuộc tính BI Pro hiển thị nhưng chưa sửa được (ví dụ `lineageTag`) không bao giờ bị BI Pro đổi.
- Khối mới đặt ngay sau mục cùng loại đứng trước nó (measure mới sau measure cuối), như Desktop (QUAN-SAT §5).
- Agent điều khiển VM (báo trước khi chiếm chuột, chụp cắt ảnh, dọn thư mục VM sau mỗi buổi) để chạy cổng SC-003. Quan sát trước khi code đã xong (QUAN-SAT §5).
- Không thêm thư viện ngoài.
