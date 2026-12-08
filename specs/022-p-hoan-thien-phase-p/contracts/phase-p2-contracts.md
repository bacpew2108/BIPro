# Hợp đồng — Hoàn thiện Phase P (022)

Chữ ký Swift chốt trước khi viết code. Tên có thể tinh chỉnh khi cài đặt nếu không đổi ý nghĩa; mọi thay đổi ghi lại ở đây.

## 1. Định dạng tệp (PBIXKit)

```swift
// PBIR/PBIVizPackage.swift (mở rộng)
public struct PBIVizCapabilities: Sendable, Equatable { public var dataRoles: [PBIVizDataRole]; public var mappings: [PBIVizMapping] }
public struct PBIVizMapping: Sendable, Equatable { public enum Kind: String, Sendable { case categorical, single, table, matrix, unknown }
                                                  public var kind: Kind; public var categoryRoles: [String]; public var valueRoles: [String] }
extension PBIVizPackage { public var capabilities: PBIVizCapabilities; public var rawPbivizJSON: Data; public var packageJSON: Data }
public enum PBIVizReader { public static func read(data: Data) throws -> PBIVizPackage }   // lỗi: PBIVizError.notZip/.missingDescriptor/.invalidGUID/.emptyScript

// PBIR/PBIVizEmbedding.swift (mới)
public enum PBIVizEmbedding {
    /// Các phần cần thêm vào archive: `Report/CustomVisuals/<guid>/package.json`, `…/resources/<guid>.pbiviz.json`.
    public static func parts(for package: PBIVizPackage) -> [String: Data]
    /// Vá `report.json`: thêm (hoặc thay) gói `CustomVisual` cho `guid`, giữ byte phần còn lại.
    public static func addingResourcePackage(guid: String, to reportJSON: Data) throws -> Data
    /// Đọc gói nhúng từ một archive (`.pbix`) hoặc tập tệp báo cáo (`.pbip`).
    public static func packages(in reportFiles: [String: Data]) -> [PBIVizPackage]
    public static func publicCustomVisuals(in reportJSON: Data) -> [String]
}

// PBIP/PBIPPackage.swift (viết lại)
public struct PBIPProject: Sendable { /* xem data-model.md */ }
public enum PBIPReader { public static func read(pbipFileURL: URL) throws -> PBIPProject }
public enum PBIPWriter {
    /// Ghi theo cấu trúc Desktop 2.160 (QUAN-SAT §2.2); giữ tệp không quản lý; xoá tệp báo cáo đã bị xoá khỏi `project.reportFiles`.
    public static func write(_ project: PBIPProject, to pbipFileURL: URL, previous: PBIPProject?) throws
}

// PBIT/PBITPackage.swift (mở rộng)
public struct PBITParameterSpec { public var type: MParamType; public var isRequired: Bool; public var defaultValue: String?; public var allowedValues: [String]?; /* + name, description */ }
public enum PBITParameterInjector { public static func inject(values: [String: String], specs: [PBITParameterSpec], into schema: Data) throws -> Data }
```

## 2. Dựng mô hình (BIPro)

```swift
// Model/Build/ModelDefinition.swift (mới)
struct ModelDefinition: Sendable { init(tomJSON: Data) throws; init(tmdl: TMDLModel) throws }
// Model/Build/ModelBuilder.swift (mới)
enum ModelBuilder {
    struct Result { var workspace: Workspace; var tableErrors: [String: String] }
    /// Bắt đầu từ NewDocument.blank(), đánh giá M theo thứ tự phụ thuộc, áp ModelEdit một lần, gắn báo cáo `reportParts`.
    static func build(_ def: ModelDefinition, reportParts: [String: Data], progress: RefreshProgressState?) async throws -> Result
}
// Shell/PBIPOpener.swift (mới)
enum PBIPOpener { static func open(pbipURL: URL) async throws -> (Workspace, PBIPProject) }   // R1: cache.abf hoặc ModelBuilder
```

## 3. Custom visual (BIPro)

```swift
// Visuals/Custom/CustomVisualQueryAdapter.swift (mới)
enum CustomVisualQueryAdapter { static func standardVisual(for visual: ReportVisual, package: PBIVizPackage) -> ReportVisual? }   // nil = ánh xạ chưa hỗ trợ
// Visuals/Custom/PBIVizDataViewEncoder.swift (mới)
enum PBIVizDataViewEncoder { static func encode(_ view: DataView, roles: [String: String] /* queryRef → vai trò */, mapping: PBIVizMapping) -> String /* JSON */ }
// Visuals/Custom/PBIVizBridge.swift (sửa): HTML tạo window.powerbi trước JS gói; gọi plugins[guid].create rồi update
// Visuals/Custom/CustomVisualHostView.swift (tách ra): nhận LiveVisualData, kích thước, theme; message biproSelect/biproError/biproRendered
// DocumentState+CustomVisuals.swift (mới)
extension DocumentState {
    func beginImportCustomVisual()                       // cảnh báo → NSOpenPanel → importCustomVisual(from:)
    func importCustomVisual(from url: URL) throws -> PBIVizPackage
    func insertCustomVisual(guid: String) -> String?
}
```

## 4. Dự án `.pbip` (BIPro)

```swift
extension UTType { static let pbip: UTType }             // com.microsoft.powerbi.pbip
struct PBIXDocument { enum Content { case pbix(Workspace), pbipManifest(Data) } }
// Shell/PBIPFileWatcher.swift (viết lại trên FSEvents)
final class PBIPFileWatcher { init(rootURL: URL, latency: TimeInterval = 1, onChange: @escaping @MainActor ([String]) -> Void); func start(); func stop() }
extension DocumentState {
    func saveToPBIPProject() throws                       // ⌘S khi gắn dự án; chụp vân tay sau khi ghi
    func applyExternalPBIPChanges() async                 // hỏi nếu có thay đổi chưa lưu; tải lại tại chỗ
}
```

## 5. Giao diện và mã AXID

| Thành phần | AXID | Ghi chú |
|---|---|---|
| Ribbon Home ▸ More visuals | `bipro.ribbon.cmd.moreVisuals` | menu |
| Mục From my files | `bipro.ribbon.cmd.moreVisuals.fromFile` | |
| Hộp cảnh báo nhập | `bipro.cv.caution` (+ `.import`, `.cancel`, `.dontShow`) | |
| Thông báo nhập xong | `bipro.cv.importSuccess` | |
| Hàng visual tuỳ biến | `bipro.vis.custom.<guid>` | dưới thư viện |
| Khung visual tuỳ biến | `bipro.cv.host` (+ `.trust`, `.error`) | |
| Banner thay đổi ngoài | `bipro.pbip.reloadBanner` (+ `.apply`, `.dismiss`) | AXID cũ giữ |
| Hộp tham số `.pbit` | `bipro.pbit.parameterPrompt` (+ `.load`, `.cancel`, `.param.<tên>`) | AXID cũ giữ |

Mỗi dòng thêm vào `docs/ui-test/COVERAGE.tsv`.
