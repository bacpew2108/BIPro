# Bằng chứng REA — Phase O Nhóm 2 (`OptionsDialog` & Bookmark `explorationState`)

**Ngày trích xuất:** 2026-11-30  
**Nguồn:** Power BI Desktop `2.160.1151.0` (`build/l-out/rea/Microsoft.PowerBI.Client.Windows.dll`, `Sources/PBIXKit/ReportBookmarks.swift`, `Sources/PBIXKit/Writing/PBIRBookmarkPatch.swift`)

---

## 1. Template danh mục `OptionsDialog` (`Microsoft.PowerBI.Client.Windows.dll`)

Trích trực tiếp 22 template cấu hình từ nhị phân Desktop `2.160.1151.0`:
- Nhóm cục bộ mở khoá trong Phase O (tổng 13/22 mục hoạt động):
  - `kooptionsdialogpythonconfiggrouptemplate.pht` (`global.pythonScripting`)
  - `kooptionsdialogrconfiggrouptemplate.pht` (`global.rScripting`)
  - `kooptionsdialogsavesettingstemplate.pht` + `kooptionsdialogautorecoverygrouptemplate.pht` + `kooptionsdialogcurrentfileautorecoverygrouptemplate.pht` (`global.saveRecover`, `file.autoRecovery`)
  - `kooptionsdialogsecuritygrouptemplate.pht` (`global.security`)
  - `kooptionsdialogqueryreductiontemplate.pht` (`file.queryReduction`)
  - `kooptionsdialogreportsettingstemplate.pht` + `kooptionsdialogglobalreportsettingstemplate.pht` (`global.reportSettings`, `file.reportSettings`)
  - Cùng `global.pqEditor`, `file.regional`, `global.dataLoad`, `global.regional`, `file.dataLoad`.
- Nhóm đám mây / Windows-only giữ trạng thái vô hiệu có lý do rõ: `directquery`, `copilot`, `publisheddataset`, `updates`, `usageData`, `privacy`, `diagnostics`, `previewFeatures`.

---

## 2. Cấu trúc Bookmark `explorationState` (PBIR `bookmark/2.1.0` & `2.2.0`)

Đối chiếu `PBIRBookmarkPatch.swift` (đã xác minh mở sạch trên Desktop 2.160 ở VM-D6) và `ReportBookmarks.swift`:
- Khi `suppressData == false`:
  - `options`: `targetVisualNames: []`, `preserveNewVisualVisibility: true` (cùng `suppressActiveSection` / `suppressDisplay` nếu tắt).
  - `explorationState.version`: `"1.3"`.
  - Slicer trong `explorationState.sections.<page>.visualContainers.<id>.singleVisual.objects.merge.general[0].properties.filter.filter` (lựa chọn đang chọn; không có `objects` nghĩa là đặt về `"All"`).
  - Bộ lọc trang tại `explorationState.sections.<page>.filters.byExpr` (hoặc `byName`) và bộ lọc toàn báo cáo tại `explorationState.filters.byExpr` / `explorationState.sections.<page>.filters` (được `ReportBookmarks.swift` đọc về `BookmarkData.pageFilters` và `BookmarkData.reportFilters`).
  - Trong BI Pro (`ReportInteraction`), áp dụng bookmark có `suppressData == false` đẩy snapshot bộ lọc & slicer hiện tại vào undo stack (`BookmarkRestoreUndo`), cho phép hoàn tác (`⌘Z`) ngay cả với bookmark đọc từ tệp.
