# Data Model: Phase L — Hoàn thiện Thanh Ribbon Chính

**Thư mục**: `specs/019-l-hoan-thien-ribbon` | **Ngày**: 2026-11-30 | **Spec**: [spec.md](spec.md)

Mô tả các thực thể dữ liệu mới và mở rộng qua 5 đợt triển khai. Mọi kiểu đều `Sendable`, `Equatable` (và `Codable` khi cần lưu cấu hình/PBIR).

---

## 1. Đợt 1 — Trạng thái ứng dụng, Soạn thảo & Điều hướng

### `RecentSourceStore` (dùng chung Home + Power Query)
- Lưu mảng `[RecentQuerySource]` (tối đa 15 mục, sắp mới nhất trước, khử trùng theo `(kind, location)`).
- Lưu vào `AppPreferences` (`UserDefaults`), tuyệt đối không chứa mật khẩu/token.

### `AppPreferences` mở rộng
- `showGridlines: Bool` (mặc định `false`, chỉ ảnh hưởng hiển thị canvas ở chế độ Sửa, không ghi `.pbix`).

### `LayoutEditor` mở rộng
- `isObjectsLocked: Bool` (mặc định `false`; chặn di chuyển, đổi cỡ, xoá visual bằng thao tác chuột/phím khi bật).

### `CodeFindReplaceState` (dùng chung DAX Query & TMDL)
- `isVisible: Bool`, `showReplace: Bool`
- `query: String`, `replacement: String`, `caseSensitive: Bool`
- `matches: [NSRange]`, `currentMatchIndex: Int`

### `ColumnDecimalPlaces`
- Enum: `.auto` | `.fixed(Int)` (`0...9`), chuyển đổi 2 chiều với `formatString` của cột/measure qua `ColumnFormatShortcut`.

---

## 2. Đợt 2 — Giao diện Trang & Chủ đề (`Design`)

### `PageSizePreset`
- Enum: `.ratio16x9` (`1280×720`), `.ratio4x3` (`960×720`), `.letter` (`816×1056`), `.tooltip` (`320×240`), `.custom(width: Int, height: Int)`.
- Ánh xạ trực tiếp sang `page.width`, `page.height`, `page.displayOption` của PBIR `page.json`.

### `PageFillSpec` (dùng cho `Page background` & `Wallpaper`)
- `colorHex: String?`
- `transparency: Double` (`0...100`)
- `imageResourceName: String?` (tệp trong `StaticResources/RegisteredResources/`)
- `imageFit: PageImageFit` (`.normal`, `.fit`, `.fill`)

### `CustomThemeSpec`
- `name: String`
- `dataColors: [String]` (8 mã màu hex)
- `background: String`, `foreground: String`, `tableAccent: String`
- `fontFamily: String`
- `textSizes: ThemeTextSizes` (`general`, `title`, `card`, `tab`)
- `visualDefaults: ThemeVisualDefaults` (`backgroundHex`, `borderEnabled`, `borderColorHex`, `borderRadius`, `shadowEnabled`)
- `pageDefaults: ThemePageDefaults` (`backgroundHex`, `wallpaperHex`)
- Chuyển đổi 2 chiều với JSON Theme chuẩn Power BI Desktop; lưu chủ đề người dùng tại `~/Library/Application Support/BIPro/Themes/<slug>.json`.

---

## 3. Đợt 3 — Hình khối, Nút, Tối ưu & Đồng bộ Slicer

### `ShapeKind` (23 loại đầy đủ)
- Nhóm chữ nhật (6): `rectangle`, `roundedRectangle`, `snipSingleCorner`, `snipTopCorners`, `roundSingleCorner`, `roundTopCorners`.
- Nhóm cơ bản (11): `oval`, `pill`, `triangle`, `rightTriangle`, `parallelogram`, `trapezoid`, `pentagon`, `hexagon`, `octagon`, `heart`, `speechBubble`, `line`.
- Nhóm mũi tên khối (6): `arrowRight`, `arrowLeft`, `arrowUp`, `arrowDown`, `pentagonArrow`, `chevronArrow`.
- Mỗi giá trị ánh xạ 1-1 tới `tileShape` chuẩn PBIR 2.14.0 (xác minh qua REA Đợt 3).

### `ActionButtonPreset` (10 loại đầy đủ)
- `blank`, `rightArrow`, `reset`, `back`, `information`, `help`, `bookmark`, `applyAllSlicers`, `clearAllSlicers`, (+ `pageNavigator`, `bookmarkNavigator` trong submenu Navigator).
- Gồm `iconShapeType: String`, `defaultAction: VisualLinkAction`, nhãn/biểu tượng mặc định.

### `OptimizationPreset` & `PendingSlicerQueue`
- `OptimizationPreset`: `.queryReduction`, `.interactivity`, `.custom`.
- `isVisualsPaused: Bool` trên trạng thái tương tác báo cáo.
- `pendingSlicerFilters: [String: FilterCondition]` (khóa = `visualID`, chỉ đẩy sang `activeFilters` khi người dùng bấm nút `ApplyAllSlicers`).

### `SyncSlicerEntry`
- `visualID: String`
- `groupName: String`
- `syncOnPages: Set<String>` (tập `pageID` đồng bộ bộ lọc)
- `visibleOnPages: Set<String>` (tập `pageID` hiển thị slicer)
- Đọc/ghi trực tiếp sang `syncGroup` của `visual.json` chuẩn PBIR.

---

## 4. Đợt 4 — Modeling Nâng Cao

### `DataGroupSpec`
- `name: String`, `sourceTable: String`, `sourceColumn: String`
- `mode`:
  - `.list(groups: [ValueGroup], includeOther: Bool, otherLabel: String)`
  - `.binBySize(size: Double, min: Double?, max: Double?)`
  - `.binByCount(count: Int, min: Double?, max: Double?)`
- Sinh biểu thức DAX cột tính toán chuẩn và siêu dữ liệu nhóm cho mô hình.

### `ModelParameterSpec`
- `.numericRange(name: String, dataType: DAXType, min: Double, max: Double, increment: Double, defaultValue: Double?, addSlicer: Bool)`
- `.fields(name: String, items: [FieldParameterItem], addSlicer: Bool)` trong đó `FieldParameterItem` gồm `displayName: String`, `table: String`, `field: String`, `isMeasure: Bool`, `ordinal: Int`.

### `CalculationGroupSpec` & `CalculationItemSpec`
- `CalculationGroupSpec`: `tableName: String`, `precedence: Int`, `columnName: String`, `items: [CalculationItemSpec]`.
- `CalculationItemSpec`: `id: UUID`, `name: String`, `ordinal: Int`, `expression: String` (dùng `SELECTEDMEASURE()`), `formatStringExpression: String?`.
- Đọc/ghi chuẩn TOM/TMDL/T2 trong `PBIXKit` và thực thi trong `DAXEngine`.

### `RefreshScope`
- Enum: `.schemaAndData`, `.schemaOnly`, `.dataOnly`.

---

## 5. Đợt 5 — Visuals Nâng Cao, Visual Calc, Mobile Layout & Find Anomalies

### `SparklineSpec`
- `id: String`, `yField: FieldRef`, `aggregation: AggregationKind`, `xField: FieldRef`
- `chartType: SparklineChartType` (`.line`, `.column`)
- `colorHex: String`, `lineWidth: Double`, `highlightPoints: Set<SparklineMarker>` (`.min`, `.max`, `.first`, `.last`)

### `VisualCalculationSpec`
- `id: String`, `name: String`, `expression: String`, `isHidden: Bool`
- `VisualCalcWindowOp`: `runningSum`, `movingAverage`, `previous`, `next`, `first`, `last`, `index`, `range`, `collapse`, `expand`, `isAtLevel`.

### `DecompositionTreeState`
- `analyzeField: FieldRef`, `explainByFields: [FieldRef]`
- `expandedLevels: [DecompositionLevel]` (mỗi cấp gồm chiều phân rã + chế độ `.manual` / `.highValue` / `.lowValue` + giá trị nút đang chọn).

### `NarrativeSpec`
- `blocks: [NarrativeBlock]` gồm `.text(String)` và `.dynamicValue(id: String, name: String, daxExpression: String, formatString: String?)`.

### `KeyInfluencerResult`
- `targetDescription: String`, `overallAverage: Double`
- `influencers: [InfluencerFactor]` (`column`, `conditionLabel`, `impactDelta`, `impactRatio`, `sampleCount`, `segments: [SegmentBucket]`).

### `MobileLayoutState`
- `pageID: String`, `gridColumns: Int` (mặc định 12 cột trên khung `320×568`)
- `placements: [String: MobileVisualPlacement]` (`visualID` → `row`, `col`, `rowSpan`, `colSpan`, `zOrder`).
- Đọc/ghi riêng vào `mobileState` của PBIR, không động vào toạ độ Desktop.

### `AnomalyDetectionConfig` & `AnomalyPoint`
- `isEnabled: Bool`, `sensitivity: Double` (`0...100`, mặc định `70`), `explainBy: [FieldRef]`
- `AnomalyPoint`: `index: Int`, `actual: Double`, `expected: Double`, `lowerBound: Double`, `upperBound: Double`, `isAnomaly: Bool`, `explanations: [AnomalyExplanation]`.
