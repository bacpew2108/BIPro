---
description: "Danh sách việc: nhóm tính toán thật như Power BI Desktop"
---

# Tasks: Nhóm tính toán thật như Power BI Desktop

**Đầu vào**: `specs/025-nhom-tinh-toan/`: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/calcgroup-contract.md](contracts/calcgroup-contract.md), [quickstart.md](quickstart.md).

**Test**: viết trước (CLAUDE.md: dùng `/tdd` khi viết code). Test của mỗi việc phải đỏ trước khi làm phần cài đặt tương ứng.

**Golden**: chỉ đọc. Test làm trên bản chép (`PhaseP2Fixtures.copyProject`, tệp `.pbix` chép vào thư mục tạm).
- `docs/phase-p-evidence/vm/pbip-calcgroup/` (đã có).
- `docs/phase-p-evidence/vm/calcgroup-steps/NN-<mã>/` (T001 tạo): dự án Desktop kèm `.pbi/cache.abf` sau từng thao tác; bước ★ có thêm `.pbix`; `dax-golden.tsv`.

## Định dạng: `[ID] [P?] [Story] Mô tả`

- **[P]**: làm song song được (khác tệp, không chờ việc chưa xong).
- **[Story]**: US1 tạo/sửa và lưu như Desktop; US2 đọc và tính đúng; US3 chuyển dạng cũ.

---

## Phase 1: Chuẩn bị

**Mục đích**: quan sát Desktop trước khi code (Hiến pháp I, research R1).

- [X] T001 Lái VM Windows 11, dựng golden bằng Desktop 2.160 theo research R1.
  - **Quy tắc VM:** báo trước khi chiếm chuột; hộp đăng nhập chỉ bấm Cancel; cắt ảnh có nội dung riêng; dọn `C:\Users\bacpew\p25*` sau buổi.
  - **Chuẩn bị:** trên bản chép `pbip-params-steps/03-query-add`, thêm một bảng (table visual) dùng cột `Financials[Sales]` gộp ngầm, lưu thành `00-implicit-visual`. Sau bước `01` ghi visual đó ra sao khi Desktop bật `discourageImplicitMeasures` (plan, Rủi ro).
  - **Thao tác:** từ `00-implicit-visual`, làm nối tiếp 10 thao tác `01-group-new` … `10-all-delete`, rồi `11-no-implicit` trên một bản chép mới.
  - **Sau mỗi bước:** chép cả dự án bằng `xcopy /E /I /Y /H` về `docs/phase-p-evidence/vm/calcgroup-steps/NN-<mã>/`. Ở bước ★ (`01`, `02`, `07`) thêm bản *Save as* `.pbix`.
  - **Ghi lại:**
    - chữ hộp hỏi implicit measures;
    - tên mặc định của mục thứ hai;
    - Desktop có cho hai nhóm cùng precedence không;
    - trên dự án không có measure (bản chép `pbip-desktop` sau khi xoá các measure, không lưu), Desktop có cho tạo nhóm không;
    - sửa `model.tmdl` bỏ `discourageImplicitMeasures` khi còn nhóm rồi mở lại: Desktop làm gì.
  - **DAX golden:** ở bước `07-group2`, chạy các truy vấn R1 trong DAX query view, chép kết quả vào `calcgroup-steps/dax-golden.tsv`.
- [X] T002 Đọc golden `.pbix` (`01`, `02`, `07`) trên Mac bằng `sqlite3` và bộ đọc PBIXKit trên bản chép, theo danh sách ở research R1.
  - Ghi vào `docs/phase-p-evidence/QUAN-SAT.md` §7: dạng TOM, dữ liệu lưu trữ của bảng nhóm, quy tắc `ordinal`/`precedence`/`formatStringDefinition` trong TMDL, việc xoá nhóm cuối, hành vi khi trả lời No.
  - Chốt mọi `[SUY ĐOÁN]` trong `specs/025-nhom-tinh-toan/contracts/calcgroup-contract.md`.
  - Sửa `research.md` (R2, R4, R7) và `data-model.md` nếu khác.
- [X] T003 [P] Thêm khối đợt 025 vào `docs/phase-p3-ownership.tsv`: mỗi tệp nguồn và tệp test ở plan một dòng, ghi câu chuyện.

**Checkpoint**: hợp đồng không còn `[SUY ĐOÁN]`, hoặc ghi rõ lý do giữ nhãn.

---

## Phase 2: Nền tảng (chặn mọi câu chuyện)

**Mục đích**: đọc đúng nhóm tính toán của Desktop từ `.pbix` và TMDL (research R5, R6, R8).

- [X] T004 [P] Thêm test vào `Tests/PBIXKitTests/CalculationGroupWriterTests.swift` (tệp mới) cho `ModelMetadata(sqlite:)` trên bản chép golden `.pbix` `02-items` và `07-group2`:
  - đủ nhóm, mục, thứ tự, biểu thức, precedence, chuỗi định dạng động;
  - `columnName` là cột có `SourceColumn = 'Name'`, kể cả khi `Ordinal` đứng trước (R6);
  - `legacyCalculationGroupTables` rỗng với golden. Với gói có chú thích `BIPro_CalculationGroups` mà không có dòng `CalculationGroup`, trường này có tên nhóm (R8).
- [X] T005 Cài trong `Sources/PBIXKit/ModelMetadata.swift`: lấy cột nhóm theo `SourceColumn`, thêm `legacyCalculationGroupTables`. Truyền trường này qua `ModelMetadata(copying:)` trong `Sources/PBIXKit/ModelMetadata+Edit.swift`.
- [X] T006 [P] Thêm test vào `Tests/PBIXKitTests/TMDLCalculationGroupTests.swift` (tệp mới) cho `TMDLParser.parse` trên `pbip-calcgroup` và mọi bước `calcgroup-steps/*`:
  - khối `calculationGroup` ra `TMDLTable.calculationGroup`: precedence, mục, biểu thức một dòng và nhiều dòng, `ordinal`, `formatStringDefinition`, mô tả `///`;
  - khối này không còn trong `opaque`;
  - thuộc tính mô hình `discourageImplicitMeasures` được đọc.
- [X] T007 Cài `TMDLCalculationGroup` và phần đọc trong `Sources/PBIXKit/TMDLParser.swift`.

**Checkpoint**: T004 và T006 xanh; test `TMDL`, `PhaseL` hiện có vẫn xanh.

---

## Phase 3: US1. Tạo và sửa nhóm tính toán, Desktop thấy đúng (Priority: P1) 🎯 MVP

**Mục tiêu**: lưu `.pbix` và `.pbip` ghi nhóm tính toán thật như Desktop (FR-001 đến FR-004, FR-010, FR-011).

**Kiểm độc lập**: trên bản chép `03-query-add`, tạo nhóm mặc định rồi lưu. TMDL trùng `pbip-calcgroup` (chỉ khác GUID mới), và bảng không có trong `PBI_QueryOrder`.

### Ghi `.pbix`

- [X] T008 [US1] Thêm test vào `Tests/PBIXKitTests/CalculationGroupWriterTests.swift` cho `MetadataWriter` với `.upsertCalculationGroup` và `.deleteCalculationGroup` (hợp đồng T3, T4):
  - **Tạo mới:** dòng `CalculationGroup`, `CalculationItem`, `FormatStringDefinition`, `Partition.Type`, `Column.SourceColumn`, `SortByColumnID`, `Table.CalculationGroupID` khớp golden `.pbix` `01-group-new` và `02-items`. Bỏ qua ID và thời gian khi so.
  - **Dấu vết mô hình:** không có trong `PBI_QueryOrder`; có `PBI_ProTooling`; không có `BIPro_CalculationGroups`.
  - **Sửa:** giữ ID bảng và `LineageTag`. Đổi tên nhóm hay cột, sắp lại mục, xoá mục.
  - **Xoá:** bỏ hết dòng của nhóm. Xoá nhóm cuối thì dấu vết mô hình như golden `10-all-delete`.
  - **Lỗi:** mục trùng tên, nhóm trùng tên bảng, nhóm không có mục, hai nhóm cùng precedence (Desktop chặn, QUAN-SAT §7).
- [X] T009 [US1] Cài trong `Sources/PBIXKit/Writing/TableMetadataWriter.swift` và `Sources/PBIXKit/Writing/MetadataWriter.swift` (research R2):
  - `TableMetadataWriter.markCalculationGroup`;
  - kiểm lỗi của T008, gồm precedence trùng theo T002;
  - đổi nghĩa upsert/delete trong `MetadataWriter` (thêm/thay bảng rồi đánh dấu, `PBI_ProTooling`);
  - bỏ đường ghi JSON.

  Thêm phần kiểm sau ghi trong `Sources/PBIXKit/Writing/PBIXWriter.swift`.
- [X] T010 [P] [US1] Thêm test vào `Tests/PBIXKitTests/CalculationGroupWriterTests.swift`:
  - mô hình trong bộ nhớ sau upsert/delete khớp mô hình đọc lại từ gói đã ghi;
  - `.setDiscourageImplicitMeasures` ghi và áp đúng ở cả hai đường.
- [X] T011 [US1] Cài `.setDiscourageImplicitMeasures` trong `Sources/PBIXKit/Writing/ModelEdit.swift` và `Sources/PBIXKit/Writing/MetadataWriter.swift`. Cài phần áp upsert/delete/discourage trong `Sources/PBIXKit/ModelMetadata+Edit.swift`.

### Ghi TMDL

- [X] T012 [P] [US1] Thêm test vào `Tests/PBIXKitTests/TMDLCalculationGroupTests.swift` cho bộ dựng (hợp đồng T1, T2):
  - dựng từ `cache.abf` của `01-group-new`, `02-items`, `06-precedence`, `07-group2` ra tệp bảng nhóm và `model.tmdl` trùng từng byte tệp Desktop;
  - `parse(writer(m))` đọc lại đủ;
  - tên có nháy và ký tự Việt.
- [X] T013 [US1] Cài khối `calculationGroup`, hai cột, `partition … = calculationGroup` và `discourageImplicitMeasures` trong `Sources/PBIXKit/TMDLWriter.swift` (R4). Cập nhật snapshot TMDL có chủ đích; tìm bằng `--filter TMDL`.

### App và lưu dự án

- [X] T014 [P] [US1] Sửa `Tests/BIProTests/PhaseL/PhaseLDot4ModelingTests.swift` theo cách lưu mới (FR-011):
  - `DocumentState.upsertCalculationGroup` chỉ phát thao tác nhóm, không phát `addTable`/`updateColumn` riêng;
  - ⌘Z hoàn tác một bước;
  - tên mặc định giống Desktop (FR-010);
  - mô hình chưa bật implicit-measures thì cần đồng ý: gửi kèm `.setDiscourageImplicitMeasures(true)`. Cancel thì không tạo gì (QUAN-SAT §7).
- [X] T015 [US1] Cài trong `Sources/BIPro/Model/Edit/ModelEditor+PhaseL.swift` và `Sources/BIPro/Panes/CalculationGroupEditor.swift`:
  - tên mặc định;
  - hộp hỏi implicit measures với chữ và hai nút Yes/Cancel theo QUAN-SAT §7, mã trợ năng `bipro.calcgroup.implicitPrompt`.
- [X] T016 [US1] Thêm test SC-001 vào `Tests/BIProTests/PhaseP3/PBIPCalcGroupTests.swift` (tệp mới):
  - **Từng bước:** với mỗi bước `01` … `10` của `calcgroup-steps/`, mở bản chép bước trước (bước 01 mở `00-implicit-visual`), làm thao tác bằng `DocumentState`, lưu. So từng tệp TMDL với bước đó sau khi thay GUID mới (R10); tệp khác phải trùng byte.
  - **Lưu `.pbix`:** ở bước ★, lưu thêm `.pbix`. So dòng TOM của nhóm với `.pbix` Desktop như T008.
  - **Golden `pbip-calcgroup`:** tạo nhóm mặc định trên `03-query-add`, kết quả trùng golden.
- [X] T017 [US1] Sửa chỗ còn lệch mà T016 chỉ ra, trong `Sources/PBIXKit/TMDLWriter.swift` hoặc `Sources/PBIXKit/Writing/MetadataWriter.swift`. Không đổi luật gộp của 023.
- [X] T018 [US1] Trong `Tests/BIProTests/PhaseP3/PBIPKeepTMDLTests.swift`, đổi hai test cũ thành test chứng minh nhóm tính toán thật tới TMDL và không còn chú thích (FR-011):
  - test "chú thích riêng `BIPro_CalculationGroups` không ra `model.tmdl`";
  - ca `calculationGroup` của `otherEdits`.

**Checkpoint**: T008, T010, T012, T014, T016 xanh.

---

## Phase 4: US2. Đọc và tính đúng nhóm tính toán do Desktop tạo (Priority: P1)

**Mục tiêu**: mở có hoặc không có cache đều đủ nhóm; thay đổi ngoài áp được; DAX khớp golden (FR-005 đến FR-008).

**Kiểm độc lập**: mở `pbip-calcgroup` không có cache thì có nhóm với một mục; mở rồi lưu không đổi byte.

- [X] T019 [P] [US2] Thêm test vào `Tests/PBIXKitTests/TMDLCalculationGroupTests.swift` cho `TMDLParser.edits(old:new:)`:
  - mục mới, mục mất, biểu thức khác, precedence khác → `.upsertCalculationGroup`;
  - bảng nhóm mất → `.deleteCalculationGroup`;
  - `discourageImplicitMeasures` đổi → `.setDiscourageImplicitMeasures`. Bị bỏ khi còn nhóm thì ra issue và không đổi mô hình (Desktop từ chối mở dự án, QUAN-SAT §7);
  - thuộc tính con chưa hiểu → `unrepresented`.
- [X] T020 [US2] Cài phần so nhóm tính toán trong `TMDLParser.edits` (`Sources/PBIXKit/TMDLParser.swift`).
- [X] T021 [P] [US2] Thêm test vào `Tests/BIProTests/PhaseP3/PBIPCalcGroupTests.swift`:
  - **Mở không có cache:** `pbip-calcgroup` và `calcgroup-steps/07-group2` bỏ `cache.abf`. Nhóm có đủ mục và precedence, hiện như nhóm tính toán, không thành bảng thường.
  - **Thay đổi ngoài:** sửa biểu thức một mục trong tệp bảng nhóm khi đang mở, rồi áp dụng. Biểu thức mới có trong mô hình, không cảnh báo.
  - **Mở rồi lưu không sửa:** 0 tệp TMDL đổi trên mọi golden của đợt, có và không có cache. `.pbix` golden giữ nguyên dòng TOM của nhóm.
- [X] T022 [US2] Cài trong `Sources/BIPro/Model/Build/ModelDefinition.swift` và `Sources/BIPro/Model/Build/ModelBuilder.swift`: `ModelDefinition(tmdl:)` mang nhóm tính toán; `ModelBuilder` dựng nhóm bằng `.upsertCalculationGroup` (R5). Nếu T021 chỉ ra thì sửa thêm `Sources/BIPro/Shell/PBIPOpener.swift`.
- [X] T023 [P] [US2] Thêm golden DAX vào `Tests/DAXEngineTests/CalculationGroupDAXTests.swift`, dưới `BIPRO_HEAVY=1` (R9, SC-003):
  - đọc `calcgroup-steps/dax-golden.tsv`;
  - chạy trên `.pbix` Desktop `07-group2` và trên `.pbix` BI Pro tạo ở T016;
  - so theo `docs/PHASE_B_PLAN.md` §5.3.
- [X] T024 [US2] Sửa engine DAX ở chỗ T023 chỉ ra lệch, trong `Sources/DAXEngine/Runtime/Evaluator.swift` hoặc `Sources/DAXEngine/Semantic/Catalog.swift`. Không hard-code.

**Checkpoint**: T019, T021, T023 xanh.

---

## Phase 5: US3. Chuyển nhóm tính toán cũ sang dạng thật (Priority: P2)

**Mục tiêu**: tệp có `BIPro_CalculationGroups` lưu lần kế tiếp thành nhóm thật, số liệu như cũ (FR-009, SC-005).

**Kiểm độc lập**: dựng gói dạng cũ (bảng nạp hai cột + chú thích JSON), mở, lưu. Gói mới có nhóm thật, không còn chú thích, cùng số liệu.

- [X] T025 [P] [US3] Thêm test vào `Tests/BIProTests/Model/CalculationGroupLegacyTests.swift` (tệp mới):
  - **Fixture:** dựng bằng `addTable` + `setModelAnnotation(BIPro_CalculationGroups)`, đúng như bản 0.5.3 ghi.
  - **Mở:** tài liệu không bị đánh dấu đã sửa; nhóm hiện; visual cho số như trước.
  - **Lưu `.pbix`:** có nhóm thật; ID bảng và `LineageTag` giữ; không còn `PBI_QueryOrder` của bảng nhóm; không còn chú thích cũ.
  - **Lưu `.pbip`:** tệp bảng thành khối `calculationGroup`; tệp không liên quan trùng byte.
  - **Lưu lần hai:** không đổi gì.
- [X] T026 [US3] Cài theo R8:
  - `.convertLegacyCalculationGroups` trong `Sources/PBIXKit/Writing/ModelEdit.swift`, `Sources/PBIXKit/Writing/MetadataWriter.swift` và `Sources/PBIXKit/ModelMetadata+Edit.swift`;
  - chèn thao tác này khi lưu trong `Sources/BIPro/Report/Edit/DocumentSaver.swift`, cho lưu `.pbix`, `.pbip`, Lưu thành và Lưu bản sao.

**Checkpoint**: T025 xanh.

---

## Phase 6: Hoàn thiện và cổng

- [X] T027 Chạy `swift build` (0 cảnh báo) và `swift test --no-parallel`. Sửa test vỡ do cách lưu mới; chỉ sửa expectation có chủ đích.
- [X] T028 [P] Chạy golden nặng (`BIPRO_HEAVY=1 … --filter "Nhom6|ORA|VIS|CalculationGroup"`) và `python3 scripts/ui_coverage.py check` (SC-006).
- [X] T029 Thêm vào cổng `BIPRO_P3_GATE=1` trong `Tests/BIProTests/PhaseP3/PhaseP3GateTests.swift`, kèm `CHECKLIST-025.md`:
  - `.pbix` và `.pbip` do BI Pro tạo theo thao tác `07-group2`;
  - một tệp dạng cũ đã chuyển (US3).
- [X] T030 Lái VM chạy cổng SC-002 trên Desktop 2.160:
  - mở không lỗi;
  - Model view thấy nhóm tính toán với đúng mục, thứ tự, biểu thức;
  - matrix theo cột nhóm cho cùng số như BI Pro.

  Ghi kết quả và ảnh cắt vào `docs/phase-p-evidence/gate/KET-QUA.md`. Dọn VM.
- [X] T031 Cập nhật `docs/phase-p-evidence/QUAN-SAT.md` §7 (nếu cổng thấy gì mới) và `docs/STATE.md`: đợt 025, số đo, việc chuyển dạng cũ (ghi chú phát hành), giới hạn còn lại.

---

## Phụ thuộc và thứ tự

- **Thứ tự chung:** Phase 1 → Phase 2 → US1 → US2 → US3 → Phase 6. Làm tuần tự vì một người làm, và các câu chuyện cùng sửa `MetadataWriter.swift`, `TMDLWriter.swift`, `TMDLParser.swift`.
- **T001, T002:** chặn mọi test so golden (T004, T008, T012, T016, T021, T023).
- **T007:** chặn T012, vì vòng tròn cần bộ đọc.
- **T009:** chặn T011, T015, T016, T022 (`ModelBuilder` dùng upsert) và T026 (dùng `markCalculationGroup`).
- **T016:** tạo `.pbix` BI Pro mà T023 dùng.
- **T020:** chặn ca thay đổi ngoài của T021.

## Song song

- Phase 1: T003 song song với T001, T002.
- Phase 2: T004 song song với T006.
- US1: T010, T012, T014 viết test song song (ba tệp khác nhau) sau T009; cài đặt tuần tự.
- US2: T019, T021, T023 viết test song song.

## Chiến lược

- **MVP:** Phase 1, Phase 2 và US1. Xong US1 thì nhóm tạo trong BI Pro đã là nhóm tính toán thật trong Desktop.
- **US2:** không tách khỏi đợt. Không có US2 thì mở dự án Desktop không có cache sẽ mất nhóm, và golden DAX chưa có.
- **US3:** nhỏ, làm sau khi `markCalculationGroup` đã ổn.
- **Cổng Desktop (T030):** chạy một lần ở cuối.

---

## Phase 7: Convergence

- [X] T032 Mở rộng `openSaveRoundTrip` trong `Tests/BIProTests/PhaseP3/PBIPCalcGroupTests.swift` ra cả 10 bước `calcgroup-steps` và golden `pbip-calcgroup` (có và không có cache); thêm ca `.pbix` Desktop `07-group2` mở, thêm một measure, lưu: định nghĩa nhóm và dòng TOM nhóm giữ nguyên per FR-007, SC-004 (partial)
- [X] T033 Trên VM, với `build/p3-out/gate/pbip-calcgroup`: xem Model view (nhóm, mục, thứ tự, biểu thức), dựng matrix theo `Scenario[Scenario]` với `Total Sales` so số BI Pro, rồi Desktop Ctrl+S, chép về và so byte với bản BI Pro; ghi vào `docs/phase-p-evidence/gate/KET-QUA.md` per SC-002 (partial)
