---
description: "Danh sách việc: .pbip ghi truy vấn, tham số và chú thích mô hình vào TMDL"
---

# Tasks: `.pbip` ghi truy vấn, tham số và chú thích mô hình vào TMDL

**Đầu vào**: `specs/024-pbip-tmdl-truy-van/`: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/tmdl-expressions-contract.md](contracts/tmdl-expressions-contract.md), [quickstart.md](quickstart.md).

**Test**: có, viết trước (CLAUDE.md: `/tdd` khi viết code). Test của mỗi việc phải đỏ trước khi làm phần cài đặt tương ứng.

**Golden**: chỉ đọc; test làm trên bản chép qua `PhaseP2Fixtures.copyProject`.
- `docs/phase-p-evidence/vm/pbip-desktop/` (đã có).
- `docs/phase-p-evidence/vm/pbip-params-steps/NN-<thao-tác>/` (T001 tạo): dự án Desktop sau từng thao tác; `03-query-add` là `pbip-params`.

## Định dạng: `[ID] [P?] [Story] Mô tả`

- **[P]**: làm song song được (khác tệp, không chờ việc chưa xong).
- **[Story]**: US1 truy vấn và tham số, US2 chú thích mô hình, US3 đọc.

---

## Phase 1: Chuẩn bị

**Mục đích**: quan sát Desktop trước khi code (Hiến pháp I, research R1).

- [X] T001 Lái VM Windows 11 để dựng golden và mẫu thao tác bằng Desktop 2.160.
  - Quy tắc VM: báo trước khi chiếm chuột, cắt ảnh có nội dung riêng, dọn `C:\Users\bacpew\p24*` sau buổi.
  - Từ bản chép `pbip-desktop`, dựng dự án `pbip-params` như research R1: tham số `Threshold` và `Region`, truy vấn dùng chung `Countries` trong thư mục `Helpers`. Dự án sau bước `03-query-add` là `pbip-params`.
  - Làm các thao tác R1 nối tiếp trên một dự án (thay đổi so với kế hoạch: đỡ mở lại cho từng thao tác), chép cả dự án sau mỗi thao tác vào `docs/phase-p-evidence/vm/pbip-params-steps/NN-<thao-tác>/`. Desktop không lưu khi không có thay đổi, nên không có mẫu "mở rồi lưu không sửa"; ngoại lệ R8 được kiểm bằng việc mọi bước chỉ đổi đúng các dòng của thao tác.
  - Ghi vào `docs/phase-p-evidence/QUAN-SAT.md` §6:
    - tên và chỗ tệp, thứ tự khối, thứ tự mục con;
    - cách cập nhật `PBI_QueryOrder` và `queryGroup`;
    - tệp còn hay mất khi xoá hết truy vấn;
    - có dải "cần làm mới" sau khi đổi giá trị tham số không;
    - chú thích mô hình nào không ra TMDL.
- [X] T002 Đối chiếu T001 với giả định.
  - Chốt các điểm `[R1]` trong `specs/024-pbip-tmdl-truy-van/contracts/tmdl-expressions-contract.md`.
  - Sửa `spec.md` (bỏ nhãn `[SUY ĐOÁN]` cho điểm đã thấy), `research.md` (R2, R3, R7) và `data-model.md` nếu khác.
- [X] T003 [P] Thêm dòng đợt 024 vào `docs/phase-p3-ownership.tsv`: mỗi tệp nguồn và tệp test ở plan một dòng, ghi câu chuyện người dùng.

**Checkpoint**: hợp đồng không còn `[R1]`; mọi `[SUY ĐOÁN]` đã quan sát, hoặc ghi lý do giữ nhãn.

---

## Phase 2: Nền tảng (chặn mọi câu chuyện)

**Mục đích**: mô hình biết `lineageTag` và annotation của truy vấn; bộ đọc TMDL hiểu `expression`, chú thích mô hình, `queryGroup` (data-model).

- [X] T004 [P] Test `ModelMetadata` đọc `expressionLineageTags` và `expressionAnnotations` (ObjectType 41, theo `ID`) trên gói dựng từ `pbip-params`, và trên `.pbix` có tham số sẵn có trong test K6, trong `Tests/PBIXKitTests/ModelMetadataExpressionTests.swift`.
- [X] T005 Cài đọc `LineageTag` và annotation của `Expression` trong `Sources/PBIXKit/ModelMetadata.swift`, và truyền qua `ModelMetadata(copying:)` trong `Sources/PBIXKit/ModelMetadata+Edit.swift`.
- [X] T006 [P] Test `TMDLParser.parse` trong `Tests/PBIXKitTests/TMDLParserTests.swift` (hợp đồng P2):
  - mọi tệp TMDL của `pbip-params-steps/*` đọc ra `TMDLModel.expressions` (tên, M một dòng và nhiều dòng giữ thụt lề, mô tả `///`, `queryGroup`, `other` gồm `lineageTag` và annotation khối), `modelAnnotations`, `queryGroups`;
  - tên trong nháy có `''` và ký tự Việt;
  - tham số có `List={…}`.
- [X] T007 Cài `TMDLModel.Expression`, `expressions`, `modelAnnotations`, `queryGroups` và phần đọc trong `Sources/PBIXKit/TMDLParser.swift`. Dòng đã đọc thành trường riêng không còn tính trong phần so chữ `otherDocuments`.
- [X] T008 Cho `ModelDefinition.init(tmdl:)` đọc từ `TMDLModel.expressions` và `modelAnnotations`, bỏ `tmdlExpressions`/`tmdlAnnotations` riêng, trong `Sources/BIPro/Model/Build/ModelDefinition.swift`. Test mở `.pbip` không có cache của đợt 022 phải xanh lại.

**Checkpoint**: T004, T006 xanh; test `.pbip`/`.pbit` hiện có xanh.

---

## Phase 3: US1 — Sửa tham số và truy vấn dùng chung, Desktop thấy đúng (Priority: P1) 🎯 MVP

**Mục tiêu**: mọi sửa truy vấn dùng chung và tham số tới `expressions.tmdl` qua bộ gộp của 023, trùng mẫu Desktop (FR-001–FR-004, FR-009, FR-010).

**Kiểm độc lập**: bản chép `pbip-params-steps/03-query-add`, đổi `Threshold` 10 → 20, lưu. Chỉ dòng giá trị đổi; tệp khác trùng byte; kết quả trùng `pbip-params-steps/04-param-value/`.

### Bộ dựng

- [X] T009 [P] [US1] Test bộ dựng trong `Tests/PBIXKitTests/TMDLWriterExpressionsTests.swift` (hợp đồng W1, W2, W3, W5, P1):
  - không có truy vấn thì không có `expressions.tmdl`;
  - khối một dòng và nhiều dòng, mô tả, `lineageTag`, `queryGroup`, annotation đúng thứ tự hợp đồng W2;
  - thứ tự khối theo `ID` (W3);
  - `03-query-add`: dựng từ `cache.abf` của bước đó ra `expressions.tmdl` và khối `queryGroup` trùng từng byte tệp Desktop;
  - cùng mô hình thì cùng chữ;
  - `parse(writer(m))` đọc lại đủ, gồm tham số ngày (`#date(…)`), logic (`true`), số thập phân và Text có `List={…}`;
  - truy vấn tên `Doanh thu 'Q1'`: đặt nháy đúng, đọc lại đúng tên, `TMDLTextMerge` gộp không lỗi.
- [X] T010 [US1] Cài `expressions.tmdl` và khối `queryGroup` của `model.tmdl` trong `Sources/PBIXKit/TMDLWriter.swift`.
- [X] T011 [US1] Cập nhật test snapshot của bộ dựng và khung TMDL (Phase E) theo đầu ra mới (research R6). Chỉ đổi expectation có `expression`/`queryGroup`; tìm bằng `swift test --no-parallel --filter TMDL`.

### Đổi tên giữ `lineageTag`

- [X] T012 [P] [US1] Test `setQuery(previousName:)` theo bảng trạng thái ở data-model, trong `Tests/PBIXKitTests/ModelEditQueryRenameTests.swift`:
  - đổi tên giữ `ID`, `LineageTag` và annotation trong `metadata.sqlitedb`;
  - `PBI_QueryOrder` đổi tên tại chỗ;
  - `previousName` không còn thì lỗi;
  - trùng tên thì lỗi;
  - mô hình trong bộ nhớ (`ModelMetadata+Edit`) khớp `MetadataWriter`.
- [X] T013 [US1] Thêm `previousName: String? = nil` vào `ModelEdit.setQuery` trong `Sources/PBIXKit/Writing/ModelEdit.swift`. Cài phần ghi trong `Sources/PBIXKit/Writing/MetadataWriter.swift` và phần áp trong `Sources/PBIXKit/ModelMetadata+Edit.swift`.
- [X] T014 [P] [US1] Test `QueryApply` đổi tên tham số và đổi tên truy vấn tắt nạp: phát đúng một `setQuery(previousName:)`, không phát `dropQuery`. Thêm vào `Tests/BIProTests/Model/QueryApplyTests.swift`.
- [X] T015 [US1] Đổi nhánh đổi tên trong `Sources/BIPro/Model/Edit/QueryApply.swift` sang `setQuery(previousName:)`.

### Lưu dự án

- [X] T016 [US1] Test SC-001/SC-002 và hợp đồng M2, M3, M4 trong `Tests/BIProTests/PhaseP3/PBIPQueryTMDLTests.swift`:
  - với mỗi bước `01-first-param` … `11-all-delete` của `pbip-params-steps/`: mở bản chép bước trước (bước 01 từ `pbip-desktop`), làm thao tác bằng `QueryApply`/`ModelEdit`, lưu;
  - so từng tệp TMDL với bước đó sau khi thay GUID mới bằng `<new>` (research R8), tệp khác trùng byte; bước 11 thì `expressions.tmdl` bị xoá;
  - với mỗi thao tác, phần `expression` của `cache.abf` vừa lưu khớp `expressions.tmdl`: tên, M, mô tả, `lineageTag`.
- [X] T017 [US1] Sửa chỗ còn lệch mà T016 chỉ ra (thứ tự, dòng trống, `PBI_QueryOrder`, xoá tệp khi rỗng) trong `Sources/PBIXKit/TMDLWriter.swift`, hoặc `Sources/BIPro/DocumentState+PBIP.swift` nếu là việc của phần lưu (ví dụ xoá `expressions.tmdl`). Không đổi luật gộp của 023.
- [X] T018 [US1] Trong `Tests/BIProTests/PhaseP3/PBIPKeepTMDLTests.swift`, đổi ca `query` của `editsNotInTMDL` thành ca chứng minh `setQuery` tới `expressions.tmdl` (FR-010); ca `modelAnnotation` làm ở T021.

**Checkpoint**: T009, T012, T014, T016 xanh. Lưu `pbip-params` sau mỗi thao tác trùng mẫu Desktop.

---

## Phase 4: US2 — Đổi chú thích mô hình, Desktop thấy đúng (Priority: P2)

**Mục tiêu**: chú thích mô hình tới `model.tmdl` như Desktop; chú thích riêng của BI Pro không ra tệp (FR-005).

**Kiểm độc lập**: bản chép `pbip-desktop`, `setModelAnnotation("BIProTest"…)`, lưu: `model.tmdl` có đúng một khối mới, mọi dòng khác giữ nguyên.

- [X] T019 [P] [US2] Test hợp đồng W4 trong `Tests/PBIXKitTests/TMDLWriterExpressionsTests.swift`:
  - khối `annotation` sau thuộc tính `model`, trước `ref table`, cách nhau một dòng trống;
  - bỏ tên `BIPro_` và các tên T001 thấy Desktop không ghi;
  - giá trị JSON giữ nguyên văn.
- [X] T020 [US2] Cài chú thích mô hình trong `TMDLWriter.modelDocument` (`Sources/PBIXKit/TMDLWriter.swift`), kèm danh sách loại trừ.
- [X] T021 [US2] Đổi ca `modelAnnotation` của `editsNotInTMDL` trong `Tests/BIProTests/PhaseP3/PBIPKeepTMDLTests.swift` thành ba ca theo kịch bản US2:
  - sửa giá trị chú thích có sẵn: một dòng đổi;
  - thêm chú thích mới: khối mới sau chú thích cuối, CRLF;
  - lưu không sửa: `model.tmdl` trùng byte.
  Cập nhật snapshot liên quan (R6). Thêm ca nhóm tính toán: chú thích `BIPro_CalculationGroups` không ra `model.tmdl`.

**Checkpoint**: T019, T021 xanh; `pbip-desktop` mở rồi lưu không đổi byte.

---

## Phase 5: US3 — Mở dự án đọc đủ truy vấn, tham số, chú thích mô hình (Priority: P2)

**Mục tiêu**: thay đổi ngoài ở các phần này áp dụng được khi có cache; vòng tròn mở → lưu không đổi byte (FR-006–FR-008).

**Kiểm độc lập**: sửa giá trị `Threshold` trong `expressions.tmdl` của bản chép `pbip-params` khi đang mở, áp dụng: giá trị mới có trong mô hình, không cảnh báo.

- [X] T022 [P] [US3] Test `TMDLParser.edits(old:new:)` theo bảng P3 của hợp đồng trong `Tests/PBIXKitTests/TMDLParserTests.swift`:
  - truy vấn mới, mất, M hoặc mô tả khác, cùng `lineageTag` khác tên (ra `previousName`), `queryGroup` khác;
  - `other` khác thì `unrepresented`;
  - chú thích mô hình mới hoặc khác thì `setModelAnnotation`; tên `BIPro_` bỏ qua; chú thích mất thì `issue`.
- [X] T023 [US3] Cài phần so `expressions` và `modelAnnotations` trong `TMDLParser.edits` (`Sources/PBIXKit/TMDLParser.swift`).
- [X] T024 [P] [US3] Test kịch bản US3 và rủi ro dự án 0.5.x trong `Tests/BIProTests/PhaseP3/PBIPQueryTMDLTests.swift`:
  - mở `pbip-params` không có `cache.abf`: tham số (tên, kiểu, giá trị, mô tả, bắt buộc) và truy vấn đúng thứ tự, đúng thư mục;
  - sửa `expressions.tmdl` ngoài rồi áp dụng: giá trị mới, không cảnh báo;
  - hợp đồng M1: mở rồi lưu không sửa, 0 tệp TMDL đổi trên `pbip-desktop` và `pbip-params`, có và không có cache;
  - dự án có tham số trong cache nhưng không có tệp `expressions.tmdl` (như 0.5.x lưu): mở không xoá tham số, lưu tạo tệp.
- [X] T025 [US3] Cài phần áp dụng trong `Sources/BIPro/Shell/PBIPOpener.swift` (`applyTMDL`) và `Sources/BIPro/DocumentState+PBIP.swift`:
  - thao tác `setQuery`/`dropQuery`/`setModelAnnotation` từ TMDL được áp;
  - tệp `expressions.tmdl` vắng hẳn mà cache có truy vấn thì không ra `dropQuery` (rủi ro ở plan);
  - lần mở hoặc áp dụng không báo nhầm khác biệt `unrepresented` của khối `expression`.

**Checkpoint**: T022, T024 xanh.

---

## Phase 6: Hoàn thiện và cổng

- [X] T026 Chạy `swift build` (0 cảnh báo) và `swift test --no-parallel`; sửa test vỡ do đầu ra bộ dựng mới (chỉ expectation có chủ đích, R6).
- [X] T027 [P] Chạy golden nặng (lệnh trong `docs/STATE.md`) và `python3 scripts/ui_coverage.py check` (SC-005).
- [X] T028 Thêm dự án `pbip-params` đã sửa bằng BI Pro (đổi `Threshold`, thêm `Limit`, sửa `Countries`) vào cổng `BIPRO_P3_GATE=1` trong `Tests/BIProTests/PhaseP3/PhaseP3GateTests.swift`, kèm `CHECKLIST.md` ở `build/p3-out/gate/`.
- [X] T029 Lái VM chạy cổng SC-004 trên Desktop 2.160:
  - mở không lỗi;
  - Manage Parameters và Power Query Editor có đúng giá trị BI Pro lưu;
  - Financials còn dữ liệu.
  Ghi kết quả và ảnh cắt vào `docs/phase-p-evidence/gate/KET-QUA.md`. Dọn thư mục VM.
- [X] T030 Cập nhật `docs/phase-p-evidence/QUAN-SAT.md` §6 (nếu cổng thấy gì mới) và `docs/STATE.md`: đợt 024, số đo, giới hạn còn lại.

---

## Phụ thuộc và thứ tự

- **Phase 1 → Phase 2 → US1 → US2 → US3 → Phase 6.** Làm tuần tự: một người làm, và cả ba câu chuyện cùng sửa `TMDLWriter.swift`/`TMDLParser.swift`.
- T001 (xong) cho mẫu Desktop mà T009, T016, T019 dùng.
- T007 (bộ đọc) chặn T009, vì vòng tròn P1 cần bộ đọc. T007 cũng chặn kiểm ngữ nghĩa của bộ gộp trên khối `expression`.
- T013 chặn T015 và ca `query-rename` của T016.
- T020 nên xong trước T024, vì vòng tròn M1 trên `model.tmdl` cần chú thích có trong bản BI Pro dựng.
- T025 phụ thuộc T023.

## Song song

- Phase 1: T003 song song với T001.
- Phase 2: T004 song song với T006 (khác tệp test).
- US1: T009, T012, T014 viết test song song (ba tệp khác nhau), rồi cài đặt tuần tự.

## Chiến lược

- **MVP:** Phase 1, Phase 2 và US1. Sau US1, tham số và truy vấn dùng chung đã tới TMDL, nên Desktop thấy thay đổi của người dùng.
- US2 và US3 hoàn thiện vòng tròn. US3 cần cho dự án lấy từ Git và cho rủi ro dự án 0.5.x, nên nằm trong đợt này, không để sau.
- Cổng Desktop (T029) chạy một lần ở cuối, trên dự án gồm thay đổi của cả ba câu chuyện.

## Phase 7: Convergence

- [X] T031 Áp dụng thay đổi thư mục truy vấn từ TMDL (thư mục của truy vấn, thêm/xoá/đổi tên khối `queryGroup`, mô tả, `PBI_QueryGroupOrder`) bằng `syncQueryMetadata` dựng đủ từ mô hình hiện tại (giữ mô tả bảng, cờ refresh, thứ tự), thay `issue` ở `Sources/PBIXKit/TMDLParser.swift` và nơi gọi `applyTMDL`, test bằng golden `06-query-edit` → `07-group-move` per FR-007 (partial)
- [X] T032 Thêm thao tác xoá chú thích mô hình (`ModelEdit`, `MetadataWriter`, `ModelMetadata.applying`) và để `TMDLParser.edits` phát ra khi chú thích mất khỏi `model.tmdl` có `PBI_QueryOrder` (dự án 0.5.x không ghi chú thích thì không xoá) per FR-005, FR-007 (partial)
