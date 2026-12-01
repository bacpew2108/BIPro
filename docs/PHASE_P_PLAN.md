# Kế hoạch Tổng thể Phase P — BI Pro `0.5 Beta` (4 Hướng Nâng cấp)

**Phiên bản đích:** `0.5 Beta` (`0.5.0`, build `150`, **không đóng gói `.dmg`**)  
**Nền tảng xuất phát:** `main` @ `6a69d31` (`BI Pro 0.4 Beta`, 2.999/2.999 unit test PASS, 491 mục `COVERAGE.tsv` / 0 pending, 3/3 Desktop `2.160.1151.0` VM Gate 0 lỗi)  
**Bộ Spec Kit:** [specs/021-p-nang-cap-05-beta/spec.md](../specs/021-p-nang-cap-05-beta/spec.md) · [plan.md](../specs/021-p-nang-cap-05-beta/plan.md) · [tasks.md](../specs/021-p-nang-cap-05-beta/tasks.md) · [phase-p-contracts.md](../specs/021-p-nang-cap-05-beta/contracts/phase-p-contracts.md)

## Nguyên tắc Hiến pháp
- 100% Swift 6 native trên macOS, **0 thư viện bên thứ ba**, không `try!`/`fatalError`.
- Song ngữ VI/EN đầy đủ, 0 vi phạm `HoverCoverageTests`, 0 `pending` trong `COVERAGE.tsv`, **0 cảnh báo SwiftPM & Swift 6** (cả debug lẫn release).
- Bảo toàn tương thích Power BI Desktop `2.160.1151.0` (kiểm mở `.pbix`, `.pbip`, `.pbit`, `.pptx`).

## Tổng quan 4 Hướng (P1–P4)

| Hướng | Nội dung cốt lõi | Đích kiểm chứng |
|---|---|---|
| **P1 (Hướng A)** | `SQLFoldingEngine` (PostgreSQL / MySQL / SQL Server / SQLite) + *View Native Query* + huy hiệu folding; Incremental Refresh (`RangeStart`/`RangeEnd`); `Web.Page` HTML tables & OAuth2 PKCE cục bộ | `SQLFoldingEngineTests`, `IncrementalRefreshTests`, `WebPageAndOAuth2Tests` |
| **P2 (Hướng B)** | Performance Analyzer 3 pha (DAX Query / Visual Display / Other + *Copy query* + *Run in DAX query view* + Export JSON); DirectQuery thực trên 4 SQL DB + mở khoá mục #14/22 `OptionsDialog`; `DAXFormatter` (`⇧⌥F`) | `PerformanceAnalyzerTests`, `DirectQueryRouterTests`, `DAXFormatterTests` |
| **P3 (Hướng C)** | Custom Visuals `.pbiviz` chạy trong `WKWebView` cô lập (CSP chặn mạng ngoài + opt-in trust + cross-filter); Xuất PowerPoint `.pptx` thuần Swift; `.pbip` Native Document (⌘S ghi thẳng folder + `PBIPFileWatcher` báo tải lại khi Git/editor ngoài sửa) | `PBIVizRuntimeTests`, `PPTXExporterTests`, `PBIPNativeWorkflowTests` |
| **P4 (Hướng D)** | Hộp thoại `PBITParameterSheet` hỏi tham số khi mở `.pbit`; Tối ưu quy mô lớn 1M–10M dòng (`TaskGroup` VertiPaq/DAX + `BIPRO_HEAVY=1`); Dọn 3 cảnh báo deprecated `TableWorkspace.swift`; Đóng gói `0.5 Beta` (không `.dmg`) | `PBITParameterPromptTests`, `DAXScalePerformanceTests`, `PhasePCompletionTests`, Full `swift test` + `build-app.sh release` |
