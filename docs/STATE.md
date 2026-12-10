# BI Pro: trạng thái làm việc

Cập nhật 2026-12-10.

**Bản hiện tại: 0.5.3 Beta** (bundle `0.5.3`, build `153`, 2026-12-10; có đợt 023 và 024, merge vào `main` qua PR #2 và PR #3). `build/BI Pro.app` kèm 2 extension Quick Look, `codesign --verify --deep --strict` đạt, 0 cảnh báo biên dịch, không đóng gói `.dmg`.

Nhật ký chi tiết từng phase (A → P) ở [HISTORY.md](HISTORY.md).

## Mục tiêu và tiến độ

Mục tiêu: ứng dụng macOS native (Apple Silicon) có tính năng tương tự Power BI Desktop, mở và lưu `.pbix` mà Desktop đọc được.

| Mốc | Phase | Spec Kit | Kết quả |
|---|---|---|---|
| v1.0 | A, W, B, C, D, E, F, G, G2 | `specs/001`–`012` | Xong 2026-11-21. Đọc/ghi `.pbix` (T1/T2/T3), DAX engine (30/30 golden), report tương tác, chỉnh sửa canvas, mô hình hoá, Get Data + Power Query, export, song ngữ, Quick Look |
| v1.1–v1.2 | Đợt 1–4 | `specs/013`–`015` | Xong. 40 loại visual, slicer nâng cao, mở khoá Ribbon, RLS, Quick Measures |
| v1.3 | H (giao diện giống Desktop 2.159) | `specs/016` | Xong, cổng người dùng T086 đã duyệt 2026-11-23 |
| — | I (UI test XCUITest) | `specs/017` | Xong 2026-11-26 |
| — | J (chỉnh giao diện theo dùng thử) | `specs/018` | Xong 61/61 |
| — | K (Power Query Editor) | `docs/PHASE_K_*` | Xong 4 đợt 2026-11-29 |
| — | L (Ribbon chính, 6 đợt) | `specs/019` | Xong 2026-11-30, `1e1e7dc` |
| — | M, N, catalog visual Desktop 2.160 | — | Xong, `06c784d`, `92b1f0d` (59 `VisualType`) |
| 0.4 Beta | O (hoàn thiện 4 nhóm) | `specs/020` | Xong, `6a69d31` |
| 0.5 Beta | P (folding, DirectQuery, Performance Analyzer, `.pbiviz`, `.pptx`, `.pbip`, `.pbit`, 1M–10M dòng) | `specs/021` | Xong 2026-12-01, `2c40c77` |
| 0.5.1 Beta | Hoàn thiện P (`.pbiviz` vẽ JS thật, `.pbip` theo Desktop, `.pbit` tham số, `.pptx`) | `specs/022` | Xong 2026-12-08, PR #1 `b438209` |

Số đo gần nhất (Phase P): `swift test --no-parallel` 3.018/3.018; `DAXScalePerformanceTests` 1M dòng 122 ms; sổ phủ UI 492 mục, 0 pending; XCUITest `phasep` 2/2; `codesign --verify --deep --strict` đạt.

## Quyết định đã chốt

- **Định dạng tài liệu:** `.pbix` là định dạng chính (ghi phân tầng T1/T2/T3 nguyên tử, đọc lại kiểm, có bản sao lưu); thêm `.pbip`, `.pbit`, xuất `.pptx`.
- **Native macOS, không thư viện ngoài:** SwiftUI, AppKit, Swift Charts, framework Apple; chỉ code vendor đã duyệt (XPress9).
- **Power BI Desktop là chuẩn (golden):** visual sinh DAX giống Performance Analyzer rồi chạy qua engine; quan sát bằng REA, quy tắc chưa quan sát ghi `[SUY ĐOÁN]`.
- **Song ngữ và Dark Mode:** `L10n`/`bi(_:_:)` Việt/Anh, không đổi byte `.pbix`; giữ nền giấy sáng trên Report Canvas.
- **Chưa làm AI:** ẩn Copilot/Generate. Bỏ đóng gói `.dmg` (từ Phase P).
- **Ribbon không cuộn ngang;** thiếu chỗ thì thu icon/bỏ chữ theo nhóm.
- **Quy trình:** Spec Kit (`docs/` cấp trên, `specs/NNN-…/` cấp dưới; dừng duyệt sau `spec.md`, `plan.md`, `tasks.md`), `/tdd`, `/diagnosing-bugs`, `/code-review`, `/speckit-converge`. Thử trên VM Windows 11 do người dùng tự làm, trừ khi được cho phép từng lần.

## Lệnh build / test

- Build và unit test: `swift build`; `swift test --no-parallel`.
- Golden nặng (release):
  ```
  BIPRO_HEAVY=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build-1a-rel --no-parallel --filter "Nhom6|ORA|VIS|ExportCSVTests|ExportRenderTests|QuickLookSummaryTests|V11BDAXGoldenTests"
  ```
- Hiệu năng quy mô lớn: `BIPRO_HEAVY=1 swift test --filter DAXScalePerformanceTests`; truy vấn chậm: `zsh scripts/e3-loop.sh`.
- UI test: `zsh scripts/ui-test.sh --smoke | --group <nhóm> | --only <Lớp[/hàm]>`; sổ phủ `python3 scripts/ui_coverage.py check`.
- Đóng gói: `zsh scripts/build-app.sh release` rồi `codesign --verify --deep --strict "build/BI Pro.app"`.
- Lỗi SIGBUS sau khi sửa struct dùng chung: xoá `.build` rồi build lại.

## Việc tiếp theo

1. ~~Dọn `STATE.md`~~ (xong 2026-12-07, nhật ký chuyển sang `HISTORY.md`).
2. ~~Cổng W2/W3 Phase W~~: đã đạt từ trước qua cổng Phase D/E (`BIPRO_BUILD_PLAN.md`); cập nhật bảng trong `PHASE_W_PLAN.md`.
3. **Đợt hoàn thiện Phase P → 0.5.1 Beta** (`specs/022-p-hoan-thien-phase-p/`). Kiểm 2026-12-07 thấy Phase P chưa xong thật; chi tiết và quan sát Desktop ở [phase-p-evidence/QUAN-SAT.md](phase-p-evidence/QUAN-SAT.md).
   - `.pptx`: **đã sửa** (`notesMaster`, `fmtScheme` đủ 3 mục); PowerPoint Mac 16.115.3 mở sạch ([ảnh](phase-p-evidence/pptx-powerpoint-mac.png)); sinh lại: `BIPRO_P_GATE=1 swift test --filter PhasePGateTests`.
   - **Implement xong 64/64 task + T068** (2026-12-08, commit `2ae6981`): `.pbiviz` (nhập, vẽ JS trong `WKWebView` cô lập, lưu như Desktop), `.pbip` (mở từ Finder, ⌘S về thư mục giữ byte Desktop, FSEvents + banner, Lưu thành `.pbix`/`.pbit`/`.pbip`), `.pbit` (đọc tham số mẫu Desktop, Load khớp golden 200/North, xuất lại giữ mô tả). Bản 0.5.1 build 151.
   - Cổng Desktop 2.160 + PowerPoint đạt cả 6 tệp: [phase-p-evidence/gate/KET-QUA.md](phase-p-evidence/gate/KET-QUA.md). Sửa sau cổng: mô tả tham số `.pbit` (`setQuery` mang `description`).
   - `/code-review` (2026-12-08) ra 10 lỗi, đã sửa hết kèm test: Lưu thành không mở/ghi vào thư mục tạm; vân tay `.pbip` chỉ gồm tệp dự án; giữ thư mục báo cáo/mô hình đã đọc khi tên `.pbip` khác; tham số DateTime/DateTimeZone; nhập `.pbiviz` đánh dấu chưa lưu; visual AppSource luôn là khung giữ chỗ; truy vấn dùng gói của chính tài liệu (sổ chung nạp lại khi cửa sổ thành key); tin cậy theo guid + SHA-256 gói; dòng sổ phủ Ribbon.
   - Quyết định: lưu dự án **ghi** `cache.abf` từ mô hình đang có (research R10, đổi giả định của spec). Desktop dùng thẳng cache khi nó khớp TMDL; xoá cache thì mất dữ liệu nguồn Windows.
   - Phase 8 Convergence (commit `9cf5719`, `0ba5bdb`):
     - T065 xong: Desktop bỏ dữ liệu bảng nào trong `cache.abf` lệch TMDL (truy vấn khác từng ký tự, tên bảng ngày tự động khác). BI Pro sửa bộ đọc TMDL giữ nguyên thụt lề dấu cách và dòng trống trong biểu thức; dựng lại mô hình dùng lại guid bảng ngày và quan hệ của TMDL. Desktop dùng cache BI Pro ghi, không dải cảnh báo. Giả thuyết `localSettings.json` sai: lỗi cổng đầu do `xcopy` thiếu `/H`.
     - T066 xong: bộ ghi VertiPaq lưu bảng 0 dòng khớp từng byte golden Desktop (`docs/phase-p-evidence/vm/empty-table/`); Desktop mở `pbip-nocache` Financials 0 dòng không lỗi.
     - T067 xong cả ba điểm. Tiêu đề dự án chỉ là tên (`cvproj`). Desktop giữ gói không còn visual dùng. Nhập lại cùng guid thì Desktop hỏi "Visual already exists" (Update/Cancel); BI Pro thêm hộp này (`bipro.cv.reimport`, UI-P2-001).
     - T069: bấm SC-001 trong app, 11 thao tác, visual vẽ dữ liệu (KET-QUA). Đồng hồ agent 83 s gồm cả thời gian chụp/đọc ảnh; người dùng nên bấm thử một lần để chốt < 1 phút.
     - UI `--group phasep` 6/6 (gồm nhập lại cùng guid). Sổ phủ 500 mục, 0 pending.
   - Phase 8 Convergence xong 5/5.
   - `/code-review` lần 2 (2026-12-08, commit `263ca70`) ra 10 lỗi, đã sửa hết, mỗi lỗi có test:
     - Lưu thành `.pbix` khi không sửa gì vẫn ghi tệp đích.
     - `.pbix` định dạng cũ lưu thành `.pbip`: không mang `definition.pbir` của bộ chuyển đổi, giữ `StaticResources`.
     - Custom visual: hỏi tin cậy lại khi gói đổi; khoá chạy theo SHA-256. Vẽ và truy vấn dùng chung một gói (của tài liệu trước, sổ chung sau).
     - ⌘S khi thư mục dự án đã đổi bên ngoài: hỏi Ghi đè / Áp dụng thay đổi bên ngoài / Huỷ.
     - Mở `.pbip`: báo phần TMDL chưa áp dụng được (bảng, cột, quan hệ đổi ngoài) và giữ nguyên tệp đó khi lưu. Bỏ qua phần BI Pro không mang (`other`, model/vai trò/ngôn ngữ) vì nó luôn khác TMDL của Desktop.
     - Mô hình ngoài thư mục dự án: lưu tại chỗ ghi về mô hình đó, giữ `byPath`.
     - Backstage ▸ Lưu bản sao ▸ `.pbip` không lưu bản làm việc và không gắn tài liệu sang bản sao. `write(as: .pbix)` là bản sao, không đánh dấu đã lưu.
   - Giới hạn của 0.5.1 (mất `annotation`/`lineageTag` khi BI Pro sửa tệp TMDL; mô hình dùng chung không được theo dõi): đợt 023 đã sửa cả hai.
   - `/speckit-converge` lần 2 → Phase 9 (T070, T071) xong:
     - Hai hộp mới có mã `bipro.pbip.saveConflict` và `bipro.pbip.openWarnings`, có trong sổ phủ.
     - Ba hành vi chưa quan sát được ghi `[SUY ĐOÁN]` ở QUAN-SAT §3b.
   - Số đo: `swift test --no-parallel` 3091/3091; build 0 cảnh báo; sổ phủ 502 mục, 0 pending. Chưa chạy UI test cho hai hộp mới (ca manual). Golden nặng (release) 120/120. Đã đóng gói lại `build/BI Pro.app` 0.5.1 (151): release 0 cảnh báo, `codesign --verify --deep --strict` đạt.
   - SC-001 chốt 2026-12-09 bằng UI test `testSC001ImportAndRenderUnderOneMinute`: 9,6 s (< 60 s), KET-QUA.
4. **Đợt 023: `.pbip` giữ trọn TMDL của Desktop khi sửa mô hình, theo dõi mô hình dùng chung** (`specs/023-pbip-giu-tmdl-desktop/`, nhánh cùng tên, commit f641642 đã push). Xong 27/27 task.
   - US1: `TMDLTextMerge` (PBIXKit) gộp ba chiều theo cây mục; lưu dự án dùng nó; hộp `bipro.pbip.rewrittenFiles` (sổ phủ: exempt, không dựng được từ UI).
   - US2: vân tay và FSEvents theo thêm thư mục mô hình dùng chung (`definition/`, `definition.pbism`).
   - Quyết định: ⌘S khi mô hình đổi bên ngoài vẫn hỏi (Desktop ghi đè lặng lẽ). Kiểm ngữ nghĩa: khác biệt N ↔ bản gộp phải là tập con của khác biệt B ↔ O. Mục mới đặt sau mục cùng loại cuối, khối mới cách một dòng trống. Tệp B không có (ví dụ `relationships.tmdl` của Desktop) thì gộp với mốc rỗng.
   - Số đo (2026-12-09): 3132/3132 test, build 0 cảnh báo, golden nặng 106/106 (ca QuickLook < 1 s lần đầu chậm 3,4 s do cache lạnh, chạy lại xanh), sổ phủ 503 mục 0 pending. Cổng sinh ở `build/p3-out/gate/` (chỉ 3 dòng `Financials.tmdl` đổi).
   - Giới hạn đã biết: `TMDLWriter` chưa ghi truy vấn/tham số (`expression`) và annotation mô hình vào TMDL (có từ 0.5.1), nên sửa chúng chỉ tới `cache.abf`.
   - Cổng SC-003 (2026-12-09) đạt: Desktop 2.160 mở không lỗi, cùng số, còn bảng ngày tự động; Desktop lưu lại thì mọi tệp TMDL trùng từng byte bản BI Pro (`phase-p-evidence/gate/KET-QUA.md`).
   - Review 2026-12-09: `/code-review` ra 6 lỗi, đã sửa cả 6 (có test): ghép tên sau khi bỏ nháy (Desktop không nháy tên có `-`); tệp giữ chữ dự án thì mốc giữ bản cũ để lần sau vẫn báo; Lưu thành/Lưu bản sao `.pbip` cũng báo; kiểm ngữ nghĩa không đạt khi chữ không đọc được; đổi tên bảng chỉ khác hoa thường không mất tệp; mô hình dùng chung giữ `.platform` và `definition.pbism`. `/speckit-converge`: đã hội tụ. 3138/3138 test, 0 cảnh báo.
   - SC-001 chốt bằng UI test (commit `237b40f`): khung custom visual có nhãn trợ năng `bipro.cv.host.status`.
   - Đóng gói `build/BI Pro.app` **0.5.2 (152)** (2026-12-09): `codesign --verify --deep --strict` đạt, app và hai extension cùng 0.5.2.
   - PR #2 (nhánh 023 → `main`) merge 2026-12-10.
5. **Đợt 024: `.pbip` ghi truy vấn, tham số, chú thích mô hình vào TMDL** (`specs/024-pbip-tmdl-truy-van/`, merge vào `main` qua PR #3, 2026-12-10). Spec, plan, tasks duyệt 2026-12-09; implement xong 30/30.
   - Quan sát Desktop (T001, QUAN-SAT §6): 11 thao tác Power Query nối tiếp, golden `docs/phase-p-evidence/vm/pbip-params-steps/NN-…` (cặp liền nhau là một mẫu; `03-query-add` = `pbip-params`).
   - `TMDLWriter` ghi `expressions.tmdl` (khối theo thứ tự tạo, `///` mô tả, M nhiều dòng thêm hai tab, `lineageTag`, `queryGroup`, annotation), khối `queryGroup` và chú thích mô hình trong `model.tmdl` (bỏ `BIPro_…`). Không có truy vấn thì không có tệp.
   - Đổi tên truy vấn: `setQuery(previousName:)` sửa dòng `Expression` tại chỗ, giữ `lineageTag` (QueryApply dùng nó thay `dropQuery` + `setQuery`).
   - `TMDLParser` đọc `expression`, `queryGroup`, chú thích mô hình; `edits` ra `setQuery`/`dropQuery`/`setModelAnnotation`.
   - Quyết định: tệp `expressions.tmdl` vắng hẳn không coi là xoá (dự án 0.5.x). Đổi thư mục truy vấn từ TMDL khi có cache chỉ báo, chưa áp (`syncQueryMetadata` ghi đè trạng thái bảng). Chú thích mô hình mất chỉ là `unrepresented`.
   - Số đo: lưu từ BI Pro trùng Desktop cả 11 bước (che GUID mới); mở rồi lưu không đổi byte (có/không cache). `swift test --no-parallel` 3178/3178 (sau khi xoá `.build`: lần đầu SIGBUS do đổi `ModelMetadata`), build 0 cảnh báo. Golden nặng (release) 120/120 sau khi xoá `.build-1a-rel` (lần đầu sập `__EmptySetSingleton lock`, cùng nguyên nhân). Sổ phủ 503 mục, 0 pending.
   - Cổng SC-004 (T029) đạt: Desktop 2.160 mở không lỗi, Manage Parameters/Power Query đúng, Desktop lưu lại trùng từng byte bản BI Pro (`phase-p-evidence/gate/KET-QUA.md`).
   - Giới hạn còn lại: nhóm tính toán của BI Pro là bảng nạp thường kèm chú thích `BIPro_CalculationGroups`, nên vào `PBI_QueryOrder` và ra TMDL như bảng thường. Desktop (quan sát 2026-12-09, QUAN-SAT §6, `vm/pbip-calcgroup/`) ghi khối `calculationGroup`, partition `= calculationGroup`, `discourageImplicitMeasures`, không vào `PBI_QueryOrder`. Đề xuất đợt riêng: nhóm tính toán thật.
   - `/code-review` (2026-12-09) ra 8 lỗi, đã sửa cả 8 (có test): đổi tên tại chỗ va tên trong cùng lần Apply (đổi chéo, đổi nối, tạo mới lấy lại tên cũ) thì quay về xoá + thêm; `expressions.tmdl` vắng mà `PBI_QueryOrder` không còn tên là Desktop xoá hết, ra `dropQuery`; sửa mô tả/`PBI_QueryGroupOrder` của `queryGroup` có issue, mô tả thư mục dựng được khi không cache; chú thích giá trị nhiều dòng không ra TMDL; `dropQuery` trong bộ nhớ bỏ cả `lineageTag`/annotation/thư mục/`PBI_QueryOrder`; chỗ doc comment.
   - **Lỗi có từ đợt 022:** `.gitignore` dòng `build/` (git không phân biệt hoa thường) bỏ cả `Sources/BIPro/Model/Build/`, nên `ModelBuilder.swift`, `ModelDefinition.swift` chưa từng được commit: `main` và nhánh 023 clone sạch không build được. Đã đổi thành `/build/`. Bản 023 của hai tệp (dựng lại từ nhật ký phiên, khác bản 024 đúng phần sửa của 024) commit `b8ca229` lên nhánh 023, đã push vào PR #2: clone sạch build được, 3138/3138 test. Nhánh 024 rebase lên đó.
   - `/speckit-converge` → Phase 7 (T031, T032) xong: sửa thư mục truy vấn từ TMDL (thư mục của truy vấn, thêm/xoá/đổi tên/mô tả/thứ tự `queryGroup`) áp dụng bằng `syncQueryMetadata(expressionsOnly:)` giữ trạng thái bảng; chú thích mô hình mất khỏi `model.tmdl` ra `removeModelAnnotation` (thao tác mới). Dự án 0.5.x (không `PBI_QueryOrder`) vẫn chỉ báo.
   - Đóng gói 0.5.3 (153) từ `main` sau khi merge (2026-12-10). Nhánh 023, 024 đã xoá trên GitHub.
   - Việc tiếp: đợt 025.
6. **Đợt 025: nhóm tính toán thật như Desktop** (`specs/025-nhom-tinh-toan/`, nhánh cùng tên, từ `main` 0.5.3). Spec duyệt 2026-12-10; plan xong (R1–R10, hợp đồng `contracts/calcgroup-contract.md`), tasks duyệt (T001–T031). Implement xong T001–T031 ngày 2026-12-10 (chưa commit, chờ review).
   - Mục tiêu: lưu `.pbix`/`.pbip` ghi nhóm tính toán như Desktop (khối `calculationGroup`, partition `= calculationGroup`, không vào `PBI_QueryOrder`) thay cho bảng thường + `BIPro_CalculationGroups`; đọc nhóm do Desktop tạo cả khi không cache; DAX khớp golden.
   - Đã chốt: agent được lái VM (quan sát + cổng SC-002); nhóm dạng cũ tự chuyển sang dạng thật ở lần lưu kế tiếp, không hỏi.
   - Thiết kế: `.upsertCalculationGroup`/`.deleteCalculationGroup` thành thao tác trọn trong PBIXKit (thêm/thay bảng + `markCalculationGroup` theo mẫu bảng tính toán), không còn chú thích JSON; T001 trên VM quan sát `.pbix` và 11 thao tác nối tiếp (`vm/calcgroup-steps/`) trước khi code.
   - Quan sát (QUAN-SAT §7, golden `vm/calcgroup-steps/01…10`, `.pbix` ở 01/02/07, `dax-golden.tsv`): TMDL không ghi `ordinal`; `precedence` ≠ 0 dưới `calculationGroup`; xoá nhóm cuối giữ `discourageImplicitMeasures` + `PBI_ProTooling`; hộp hỏi Yes/Cancel; tên trùng thêm ` 2`; Desktop từ chối mở dự án bỏ `discourageImplicitMeasures` khi còn nhóm. Hợp đồng chỉ còn `[SUY ĐOÁN]` cho biểu thức nhiều dòng, mô tả mục, `PBI_ProTooling` khi chưa có `DevMode`.
   - Khi commit: `git add -f` các `cache.abf` golden (bị `.gitignore` của Desktop loại) trong commit riêng.
   - Đã làm (US1): `MetadataWriter` upsert/delete ghi dòng TOM thật (`TableMetadataWriter.markCalculationGroup`), giữ ID bảng/cột/nhóm/mục khi sửa như Desktop; thao tác mới `.setDiscourageImplicitMeasures` (từ chối tắt khi còn nhóm; upsert từ chối khi chưa bật); áp trong bộ nhớ khớp đọc lại; `TMDLWriter` ghi tệp bảng nhóm trùng byte Desktop và `discourageImplicitMeasures`; app chỉ phát thao tác nhóm, tên mặc định và hộp hỏi `bipro.calcgroup.implicitPrompt` như Desktop. SC-001 xanh cả 10 bước `calcgroup-steps`.
   - Sửa kèm: bộ đọc đánh số lại `ordinal` (cache `.pbip` Desktop ghi `-1`); kiểm sau ghi dò tệp ABF theo `TableStorage.Name` (Desktop giữ tên thư mục lúc tạo bảng); luật gộp xếp lại `calculationItem` theo thứ tự N (thứ tự khối là thứ tự mục), loại khác giữ luật 023.
   - Giới hạn đã biết: `diagramLayout.json` chưa thêm/đổi tên/bỏ nút khi thêm, đổi tên, xoá bảng (mọi loại bảng, không riêng nhóm); SC-001 không so tệp này.
   - Đã làm (US2): `TMDLParser.edits` đổi khác nhóm thành `.upsertCalculationGroup`/`.deleteCalculationGroup` (đổi tên theo `lineageTag`) và `.setDiscourageImplicitMeasures` (bỏ cờ khi còn nhóm: issue, như Desktop); `ref table` của `model.tmdl` đọc riêng, không còn làm issue. Mở `.pbip` không cache: `ModelDefinition` mang nhóm theo thứ tự `ref table`, `ModelBuilder` dựng bằng upsert. Golden DAX `CalculationGroupGoldenTests` (`BIPRO_HEAVY`) khớp trên `.pbix` Desktop 07 và `.pbix` BI Pro, engine không phải sửa.
   - Đã làm (US3): `.convertLegacyCalculationGroups` (writer + bộ nhớ): nhóm trong `BIPro_CalculationGroups` thành nhóm thật trên bảng sẵn có (giữ ID, `LineageTag`, dữ liệu), bật `discourageImplicitMeasures` (Desktop bắt buộc), precedence trùng thì lớn nhất + 1, bỏ khỏi `PBI_QueryOrder`, xoá chú thích. `LayoutEditor.writableModelDelta` chèn ở đầu lần lưu khi `modelBase` còn nhóm dạng cũ; `needsSave` cho ⌘S, Lưu thành, `.pbip`, Lưu bản sao ghi cả khi chưa sửa; mở không đánh dấu đã sửa; sau lưu `modelBase` là bản đã chuyển nên lần sau không chuyển lại. **Ghi chú phát hành:** tệp lưu bằng 0.5.3 trở về trước có nhóm tính toán sẽ đổi ở lần lưu đầu (nhóm thật, bật Discourage implicit measures).
   - Lỗi cổng tìm ra và đã sửa: (1) engine trong app không chồng dữ liệu bảng nhóm sau upsert (`hasTableEdits` thiếu thao tác nhóm: bỏ mục vẫn thấy dữ liệu cũ, nhóm mới `storageMissing`); (2) gộp `model.tmdl` khi đổi tên rồi thêm nhóm trong một lần lưu đặt `ref table` sai thứ tự (mục mới nay neo theo mục mới trước nó); (3) Desktop nối dòng bảng nhóm với mục theo vị trí trong bộ mục (thứ tự ID), BI Pro ghi dòng theo thứ tự hiển thị làm `Share`/`Double` tráo trên Desktop: `MetadataWriter` nay ghi dòng theo ID mục, `Ordinal` mang thứ tự hiển thị (QUAN-SAT §7).
   - Cổng SC-002 (T030, `gate/KET-QUA.md`): Desktop 2.160 mở `.pbip`, `.pbix` có hai nhóm và tệp dạng cũ đã chuyển, không lỗi, không dải làm mới; DMV và số khớp golden. Chưa làm: Desktop Ctrl+S để so byte.
   - Số đo: `swift test` 3235 test xanh (sau sửa review); golden nặng `Nhom6|ORA|VIS|CalculationGroup` 140 test xanh; sổ phủ UI 503 mục, 0 pending; build 0 cảnh báo.
   - Review 2026-12-10: `/speckit-converge` thêm Phase 7 (T032: mở rồi lưu cả 10 bước + golden `pbip-calcgroup` 0 tệp TMDL đổi, `.pbix` Desktop giữ nhóm khi sửa thứ khác; T033: Desktop lưu lại dự án cổng trùng từng byte bản BI Pro trừ `diagramLayout.json`, xem `gate/KET-QUA.md`). `/code-review` ra 9 lỗi, đã sửa hết kèm test: nhóm mới hay sửa nhóm trùng tên bảng thường bị từ chối (trước đây biến bảng thành nhóm, mất dữ liệu); mục biểu thức trống bị từ chối; tráo precedence hai nhóm trong một lần áp TMDL qua precedence tạm; sửa cột/hierarchy của bảng nhóm trong TMDL báo ra, không bỏ im lặng; gộp `.pbip` giữ thứ tự mục người dùng đổi trong dự án khi BI Pro không đổi; chuyển dạng cũ so tên không phân biệt hoa thường; tệp dạng cũ: `ModelRuntime.base` là bản đã chuyển (TMDL có `discourageImplicitMeasures`, không hỏi lại implicit measures), `fileBase` đúng như tệp làm mốc lưu và mốc TMDL dự án; hộp hỏi implicit measures sau khi kiểm chặn sửa; nút Save theo `needsSave` như ⌘S.
   - Việc tiếp: đợt 025 xong (T001–T033), đã commit trên nhánh `025-nhom-tinh-toan`, chưa push. Sau đó: `diagramLayout.json` khi thêm, đổi tên, xoá bảng.
