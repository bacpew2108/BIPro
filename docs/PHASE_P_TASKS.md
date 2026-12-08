# Phase P: Danh mục Công việc Cấp trên (4 Hướng — `0.5 Beta`)

Kế hoạch tổng thể ở [PHASE_P_PLAN.md](PHASE_P_PLAN.md). Đặc tả & danh sách task chi tiết cấp Spec Kit ở [specs/021-p-nang-cap-05-beta/tasks.md](../specs/021-p-nang-cap-05-beta/tasks.md).

## Tổng quan tiến độ

| Hướng | Trọng tâm | Hạng mục | Trạng thái |
|---|---|---|---|
| **P0** | Chốt `0.4 Beta` (push `6a69d31`), Spec Kit & hợp đồng AXID Phase P | P0-01 .. P0-03 | ✅ Hoàn tất |
| **Hướng A (P1)** | SQL Query Folding + View Native Query, Incremental Refresh (`RangeStart`/`RangeEnd`), `Web.Page` & OAuth2 PKCE | P1-01 .. P1-03 | ✅ Hoàn tất (11/11 PASS) |
| **Hướng B (P2)** | Performance Analyzer 3 pha + Export JSON, DirectQuery thực + Options #14/22, `DAXFormatter` (`⇧⌥F`) | P2-01 .. P2-03 | ✅ Hoàn tất (9/9 PASS) |
| **Hướng C (P3)** | Custom Visuals `.pbiviz` (`WKWebView` cô lập), Xuất PowerPoint `.pptx`, `.pbip` Native ⌘S + File Watcher | P3-01 .. P3-03 | ✅ Hoàn tất (5/5 PASS) |
| **Hướng D (P4)** | `PBITParameterSheet`, Tối ưu 1M–10M dòng (`BIPRO_HEAVY=1`, 122ms/1M), dọn 3 warning `TableWorkspace.swift`, Cổng `0.5 Beta` *(không `.dmg`)* | P4-01 .. P4-03 | ✅ Hoàn tất (3.018/3.018 PASS, 0 warning) |

---

## P0 — Chốt `0.4 Beta` & Khởi tạo Phase P
- [x] **P0-01:** `git push origin main` (`92b1f0d..6a69d31`).
- [x] **P0-02:** Tạo `docs/PHASE_P_PLAN.md`, `docs/PHASE_P_TASKS.md`, `specs/021-p-nang-cap-05-beta/`.
- [x] **P0-03:** Đồng bộ AXID Phase P trên `AccessibilityID.swift`, `IDs.swift`, `accessibility-identifiers.md`.

## Hướng A (P1) — Power Query Folding, Incremental Refresh & Web/OAuth2
- [x] **P1-01:** `SQLFoldingEngine` (4 dialect SQL) + chấm chỉ báo folding ở `AppliedStepsView` + *View Native Query* sheet.
- [x] **P1-02:** Incremental Refresh (`IncrementalRefreshPolicy`, `RangeStart`/`RangeEnd`, `IncrementalRefreshSheet`).
- [x] **P1-03:** `HTMLTableParser` + `Web.Page` + `OAuth2PKCEClient` (PKCE SHA-256 + Keychain + auto-refresh token).

## Hướng B (P2) — Performance Analyzer 3 Pha, DirectQuery & DAX Formatter
- [x] **P2-01:** Nâng cấp `PerformanceAnalyzerPane` (3 pha DAX/Visual/Other, *Copy query*, *Run in DAX query view*, sort, Clear, Export JSON).
- [x] **P2-02:** `DirectQueryRouter` (tái dùng `SQLFoldingEngine`) + `TableStorageMode` (`Partition.Mode = 1`) + mở khoá `OptionsDialog` #14/22 `DirectQuery`.
- [x] **P2-03:** Gắn nút *Format DAX* (`⇧⌥F`, `AXID.daxFormat`) trên `DAXCodeActionBar` + test idempotence.

## Hướng C (P3) — Custom Visuals (`.pbiviz`), `.pptx` & `.pbip` Live Sync
- [x] **P3-01** *(làm lại xong ở `specs/022` 2026-12-08: nhập từ More visuals ▸ From my files, vẽ JS trong `WKWebView` cô lập, lưu như Desktop; cổng Desktop đạt; chưa commit)*: `PBIVizPackage` + `PBIVizBridge` + `CustomVisualHostView` (CSP chặn mạng ngoài + opt-in trust + selection bridge).
- [x] **P3-02** *(lỗi PowerPoint đòi Repair đã sửa 2026-12-07)*: `PPTXExporter` (OOXML 16:9 thuần Swift tái dùng `ZipWriter` + PNG 2x) + `ExportSheet` + `BackstageView` (`AXID.export("pptx")`).
- [x] **P3-03** *(làm lại xong ở `specs/022` 2026-12-08: mở `.pbip` từ Finder, ⌘S ghi về thư mục theo định dạng Desktop, FSEvents + banner; cổng Desktop đạt; chưa commit)*: `.pbip` Native Document (`pbipProjectURL` + ghi trực tiếp `saveToPBIPProject`) + `PBIPFileWatcher` (`DispatchSource`) + banner tải lại (`AXID.pbipReloadBanner`).

## Hướng D (P4) — PBIT Parameter Prompt, Quy mô lớn & Cổng `0.5 Beta`
- [x] **P4-01** *(làm lại xong ở `specs/022` 2026-12-08: đọc tham số mẫu Desktop, Load nạp dữ liệu khớp golden 200/North, xuất lại giữ mô tả; cổng Desktop đạt; chưa commit)*: `PBITParameterSheet` + `PBITParameterInjector` (hỏi tham số khi mở `.pbit`, tiêm UTF-16LE `DataModelSchema`).
- [x] **P4-02:** Tối ưu đa nhân `ColumnParallelAgg` (ngưỡng 250k dòng) + `DAXScalePerformanceTests` (`BIPRO_HEAVY=1`, 1M dòng đạt **122 ms**).
- [x] **P4-03:** Dọn 3 warning deprecated `TableWorkspace.swift` (0 warning), soạn XCUITest `PhasePCompletionTests` (`--group phasep`), nâng bản **`0.5 Beta`** (`0.5.0`, build `150`, không `.dmg`), full `swift test` **3.018/3.018 PASS** + `COVERAGE.tsv` **492/0 pending** + `build-app.sh release` + `codesign --verify` + cập nhật `docs/STATE.md`.
