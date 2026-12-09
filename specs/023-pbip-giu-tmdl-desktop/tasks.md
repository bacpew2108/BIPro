---
description: "Danh sách việc: .pbip giữ trọn TMDL của Desktop, theo dõi mô hình dùng chung"
---

# Tasks: `.pbip` giữ trọn TMDL của Desktop, theo dõi mô hình dùng chung

**Đầu vào**: `specs/023-pbip-giu-tmdl-desktop/`: [spec.md](spec.md), [plan.md](plan.md), [research.md](research.md), [data-model.md](data-model.md), [contracts/tmdl-merge-contract.md](contracts/tmdl-merge-contract.md), [quickstart.md](quickstart.md).

**Test**: có, viết trước (CLAUDE.md: `/tdd` khi viết code). Mỗi việc test phải đỏ trước khi làm việc cài đặt tương ứng.

**Golden** (chỉ đọc, test làm trên bản chép qua `PhaseP2Fixtures.copyProject`): `docs/phase-p-evidence/vm/pbip-desktop/`.

## Định dạng: `[ID] [P?] [Story] Mô tả`

- **[P]**: làm song song được (khác tệp, không chờ việc chưa xong).
- **[Story]**: US1 giữ TMDL, US2 mô hình dùng chung.

---

## Phase 1: Chuẩn bị

**Mục đích**: quan sát Desktop trước khi code (constitution I, research R8).

- [X] T001 Lái VM Windows 11 (báo trước khi chiếm chuột, chụp cắt ảnh, dọn `C:\Users\bacpew\p23*` sau buổi) quan sát trên Desktop 2.160 bốn điểm ở research R8: (1) mở dự án có `definition.pbir` trỏ `byPath` ra ngoài thư mục gốc (mở được không, tiêu đề, lưu ghi vào đâu); (2) sửa `.tmdl` của mô hình ngoài khi Desktop đang mở (có banner không); (3) thêm measure rồi lưu (khối mới nằm ở đâu, có `lineageTag` không); (4) đổi `formatString` một measure rồi lưu (Desktop đổi những dòng nào). Ghi vào `docs/phase-p-evidence/QUAN-SAT.md` §5, lưu tệp mẫu vào `docs/phase-p-evidence/vm/pbip-023/`
- [X] T002 Đối chiếu kết quả T001 với giả định của spec/plan (luật chèn khối mới R1, `lineageTag` R2, banner mô hình ngoài R7). Sửa `specs/023-pbip-giu-tmdl-desktop/spec.md`, `plan.md` và `research.md` nếu khác; bỏ nhãn `[SUY ĐOÁN]` cho điểm đã thấy

**Checkpoint**: mọi điểm `[SUY ĐOÁN]` của spec đã quan sát hoặc ghi lý do giữ nhãn.

---

## Phase 2: Nền tảng (chặn US1)

**Mục đích**: tách và ghép cây mục TMDL đúng từng byte (data-model `TMDLEntry`, `TMDLDocumentTree`).

- [X] T003 [P] Test tách rồi ghép trả đúng từng byte cho mọi tệp `.tmdl` của `pbip-desktop` (CRLF), cho bản LF, tệp có biểu thức nhiều dòng có dòng trống (T065 đợt 022), tệp có `///`, tệp không có dòng trống cuối; kiểm khoá mục (`measure 'Total Sales'`, `lineageTag`, `ref table …`, `variation Variation`, `source`) và `lineageTag` của mục trong `Tests/PBIXKitTests/TMDLTextMergeTests.swift`
- [X] T004 Cài `TMDLDocumentTree.parse(_:)` và `render()` (mục, phần dẫn, đầu mục + phần nối, mục con, dòng trống cuối, kiểu xuống dòng) trong `Sources/PBIXKit/PBIP/TMDLTextMerge.swift`

**Checkpoint**: T003 xanh.

---

## Phase 3: US1 — Sửa mô hình mà không làm hỏng TMDL của Desktop (Priority: P1) 🎯 MVP

**Mục tiêu**: lưu chỉ đổi dòng của đối tượng bị sửa; mọi phần khác trùng byte Desktop (FR-001–FR-006, FR-011).

**Kiểm độc lập**: bản chép `pbip-desktop`, thêm measure, lưu: chỉ khối measure mới xuất hiện trong `tables/Financials.tmdl`, tệp khác trùng byte.

### Gộp một tệp

- [X] T005 [US1] Test luật gộp (research R1) trong `Tests/PBIXKitTests/TMDLTextMergeTests.swift`:
  - bất biến của hợp đồng: `merge(O, B, B) == O`, `merge(B, B, N) == N`;
  - mục B == N lấy của O;
  - đổi thuộc tính lá (`formatString`) chỉ thay dòng đó;
  - đổi biểu thức một dòng và nhiều dòng;
  - thêm mục chèn sau mục đứng trước theo luật đã chốt ở T002;
  - xoá mục bỏ cả phần dẫn;
  - mục chỉ có ở O giữ nguyên (`variation`, annotation, `ref table` bảng ngày);
  - dòng chèn dùng CRLF khi O dùng CRLF, LF khi O dùng LF;
  - mục B không có ở O ném `unlocatable`, khoá trùng ném `duplicateKey`.
- [X] T006 [US1] Cài `TMDLTextMerge.merge(original:base:new:)` trong `Sources/PBIXKit/PBIP/TMDLTextMerge.swift`
- [X] T007 [US1] Test đổi tên theo `lineageTag`: measure đổi tên được sửa tại chỗ, giữ annotation riêng của O; bảng đổi tên thì `tables/Cũ.tmdl` gộp sang `tables/Mới.tmdl` và tệp cũ bị bỏ, trong `Tests/PBIXKitTests/TMDLTextMergeTests.swift`
- [X] T008 [US1] Cài ghép mục và tệp theo `lineageTag` trong `Sources/PBIXKit/PBIP/TMDLTextMerge.swift`
- [X] T009 [US1] Test mục chỉ có ở O nhắc tới đối tượng N đã xoá bị bỏ theo (ví dụ `variation` có `relationship: <tên>` khi quan hệ bị xoá; plan mục Rủi ro) trong `Tests/PBIXKitTests/TMDLTextMergeTests.swift`
- [X] T010 [US1] Cài luật bỏ mục O tham chiếu đối tượng đã xoá trong `Sources/PBIXKit/PBIP/TMDLTextMerge.swift`

### Gộp cả dự án

- [X] T011 [US1] Test `mergeProject` trong `Tests/PBIXKitTests/TMDLTextMergeTests.swift`:
  - kiểm ngữ nghĩa R3: gộp lệch N thì quay về N, `reason = semanticMismatch`;
  - `unlocatable` thì quay về N;
  - tệp được giữ gộp lỗi thì giữ O, `keptProjectText = true`;
  - tệp không đổi (B == N) trả O nguyên byte;
  - tệp mới hoàn toàn theo kiểu xuống dòng đa số của dự án (R4);
  - tệp có ở B mà không có ở N thì bỏ.
- [X] T012 [US1] Cài `TMDLTextMerge.mergeProject(project:base:new:protected:)` và `TMDLMergeOutcome` trong `Sources/PBIXKit/PBIP/TMDLTextMerge.swift`

### Nối vào lưu dự án

- [X] T013 [P] [US1] Test `lineageTag` cho đối tượng mới sau khi lưu (R2): measure, cột tính toán, bảng tính toán, phân cấp và cấp phân cấp. Mỗi loại phải có `lineageTag` GUID trong TMDL đọc lại từ `.pbix` vừa lưu. Đặt trong `Tests/BIProTests/PhaseP3/PBIPKeepTMDLTests.swift`
- [X] T014 [US1] Cấp `LineageTag` GUID chữ thường cho loại nào T013 thấy thiếu, như measure ở `MetadataWriter.swift:110`, trong `Sources/PBIXKit/Writing/MetadataWriter.swift`
- [X] T015 [US1] Test SC-001/SC-002 trên bản chép `pbip-desktop` (mở bằng `PBIPOpener`, sửa qua `modelEditor`, `saveToPBIPProject`) trong `Tests/BIProTests/PhaseP3/PBIPKeepTMDLTests.swift`:
  - thêm, sửa biểu thức, sửa `formatString`, xoá, đổi tên measure: chỉ các dòng của measure đó đổi, `lineageTag`/`variation`/CRLF còn;
  - đổi định dạng cột;
  - thêm quan hệ: chỉ `relationships.tmdl` thêm khối;
  - các tệp khác trùng byte bản gốc;
  - lưu không sửa: 0 tệp đổi;
  - sửa tệp được giữ (đợt 022): thay đổi được chèn vào chữ dự án;
  - mỗi loại sửa còn lại của FR-003 một ca: cột tính toán, bảng tính toán, phân cấp, thêm/xoá/đổi tên bảng, truy vấn/tham số, vai trò, nhóm tính toán, annotation mô hình. Mỗi ca chỉ đổi dòng liên quan, hoặc quay về ghi cả tệp kèm báo (FR-005) và ghi rõ lý do trong test.
- [X] T016 [US1] Đổi `DocumentState.mergedTMDL` sang `TMDLTextMerge.mergeProject`, thêm `PBIPAttachment.lastRewritten`; giữ chữ ký cũ cho test đợt 022. Sửa trong `Sources/BIPro/DocumentState+PBIP.swift`
- [X] T017 [US1] Sau ⌘S, nếu `lastRewritten` khác rỗng thì hiện hộp `bipro.pbip.rewrittenFiles` (song ngữ, nút `.close`) liệt kê tệp và lý do. Sửa trong `Sources/BIPro/Report/Edit/DocumentActions.swift`; thêm mã vào `Sources/BIPro/DesignSystem/AccessibilityID.swift` (cả danh mục) và `UITests/BIProUITests/Support/IDs.swift`; thêm dòng vào `docs/ui-test/COVERAGE.tsv` và `specs/017-i-ui-test-xcode/contracts/accessibility-identifiers.md`; kiểm bằng `python3 scripts/ui_coverage.py check` (FR-011)

**Checkpoint**: T003, T005, T007, T009, T011, T013, T015 xanh; test `.pbip` của đợt 022 vẫn xanh.

---

## Phase 4: US2 — Biết khi mô hình dùng chung bị sửa bên ngoài (Priority: P2)

**Mục tiêu**: banner và hộp hỏi ⌘S phủ cả mô hình ngoài thư mục dự án (FR-007–FR-010).

**Kiểm độc lập**: dự án có mô hình ngoài; sửa `.tmdl` của mô hình bằng tiến trình khác thì `checkPBIPFolder()` bật cờ, ⌘S ném `PBIPSaveError.externalChanges`.

- [X] T018 [US2] Test vân tay nhiều gốc trong `Tests/BIProTests/PhaseP3/PBIPExternalModelWatchTests.swift`. Dùng dự án có mô hình ngoài (dựng như `PBIPProjectTests.keepsExternalModelReference`), gắn vào `DocumentState`:
  - sửa `definition/tables/*.tmdl` của mô hình ngoài thì bật cờ;
  - sửa tệp lạ cạnh mô hình, hoặc tệp trong `.pbi/`, thì không bật (FR-010);
  - 10 lần `saveToPBIPProject` liên tiếp không bật (FR-008, SC-004);
  - ⌘S sau khi mô hình ngoài đổi thì ném `externalChanges` (FR-009).
- [X] T019 [US2] Cài `PBIPFingerprint.take(roots:previous:)`, `PBIPFingerprint.scopes(for:pbipURL:)` (thêm mô hình ngoài khi có `externalModelReference`) và giữ bản cũ chuyển tiếp, trong `Sources/BIPro/Shell/PBIPFileWatcher.swift`; dùng ở `checkPBIPFolder`/`saveToPBIPProject` trong `Sources/BIPro/DocumentState+PBIP.swift`
- [X] T020 [US2] Test FSEvents nhiều thư mục: sửa tệp trong thư mục mô hình ngoài 10 lần, lần nào callback cũng trong ≤ 10 s (SC-004, kiểu `PBIPWatcherTests`), trong `Tests/BIProTests/PhaseP3/PBIPExternalModelWatchTests.swift`
- [X] T021 [US2] Cài `PBIPFileWatcher(rootURLs:latency:onChange:)` (giữ `init(rootURL:)` chuyển tiếp) trong `Sources/BIPro/Shell/PBIPFileWatcher.swift`; `attachPBIPProject` theo dõi thêm thư mục mô hình ngoài trong `Sources/BIPro/DocumentState+PBIP.swift`
- [X] T022 [US2] Test áp dụng thay đổi ngoài nạp lại mô hình ngoài (đổi tên measure trong `.tmdl` ngoài → `applyExternalPBIPChanges` thấy tên mới) và mô hình ngoài bị xoá thì báo lỗi rõ đường dẫn, trong `Tests/BIProTests/PhaseP3/PBIPExternalModelWatchTests.swift`; sửa `Sources/BIPro/DocumentState+PBIP.swift` nếu đỏ

**Checkpoint**: T018, T020, T022 xanh.

---

## Phase 5: Cổng và hoàn thiện

- [X] T023 Bộ sinh cổng `BIPRO_P3_GATE=1` trong `Tests/BIProTests/PhaseP3/PhaseP3GateTests.swift`: chép `pbip-desktop`, thêm measure `Test Measure = [Total Sales] * 2`, đổi `formatString` của `Total Profit`, rồi lưu. Ghi ra `build/p3-out/gate/` kèm `CHECKLIST.md` (mục kiểm SC-003) và số đo BI Pro của measure mới
- [X] T024 Lái VM chạy cổng SC-003: mở `build/p3-out/gate/` bằng Desktop 2.160 và kiểm:
  - không lỗi, không dải "cần làm mới";
  - Financials có dữ liệu, cột Date có phân cấp ngày;
  - measure mới cùng số với BI Pro (DAX Query View).

  Lưu tiếp trong Desktop, so `git diff` với bản BI Pro. Ghi kết quả vào `docs/phase-p-evidence/gate/KET-QUA.md` và dọn VM.
- [X] T025 Cập nhật `docs/phase-p-evidence/QUAN-SAT.md` §5 theo cổng; bỏ `[SUY ĐOÁN]` còn lại trong spec nếu đã thấy
- [X] T026 SC-005: `swift test --no-parallel` toàn bộ, golden nặng (`BIPRO_HEAVY=1 … --filter "Nhom6|ORA|VIS|…"`), `swift build` 0 cảnh báo, `python3 scripts/ui_coverage.py check` 0 pending
- [X] T027 Cập nhật `docs/STATE.md` (tiến độ, số đo, giới hạn còn lại)

---

## Phụ thuộc và thứ tự

- **Phase 1** (T001–T002) trước mọi việc code: luật chèn và `lineageTag` có thể đổi theo quan sát.
- **Phase 2** (T003–T004) chặn US1. US2 không phụ thuộc Phase 2.
- **US1:**
  - T005 → T006 → T007 → T008 → T009 → T010 → T011 → T012 (cùng tệp, tuần tự).
  - T013 → T014 độc lập với chuỗi trên.
  - T015 cần T012 và T014; T016 cần T015 đỏ; T017 cần T016.
- **US2:** T018 → T019 → T020 → T021 → T022. Có thể làm sau Phase 1, song song với US1 vì khác tệp, trừ `DocumentState+PBIP.swift`, nên làm sau T016 để tránh đụng tệp.
- **Phase 5** sau US1 và US2.

### Song song

- T003 và T013 khác tệp, làm cùng lúc được.
- T018/T020 (test US2) viết được song song với chuỗi T005–T012 (PBIXKit).

## Chiến lược

1. **MVP = US1** (Phase 1–3): giải quyết giới hạn gây hại nhất (mất cấu hình Desktop, `git diff` cả tệp). Cổng T023–T024 chạy được ngay sau US1.
2. **US2** thêm phần theo dõi mô hình ngoài, không đổi đường lưu.
3. Mỗi checkpoint chạy test liên quan; T026 chạy đủ bộ một lần cuối.
