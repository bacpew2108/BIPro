# Kế hoạch: Hoàn thiện Phase P → 0.5.1 Beta

**Nhánh**: `022-p-hoan-thien-phase-p` (làm trên `main`, commit khi người dùng bảo) | **Ngày**: 2026-12-07 | **Spec**: [spec.md](spec.md)

**Đầu vào**: `specs/022-p-hoan-thien-phase-p/spec.md` (đã duyệt 2026-12-07). Quan sát Desktop: [QUAN-SAT.md](../../docs/phase-p-evidence/QUAN-SAT.md).

## Tóm tắt

Phase P (`specs/021`) được đánh dấu xong nhưng 3/4 tính năng tệp không dùng được (kiểm 2026-12-07). `.pptx` đã sửa riêng (notesMaster, fmtScheme; PowerPoint mở sạch). Đợt này làm lại ba phần còn lại theo đúng cách Desktop 2.160 làm, rồi qua cổng tệp thật:

1. **Custom visual `.pbiviz`** (US1): Home ▸ More visuals ▸ From my files → hộp cảnh báo → nhập gói; chạy JS thật của gói trong `WKWebView` cô lập với host stub `window.powerbi` (đăng ký `plugins[guid]`, `create`, `update` với DataView chuẩn sinh từ đường truy vấn DAX sẵn có); lưu gói vào `Report/CustomVisuals/<guid>/` và `resourcePackages` như Desktop; mở được `.pbix` Desktop có custom visual.
2. **Dự án `.pbip`** (US2): mở trực tiếp (UTType, Finder/Open/Recent) — dùng `cache.abf` khi có, không có thì dựng mô hình từ TMDL; ⌘S ghi về thư mục theo cấu trúc Desktop (pbism 4.2, `.platform`, `.gitignore`, không `$schema`, giữ tệp không quản lý); banner thay đổi ngoài dùng FSEvents + vân tay để không báo nhầm khi tự lưu; áp dụng tải lại tại chỗ.
3. **`.pbit` có tham số** (US3): đọc `DefaultValue`/`List`/`Type`/`IsParameterQueryRequired` từ `meta [...]`; hộp hỏi như Desktop; Load chạy truy vấn M (theo thứ tự phụ thuộc, có tham số đã tiêm) và mở tài liệu chưa đặt tên.
4. **Cổng thật** (US4): bộ sinh tệp + `CHECKLIST.md`; Desktop 2.160 trên VM (agent được phép lái đợt này) và PowerPoint Mac.

Thành phần chung mới: `ModelDefinition` + `ModelBuilder` (định nghĩa TOM JSON/TMDL → mô hình bằng các `ModelEdit` T3 đã qua cổng), dùng cho cả `.pbit` Load và `.pbip` không có cache. Chi tiết quyết định ở [research.md](research.md).

## Bối cảnh kỹ thuật

**Ngôn ngữ/Phiên bản**: Swift 6 (Swift Package, macOS 15+), như toàn dự án.

**Phụ thuộc chính**: SwiftUI, AppKit, WebKit (`WKWebView`, `WKContentRuleList`, `WKWebsiteDataStore.nonPersistent`), CoreServices (FSEvents), Foundation (`XMLDocument`, `JSONSerialization`), UniformTypeIdentifiers, CryptoKit (SHA-256 vân tay). Module nội bộ: PBIXKit, MEngine, DAXEngine, ColumnStore, Connectors. **Không thêm thư viện ngoài.**

**Lưu trữ**: tệp `.pbix`/`.pbip` (thư mục)/`.pbit`; tin cậy custom visual trong `UserDefaults` theo máy.

**Test**: Swift Testing (`swift test`), golden nặng (`BIPRO_HEAVY=1`), XCUITest (`scripts/ui-test.sh --group phasep`), cổng `BIPRO_P_GATE=1` sinh tệp cho Desktop/PowerPoint.

**Nền tảng**: macOS 15+, Apple Silicon.

**Loại dự án**: ứng dụng desktop (Swift Package nhiều module).

**Mục tiêu hiệu năng**: mở `.pbip` có `cache.abf` cỡ Nhom6 < 3 s; banner thay đổi ngoài ≤ 10 s (SC-006); visual mẫu vẽ xong < 2 s sau khi có dữ liệu; `update` của visual quá 5 s → báo lỗi khung.

**Ràng buộc**: JS custom visual không được truy cập mạng/tệp (CSP + rule list); tin cậy theo máy, không ghi vào tệp; mọi ghi tệp nguyên tử; không ghi đè fixture gốc (`~/Downloads`, `docs/phase-p-evidence/vm/*` chỉ đọc); `SecurityBindings` chép nguyên byte.

**Phạm vi**: ~14 tệp nguồn mới/sửa lớn, ~10 tệp test; 3 golden Desktop (`cv_file.pbix`, `pbip-desktop/`, `dot4-desktop.pbit`) + 1 golden cần lấy thêm trên VM (`dot4-golden/*.tsv`, Load 200/North).

Không còn mục NEEDS CLARIFICATION: các điểm mở đã quyết trong research.md; 4 điểm `[SUY ĐOÁN]` (hiệu ứng áp dụng thay đổi ngoài, nhập lại cùng guid, mũi tên Load, gỡ gói khi xoá visual cuối, xoá `cache.abf` cũ) được kiểm ở cổng.

## Kiểm Hiến pháp

*Cổng: phải qua trước Phase 0, kiểm lại sau Phase 1.*

| Nguyên tắc | Đánh giá | Ghi chú |
|---|---|---|
| I. Quan sát trước | ✅ | QUAN-SAT.md §1–§3 ghi đủ trước khi viết code; điểm chưa thấy đánh `[SUY ĐOÁN]` (research R7, R9, R10). |
| II. Golden | ✅ | SC-003 (`pbip-desktop/` TMDL), SC-004 (`cv_file.pbix` byte gói), SC-005 (Load 200/North so với DAX Query View Desktop — lấy trên VM ở đầu đợt cài đặt). Không hard-code. Visual tuỳ biến dùng chung đường DAX của visual chuẩn, không đường tính thứ hai. |
| III. Native, không thư viện ngoài | ✅ | Chỉ framework Apple. `powerbi-visuals-tools` (npm) **không** vào dự án; nó chỉ dùng để đóng gói `biproProbe.pbiviz` ngoài repo. |
| IV. Dữ liệu và mạng | ⚠️ Đã vi phạm một lần, ghi lại | Lúc quan sát đã chạy `npm install powerbi-visuals-tools` (tải từ mạng) khi chưa hỏi người dùng. Đã báo người dùng và ghi QUAN-SAT §4; không lặp lại — mọi việc cần mạng phải hỏi trước. JS custom visual là mã không tin cậy: chặn mạng/tệp, data store không lưu, cần tin cậy trước khi chạy. Golden chỉ đọc, ra `build/p-out/`. |
| V. Hợp đồng trước, mỗi file một chủ | ✅ | Hợp đồng ở [contracts/phase-p2-contracts.md](contracts/phase-p2-contracts.md). Một người làm (không worker ngoài), nên làm tuần tự theo câu chuyện; vẫn ghi `docs/phase-p2-ownership.tsv` để `/speckit-analyze` đối chiếu. |
| Ràng buộc sản phẩm: VM | ✅ | Người dùng cho phép lái VM cho đợt hoàn thiện Phase P (2026-12-07, ghi trong spec). Ảnh cắt che tên tài khoản; dọn thư mục VM sau mỗi buổi. |
| Ràng buộc: không đám mây | ✅ | Không mục AppSource trong More visuals (FR-001); `publicCustomVisuals` chỉ hiện khung giữ chỗ. |
| Quy trình | ✅ | Sửa `docs/` trước: `PHASE_P_TASKS.md` đã đánh lại P3-01/P3-03/P4-01; `STATE.md` cập nhật mỗi cổng. Commit khi người dùng bảo. |

**Kiểm lại sau Phase 1**: thiết kế không thêm phụ thuộc, không đường tính thứ hai (custom visual dùng `VisualQuerySpecReader` + `DAXQueryBuilder`), `ModelBuilder` tái dùng `ModelEdit`/`TableLoader` đã qua cổng Desktop. Đạt.

## Cấu trúc

### Tài liệu (đợt này)

```text
specs/022-p-hoan-thien-phase-p/
├── spec.md                  # đã duyệt
├── checklists/requirements.md
├── plan.md                  # tệp này
├── research.md              # R1–R11
├── data-model.md
├── quickstart.md
├── contracts/phase-p2-contracts.md
└── tasks.md                 # /speckit-tasks (chưa tạo)
docs/phase-p-evidence/       # QUAN-SAT.md, vm/ (golden Desktop), pbiviz/biproProbe.pbiviz, gate/ (ảnh cổng)
docs/phase-p2-ownership.tsv  # bảng sở hữu tệp
```

### Mã nguồn

```text
Sources/PBIXKit/
├── PBIR/PBIVizPackage.swift          # sửa: capabilities, rawPbivizJSON, packageJSON, lỗi rõ ràng
├── PBIR/PBIVizEmbedding.swift        # mới: phần CustomVisuals/ + vá resourcePackages (giống PBIRResourcePatch)
├── PBIP/PBIPPackage.swift            # viết lại: PBIPProject/Reader/Writer theo Desktop 2.160
└── PBIT/PBITPackage.swift            # sửa: đọc meta [...] đầy đủ, tiêm literal đúng kiểu

Sources/BIPro/
├── App.swift                         # UTType .pbip, PBIXDocument.Content
├── Model/Build/ModelDefinition.swift # mới: TOM JSON / TMDL → định nghĩa
├── Model/Build/ModelBuilder.swift    # mới: định nghĩa → Workspace (M theo phụ thuộc, ModelEdit một lần)
├── Shell/PBIPOpener.swift            # mới: cache.abf + TMDL, hoặc ModelBuilder
├── Shell/PBIPFileWatcher.swift       # viết lại trên FSEvents + vân tay
├── Shell/PBITParameterSheet.swift    # sửa: kiểu, danh sách, bắt buộc, Load/Cancel như Desktop
├── Shell/Ribbon/Catalog+Home.swift, Catalog+Insert.swift, RibbonCommandID.swift  # More visuals ▸ From my files
├── Export/DocumentState+Export.swift # gỡ đường .pbip/.pbit cũ (ghi .pbix tạm, mất TMDL), nối sang đường mới
├── DocumentState+CustomVisuals.swift # mới: cảnh báo, nhập, chèn
├── DocumentState+PBIP.swift          # mới: gắn dự án, ⌘S, áp dụng thay đổi ngoài
├── Report/ReportWorkspace.swift      # banner theo Desktop
├── Report/ReportCanvas.swift, LiveVisual.swift  # nhánh visual tuỳ biến (type == guid)
├── Report/Edit/LayoutEditor+Resources.swift     # addedParts cho gói nhập trong phiên
├── Panes/ReportPanes.swift           # hàng visual tuỳ biến dưới thư viện
├── Visuals/Custom/PBIVizBridge.swift # host stub window.powerbi, create/update
├── Visuals/Custom/CustomVisualHostView.swift    # mới (tách): WKWebView cô lập, message bridge
├── Visuals/Custom/CustomVisualQueryAdapter.swift # mới: dataRoles → queryState chuẩn
├── Visuals/Custom/PBIVizDataViewEncoder.swift   # mới: DataView BI Pro → JSON DataView Power BI
├── Workspace.swift                   # customVisuals registry
└── DesignSystem/AccessibilityID.swift # AXID mới (contracts §5)

scripts/build-app.sh                  # CFBundleDocumentTypes + UTImportedTypeDeclarations cho .pbip/.pbit

Tests/PBIXKitTests/                   # PBIVizEmbedding, PBIP reader/writer, PBIT meta
Tests/BIProTests/PhaseP2/             # ModelDefinition, ModelBuilder, PBIPOpener, watcher, DataView encoder, custom visual host, Save As
Tests/BIProTests/PhaseP/PhasePGateTests.swift  # bộ sinh tệp cổng (BIPRO_P_GATE=1)
UITests/BIProUITests/Areas/PhasePCompletionTests.swift  # nhóm phasep: More visuals, banner, hộp tham số
docs/ui-test/COVERAGE.tsv             # dòng cho Ribbon/AXID mới
```

**Quyết định cấu trúc**: giữ bố cục module hiện có; phần dựng mô hình đặt ở `Sources/BIPro/Model/Build/` vì cần `ModelEditor`/`TableLoader` (thuộc BIPro), phần định dạng tệp thuần đặt ở PBIXKit để test không cần UI.

## Thứ tự làm

1. **Nền định dạng (PBIXKit)**: PBIT meta → PBIVizPackage/Embedding → PBIP reader/writer. Test bằng golden Desktop trong `docs/phase-p-evidence/vm/`.
2. **ModelBuilder** (chặn US2 không cache và US3): TOM JSON trước (dot4), TMDL sau (cvproj).
3. **US3 `.pbit`** (nhỏ nhất, dùng ModelBuilder) → golden SC-005 (lấy `dot4-golden` trên VM).
4. **US1 custom visual**: nhập + lưu (SC-004) → host JS + DataView → UI Ribbon/pane/khung.
5. **US2 `.pbip`**: mở (UTType, opener) → ⌘S → watcher + banner + áp dụng.
6. **US4 cổng**: bộ sinh + CHECKLIST → app release + XCUITest `phasep` → VM Desktop + PowerPoint → STATE/HISTORY, `/speckit-converge`, `/code-review`.

## Rủi ro

| Rủi ro | Cách giảm |
|---|---|
| Nguồn dữ liệu của `.pbit`/TMDL ở Windows, Mac không truy cập được | Lỗi theo bảng như làm mới; golden dot4 dùng nguồn Enter Data/CSV trong gói |
| Visual thật dùng API host chưa có trong stub | Stub trả giá trị trung tính, lỗi JS hiện trong khung; ghi API thiếu vào QUAN-SAT |
| Ghi `.pbip` làm Desktop báo lỗi vì lệch TMDL | Ghi TMDL bằng đường `tmdlDocuments` đã qua cổng Phase K; cổng VM mở lại dự án sau khi BI Pro lưu |
| `DocumentGroup(viewing:)` không mở được thư mục `.pbip` | `.pbip` là tệp JSON (không phải gói): mở tệp, đọc thư mục bên cạnh trong closure có `fileURL` |

## Theo dõi độ phức tạp

Không có vi phạm cần biện minh ngoài mục IV đã ghi (sự cố quá khứ, không phải thiết kế).
