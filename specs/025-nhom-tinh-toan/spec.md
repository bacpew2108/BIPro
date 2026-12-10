# Feature Specification: Nhóm tính toán thật như Power BI Desktop

**Feature Branch**: `025-nhom-tinh-toan`

**Created**: 2026-12-10

**Status**: Draft

**Input**: User description: "Nhóm tính toán (calculation group) thật như Power BI Desktop 2.160. Hiện BI Pro tạo nhóm tính toán là bảng nạp thường kèm chú thích BIPro_CalculationGroups, nên bảng này vào PBI_QueryOrder và ra TMDL/.pbix như bảng thường. Desktop … ghi khối calculationGroup trong tệp bảng, calculationItem 'Calculation item' = SELECTEDMEASURE(), cột 'Calculation group column' (sourceColumn: Name, sortByColumn: Ordinal), cột Ordinal (int64, formatString: 0), partition 'Calculation group' = calculationGroup (mode: import); model.tmdl thêm discourageImplicitMeasures, PBI_ProTooling = ["DevMode","CalcGroup"], ref table 'Calculation group'; không vào PBI_QueryOrder. Cần: tạo/sửa/xoá nhóm tính toán và mục tính toán trong BI Pro lưu ra .pbix và .pbip đúng như Desktop, đọc được nhóm tính toán do Desktop tạo, engine DAX tính đúng SELECTEDMEASURE()/mục tính toán khi lọc theo cột nhóm, và chuyển được nhóm tính toán cũ dạng bảng + BIPro_CalculationGroups sang dạng thật. Golden: dự án pbip-calcgroup trên VM; cần quan sát thêm trên VM dạng .pbix. Desktop mở lại không lỗi, slicer/visual theo nhóm tính toán cho cùng số liệu."

## Bối cảnh

Từ Phase L (L4-03), BI Pro có trình soạn nhóm tính toán ở Model ▸ Home ▸ Calculation group. Engine DAX đã có `SELECTEDMEASURE()`, `SELECTEDMEASURENAME()`, `SELECTEDMEASUREFORMATSTRING()`, `ISSELECTEDMEASURE()`, thứ tự ưu tiên (precedence) và chuỗi định dạng động. Nhưng khi lưu, BI Pro không ghi nhóm tính toán như Desktop:

- Nhóm tính toán được lưu thành **bảng nạp thường**: hai cột dữ liệu (tên mục và `Ordinal`), cộng một chú thích riêng của BI Pro (`BIPro_CalculationGroups`) chứa định nghĩa các mục.
- Desktop mở tệp `.pbix` hay dự án `.pbip` do BI Pro lưu thì chỉ thấy một bảng có hai cột, không thấy nhóm tính toán. Visual dùng nhóm đó trong Desktop cho số liệu khác BI Pro.
- Trong `.pbip`, bảng này còn vào `PBI_QueryOrder` và ra TMDL như bảng thường. Desktop thì ghi khối `calculationGroup` và không đưa bảng vào `PBI_QueryOrder` (QUAN-SAT §6).

Đọc thì đã có một phần: BI Pro đọc được nhóm tính toán trong tệp `.pbix` do Desktop tạo. Bộ đọc TMDL thì chưa đọc khối `calculationGroup`. Vì vậy mở dự án `.pbip` không có `cache.abf` sẽ mất nhóm tính toán.

## Quan sát Power BI *(bắt buộc theo constitution)*

**Đã có (VM, 2026-12-09, Desktop `2.160.1151.0`, golden `docs/phase-p-evidence/vm/pbip-calcgroup/definition/`, QUAN-SAT §6).** Thao tác là Model view ▸ Calculation group trên dự án `03-query-add`. Desktop hỏi có tắt implicit measures không; chọn Yes, rồi lưu.

- **Tệp bảng `tables/Calculation group.tmdl`:**
  - `table 'Calculation group'` có `lineageTag`;
  - khối `calculationGroup` chứa `calculationItem 'Calculation item' = SELECTEDMEASURE()`, không có dòng `precedence` hay `ordinal`;
  - cột `'Calculation group column'`: `dataType: string`, `summarizeBy: none`, `sourceColumn: Name`, `sortByColumn: Ordinal`, annotation `SummarizationSetBy = Automatic`;
  - cột `Ordinal`: `dataType: int64`, `formatString: 0`, `summarizeBy: sum`, `sourceColumn: Ordinal`;
  - `partition 'Calculation group' = calculationGroup`, `mode: import`;
  - tệp dùng CRLF, thụt lề tab.
- **`model.tmdl`:**
  - thêm thuộc tính `discourageImplicitMeasures`, nằm sau `defaultPowerBIDataSourceVersion`;
  - thêm chú thích `PBI_ProTooling = ["DevMode","CalcGroup"]` sau `PBI_QueryOrder`;
  - thêm `ref table 'Calculation group'` cuối danh sách bảng.
- **Không vào `PBI_QueryOrder`.** Nhóm tính toán không phải truy vấn Power Query.

**Đã quan sát thêm trên VM (T001–T002, 2026-12-10; chi tiết ở QUAN-SAT §7, golden `vm/calcgroup-steps/`):**

- **`.pbix`:** có dòng `CalculationGroup`, `CalculationItem` (có lưu `Ordinal`), `FormatStringDefinition`; partition loại 7; bảng nhóm có dữ liệu (một dòng mỗi mục); `DiscourageImplicitMeasures = 1`; `PBI_ProTooling` thêm `"CalcGroup"`.
- **TMDL nhiều mục:** không bao giờ ghi `ordinal`, thứ tự khối là thứ tự mục; `precedence` khác 0 ghi ngay dưới `calculationGroup`; `formatStringDefinition` ghi dưới mục.
- **Sửa:** đổi tên nhóm đổi tên tệp, bảng, partition và `ref table`; tên cột đổi riêng; sắp lại, sửa, xoá mục chỉ đổi đúng khối mục.
- **Xoá nhóm cuối:** giữ cả `PBI_ProTooling` và `discourageImplicitMeasures`.
- **Câu hỏi implicit measures:** chỉ có Yes / Cancel. Cancel thì không tạo gì. Mô hình đã bật thì không hỏi.
- **Tên mặc định:** `Calculation group 2`, `Calculation item 2` khi trùng; cột luôn `Calculation group column`; precedence nhóm mới = lớn nhất + 1.
- **Số liệu golden:** `calcgroup-steps/dax-golden.tsv` (bước `07-group2`). Dùng cho SC-003.

## Clarifications

### Session 2026-12-10

- Q: Đợt 025 agent có được tự lái VM Windows 11 để quan sát Desktop và chạy cổng mở lại (SC-002) không? → A: Được, cả quan sát lẫn cổng SC-002 (người dùng đồng ý 2026-12-10).
- Q: Nhóm tính toán dạng cũ (`BIPro_CalculationGroups`) chuyển sang dạng thật lúc nào? → A: Tự chuyển ở lần lưu kế tiếp, không hỏi; ghi vào ghi chú phát hành.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Tạo và sửa nhóm tính toán, Desktop thấy đúng nhóm tính toán (Priority: P1)

Người dùng mở trong BI Pro một tệp `.pbix` hay dự án `.pbip`. Họ tạo nhóm tính toán có vài mục (ví dụ "Current" = `SELECTEDMEASURE()`, "PY" = `CALCULATE(SELECTEDMEASURE(), SAMEPERIODLASTYEAR(…))`), sửa biểu thức một mục, rồi lưu. Mở lại bằng Desktop 2.160:

- Model view thấy nhóm tính toán (không phải bảng thường) với đúng các mục, thứ tự và biểu thức;
- visual hay slicer theo cột nhóm cho cùng số liệu như BI Pro.

**Why this priority**: đây là lỗi chính. Hiện tính năng chỉ chạy trong BI Pro, còn tệp mang sang Desktop thì sai số liệu.

**Independent Test**:
- *Dự án `.pbip`:* trên bản chép `03-query-add`, tạo nhóm tính toán như thao tác ở golden `pbip-calcgroup`, lưu, so với golden.
- *Tệp `.pbix`:* lưu, mở bằng Desktop trên VM, xem Model view và một visual.

**Acceptance Scenarios**:

1. **Given** bản chép dự án `03-query-add`, **When** tạo nhóm tính toán mặc định (một mục `SELECTEDMEASURE()`) rồi lưu, **Then** các tệp TMDL trùng từng byte golden `pbip-calcgroup` (trừ GUID `lineageTag` mới), và bảng không có trong `PBI_QueryOrder`.
2. **Given** tệp `.pbix` có measure, **When** tạo nhóm tính toán nhiều mục rồi lưu, **Then** Desktop 2.160 mở không lỗi, thấy nhóm tính toán với đúng mục, thứ tự, biểu thức, precedence và chuỗi định dạng động.
3. **Given** nhóm tính toán đã có, **When** đổi tên nhóm, tên cột hay tên mục, sửa biểu thức, sắp lại, thêm hoặc xoá mục rồi lưu, **Then** kết quả trùng kết quả Desktop làm cùng thao tác (theo quan sát T001).
4. **Given** nhóm tính toán đã có, **When** xoá nhóm rồi lưu, **Then** bảng, mục và các dấu vết đi kèm được bỏ đúng như Desktop bỏ.
5. **Given** mô hình đang cho phép implicit measures, **When** tạo nhóm tính toán đầu tiên, **Then** BI Pro báo như Desktop rằng nhóm tính toán cần tắt implicit measures và chỉ tạo khi người dùng đồng ý.

---

### User Story 2 - Đọc và tính đúng nhóm tính toán do Desktop tạo (Priority: P1)

Người dùng mở trong BI Pro một `.pbix` hay `.pbip` có nhóm tính toán do Desktop tạo, cả dự án không có `cache.abf`. BI Pro:
- hiện nhóm và các mục trong cây mô hình và trình soạn;
- cho visual theo cột nhóm số liệu khớp Desktop.

Mở rồi lưu không sửa gì thì không tệp nào đổi.

**Why this priority**: không đọc được nhóm do Desktop tạo thì vòng qua lại giữa hai ứng dụng hỏng ở chiều ngược lại.

**Independent Test**: mở golden `pbip-calcgroup` (có và không có `cache.abf`) và golden `.pbix` của T001, chạy các truy vấn golden; lưu ngay rồi so byte.

**Acceptance Scenarios**:

1. **Given** dự án `pbip-calcgroup` không có `cache.abf`, **When** mở trong BI Pro, **Then** nhóm tính toán có đủ mục, biểu thức, precedence và hai cột của nó, không thành bảng thường hay bị bỏ.
2. **Given** golden `.pbix` có nhóm tính toán nhiều mục, **When** tính measure qua từng mục (truy vấn golden của T001), **Then** số liệu khớp Desktop theo quy tắc so khớp golden đã chốt.
3. **Given** các golden của đợt, **When** mở rồi lưu không sửa, **Then** 0 tệp TMDL đổi, và `.pbix` giữ nguyên định nghĩa nhóm tính toán.
4. **Given** dự án mở trong BI Pro, **When** khối `calculationGroup` bị sửa từ bên ngoài (Git, trình soạn khác) rồi áp dụng thay đổi bên ngoài, **Then** BI Pro nạp được thay đổi mục và biểu thức. Phần không áp được thì báo như đợt 023/024.

---

### User Story 3 - Chuyển nhóm tính toán cũ của BI Pro sang dạng thật (Priority: P2)

Người dùng có tệp lưu bằng BI Pro 0.5.3 trở về trước, chứa nhóm tính toán dạng cũ (bảng nạp thường kèm `BIPro_CalculationGroups`). Mở trong BI Pro mới:
- nhóm vẫn hiện và tính như trước;
- lưu lại thì nhóm được ghi theo dạng thật và chú thích riêng không còn.

Desktop mở tệp đó thấy nhóm tính toán.

**Why this priority**: tránh để tệp cũ mãi ở dạng Desktop không hiểu. Số tệp cũ có nhóm tính toán ít (tính năng mới từ Phase L), nên xếp sau US1 và US2.

**Independent Test**: tạo tệp bằng cách cũ (fixture có `BIPro_CalculationGroups`), mở, lưu. Kiểm tệp mới có nhóm tính toán thật, không còn chú thích cũ, số liệu như trước.

**Acceptance Scenarios**:

1. **Given** tệp `.pbix` có nhóm dạng cũ, **When** mở trong BI Pro, **Then** nhóm hiện với đủ mục và visual cho cùng số liệu như bản cũ.
2. **Given** cùng tệp, **When** lưu, **Then** tệp mới có nhóm tính toán thật như US1, không còn `BIPro_CalculationGroups`, và Desktop mở thấy nhóm tính toán.
3. **Given** dự án `.pbip` có nhóm dạng cũ, **When** lưu, **Then** TMDL của nhóm thành khối `calculationGroup` và bảng ra khỏi `PBI_QueryOrder`. Các tệp không liên quan giữ từng byte.

---

### Edge Cases

- **Chuyển dạng cũ khi lưu.** Lưu lần đầu sau khi chuyển dạng cũ là một thay đổi thật trên tệp, kể cả khi người dùng chưa sửa gì. Mở rồi lưu sau lần chuyển đó thì không đổi gì nữa.
- **Không có measure nào.** Nhóm tính toán vẫn tạo được: Desktop cho tạo cả trên mô hình trống (T001).
- **Chuỗi định dạng động.** Mục có chuỗi định dạng động thì giá trị hiển thị trong visual đổi theo chuỗi đó, như Desktop.
- **Nhiều nhóm tính toán.** Phải ghi và đọc đúng thứ tự áp dụng theo precedence. Hai nhóm không được cùng precedence: Desktop không nhận giá trị trùng và giữ giá trị cũ (T001); BI Pro báo lỗi và giữ giá trị cũ.
- **Trùng tên.**
  - Nhóm trùng tên bảng có sẵn, hay mục trùng tên trong cùng nhóm: báo lỗi, không lưu.
  - Mục trùng tên ở hai nhóm khác nhau: được phép.
- **Bật lại implicit measures.** Không cho khi còn nhóm tính toán. Desktop từ chối mở dự án có `discourageImplicitMeasures` bị bỏ khi còn nhóm (T001); BI Pro báo issue và không đổi mô hình.
- **Hoàn tác.** Tạo, sửa, xoá nhóm hoàn tác được bằng ⌘Z như hiện nay.
- **Tệp chỉ đọc hoặc mô hình khoá sửa.** Giữ hành vi chặn sửa hiện có.
- **Thay đổi ngoài vào cả bảng nhóm tính toán và nơi khác.** Áp theo cơ chế của đợt 023/024; phần không áp được thì liệt kê.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Lưu `.pbix` có nhóm tính toán MUST ghi nhóm theo đúng cách Desktop 2.160 ghi trong tệp (theo T001), gồm:
  - định nghĩa nhóm và các mục: tên, biểu thức, thứ tự, chuỗi định dạng động;
  - precedence;
  - hai cột của nhóm;
  - loại partition;
  - các thuộc tính và chú thích mô hình Desktop thêm.

  Desktop mở tệp đó MUST thấy nhóm tính toán, không thấy bảng thường.
- **FR-002**: Lưu `.pbip` có nhóm tính toán MUST ghi TMDL như Desktop ghi:
  - khối `calculationGroup` và các `calculationItem` trong tệp bảng;
  - hai cột `Name`/`Ordinal` với các thuộc tính đã quan sát;
  - `partition … = calculationGroup`;
  - `discourageImplicitMeasures` và `PBI_ProTooling` trong `model.tmdl`.

  Bảng nhóm tính toán MUST NOT có trong `PBI_QueryOrder`. Ghi đi qua cơ chế gộp của đợt 023, nên phần không đổi giữ từng byte.
- **FR-003**: Tạo, sửa (tên nhóm, tên cột, tên mục, biểu thức, chuỗi định dạng động, precedence, thứ tự mục), thêm hoặc xoá mục, và xoá nhóm trong BI Pro MUST cho kết quả lưu trùng kết quả Desktop làm cùng thao tác (theo T001), trừ GUID mới.
- **FR-004**: Tạo nhóm tính toán khi mô hình còn cho phép implicit measures MUST hỏi người dùng như Desktop. Hộp hỏi có hai nút Yes / Cancel như Desktop. Yes thì tắt implicit measures và tạo nhóm; Cancel thì không tạo gì.
- **FR-005**: Mở `.pbix` hay `.pbip` (kể cả không có `cache.abf`) MUST đọc đủ nhóm tính toán do Desktop tạo: mục, biểu thức, thứ tự, chuỗi định dạng động, precedence, tên cột. Nhóm MUST hiện trong cây mô hình và trình soạn của BI Pro như nhóm tính toán.
- **FR-006**: Engine DAX MUST tính measure qua nhóm tính toán khớp Desktop trên các truy vấn golden của đợt: lọc theo cột nhóm, không lọc, nhiều nhóm theo precedence, chuỗi định dạng động.
- **FR-007**: Mở rồi lưu không sửa MUST cho 0 tệp TMDL đổi trên mọi golden `.pbip` của đợt. Với `.pbix`, định nghĩa nhóm tính toán MUST giữ nguyên.
- **FR-008**: Áp dụng thay đổi bên ngoài vào khối `calculationGroup` MUST nạp được thay đổi mục, biểu thức, precedence. Phần chưa áp được MUST được liệt kê, không bỏ im lặng.
- **FR-009**: Tệp có nhóm tính toán dạng cũ (`BIPro_CalculationGroups`) MUST mở được và tính như trước. Lần lưu kế tiếp MUST tự chuyển sang dạng thật (FR-001/FR-002), không hỏi, và bỏ chú thích cũ.
- **FR-010**: Tên mặc định khi tạo nhóm mới MUST giống Desktop: bảng `Calculation group` (trùng thì `Calculation group 2`, …), cột `Calculation group column`, mục `Calculation item` = `SELECTEDMEASURE()` (trùng trong nhóm thì `Calculation item 2`, …), precedence = lớn nhất hiện có + 1.
- **FR-011**: Test hiện ghi nhận cách lưu cũ (chú thích `BIPro_CalculationGroups`, nhóm tính toán là bảng nạp thường) MUST được thay bằng test chứng minh cách lưu mới.

### Key Entities

- **Nhóm tính toán (calculation group)**: một bảng đặc biệt của mô hình. Gồm tên bảng, tên cột hiển thị các mục, precedence, danh sách mục; không có nguồn Power Query.
- **Mục tính toán (calculation item)**: thuộc một nhóm. Gồm tên, biểu thức DAX (thường dùng `SELECTEDMEASURE()`), thứ tự, chuỗi định dạng động tuỳ chọn.
- **Nhóm dạng cũ**: bảng nạp thường hai cột cộng chú thích `BIPro_CalculationGroups` (JSON các định nghĩa nhóm). Chỉ còn để đọc và chuyển đổi.
- **Thuộc tính mô hình liên quan**: `discourageImplicitMeasures` và chú thích `PBI_ProTooling`.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** *(golden)*: Trên bản chép `03-query-add`, tạo nhóm tính toán mặc định trong BI Pro rồi lưu: mọi tệp TMDL trùng từng byte golden `pbip-calcgroup`, trừ GUID `lineageTag` mới. Với mỗi thao tác sửa ở US1 (theo T001), kết quả TMDL trùng kết quả Desktop, trừ GUID mới.
- **SC-002** *(golden)*: Desktop 2.160 mở tệp `.pbix` và dự án `.pbip` do BI Pro lưu ở US1 và US3 không lỗi. Model view thấy nhóm tính toán với đúng mục, thứ tự và biểu thức. Một visual theo cột nhóm cho cùng số liệu như BI Pro.
- **SC-003** *(golden)*: 100% truy vấn DAX golden của đợt (đo ở DAX query view của Desktop, T001) cho kết quả BI Pro khớp Desktop theo quy tắc so khớp đã chốt.
- **SC-004**: Mở rồi lưu không sửa trên mọi golden của đợt (`.pbip` có và không có `cache.abf`): 0 tệp TMDL đổi; `.pbix` giữ nguyên định nghĩa nhóm.
- **SC-005**: Tệp có nhóm dạng cũ sau một lần lưu: 0 chú thích `BIPro_CalculationGroups`, nhóm tính toán thật, và số liệu visual như trước khi chuyển.
- **SC-006**: Không giảm chất lượng: toàn bộ test thường qua, golden nặng khớp, 0 cảnh báo biên dịch, sổ phủ UI 0 mục chờ.

## Assumptions

- **Phạm vi:** đợt này đổi cách lưu và đọc, không làm lại trình soạn. Trình soạn nhóm tính toán và các hàm DAX của Phase L được giữ; chỉ đổi tên mặc định (FR-010) và thêm câu hỏi implicit measures (FR-004).
- **Golden `.pbix`:** dựng trên VM từ dữ liệu `Financials` có sẵn, có measure, không cần mạng hay tài khoản.
- **Lái VM:** agent lái VM để quan sát T001 và chạy cổng SC-002 (đã được phép, xem Clarifications). Khi lái VM:
  - báo trước khi chiếm chuột;
  - ở hộp đăng nhập chỉ bấm Cancel;
  - cắt ảnh có nội dung riêng;
  - dọn VM sau mỗi buổi;
  - không sửa bản gốc trong `docs/phase-p-evidence/vm/`.
- **Chuyển dạng cũ:** tự chuyển ở lần lưu kế tiếp, không hỏi (đã chốt, xem Clarifications), vì dạng cũ chỉ BI Pro hiểu. Ghi thay đổi này vào STATE và ghi chú phát hành.
- **Cơ chế dùng lại:** gộp ba chiều, hộp danh sách tệp bị ghi lại và theo dõi thay đổi ngoài của đợt 023/024 được dùng lại, không đổi hành vi.
- Không thêm thư viện ngoài.
