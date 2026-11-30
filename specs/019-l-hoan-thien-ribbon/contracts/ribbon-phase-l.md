# Hợp đồng kỹ thuật: Phase L — Hoàn thiện Thanh Ribbon Chính

**Thư mục**: `specs/019-l-hoan-thien-ribbon` | **Ngày**: 2026-11-30 | **Plan**: [../plan.md](../plan.md)

---

## 1. Hợp đồng Thanh Ribbon (`RibbonCatalog` & `RibbonActions`)

1. **Danh sách tab theo workspace sau L1-01** (đã gỡ tab `.help`):
   - `.report`: `[.file, .home, .insert, .modeling, .design, .view, .optimize]` + (nếu chọn visual: `[.format, .dataDrill]`)
   - `.table`: `[.file, .home, .tableTools, .columnTools]`
   - `.model`, `.daxQuery`, `.tmdl`: `[.file, .home]`
2. **Ràng buộc cuối Phase L**:
   - `RibbonCatalog.allRegisteredSpecs()` có **0 mục** `.pending(...)` và **0 mục** `.unsupported(...)`.
   - `RibbonActions.actionKind(for:)` trả `.active` cho **100%** lệnh lá còn đăng ký trong `RibbonCatalog`.
   - `RibbonMenus` (`buttonsEntries`, `shapeSections`, `refreshEntries`, `pageViewEntries`, `newPageEntries`) có **100%** mục `enabled == true`.
3. **Menu ứng dụng macOS (`BI Pro`)**:
   - Giữ `About BI Pro` (`bipro.menu.about`) và `Guided learning` (`bipro.menu.guidedLearning`) luôn truy cập được bất kể workspace nào.

---

## 2. Hợp đồng Mã trợ năng mới (`AXID`)

Mọi mã mới tuân thủ `AccessibilityID.swift` (tiền tố `bipro.`, chỉ gắn lên phần tử lá, không gắn đè lên container chứa nút con):

| Nhóm | Mã `bipro.*` |
|---|---|
| Đợt 1 — Editors & Quick Wins | `bipro.code.findBar`, `bipro.code.findInput`, `bipro.code.replaceInput`, `bipro.code.findNext`, `bipro.code.findPrev`, `bipro.code.replaceOne`, `bipro.code.replaceAll`, `bipro.ribbon.recentSources.<index>`, `bipro.ribbon.decimalPlaces`, `bipro.ribbon.dataType` |
| Đợt 2 — Design | `bipro.design.pageSize.<preset>`, `bipro.design.pageSize.width`, `bipro.design.pageSize.height`, `bipro.design.pageBg.color`, `bipro.design.pageBg.transparency`, `bipro.design.wallpaper.color`, `bipro.design.theme.customize.apply`, `bipro.design.theme.gallery.<id>` |
| Đợt 3 — Buttons, Shapes, Optimize, Sync Slicers | `bipro.insert.button.<id>`, `bipro.insert.shape.<id>`, `bipro.optimize.pauseBanner`, `bipro.optimize.resume`, `bipro.optimize.preset.<id>`, `bipro.pane.syncSlicers`, `bipro.pane.syncSlicers.sync.<pageID>`, `bipro.pane.syncSlicers.visible.<pageID>` |
| Đợt 4 — Modeling | `bipro.dialog.groups.mode`, `bipro.dialog.groups.ok`, `bipro.dialog.parameter.kind`, `bipro.dialog.parameter.name`, `bipro.dialog.parameter.ok`, `bipro.model.calcGroup.add`, `bipro.model.calcItem.add` |
| Đợt 5 — Visuals, Visual Calc, Mobile, Anomalies | `bipro.dialog.sparkline.ok`, `bipro.visualCalc.formula`, `bipro.visualCalc.commit`, `bipro.visual.decomp.plus`, `bipro.visual.narrative.addDynamic`, `bipro.mobile.canvas`, `bipro.mobile.visualList`, `bipro.anomalies.sensitivity`, `bipro.anomalies.explainPopover` |

---

## 3. Hợp đồng API lõi theo Đợt

### Đợt 1
```swift
// Sources/BIPro/Query/RecentSourceStore.swift
@MainActor final class RecentSourceStore {
    static let shared: RecentSourceStore
    var sources: [RecentQuerySource] { get }
    func record(_ source: RecentQuerySource)
    func remove(id: UUID)
    func clearAll()
}

// Sources/BIPro/Query/TMDLFormatter.swift
public enum TMDLFormatter {
    public static func format(_ source: String) -> String
}

// Sources/BIPro/Report/ReportInteraction.swift
func switchToNextLevel(visual: VisualSpec, spec: VisualQuerySpec)
```

### Đợt 2
```swift
// Sources/BIPro/Report/Edit/LayoutEditor+PageAppearance.swift
func setPageSize(_ preset: PageSizePreset)
func setPageBackground(_ fill: PageFillSpec)
func setWallpaper(_ fill: PageFillSpec)
func applyCustomTheme(_ spec: CustomThemeSpec)
```

### Đợt 3
```swift
// Sources/BIPro/Visuals/Format/ShapePathBuilder.swift
enum ShapePathBuilder {
    static func path(for kind: ShapeKind, in rect: CGRect) -> Path
}

// Sources/BIPro/Report/ReportInteraction.swift
var isVisualsPaused: Bool { get set }
func applyAllPendingSlicers(on pageID: String)
func clearAllSlicers(on pageID: String)
func syncSlicerFilter(from visualID: String, on pageID: String)
```

### Đợt 4
```swift
// Sources/DAXEngine/
// Bổ sung hàm/ngữ cảnh Calculation Group:
// SELECTEDMEASURE(), SELECTEDMEASURENAME(), ISSELECTEDMEASURE(...)

// Sources/BIPro/Model/Edit/ModelEditor+PhaseL.swift
func createDataGroup(_ spec: DataGroupSpec) -> String?
func createModelParameter(_ spec: ModelParameterSpec) -> String?
func createCalculationGroup(_ spec: CalculationGroupSpec) -> String?
func updateCalculationItem(_ item: CalculationItemSpec, in groupName: String) -> String?
```

### Đợt 5
```swift
// Sources/BIPro/Visuals/Query/VisualCalculationEvaluator.swift
public enum VisualCalculationEvaluator {
    public static func evaluate(_ spec: VisualCalculationSpec, on dataView: DataView) throws -> [Double?]
}

// Sources/BIPro/Visuals/Charts/AnomalyDetector.swift
public enum AnomalyDetector {
    public static func detect(values: [Double], sensitivity: Double) -> [AnomalyPoint]
}

// Sources/BIPro/Visuals/Charts/KeyInfluencerAnalyzer.swift
public enum KeyInfluencerAnalyzer {
    public static func analyze(table: TableData, targetColumn: String, explainColumns: [String], targetValue: String?) -> KeyInfluencerResult
}
```

---

## 4. Hợp đồng Cổng Kiểm chứng PBIX / Power BI Desktop 2.160

- Mọi thuộc tính PBIR/TOM mới (`page.width/height`, `objects.background/outspace`, `theme JSON`, 23 `shape.tileShape`, 10 `actionButton`, `syncGroup`, `groupingBehavior`, `PBI_ParameterMetadata`, `CalculationGroup`, `sparkline`, `mobileState`) MUST:
  1. Qua test round-trip nội bộ: tạo trên BI Pro → lưu `.pbix` → đóng & mở lại trên BI Pro khớp 100%.
  2. Qua cổng mở tệp trên Power BI Desktop `2.160.1151.0` không phát sinh cảnh báo/lỗi schema.
- Bất biến byte: mở tệp `.pbix` có sẵn rồi lưu không sửa giữ nguyên byte 100%.
