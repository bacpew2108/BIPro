# Feature Specification: Dự án .pbip ghi truy vấn, tham số và chú thích mô hình vào TMDL

**Feature Branch**: `024-pbip-tmdl-truy-van`

**Created**: 2026-12-09

**Status**: Draft

**Input**: User description: "Sửa giới hạn cuối của dự án .pbip sau đợt 023 (specs/023, BI Pro 0.5.2): TMDLWriter chưa ghi truy vấn Power Query dùng chung, tham số (expression ... meta [IsParameterQuery=true ...]) và annotation mô hình (PBI_QueryOrder, __PBI_TimeIntelligenceEnabled, chú thích do người dùng đặt…) vào TMDL … khi lưu dự án, các truy vấn/tham số được ghi vào TMDL đúng như Desktop 2.160 ghi …, annotation mô hình ghi vào model.tmdl như Desktop; đi qua TMDLTextMerge của 023 …; mở dự án đọc lại được các phần này (vòng tròn mở → lưu không đổi byte). Desktop 2.160 mở lại không lỗi, thấy đúng truy vấn/tham số mới, không mất dữ liệu cache. Golden: dự án docs/phase-p-evidence/vm/pbip-desktop (chưa có expressions.tmdl) — cần quan sát trên VM một dự án Desktop có tham số và truy vấn dùng chung (được phép lái VM đợt này)."

## Bối cảnh

Sau đợt 023 (BI Pro 0.5.2, PR #2), lưu dự án `.pbip` giữ trọn chữ TMDL của Desktop và chỉ thay đúng phần BI Pro sửa. Còn một nhóm thay đổi chưa tới TMDL:

- **Truy vấn dùng chung và tham số.** Đây là các truy vấn Power Query không nạp thành bảng (tắt Enable load) và các tham số (Manage Parameters). Thêm, sửa, xoá, đổi tên hay đổi giá trị chúng trong BI Pro rồi ⌘S thì thay đổi chỉ vào `cache.abf`, vì bộ dựng TMDL không có loại khối này.
- **Chú thích (annotation) của mô hình.** Ví dụ `PBI_QueryOrder` (thứ tự truy vấn trong Power Query Editor), `__PBI_TimeIntelligenceEnabled` (Auto date/time). Đổi các giá trị này trong BI Pro cũng không tới `model.tmdl`.

Desktop mở dự án bằng cách đọc TMDL. Vì vậy người dùng sửa tham số trong BI Pro, mở lại bằng Desktop thì không thấy thay đổi. Hoặc tệp TMDL và `cache.abf` lệch nhau, và Desktop có thể bỏ dữ liệu cache của bảng dùng tham số đó (QUAN-SAT §3b).

Bộ đọc TMDL của BI Pro hiện cũng bỏ qua khối truy vấn và tham số. Mở một dự án không có `cache.abf` (BI Pro dựng lại mô hình từ TMDL) thì mất truy vấn dùng chung và tham số. Thay đổi bên ngoài vào các khối này cũng không được áp dụng.

## Quan sát Power BI *(bắt buộc theo constitution)*

**Đã có (golden `docs/phase-p-evidence/vm/pbip-desktop/`, Desktop `2.160.1151.0`):**

- `model.tmdl` ghi chú thích mô hình mỗi cái một khối `annotation <Tên> = <giá trị>`, cách nhau một dòng trống, đặt sau thuộc tính `model` và trước các dòng `ref table`. Giá trị JSON (ví dụ `PBI_QueryOrder = ["Financials"]`) ghi nguyên văn trên một dòng. Tệp dùng CRLF, thụt lề tab.
- Dự án golden không có truy vấn dùng chung hay tham số, nên không có tệp `expressions.tmdl`.
- `.pbit` (QUAN-SAT §3, đợt 022): mô hình giữ tham số dạng `<giá trị> meta [IsParameterQuery=true, Type="Number", IsParameterQueryRequired=true, …]`, có `description`, `lineageTag` và annotation `PBI_ResultType`.

**Quan sát trên VM (T001, 2026-12-09; QUAN-SAT §6, golden `docs/phase-p-evidence/vm/pbip-params-steps/`):** 11 thao tác Power Query làm nối tiếp trong Desktop, lưu và chép cả dự án sau mỗi thao tác.

- Desktop ghi truy vấn dùng chung và tham số vào `definition/expressions.tmdl`, mỗi cái một khối `expression <Tên> = <M>`. Mô tả là các dòng `///` ngay trên. M nhiều dòng ghi sau `=` xuống dòng, mỗi dòng thêm hai tab. Mục con: `lineageTag`, `queryGroup` (nếu có), rồi annotation `PBI_NavigationStepName = Navigation` và `PBI_ResultType` (`Number`, `Text`, `Table`), cách nhau một dòng trống.
- Khối mới nối cuối tệp. Thứ tự khối là thứ tự tạo, không theo `PBI_QueryOrder`. Xoá hết truy vấn dùng chung và tham số thì Desktop xoá tệp `expressions.tmdl`.
- Thư mục truy vấn là khối `queryGroup <Tên>` (kèm `annotation PBI_QueryGroupOrder`) trong `model.tmdl`, sau thuộc tính `model`, trước annotation mô hình. Thư mục rỗng vẫn được giữ.
- `PBI_QueryOrder` (JSON không khoảng trắng): thêm thì nối tên cuối, đổi tên thì sửa tại chỗ, xoá thì bỏ tên, Move Up/Down thì sắp lại. Chuyển thư mục không đổi nó.
- Đổi tên truy vấn: chỉ dòng đầu khối đổi, `lineageTag` giữ nguyên. Đổi giá trị tham số: chỉ phần giá trị đổi, `meta […]` (gồm `List`, `DefaultValue`) giữ nguyên.
- Đổi giá trị tham số không gây dải "cần làm mới"; bảng không dùng tham số vẫn có dữ liệu.

## Clarifications

### Session 2026-12-09

- Q: Agent có được lái VM Windows 11 để quan sát Desktop ghi truy vấn, tham số, chú thích mô hình và chạy cổng mở lại trên Desktop 2.160 không? → A: Được (người dùng đồng ý đề xuất đợt 024, 2026-12-09).

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Sửa tham số và truy vấn dùng chung, Desktop thấy đúng (Priority: P1)

Người dùng mở trong BI Pro một dự án `.pbip` do Desktop lưu, có tham số (ví dụ `Threshold`) và truy vấn dùng chung. Họ đổi giá trị tham số, thêm một tham số mới, sửa M của một truy vấn dùng chung, rồi ⌘S. Trong Git chỉ thấy đúng các dòng thuộc thay đổi đó. Mở lại bằng Desktop 2.160 thì thấy tham số và truy vấn mới trong Power Query Editor và Manage Parameters, dữ liệu cache còn nguyên.

**Why this priority**: tham số là cách phổ biến để đổi nguồn dữ liệu (máy chủ, thư mục, ngưỡng). Nếu đổi trong BI Pro mà Desktop không thấy thì `.pbip` không dùng chung được giữa hai ứng dụng.

**Independent Test**: dùng golden Desktop có tham số và truy vấn dùng chung (T001). Mở trong BI Pro, đổi giá trị tham số, lưu. So từng tệp với bản gốc: chỉ dòng giá trị của tham số đó trong tệp truy vấn đổi, mọi tệp khác trùng từng byte.

**Acceptance Scenarios**:

1. **Given** dự án Desktop có tham số `Threshold = 10`, **When** đổi giá trị thành 20 trong BI Pro rồi lưu, **Then** trong tệp truy vấn chỉ phần giá trị đổi; `meta […]`, `lineageTag`, annotation và các khối khác giữ nguyên từng byte.
2. **Given** cùng dự án, **When** thêm tham số mới hoặc truy vấn dùng chung mới rồi lưu, **Then** khối mới được ghi đúng chỗ và đúng cách Desktop ghi (theo quan sát T001), có `lineageTag` mới, và `PBI_QueryOrder` trong `model.tmdl` có thêm tên mới.
3. **Given** cùng dự án, **When** sửa M của một truy vấn dùng chung, đổi tên hoặc xoá nó rồi lưu, **Then** chỉ các dòng thuộc truy vấn đó (và tên trong `PBI_QueryOrder`) đổi.
4. **Given** dự án Desktop chưa có truy vấn dùng chung (golden `pbip-desktop`), **When** thêm tham số đầu tiên rồi lưu, **Then** tệp truy vấn được tạo như Desktop tạo, các tệp khác trùng từng byte trừ phần `PBI_QueryOrder`.
5. **Given** dự án đã sửa như trên, **When** mở lại bằng Desktop 2.160, **Then** không có thông báo lỗi; tham số và truy vấn mang đúng giá trị BI Pro đã lưu; bảng không dùng tham số vừa đổi vẫn có dữ liệu cache.

---

### User Story 2 - Đổi chú thích mô hình, Desktop thấy đúng (Priority: P2)

Người dùng bật hoặc tắt Auto date/time, sắp lại thứ tự truy vấn trong Power Query Editor, hoặc thay đổi khác mà BI Pro lưu bằng chú thích mô hình, rồi ⌘S. `model.tmdl` chỉ đổi đúng dòng chú thích đó. Desktop mở lại thấy đúng cài đặt.

**Why this priority**: ít gặp hơn tham số, nhưng hiện thay đổi bị mất lặng lẽ khi Desktop mở lại.

**Independent Test**: chép `pbip-desktop`, đặt một chú thích mô hình trong BI Pro, lưu. `model.tmdl` có đúng một khối chú thích mới (hoặc một dòng đổi), mọi dòng khác giữ nguyên.

**Acceptance Scenarios**:

1. **Given** dự án `pbip-desktop`, **When** BI Pro đổi giá trị một chú thích mô hình có sẵn rồi lưu, **Then** chỉ dòng chú thích đó trong `model.tmdl` đổi.
2. **Given** cùng dự án, **When** BI Pro thêm chú thích mô hình mới rồi lưu, **Then** khối mới đặt sau chú thích cuối, cách một dòng trống, CRLF như tệp.
3. **Given** cùng dự án, **When** lưu mà không sửa gì, **Then** `model.tmdl` trùng từng byte.

---

### User Story 3 - Mở dự án đọc đủ truy vấn, tham số, chú thích mô hình (Priority: P2)

Người dùng mở dự án `.pbip` không có `cache.abf` (ví dụ dự án lấy từ Git, Desktop không commit cache), hoặc có người sửa `expressions.tmdl` bên ngoài rồi người dùng bấm "Áp dụng thay đổi bên ngoài". BI Pro thấy đủ tham số và truy vấn dùng chung trong Power Query Editor, Manage Parameters và Thuộc tính, như trong TMDL.

**Why this priority**: không đọc được thì vòng tròn mở → lưu làm mất tham số của dự án lấy từ Git. Đây là điều kiện để US1 an toàn.

**Independent Test**: xoá `cache.abf` của golden có tham số, mở trong BI Pro: danh sách tham số và truy vấn dùng chung khớp TMDL. Lưu không sửa: 0 tệp TMDL đổi.

**Acceptance Scenarios**:

1. **Given** dự án có tham số và truy vấn dùng chung, không có `cache.abf`, **When** mở trong BI Pro, **Then** Manage Parameters liệt kê đủ tham số (tên, kiểu, giá trị, mô tả, bắt buộc); Power Query Editor có đủ truy vấn theo đúng thứ tự và thư mục.
2. **Given** dự án mở trong BI Pro, **When** tệp truy vấn bị sửa bên ngoài (đổi giá trị tham số) và người dùng bấm "Áp dụng thay đổi bên ngoài", **Then** giá trị mới có trong BI Pro, không còn cảnh báo "phần TMDL chưa áp dụng được" cho thay đổi đó.
3. **Given** dự án vừa mở, **When** lưu mà không sửa gì, **Then** 0 tệp TMDL đổi.

---

### Edge Cases

- Tham số kiểu văn bản, ngày, số thập phân, logic: giá trị ghi theo cú pháp M Desktop dùng (`"text"`, `#date(…)`, `0.5`, `true`), không làm hỏng `meta […]`.
- Tham số có danh sách giá trị (`List={…}`, `DefaultValue=…`): giữ nguyên phần danh sách khi chỉ đổi giá trị hiện tại.
- M nhiều dòng (truy vấn dùng chung có `let … in`): giữ nguyên thụt lề, dòng trống và chú thích trong M (như measure nhiều dòng ở đợt 022–023).
- Tên truy vấn có dấu cách, dấu nháy hay ký tự Việt: đặt trong nháy đơn theo quy tắc TMDL, khớp tên khi gộp (như đợt 023 với tên có `-`).
- Xoá truy vấn dùng chung cuối cùng: tệp truy vấn được xử lý như Desktop xử lý (xoá tệp hay để tệp rỗng, theo T001).
- Truy vấn bảng (có partition) đổi M: đã ghi vào `tables/<bảng>.tmdl` từ trước; đợt này không đổi cách đó.
- Chú thích mô hình BI Pro dùng nội bộ, ví dụ định nghĩa nhóm tính toán lưu trong chú thích: nếu Desktop không ghi chú thích đó vào TMDL thì BI Pro cũng không ghi (theo T001).
- Tệp truy vấn bị viết tay khác cấu trúc Desktop, không định vị được chỗ sửa: ghi cả tệp bằng bản BI Pro dựng và báo trong hộp danh sách tệp bị ghi lại (đợt 023).
- `.pbix` và `.pbit` không đổi cách lưu.

## Requirements *(mandatory)*

### Functional Requirements

**Ghi truy vấn và tham số (US1)**

- **FR-001**: Lưu dự án `.pbip` MUST ghi mọi truy vấn dùng chung và tham số của mô hình vào TMDL, ở đúng tệp, chỗ và cú pháp Desktop 2.160 dùng (quan sát T001). Phải có đủ: biểu thức M, `meta […]` của tham số, `lineageTag`, thư mục truy vấn, mô tả và các annotation Desktop ghi cho từng truy vấn.
- **FR-002**: Thêm, sửa M, đổi giá trị tham số, đổi tên, xoá, đổi mô tả hoặc thư mục của truy vấn dùng chung hay tham số trong BI Pro MUST đi qua cơ chế gộp của đợt 023. Chỉ các dòng thuộc truy vấn đó đổi; mọi dòng khác giữ nguyên từng byte.
- **FR-003**: Thứ tự truy vấn (`PBI_QueryOrder`) và thư mục truy vấn trong `model.tmdl` MUST được cập nhật khi thêm, đổi tên, xoá hoặc sắp lại truy vấn, theo cách Desktop cập nhật.
- **FR-004**: Truy vấn hoặc tham số mới MUST có `lineageTag` là GUID mới. Truy vấn có sẵn MUST giữ `lineageTag` cũ, kể cả khi đổi tên.

**Ghi chú thích mô hình (US2)**

- **FR-005**: Chú thích mô hình MUST được ghi vào `model.tmdl` như Desktop ghi: thêm, sửa giá trị, xoá đều qua cơ chế gộp. Chỉ những chú thích Desktop ghi ra TMDL mới được ghi (theo T001); chú thích chỉ BI Pro dùng thì không thêm vào tệp của Desktop.

**Đọc (US3)**

- **FR-006**: Mở dự án `.pbip` MUST đọc truy vấn dùng chung, tham số (gồm `meta`, mô tả), thư mục truy vấn, thứ tự truy vấn và chú thích mô hình từ TMDL, cả khi không có `cache.abf`.
- **FR-007**: Áp dụng thay đổi bên ngoài MUST nạp được thay đổi ở truy vấn dùng chung, tham số và chú thích mô hình. Các thay đổi này không còn bị báo là "phần TMDL chưa áp dụng được".
- **FR-008**: Mở rồi lưu không sửa gì MUST cho 0 tệp TMDL đổi trên mọi golden của đợt (vòng tròn không đổi byte).

**Khớp với cache và Desktop**

- **FR-009**: TMDL lưu ra MUST khớp mô hình trong `cache.abf` lưu cùng lần, cả truy vấn dùng chung và tham số, để Desktop không bỏ dữ liệu bảng nào khi mở lại.
- **FR-010**: Test hiện ghi nhận giới hạn ("sửa truy vấn/chú thích mô hình không tới TMDL") MUST được thay bằng test chứng minh các thay đổi đó tới TMDL.

### Key Entities

- **Truy vấn dùng chung**: truy vấn Power Query không nạp thành bảng. Có tên, biểu thức M, mô tả, thư mục, `lineageTag`, các annotation của Desktop.
- **Tham số**: truy vấn dùng chung có `meta [IsParameterQuery=true, …]`. Có kiểu, giá trị hiện tại, bắt buộc hay không, danh sách giá trị tuỳ chọn.
- **Chú thích mô hình**: cặp tên–giá trị gắn với mô hình (`annotation` trong `model.tmdl`), ví dụ thứ tự truy vấn, Auto date/time.
- **Thư mục truy vấn**: nhóm truy vấn trong Power Query Editor, có thứ tự riêng.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** *(golden)*: Trên bản chép golden Desktop có tham số và truy vấn dùng chung (T001), với mỗi thao tác ở US1 (đổi giá trị tham số, thêm tham số, sửa M truy vấn, đổi tên, xoá): sau khi lưu, các tệp không liên quan trùng 100% từng byte, và trong tệp liên quan chỉ các dòng của truy vấn bị sửa (cộng `PBI_QueryOrder` khi thứ tự đổi) thay đổi.
- **SC-002** *(golden)*: Với mỗi thao tác ở SC-001, kết quả TMDL của BI Pro trùng từng byte kết quả Desktop 2.160 làm cùng thao tác (đo trên VM), trừ GUID `lineageTag` của đối tượng mới.
- **SC-003**: Mở rồi lưu không sửa trên mọi golden của đợt (có và không có `cache.abf`): 0 tệp TMDL đổi.
- **SC-004** *(golden)*: Desktop 2.160 mở dự án đã sửa ở SC-001 không lỗi. Manage Parameters và Power Query Editor cho đúng giá trị BI Pro lưu. Bảng không phụ thuộc tham số đã đổi vẫn có dữ liệu cache.
- **SC-005**: Không giảm chất lượng: toàn bộ test thường qua, golden nặng khớp, 0 cảnh báo biên dịch, sổ phủ UI 0 mục chờ.

## Assumptions

- Thao tác sửa truy vấn, tham số và chú thích mô hình đã có sẵn trong BI Pro (Power Query Editor, Manage Parameters, Auto date/time). Đợt này chỉ làm phần ghi và đọc TMDL, không thêm giao diện mới.
- Agent lái VM (báo trước khi chiếm chuột, cắt ảnh có nội dung riêng, dọn VM sau mỗi buổi) để dựng golden Desktop có tham số và truy vấn dùng chung, đo kết quả Desktop cho từng thao tác (SC-002) và chạy cổng SC-004.
- Nguồn dữ liệu của golden mới là tệp Desktop có sẵn trên VM (như `Financials`), không cần mạng hay tài khoản.
- Cơ chế gộp ba chiều, hộp danh sách tệp bị ghi lại và theo dõi thay đổi ngoài của đợt 023 được dùng lại, không đổi hành vi.
- Không thêm thư viện ngoài.
