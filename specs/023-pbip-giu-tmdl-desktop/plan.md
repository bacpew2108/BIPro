# Kế hoạch: `.pbip` giữ trọn TMDL của Desktop, theo dõi mô hình dùng chung

**Nhánh**: `023-pbip-giu-tmdl-desktop` | **Ngày**: 2026-12-08 | **Spec**: [spec.md](spec.md)

**Đầu vào**: `specs/023-pbip-giu-tmdl-desktop/spec.md` (người dùng đã duyệt 2026-12-08). Quan sát Desktop: [QUAN-SAT.md](../../docs/phase-p-evidence/QUAN-SAT.md) §2, §3b.

## Tóm tắt

1. **Giữ TMDL (US1):** thay cách gộp theo tệp của 0.5.1 bằng **gộp ba chiều theo cây mục TMDL** (`TMDLTextMerge`, PBIXKit).
   - Thay đổi BI Pro làm được tính bằng hiệu giữa bản BI Pro dựng ở mốc (B) và bản dựng lúc lưu (N), rồi áp lên chữ của dự án (O).
   - Mọi mục chỉ có ở O (`variation`, annotation, `ref`, thuộc tính model, chú thích) và kiểu xuống dòng CRLF giữ nguyên.
   - Sau khi gộp, đọc lại để kiểm ngữ nghĩa so với N. Gộp không được thì quay về ghi cả tệp như 0.5.1 và báo người dùng.
2. **Mô hình dùng chung (US2):** bộ theo dõi FSEvents và vân tay nhận nhiều thư mục, thêm thư mục mô hình ngoài khi `definition.pbir` trỏ ra ngoài. Banner và hộp hỏi ⌘S của 0.5.1 tự phủ phần này.
3. **Quan sát trước (T001, VM):** bốn điểm ở research R8, rồi cổng SC-003 trên Desktop 2.160.

Chi tiết quyết định ở [research.md](research.md).

## Bối cảnh kỹ thuật

**Ngôn ngữ/Phiên bản**: Swift 6 (Swift Package, macOS 15+).

**Phụ thuộc chính**: Foundation, CoreServices (FSEvents), CryptoKit (SHA-256 vân tay). Không có phụ thuộc mới.

**Lưu trữ**: thư mục dự án `.pbip`. Mô hình có thể nằm ngoài thư mục dự án (`byPath`).

**Test**:
- Swift Testing (`swift test --no-parallel`).
- Golden: bản chép `docs/phase-p-evidence/vm/pbip-desktop/`.
- Cổng `BIPRO_P3_GATE=1` sinh dự án đã sửa cho Desktop.

**Nền tảng**: macOS 15+, Apple Silicon.

**Loại dự án**: ứng dụng desktop (Swift Package nhiều module).

**Mục tiêu hiệu năng**:
- Gộp TMDL thêm < 100 ms cho dự án cỡ Nhom6 (vài chục tệp).
- Banner mô hình ngoài ≤ 10 s.

**Ràng buộc**:
- Ghi tệp nguyên tử như 0.5.1.
- Không ghi đè fixture gốc: `docs/phase-p-evidence/vm/*` chỉ đọc, test làm trên bản chép.
- Không đổi cách lưu `.pbix`/`.pbit`.

**Phạm vi**: 1 tệp nguồn mới (`TMDLTextMerge.swift`), sửa 4 tệp nguồn, 4 tệp test mới, cổng VM.

Không còn mục NEEDS CLARIFICATION. Bốn điểm chưa quan sát (research R8) được kiểm ở T001 trước khi viết code. Điểm nào khác giả định thì sửa plan trước.

## Kiểm Hiến pháp

*Cổng: phải qua trước Phase 0, kiểm lại sau Phase 1.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| I. Quan sát trước | ✅ | Spec mục Quan sát (đo trên golden `pbip-desktop`). Bốn điểm chưa thấy đánh `[SUY ĐOÁN]`, quan sát trên VM ở T001 trước khi code (được phép, Clarifications 2026-12-08), ghi QUAN-SAT §5. |
| II. Golden | ✅ | SC-001/SC-002 so từng byte với tệp Desktop. SC-003 mở trong Desktop 2.160, measure mới so số với Desktop. Không hard-code. |
| III. Native, không thư viện ngoài | ✅ | Chỉ Foundation, CoreServices, CryptoKit. |
| IV. Dữ liệu và mạng | ✅ | Không cần mạng. Fixture chỉ đọc, test chép sang thư mục tạm. Ra cổng ở `build/p3-out/`. Tệp TMDL là dữ liệu không tin cậy: khoá trùng hoặc cấu trúc lạ thì quay về đường an toàn, không đoán. |
| V. Hợp đồng trước, mỗi file một chủ | ✅ | Hợp đồng ở [contracts/tmdl-merge-contract.md](contracts/tmdl-merge-contract.md). Một người làm, tuần tự. Bảng sở hữu ở `docs/phase-p3-ownership.tsv`. |

Kiểm lại sau Phase 1: không đổi. Thiết kế chỉ thêm một module thuần chữ trong PBIXKit và mở rộng bộ theo dõi sẵn có.

## Cấu trúc dự án

### Tài liệu (đợt này)

```text
specs/023-pbip-giu-tmdl-desktop/
├── spec.md
├── plan.md              # tệp này
├── research.md          # R1–R8
├── data-model.md        # TMDLEntry, TMDLDocumentTree, TMDLMergeOutcome
├── quickstart.md
├── contracts/tmdl-merge-contract.md
├── checklists/requirements.md
└── tasks.md             # /speckit-tasks
docs/phase-p3-ownership.tsv  # bảng sở hữu tệp
```

### Mã nguồn

```text
Sources/PBIXKit/PBIP/TMDLTextMerge.swift        # MỚI: tách cây mục, gộp ba chiều, ghép chữ, kiểm ngữ nghĩa
Sources/PBIXKit/Writing/MetadataWriter.swift    # cấp LineageTag cho đối tượng mới còn thiếu (R2, nếu test cho thấy thiếu)
Sources/BIPro/DocumentState+PBIP.swift          # mergedTMDL → TMDLTextMerge; lastRewritten; vân tay nhiều gốc
Sources/BIPro/Report/Edit/DocumentActions.swift # hộp bipro.pbip.rewrittenFiles sau ⌘S
Sources/BIPro/Shell/PBIPFileWatcher.swift       # FSEvents + vân tay nhiều thư mục
Sources/BIPro/DesignSystem/AccessibilityID.swift
UITests/BIProUITests/Support/IDs.swift

Tests/PBIXKitTests/TMDLTextMergeTests.swift                 # bất biến tách/ghép, luật gộp, đổi tên, CRLF
Tests/BIProTests/PhaseP3/PBIPKeepTMDLTests.swift            # SC-001/SC-002 trên bản chép pbip-desktop
Tests/BIProTests/PhaseP3/PBIPExternalModelWatchTests.swift  # SC-004, FR-010
Tests/BIProTests/PhaseP3/PhaseP3GateTests.swift             # BIPRO_P3_GATE=1 → build/p3-out/gate/
```

**Quyết định cấu trúc:** phần gộp chữ nằm ở PBIXKit cạnh `PBIPReader`/`PBIPWriter` để test không cần app. Phần nối vào tài liệu và giao diện nằm ở BIPro như đợt 022.

## Rủi ro

| Rủi ro | Giảm thiểu |
|---|---|
| Mục chỉ có ở O tham chiếu đối tượng BI Pro vừa xoá (ví dụ `variation` trỏ quan hệ bị xoá), Desktop báo lỗi. | Kiểm ngữ nghĩa (R3) không bắt được tham chiếu trong mục O. Thêm luật: xoá một mục ở N thì bỏ mọi mục chỉ có ở O nhắc tới khoá đó (`relationship: <tên>`), và ghi test. Cổng SC-003 kiểm thêm. |
| Desktop xếp khối mới khác "sau mục đứng trước trong N". | T001 quan sát. Nếu khác thì đổi luật chèn trước khi code. |
| Tệp TMDL viết tay (thụt bằng dấu cách, khoá trùng). | Quay về ghi cả tệp + báo (FR-005), không đoán. |

## Complexity Tracking

Không có vi phạm hiến pháp cần biện minh.
