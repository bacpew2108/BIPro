# Data Model: Phase O — Hoàn thiện Toàn diện Ứng dụng (`0.4 Beta`)

**Thư mục**: `specs/020-o-hoan-thien-04-beta` | **Ngày**: 2026-11-30 | **Spec**: [spec.md](spec.md)

Mô tả các thực thể dữ liệu mới và mở rộng qua 4 nhóm triển khai. Mọi kiểu đều tuân thủ Swift 6 concurrency (`Sendable`, `Equatable`, `Codable` khi lưu cấu hình/PBIR/PBIP/PBIT).

---

## 1. Nhóm 1 — Dữ liệu mẫu & Kịch bản Power Query

### `SampleDatasetSpec` (`Sources/BIPro/Model/SampleDatasetBuilder.swift`)
- `tableName: String` (`"Financials"`)
- `columns: [SampleColumnDef]` — đúng 16 cột chuẩn Desktop `2.160`:
  `Segment` (Text), `Country` (Text), `Product` (Text), `Discount Band` (Text), `Units Sold` (Double), `Manufacturing Price` (Double), `Sale Price` (Double), `Gross Sales` (Double), `Discounts` (Double), `Sales` (Double), `COGS` (Double), `Profit` (Double), `Date` (Date), `Month Number` (Int64), `Month Name` (Text), `Year` (Int64).
- `measures: [SampleMeasureDef]` — `Total Sales`, `Total Profit`, `Profit Margin %`.

### `ScriptExecutionRequest` & `ScriptExecutionResult` (`Sources/MEngine/Functions/ScriptFunctions.swift`)
- `language: ScriptLanguage` (`.python` | `.r`)
- `script: String`
- `inputs: [String: MTable]` (mặc định `["dataset": previousTable]`)
- `interpreterPath: String?` (đọc từ `AppPreferences` nếu có)
- `timeoutSeconds: TimeInterval` (mặc định `15.0`)
- Kết quả trả về: `MTable` gồm 2 cột `Name: String`, `Value: MTable` (mỗi bảng xuất ra từ script).

### `ScriptTrustStore`
- Lưu tập `trustedScriptHashes: Set<String>` (SHA-256 của `(language, script)`) theo phiên làm việc (hoặc theo chính sách `global.security` trong `AppPreferences`).

---

## 2. Nhóm 2 — Options, AutoRecovery, TMDL Diff & Bookmark Data State

### `AppPreferences` mở rộng (`Sources/BIPro/Settings/AppPreferences.swift`)
- `pythonInterpreterPath: String` (rỗng = tự dò)
- `rInterpreterPath: String` (rỗng = tự dò)
- `pqEditorFontSize: Double` (`11...18`, mặc định `13`)
- `pqEditorShowWhitespace: Bool` (mặc định `false`)
- `pqPreviewRowLimit: Int` (`200 | 500 | 1000`, mặc định `1000`)
- `scriptTrustPolicy: ScriptTrustPolicy` (`.promptPerSession` | `.alwaysBlock`)
- `allowSelfSignedDatabaseTLS: Bool` (mặc định `false`)
- `autoRecoveryEnabled: Bool` (mặc định `true`)
- `autoRecoveryIntervalMinutes: Int` (`1 | 5 | 10`, mặc định `5`)
- `fileLocaleIdentifier: String?` (`nil` = theo hệ thống, hoặc `"vi-VN"`, `"en-US"`, ...)

### `AutoRecoveryEntry` (`Sources/BIPro/Shell/AutoRecoveryManager.swift`)
- `documentID: UUID`
- `originalURL: URL?`
- `displayName: String`
- `savedAt: Date`
- `snapshotPath: URL` (nằm trong `~/Library/Application Support/BIPro/AutoRecovery/`)
- **Bất biến bảo mật:** Tuyệt đối không chứa mật khẩu, API key, Bearer token hoặc `SecurityBindings`.

### `TMDLDiffLine` & `TMDLScriptTab` (`Sources/BIPro/Query/TMDLDiffSheet.swift`)
- `TMDLDiffLine`: `id: Int`, `kind: Kind` (`.context` | `.added` | `.removed`), `oldLineNumber: Int?`, `newLineNumber: Int?`, `text: String`.
- `TMDLScriptTab`: `id: UUID`, `title: String`, `sourceText: String`, `isDetachedScript: Bool`.

### `BookmarkExplorationSnapshot` (`Sources/PBIXKit/ReportBookmarks.swift`)
- `slicerStates: [String: BookmarkSlicerState]` (key = `visualID`: danh sách giá trị chọn, khoảng số/ngày, chế độ loại trừ).
- `pageFilters: [FilterRuleSnapshot]`
- `reportFilters: [FilterRuleSnapshot]`
- `selectedDataPoints: [String: [String]]`
- Chuyển đổi 2 chiều với JSON `explorationState` chuẩn Power BI Desktop (khi `suppressData == false`).

### `NativeQueryParameterBinding` (`Sources/BIPro/Query/SourceFunctions.swift`)
- `enum NativeQueryParameters: Sendable`: `.positional([MValue])` | `.named([String: MValue])`.
- `enum SQLDialect: Sendable`: `.sqlite`, `.postgres`, `.mysql`, `.sqlServer`.

---

## 3. Nhóm 3 — 31 Format Properties, Live Tooltip, MapKit, Card v2 & Legacy Upgrade

### `VisualContainerFormat` mở rộng (`Sources/BIPro/Report/Edit/FormatCatalog.swift` & `ReportCanvas.swift`)
- `titleFontFamily: String?`, `titleWrap: Bool`
- `subTitle: VisualSubTitleFormat` (`show`, `text`, `fontSize`, `fontColor`)
- `divider: VisualDividerFormat` (`show`, `color`)
- `dropShadow: VisualDropShadowFormat` (`show`, `color`, `transparency`, `blur`, `spread`, `distance`, `angleDegrees`)
- `padding: VisualPaddingFormat` (`top`, `bottom`, `left`, `right`)
- `showVisualHeader: Bool`

### `CartesianAxisAndZoomFormat` (`Sources/BIPro/Visuals/Charts/CartesianChart.swift`)
- `categoryAxisShow: Bool`, `categoryAxisShowTitle: Bool`
- `valueAxisShow: Bool`, `valueAxisShowTitle: Bool`, `valueAxisInvert: Bool`
- `zoomSliderEnabled: Bool`, `zoomXRange: ClosedRange<Double>`, `zoomYRange: ClosedRange<Double>`
- `lineAreaShow: Bool`, `lineAreaFillTransparency: Double`

### `MatrixLayoutFormat` (`Sources/BIPro/Visuals/Matrix/MatrixVisual.swift`)
- `gridHorizontal: Bool`, `gridVertical: Bool`
- `rowHeadersUnfrozen: Bool`
- `layoutMode: MatrixLayoutMode` (`.compact` | `.outline` | `.tabular`)

### `LiveTooltipCacheKey` (`Sources/BIPro/Visuals/ReportPageTooltip.swift`)
- `tooltipPageID: String`, `sourceVisualID: String`, `pointKey: String`, `filterSignature: Int`
- LRU Cache giữ tối đa `32` mục `LiveTooltipSnapshot` (dữ liệu đã chạy DAX cho tối đa 4 visual trên trang Tooltip).

### `AzureMapBaseStyle` (`Sources/BIPro/Visuals/Maps/AzureMapVisual.swift`)
- `enum AzureMapBaseStyle: String, Codable, Sendable`: `.offlineVector`, `.appleMapKit`.

### `CardReferenceLabelSpec` (`Sources/BIPro/Visuals/Cards/CardVisual.swift`)
- `title: String`, `valueText: String`, `deltaPercent: Double?`, `isPositiveGood: Bool`, `sparklinePoints: [Double]?`.

### `LegacyUpgradeResult` (`Sources/PBIXKit/Writing/LegacyToPBIRConverter.swift`)
- `pbirFiles: [String: Data]` (bộ tệp `Report/definition/**`)
- `migratedPageCount: Int`, `migratedVisualCount: Int`, `warnings: [String]`
- Bất biến: `DataModel` ABF và `SecurityBindings` không nằm trong tập tệp bị thay đổi.

---

## 4. Nhóm 4 — `.pbip`, `.pbit`, `OData.Feed` & `.xlsx`

### `PBIPProjectManifest` (`Sources/PBIXKit/PBIP/`)
- `version: String` (vd. `"1.0"`)
- `artifacts: [PBIPArtifactRef]` (trỏ `report.path`, vd. `"<Name>.Report"`)
- `settings: PBIPSettings` (`enableAutoRecovery: Bool`)
- Kèm tệp định danh `<Name>.Report/definition.pbir` và `<Name>.SemanticModel/definition.pbism` (xác minh chính xác ở W0 Nhóm 4).

### `PBITPackage` (`Sources/PBIXKit/PBIT/`)
- `dataModelSchemaJSON: Data` (UTF-16LE JSON theo cấu trúc `DataModelSchema` chuẩn Power BI)
- `reportArchiveEntries: [String: Data]` (PBIR hoặc Layout + `StaticResources`)
- `parameters: [PBITParameterPrompt]` (`name`, `type`, `defaultValue`, `allowedValues`)
- **Bất biến:** Không bao giờ đóng gói `DataModel` (dữ liệu nhị phân) vào tệp `.pbit`.

### `ODataServiceConfig` & `ODataEntitySet` (`Sources/Connectors/OData/ODataSource.swift`)
- `serviceURL: URL`, `authKind: WebAuthKind`, `maxPages: Int` (mặc định `500`), `headers: [String: String]`
- `ODataEntitySet`: `name: String`, `entityTypeName: String`, `properties: [(name: String, edmType: String)]`

### `XLSXWorksheetSpec` (`Sources/BIPro/Export/XLSXExporter.swift`)
- `sheetName: String` (lọc ký tự cấm Excel `\ / ? * [ ] :`, cắt tối đa 31 ký tự)
- `columns: [XLSXColumnHeader]` (`name`, `kind: ColumnKind`)
- `rows: [[XLSXCellValue]]` (`.empty`, `.text(String)`, `.number(Double)`, `.bool(Bool)`, `.date(Date)`)
