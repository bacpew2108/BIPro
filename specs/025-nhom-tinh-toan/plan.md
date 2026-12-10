# Kế hoạch: Nhóm tính toán thật như Power BI Desktop

**Nhánh**: `025-nhom-tinh-toan` | **Ngày**: 2026-12-10 | **Spec**: [spec.md](spec.md)

**Đầu vào**: `specs/025-nhom-tinh-toan/spec.md` (người dùng duyệt 2026-12-10). Nền:
- trình soạn và hàm DAX của Phase L (L4-03);
- cơ chế gộp TMDL của đợt 023;
- bộ ghi và bộ đọc truy vấn của đợt 024.

## Tóm tắt

1. **Quan sát trước (T001, VM).** Dựng golden Desktop cho cả `.pbip` và `.pbix`:
   - nhóm tính toán nhiều mục, có chuỗi định dạng động, hai nhóm khác precedence;
   - từng thao tác sửa, xoá mục, xoá nhóm;
   - trả lời No ở câu hỏi implicit measures;
   - truy vấn DAX golden.

   Chốt hợp đồng trước khi code (R1).
2. **Ghi `.pbix` (US1).** `.upsertCalculationGroup` và `.deleteCalculationGroup` không còn ghi chú thích `BIPro_CalculationGroups`. PBIXKit làm trọn một thao tác:
   - thêm hoặc thay bảng, dữ liệu hai cột dựng từ các mục;
   - đánh dấu bảng là nhóm tính toán: dòng `CalculationGroup`/`CalculationItem`/`FormatStringDefinition`, phân vùng loại nhóm tính toán, cột `Name`/`Ordinal`;
   - bỏ bảng khỏi `PBI_QueryOrder`;
   - thêm `PBI_ProTooling`.

   Cách làm theo mẫu `addCalculatedTable` + `markCalculatedTable` sẵn có (R2, R3). Thêm thao tác `.setDiscourageImplicitMeasures` (R7).
3. **Ghi TMDL (US1).** `TMDLWriter` ghi khối `calculationGroup`, cột và `partition … = calculationGroup` đúng golden (R4). Gộp ba chiều của 023 đưa thay đổi vào chữ dự án.
4. **Đọc (US2).**
   - `ModelMetadata` đọc tên cột nhóm theo `SourceColumn = Name`, không theo cột hiện đầu tiên (R6).
   - `TMDLParser` đọc khối `calculationGroup` thành trường riêng. `edits(old:new:)` ra `.upsertCalculationGroup`.
   - `ModelDefinition(tmdl:)` và `ModelBuilder` dựng nhóm tính toán khi không có cache (R5).
5. **Chuyển dạng cũ (US3).** Lần lưu kế tiếp chèn thao tác chuyển: mỗi nhóm trong chú thích cũ thành `.upsertCalculationGroup`, rồi xoá chú thích (R8).
6. **Trình soạn.** Đổi tên mặc định giống Desktop và thêm câu hỏi implicit measures (R7).
7. **Cổng SC-002.** Desktop 2.160 mở `.pbix` và `.pbip` do BI Pro lưu.

Chi tiết quyết định ở [research.md](research.md); hợp đồng ở [contracts/calcgroup-contract.md](contracts/calcgroup-contract.md).

## Bối cảnh kỹ thuật

**Ngôn ngữ/Phiên bản**: Swift 6 (Swift Package, macOS 15+).

**Phụ thuộc chính**: Foundation, SwiftUI (trình soạn). Không có phụ thuộc mới.

**Lưu trữ**:
- `.pbix`: bảng `CalculationGroup`, `CalculationItem`, `FormatStringDefinition`, `Table`, `Partition`, `Column`, `Annotation`, `Model` trong `metadata.sqlitedb`, cộng dữ liệu VertiPaq của bảng nhóm.
- `.pbip`: `definition/tables/<Nhóm>.tmdl`, `definition/model.tmdl`, `.pbi/cache.abf`.

**Test**:
- Swift Testing (`swift test --no-parallel`).
- Golden: `docs/phase-p-evidence/vm/pbip-calcgroup/` (đã có) và `docs/phase-p-evidence/vm/calcgroup-steps/NN-…/` (T001: dự án `.pbip` có `.pbi/cache.abf` và tệp `.pbix` sau từng thao tác).
- Golden DAX trong test nặng (`BIPRO_HEAVY=1`); cổng `BIPRO_P3_GATE=1`.

**Nền tảng**: macOS 15+, Apple Silicon.

**Loại dự án**: ứng dụng desktop (Swift Package nhiều module).

**Mục tiêu hiệu năng**: không đổi; nhóm tính toán vài chục mục, ghi < 100 ms.

**Ràng buộc**:
- Fixture `docs/phase-p-evidence/vm/*` và `~/Downloads` chỉ đọc; test làm trên bản chép.
- Không đổi luật gộp của 023.
- Không đổi ngữ nghĩa engine DAX đã có, chỉ sửa chỗ golden chỉ ra lệch.

**Phạm vi**: không có tệp nguồn mới ngoài test. Sửa khoảng 14 tệp nguồn, thêm 4 tệp test, sửa khoảng 4 tệp test, thêm golden VM.

Không còn mục NEEDS CLARIFICATION. Các điểm Desktop chưa quan sát được ghi `[SUY ĐOÁN]` trong hợp đồng và chốt ở T001 trước khi code phần đó.

## Kiểm Hiến pháp

*Cổng: phải qua trước Phase 0, kiểm lại sau Phase 1.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| I. Quan sát trước | ✅ | Spec có mục Quan sát. Golden `pbip-calcgroup` đã có. T001 quan sát `.pbix` và các thao tác còn thiếu trên VM trước khi code (được phép, Clarifications 2026-12-10). Ghi vào QUAN-SAT §7. Điểm chưa quan sát được đánh dấu `[SUY ĐOÁN]`. |
| II. Golden | ✅ | SC-001 so từng byte với tệp Desktop làm cùng thao tác (chỉ thay GUID mới). SC-003 chạy truy vấn DAX golden đo ở DAX query view, so theo §5.3. SC-002 mở trong Desktop 2.160. Không hard-code. |
| III. Native, không thư viện ngoài | ✅ | Foundation và SwiftUI. |
| IV. Dữ liệu và mạng | ✅ | Golden dựng từ `Financials` có sẵn trên VM, không mạng. Fixture chỉ đọc. Kết quả cổng ở `build/p3-out/`. Dữ liệu TMDL/`.pbix` không tin cậy: khối lạ hay mục trùng tên thì báo issue hoặc lỗi, không đoán. |
| V. Hợp đồng trước, mỗi file một chủ | ✅ | Hợp đồng chốt sau T001, trước code. Một người làm tuần tự; thêm dòng đợt 025 vào `docs/phase-p3-ownership.tsv`. |

Kiểm lại sau Phase 1: không đổi. Thiết kế dùng lại mẫu bảng tính toán, bộ gộp 023 và bộ đọc 024.

## Cấu trúc dự án

### Tài liệu (đợt này)

```text
specs/025-nhom-tinh-toan/
├── spec.md
├── plan.md              # tệp này
├── research.md          # R1–R10
├── data-model.md
├── quickstart.md
├── contracts/calcgroup-contract.md
├── checklists/requirements.md
└── tasks.md             # /speckit-tasks
docs/phase-p-evidence/vm/calcgroup-steps/   # dự án .pbip (kèm cache) và .pbix Desktop sau từng thao tác (T001)
docs/phase-p-evidence/QUAN-SAT.md           # thêm §7
```

### Mã nguồn

```text
Sources/PBIXKit/ModelMetadata.swift              # tên cột theo SourceColumn = Name; cờ nhóm dạng cũ (R6, R8)
Sources/PBIXKit/Writing/ModelEdit.swift          # setDiscourageImplicitMeasures; convertLegacyCalculationGroups (R7, R8)
Sources/PBIXKit/Writing/MetadataWriter.swift     # upsert/delete nhóm thật: bảng + đánh dấu, PBI_QueryOrder, PBI_ProTooling (R2)
Sources/PBIXKit/Writing/TableMetadataWriter.swift  # markCalculationGroup: CalculationGroup/Item/FormatStringDefinition, Partition, Column (R2)
Sources/PBIXKit/Writing/PBIXWriter.swift         # kiểm sau ghi: nhóm có đủ mục, chú thích cũ đã bỏ (R2)
Sources/PBIXKit/ModelMetadata+Edit.swift         # áp các thao tác lên mô hình trong bộ nhớ (R3)
Sources/PBIXKit/TMDLWriter.swift                 # khối calculationGroup, cột, partition = calculationGroup (R4)
Sources/PBIXKit/TMDLParser.swift                 # đọc calculationGroup; edits ra upsertCalculationGroup (R5)
Sources/BIPro/Model/Build/ModelDefinition.swift  # init(tmdl:) mang nhóm tính toán (R5)
Sources/BIPro/Model/Build/ModelBuilder.swift     # dựng bảng nhóm + đánh dấu khi không có cache (R5)
Sources/BIPro/Model/Edit/ModelEditor+PhaseL.swift  # chỉ gửi upsert/delete (+ discourage); bỏ addTable/updateColumn tự làm (R3)
Sources/BIPro/Panes/CalculationGroupEditor.swift   # tên mặc định Desktop, câu hỏi implicit measures (R7)
Sources/BIPro/Report/Edit/DocumentSaver.swift    # chèn thao tác chuyển dạng cũ trước khi lưu (R8)

Tests/PBIXKitTests/CalculationGroupWriterTests.swift   # MỚI: .pbix dòng TOM, PBI_QueryOrder, PBI_ProTooling, xoá nhóm
Tests/PBIXKitTests/TMDLCalculationGroupTests.swift     # MỚI: ghi/đọc khối calculationGroup, vòng tròn
Tests/BIProTests/PhaseP3/PBIPCalcGroupTests.swift      # MỚI: SC-001 trên 03-query-add + calcgroup-steps, US2 không cache, thay đổi ngoài
Tests/BIProTests/Model/CalculationGroupLegacyTests.swift  # MỚI: US3 chuyển dạng cũ
Tests/DAXEngineTests/CalculationGroupDAXTests.swift    # thêm golden T001 (nặng)
Tests/BIProTests/PhaseL/PhaseLDot4ModelingTests.swift  # đổi kỳ vọng cách lưu (FR-011)
Tests/BIProTests/PhaseP3/PBIPKeepTMDLTests.swift       # test chú thích BIPro_CalculationGroups → chứng minh dạng thật (FR-011)
Tests/BIProTests/PhaseP3/PhaseP3GateTests.swift        # thêm .pbix và .pbip nhóm tính toán cho cổng SC-002
```

**Quyết định cấu trúc:** cách lưu nhóm tính toán nằm trọn trong PBIXKit, sau hai thao tác `.upsertCalculationGroup` và `.deleteCalculationGroup`. Test được không cần app. App chỉ gửi định nghĩa nhóm, không tự dựng bảng.

## Rủi ro

| Rủi ro | Giảm thiểu |
|---|---|
| Desktop cần dữ liệu VertiPaq của bảng nhóm ở dạng khác bảng nạp (hoặc không cần), làm Desktop báo lỗi khi mở `.pbix`. | T001 đọc `.pbix` Desktop bằng bộ đọc ABF sẵn có: so `StorageFolder`, `ColumnStorage`, số dòng. Hợp đồng chốt theo đó. Cổng SC-002 mở thật trong Desktop. |
| Mã loại phân vùng và cột `SourceColumn` khác giả định (`Type = 7`). | Ghi `[SUY ĐOÁN]` tới khi T001 đọc `metadata.sqlitedb` của golden `.pbix`. |
| Đổi cách lưu làm lệch các test Phase L (L4-03) và snapshot TMDL. | Cập nhật kỳ vọng có chủ đích (FR-011). Chạy nhóm `PhaseL`, `TMDL` và golden nặng. |
| Chuyển dạng cũ đụng tệp người dùng khi họ chỉ mở rồi lưu. | Đã chốt ở clarify. Mở không đánh dấu tài liệu đã sửa; chỉ đổi ở lần ⌘S người dùng chủ động. Ghi vào STATE và ghi chú phát hành. |
| Desktop tự thêm `discourageImplicitMeasures` khi tạo nhóm, làm visual đang dùng cột gộp ngầm hỏng. | Đó là hành vi Desktop: hỏi trước (FR-004). T001 ghi Desktop làm gì với visual cũ, BI Pro làm theo. |
| Thay đổi ngoài tới khối `calculationGroup` khi có cache phải dựng lại dữ liệu bảng nhóm. | Áp bằng `.upsertCalculationGroup`; thao tác này tự dựng lại dữ liệu từ các mục. |

## Complexity Tracking

Không có vi phạm hiến pháp cần biện minh.
