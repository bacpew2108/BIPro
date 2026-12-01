# Hợp đồng kỹ thuật: Phase O — Hoàn thiện Toàn diện Ứng dụng (`0.4 Beta`)

**Thư mục**: `specs/020-o-hoan-thien-04-beta` | **Ngày**: 2026-11-30 | **Plan**: [../plan.md](../plan.md)

---

## 1. Hợp đồng Mã trợ năng mới (`AXID`)

Mọi mã mới tuân thủ `Sources/BIPro/DesignSystem/AccessibilityID.swift` (tiền tố `bipro.`, chỉ gắn lên điều khiển lá, đồng bộ 1-1 với `UITests/BIProUITests/Support/IDs.swift` và `specs/017-i-ui-test-xcode/contracts/accessibility-identifiers.md`):

| Nhóm | Mã `bipro.*` |
|---|---|
| **Nhóm 1 (O1)** | `bipro.pagetabs.desktopLayout`, `bipro.pagetabs.mobileLayout`, `bipro.addData.sqlServer`, `bipro.addData.sample`, `bipro.start.sampleData`, `bipro.qna.convertToVisual`, `bipro.pq.runScript.editor`, `bipro.pq.runScript.ok`, `bipro.pq.runScript.trustConfirm` |
| **Nhóm 2 (O2)** | `bipro.options.section.<id>`, `bipro.options.python.path`, `bipro.options.python.test`, `bipro.options.r.path`, `bipro.options.r.test`, `bipro.options.autoRecovery.toggle`, `bipro.options.autoRecovery.interval`, `bipro.recovery.restore`, `bipro.recovery.discard`, `bipro.tmdl.previewDiff`, `bipro.tmdl.diff.apply`, `bipro.tmdl.newScript` |
| **Nhóm 3 (O3)** | `bipro.chart.zoom.x`, `bipro.chart.zoom.y`, `bipro.azureMap.baseStyle.vector`, `bipro.azureMap.baseStyle.mapkit`, `bipro.report.upgradeLegacyPBIR` |
| **Nhóm 4 (O4)** | `bipro.backstage.import.pbit`, `bipro.backstage.export.pbit`, `bipro.backstage.saveAs.pbip`, `bipro.getData.odata`, `bipro.odata.url`, `bipro.odata.connect`, `bipro.export.xlsx` |

---

## 2. Hợp đồng API lõi theo Nhóm

### Nhóm 1 (O1)
```swift
// Sources/BIPro/Model/SampleDatasetBuilder.swift
public enum SampleDatasetBuilder {
    public static func buildFinancialsDataset() -> SampleDatasetResult
}

// Sources/MEngine/Functions/ScriptFunctions.swift
public enum ScriptLanguage: String, Sendable, Codable { case python, r }

public protocol ScriptTrustProvider: Sendable {
    func isTrusted(language: ScriptLanguage, scriptHash: String) -> Bool
}

public enum ScriptMExecutor {
    public static func execute(
        language: ScriptLanguage,
        script: String,
        inputs: [String: MTable],
        interpreterPath: String?,
        timeout: TimeInterval
    ) throws -> MTable // 2 cột: [Name, Value]
}
```
- **Ràng buộc PQ Ribbon cuối Nhóm 1:** `PQRibbonCatalog` có **0 nút `disabled-by-design`** (`transform.runRScript` và `transform.runPythonScript` đều hoạt động).

### Nhóm 2 (O2)
```swift
// Sources/BIPro/Shell/AutoRecoveryManager.swift
@MainActor final class AutoRecoveryManager {
    static let shared: AutoRecoveryManager
    func scheduleSnapshot(documentID: UUID, displayName: String, originalURL: URL?, writer: () throws -> Data)
    func clearSnapshot(documentID: UUID)
    func pendingRecoveries() -> [AutoRecoveryEntry]
}

// Sources/BIPro/Query/TMDLDiffSheet.swift
public enum TMDLDiffEngine {
    public static func diff(old: String, new: String, contextLines: Int = 3) -> [TMDLDiffLine]
}

// Sources/BIPro/Query/SourceFunctions.swift
public enum NativeQueryParameterizer {
    public static func bind(
        sql: String,
        parameters: NativeQueryParameters,
        dialect: SQLDialect
    ) throws -> BoundNativeQuery
}
```
- **Ràng buộc `OptionsDialog` cuối Nhóm 2:** Tối thiểu **13/22 mục** cục bộ hoạt động; 9 mục Cloud/Windows giữ disabled kèm tooltip giải thích.

### Nhóm 3 (O3)
```swift
// Sources/BIPro/Visuals/ReportPageTooltip.swift
@MainActor final class LiveTooltipLoader {
    func load(
        pageID: String,
        sourceVisualID: String,
        pointKey: String,
        filterContext: [FilterRule],
        evaluator: @escaping @Sendable () async -> LiveTooltipSnapshot
    ) async -> LiveTooltipSnapshot?
    func cancelPending()
}

// Sources/PBIXKit/Writing/LegacyToPBIRConverter.swift
public enum LegacyToPBIRConverter {
    public static func convert(legacyLayoutData: Data) throws -> LegacyUpgradeResult
}
```
- **Ràng buộc `FormatCatalog` cuối Nhóm 3:** Toàn bộ 31 thuộc tính phạm vi O3-01 có `rendered == true`; `actionButton` có `addable == true` cho `text`, `fill`, `outline`.
- **Ràng buộc vệ sinh mã nguồn:** Không còn `Sources/BIPro/Query/QueryToolbar.swift`; `swift build` đạt **0 warning SwiftPM** và **0 warning Swift 6**.

### Nhóm 4 (O4)
```swift
// Sources/PBIXKit/PBIP/PBIPReader.swift & PBIPWriter.swift
public enum PBIPReader {
    public static func read(pbipFileURL: URL) throws -> PBIPDocument
}
public enum PBIPWriter {
    public static func write(_ document: PBIPDocument, to pbipFileURL: URL) throws
}

// Sources/PBIXKit/PBIT/PBITReader.swift & PBITWriter.swift
public enum PBITReader {
    public static func read(pbitURL: URL) throws -> PBITPackage
}
public enum PBITWriter {
    public static func write(_ package: PBITPackage, to pbitURL: URL) throws
}

// Sources/Connectors/OData/ODataSource.swift
public struct ODataSource: Sendable {
    public func listEntitySets(config: ODataServiceConfig) async throws -> [ODataEntitySet]
    public func fetchEntitySet(_ name: String, config: ODataServiceConfig) async throws -> TableData
}

// Sources/BIPro/Export/XLSXExporter.swift
public enum XLSXExporter {
    public static func export(spec: XLSXWorksheetSpec) throws -> Data
}
```

---

## 3. Hợp đồng Phát hành & Kiểm chuẩn `0.4 Beta`

1. **Phiên bản bundle:** `0.4.0` (hiển thị người dùng **`0.4 Beta`**) đồng bộ trên `BI Pro.app`, `PBIXQuickLook.appex`, `PBIXThumbnail.appex` trong `scripts/build-app.sh`.
2. **Đóng gói:** Chỉ chạy `zsh scripts/build-app.sh release` và `codesign --verify --deep --strict "build/BI Pro.app"`. **Không tạo `scripts/build-dmg.sh` hay tệp `.dmg`.**
3. **Sổ phủ & Hover:**
   - `python3 scripts/ui_coverage.py check --final --no-regen` đạt **0 mục `pending`**.
   - `HoverCoverageTests` đạt **0 vi phạm** (mọi điều khiển bấm được có `.biHover()` hoặc `.biPlain`, nút vô hiệu không gắn hover và có tooltip lý do).
4. **Cổng Power BI Desktop `2.160.1151.0`:**
   - Tệp `.pbix` kiểm chứng (Bookmark filter restore, 31 Format props, Legacy-upgraded PBIR), `.pbit` và thư mục `.pbip` mở sạch **0 lỗi** trên Desktop `2.160.1151.0`.
