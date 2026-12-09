# Kế hoạch: `.pbip` ghi truy vấn, tham số và chú thích mô hình vào TMDL

**Nhánh**: `024-pbip-tmdl-truy-van` | **Ngày**: 2026-12-09 | **Spec**: [spec.md](spec.md)

**Đầu vào**: `specs/024-pbip-tmdl-truy-van/spec.md` (người dùng đã duyệt 2026-12-09). Nền: cơ chế gộp ba chiều của đợt 023 (`specs/023-pbip-giu-tmdl-desktop/`).

## Tóm tắt

1. **Quan sát trước (T001, VM).**
   - Dựng golden Desktop `pbip-params`: hai tham số, một truy vấn dùng chung trong thư mục truy vấn.
   - Làm 10 thao tác trong Desktop, mỗi thao tác trên một bản chép, để có tệp TMDL mẫu cho từng thao tác (research R1).
   - Chốt cú pháp trong hợp đồng trước khi code.
2. **Ghi (US1, US2).** `TMDLWriter` dựng thêm `expressions.tmdl`, khối `queryGroup` và chú thích mô hình trong `model.tmdl` (R2, R3). Gộp ba chiều của 023 tự đưa mọi sửa vào chữ của dự án, không cần luật gộp mới.
3. **Đổi tên giữ `lineageTag`.** `setQuery` có thêm `previousName`; dòng `Expression` được đổi tên tại chỗ (R4).
4. **Đọc (US3).** `TMDLParser` đọc `expression`, chú thích mô hình, `queryGroup` thành trường riêng, và `edits(old:new:)` ra `setQuery`/`dropQuery`/`setModelAnnotation`. Nhờ vậy "Áp dụng thay đổi bên ngoài" khi có cache làm được, không còn bị bỏ qua lặng lẽ. `ModelDefinition(tmdl:)` dùng chung bộ đọc này (R5).
5. **Cổng SC-004.** Desktop 2.160 mở dự án BI Pro đã sửa.

Chi tiết quyết định ở [research.md](research.md); hợp đồng ở [contracts/tmdl-expressions-contract.md](contracts/tmdl-expressions-contract.md).

## Bối cảnh kỹ thuật

**Ngôn ngữ/Phiên bản**: Swift 6 (Swift Package, macOS 15+).

**Phụ thuộc chính**: Foundation. Không có phụ thuộc mới.

**Lưu trữ**:
- Thư mục dự án `.pbip`: `definition/expressions.tmdl`, `definition/model.tmdl`.
- Bảng `Expression` và `Annotation` trong `metadata.sqlitedb` của gói (cache).

**Test**:
- Swift Testing (`swift test --no-parallel`).
- Golden: bản chép `pbip-desktop` và `docs/phase-p-evidence/vm/pbip-params-steps/NN-…/` (T001): dự án Desktop sau từng thao tác, `03-query-add` là `pbip-params`.
- Cổng `BIPRO_P3_GATE=1`.

**Nền tảng**: macOS 15+, Apple Silicon.

**Loại dự án**: ứng dụng desktop (Swift Package nhiều module).

**Mục tiêu hiệu năng**: không đổi so với 023 (gộp TMDL < 100 ms cho dự án cỡ Nhom6).

**Ràng buộc**:
- Fixture `docs/phase-p-evidence/vm/*` chỉ đọc; test làm trên bản chép.
- Không đổi cách lưu `.pbix`/`.pbit`, ngoài việc đổi tên truy vấn giữ `LineageTag` (R4). Đây là sửa đúng hơn, áp dụng cho mọi định dạng.
- Không đổi luật gộp của 023.

**Phạm vi**: không có tệp nguồn mới. Sửa khoảng 7 tệp nguồn, thêm 4 tệp test mới, sửa 4 tệp test, thêm golden VM.

Không còn mục NEEDS CLARIFICATION. Hợp đồng đã chốt theo quan sát T001 (QUAN-SAT §6).

## Kiểm Hiến pháp

*Cổng: phải qua trước Phase 0, kiểm lại sau Phase 1.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| I. Quan sát trước | ✅ | Spec có mục Quan sát. T001 đã quan sát trên VM trước khi code (được phép, Clarifications 2026-12-09) và ghi vào QUAN-SAT §6. |
| II. Golden | ✅ | SC-002 so từng byte với tệp Desktop làm cùng thao tác; chỉ thay GUID của đối tượng mới, có ghi rõ (R8). SC-004 mở trong Desktop 2.160. Không hard-code. |
| III. Native, không thư viện ngoài | ✅ | Chỉ Foundation. |
| IV. Dữ liệu và mạng | ✅ | Golden dựng từ nguồn `Financials` có sẵn trên VM, không mạng. Fixture chỉ đọc. Kết quả cổng ở `build/p3-out/`. TMDL là dữ liệu không tin cậy: khối lạ hay khoá trùng thì báo `issue` hoặc ghi cả tệp kèm thông báo (023), không đoán. |
| V. Hợp đồng trước, mỗi file một chủ | ✅ | Hợp đồng chốt sau T001, trước code. Một người làm tuần tự; thêm dòng đợt 024 vào `docs/phase-p3-ownership.tsv`. |

Kiểm lại sau Phase 1: không đổi. Thiết kế mở rộng bộ dựng và bộ đọc sẵn có, dùng lại bộ gộp 023.

## Cấu trúc dự án

### Tài liệu (đợt này)

```text
specs/024-pbip-tmdl-truy-van/
├── spec.md
├── plan.md              # tệp này
├── research.md          # R1–R8
├── data-model.md
├── quickstart.md
├── contracts/tmdl-expressions-contract.md
├── checklists/requirements.md
└── tasks.md             # /speckit-tasks
docs/phase-p-evidence/vm/pbip-params-steps/  # dự án Desktop sau từng thao tác (T001); 03-query-add = pbip-params
docs/phase-p-evidence/QUAN-SAT.md            # thêm §6
```

### Mã nguồn

```text
Sources/PBIXKit/TMDLWriter.swift               # expressions.tmdl, queryGroup, annotation mô hình (R2, R3)
Sources/PBIXKit/TMDLParser.swift               # TMDLModel.expressions/modelAnnotations/queryGroups; edits ra setQuery/dropQuery/setModelAnnotation (R5)
Sources/PBIXKit/ModelMetadata.swift            # đọc LineageTag và annotation của Expression (R2)
Sources/PBIXKit/Writing/ModelEdit.swift        # setQuery(previousName:) (R4)
Sources/PBIXKit/Writing/MetadataWriter.swift   # đổi tên dòng Expression tại chỗ, PBI_QueryOrder (R4)
Sources/PBIXKit/ModelMetadata+Edit.swift       # áp setQuery(previousName:) lên mô hình trong bộ nhớ (R4)
Sources/BIPro/Model/Edit/QueryApply.swift      # đổi tên dùng previousName thay drop + set (R4)
Sources/BIPro/Model/Build/ModelDefinition.swift  # init(tmdl:) dùng TMDLModel.expressions/modelAnnotations (R5)
Sources/BIPro/Shell/PBIPOpener.swift           # applyTMDL: chú thích BIPro_ không coi là thay đổi; hết bỏ qua expressions (R5)

Tests/PBIXKitTests/TMDLWriterExpressionsTests.swift   # MỚI: W1–W5, P1 vòng tròn
Tests/PBIXKitTests/ModelMetadataExpressionTests.swift # MỚI: LineageTag, annotation của Expression
Tests/PBIXKitTests/ModelEditQueryRenameTests.swift    # MỚI: setQuery(previousName:)
Tests/BIProTests/Model/QueryApplyTests.swift          # đổi tên dùng previousName
Tests/PBIXKitTests/TMDLParserTests.swift              # P2, P3
Tests/BIProTests/PhaseP3/PBIPQueryTMDLTests.swift     # MỚI: SC-001/SC-002 trên pbip-params, M1–M4, US3
Tests/BIProTests/PhaseP3/PBIPKeepTMDLTests.swift      # editsNotInTMDL → chứng minh tới TMDL (FR-010)
Tests/BIProTests/PhaseP3/PhaseP3GateTests.swift       # thêm dự án pbip-params cho cổng SC-004
```

**Quyết định cấu trúc:** bộ dựng, bộ đọc và thao tác mô hình nằm ở PBIXKit để test không cần app. BIPro chỉ đổi chỗ gọi: `QueryApply`, `ModelDefinition`, `PBIPOpener`.

## Rủi ro

| Rủi ro | Giảm thiểu |
|---|---|
| Thêm khối vào `TMDLWriter` làm đổi snapshot TMDL của khung TMDL (Phase E) và test `.pbix`. | Cập nhật expectation có chủ đích (R6). Chạy cả nhóm `TMDL` và golden nặng. |
| Dự án đã lưu bằng 0.5.x không có `expressions.tmdl` dù mô hình có tham số (do giới hạn cũ). Mở bằng bản mới thì B có khối mà O không có. | Bản 0.5.x ghi cả `cache.abf`. Khi mở, B dựng từ cache có khối, O thì không: TMDL thiếu truy vấn so với cache, nên `applyTMDL` ra `dropQuery` và xoá tham số. Luật: truy vấn có trong cache mà cả tệp `expressions.tmdl` vắng mặt thì coi tệp là "chưa có", không phải "đã xoá". Lưu lần sau sẽ tạo tệp. Có test riêng. |
| Desktop sắp lại thứ tự khối hoặc đổi `PBI_QueryOrder` khác giả định. | T001 đã đo: khối theo thứ tự tạo, `PBI_QueryOrder` theo QUAN-SAT §6. Hợp đồng đã chốt. |
| Đổi giá trị tham số làm Desktop đòi làm mới bảng dùng tham số. | Đó là hành vi Desktop (R7). Golden `Financials` không dùng tham số để đo cache còn nguyên. |
| Chú thích mô hình Desktop có mà BI Pro không đọc vào `modelAnnotations` (ví dụ giá trị nhiều dòng). | Bộ gộp giữ mục chỉ có ở O. Chú thích không đọc được thì không bao giờ ở B/N, nên không bị đụng tới. |

## Complexity Tracking

Không có vi phạm hiến pháp cần biện minh.
