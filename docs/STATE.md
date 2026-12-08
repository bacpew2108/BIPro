# BI Pro: trạng thái làm việc

Cập nhật 2026-12-08.

**Bản hiện tại: 0.5 Beta** (bundle `0.5.0`, build `150`; đợt 022 nâng lên `0.5.1` build `151` (nhánh `022-p-hoan-thien-phase-p` đã push 2026-12-08, chưa merge vào `main`), `build/BI Pro.app` kèm 2 extension Quick Look, 0 cảnh báo biên dịch, không đóng gói `.dmg`). Commit `2c40c77`, đã push.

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
   - Giới hạn biết: tệp TMDL mà BI Pro sửa được ghi bằng bản BI Pro dựng, nên mất `annotation`/`lineageTag` Desktop có trong tệp đó. Mô hình dùng chung ngoài dự án không được theo dõi thay đổi.
   - `/speckit-converge` lần 2 → Phase 9 (T070, T071) xong:
     - Hai hộp mới có mã `bipro.pbip.saveConflict` và `bipro.pbip.openWarnings`, có trong sổ phủ.
     - Ba hành vi chưa quan sát được ghi `[SUY ĐOÁN]` ở QUAN-SAT §3b.
   - Số đo: `swift test --no-parallel` 3091/3091; build 0 cảnh báo; sổ phủ 502 mục, 0 pending. Chưa chạy UI test cho hai hộp mới (ca manual). Golden nặng (release) 120/120. Đã đóng gói lại `build/BI Pro.app` 0.5.1 (151): release 0 cảnh báo, `codesign --verify --deep --strict` đạt.
   - Việc tiếp: người dùng bấm thử SC-001; mở PR hoặc merge vào `main` khi người dùng muốn.
