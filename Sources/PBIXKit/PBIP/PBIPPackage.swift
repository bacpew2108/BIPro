// Đợt 022 (T037, QUAN-SAT §2.2): đọc/ghi dự án Power BI Project (`.pbip`) theo đúng cấu trúc Power BI Desktop 2.160 ghi
// (`docs/phase-p-evidence/vm/pbip-desktop/`):
//   <X>.pbip, .gitignore (`**/.pbi/localSettings.json`, `**/.pbi/cache.abf`),
//   <X>.Report/{.platform, definition.pbir, definition/**, CustomVisuals/**, StaticResources/**},
//   <X>.SemanticModel/{.platform, definition.pbism (version 4.2), definition/**/*.tmdl, diagramLayout.json, .pbi/{cache.abf, …}}.
// JSON như Desktop: không `$schema` (trừ `.platform`), thụt 2 dấu cách, `"khoá": giá trị`, xuống dòng CRLF, không xuống dòng cuối.
// Ghi: tệp không đổi byte thì không ghi lại; tệp lạ (`.pbi/*`, `diagramLayout.json`, `.gitignore` sẵn có) giữ nguyên; tệp báo cáo
// và TMDL không còn trong dự án thì xoá. Mỗi tệp ghi qua tệp tạm rồi đổi tên.
import Foundation

public enum PBIPError: Error, Equatable, Sendable, CustomStringConvertible {
    case missing(String)
    case invalid(String)

    public var description: String {
        switch self {
        case .missing(let path): lt("Dự án thiếu \(path).", "The project is missing \(path).")
        case .invalid(let why): lt("Dự án không hợp lệ: \(why)", "The project isn't valid: \(why)")
        }
    }
}

/// `.platform` của một thư mục trong dự án (Fabric git integration).
public struct PBIPPlatform: Equatable, Sendable {
    public var type: String
    public var displayName: String
    public var logicalId: String

    public init(type: String, displayName: String, logicalId: String) {
        self.type = type
        self.displayName = displayName
        self.logicalId = logicalId
    }
}

public struct PBIPProject: Equatable, Sendable {
    public var name: String
    /// Trong `<X>.Report/`: `definition/**`, `CustomVisuals/**`, `StaticResources/**` (không gồm `.pbi/`, `.platform`, `definition.pbir`).
    public var reportFiles: [String: Data]
    /// Trong `<X>.SemanticModel/definition/` (ví dụ `tables/Financials.tmdl`).
    public var tmdlFiles: [String: String]
    /// `<X>.SemanticModel/.pbi/cache.abf`: dữ liệu đã nạp (cùng định dạng phần `DataModel` của `.pbix`).
    public var cacheABF: Data?
    public var reportPlatform: PBIPPlatform?
    public var modelPlatform: PBIPPlatform?
    /// Tệp trong dự án mà BI Pro không quản lý, tương đối với thư mục gốc (giữ nguyên khi ghi).
    public var unmanaged: [String]
    public var enableAutoRecovery: Bool
    /// Thư mục báo cáo/mô hình đã đọc (tương đối với thư mục gốc). nil = dự án mới: thư mục theo tên tệp `.pbip`.
    public var reportPath: String?
    public var modelPath: String?
    /// `byPath` của `definition.pbir` khi mô hình nằm ngoài thư mục dự án (mô hình dùng chung; tương đối với thư mục báo cáo).
    /// Lưu tại chỗ ghi về mô hình đó; dự án mới (`asNewProject`) thì chép mô hình vào dự án (review 2026-12-08 #8).
    public var externalModelReference: String?

    public init(name: String, reportFiles: [String: Data], tmdlFiles: [String: String], cacheABF: Data? = nil,
                reportPlatform: PBIPPlatform? = nil, modelPlatform: PBIPPlatform? = nil, unmanaged: [String] = [],
                enableAutoRecovery: Bool = true) {
        self.name = name
        self.reportFiles = reportFiles
        self.tmdlFiles = tmdlFiles
        self.cacheABF = cacheABF
        self.reportPlatform = reportPlatform
        self.modelPlatform = modelPlatform
        self.unmanaged = unmanaged
        self.enableAutoRecovery = enableAutoRecovery
    }

    public var reportFolder: String { reportPath ?? "\(name).Report" }
    public var modelFolder: String { modelPath ?? "\(name).SemanticModel" }

    /// Bản để ghi thành dự án mới ở chỗ khác (Lưu thành): thư mục và `.platform` theo tên tệp mới, bỏ tệp không quản lý của dự án cũ.
    public func asNewProject() -> PBIPProject {
        var copy = self
        copy.reportPath = nil
        copy.modelPath = nil
        copy.externalModelReference = nil
        copy.unmanaged = []
        return copy
    }
}

public enum PBIPReader {
    /// Đọc dự án từ tệp `<X>.pbip` (hoặc thư mục chứa một tệp `.pbip`). Thiếu thư mục báo cáo hay mô hình thì ném lỗi có tên đường dẫn.
    public static func read(pbipFileURL: URL) throws -> PBIPProject {
        let fm = FileManager.default
        var pbip = pbipFileURL
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: pbip.path, isDirectory: &isDir), isDir.boolValue {
            let items = try fm.contentsOfDirectory(at: pbip, includingPropertiesForKeys: nil)
            guard let found = items.first(where: { $0.pathExtension.lowercased() == "pbip" }) else { throw PBIPError.missing("*.pbip") }
            pbip = found
        }
        guard fm.fileExists(atPath: pbip.path) else { throw PBIPError.missing(pbip.lastPathComponent) }
        let root = pbip.deletingLastPathComponent()
        let name = pbip.deletingPathExtension().lastPathComponent
        let manifest = (try? JSONSerialization.jsonObject(with: Data(contentsOf: pbip))) as? [String: Any]
        guard let manifest else { throw PBIPError.invalid(lt("\(pbip.lastPathComponent) không phải JSON", "\(pbip.lastPathComponent) isn't JSON")) }
        let reportPath = ((manifest["artifacts"] as? [[String: Any]])?.first?["report"] as? [String: Any])?["path"] as? String ?? "\(name).Report"
        let reportDir = root.appendingPathComponent(reportPath, isDirectory: true)
        guard fm.fileExists(atPath: reportDir.path) else { throw PBIPError.missing(reportPath) }
        let autoRecovery = (manifest["settings"] as? [String: Any])?["enableAutoRecovery"] as? Bool ?? true

        var modelDir = root.appendingPathComponent("\(name).SemanticModel", isDirectory: true)
        var modelRef = "\(name).SemanticModel"
        let pbir = reportDir.appendingPathComponent("definition.pbir")
        if let object = (try? JSONSerialization.jsonObject(with: Data(contentsOf: pbir))) as? [String: Any],
           let path = ((object["datasetReference"] as? [String: Any])?["byPath"] as? [String: Any])?["path"] as? String {
            modelRef = path
            modelDir = reportDir.appendingPathComponent(path, isDirectory: true).standardizedFileURL
        }
        guard fm.fileExists(atPath: modelDir.path) else { throw PBIPError.missing(modelRef) }
        let definition = modelDir.appendingPathComponent("definition", isDirectory: true)
        guard fm.fileExists(atPath: definition.path) else { throw PBIPError.missing("\(modelDir.lastPathComponent)/definition") }

        var reportFiles: [String: Data] = [:]
        var tmdlFiles: [String: String] = [:]
        var unmanaged: [String] = []
        for rel in files(under: reportDir) {
            if rel == "definition.pbir" || rel == ".platform" { continue }
            if rel.split(separator: "/").contains(where: { $0.hasPrefix(".") }) {
                unmanaged.append("\(reportPath)/\(rel)")
                continue
            }
            reportFiles[rel] = try Data(contentsOf: reportDir.appendingPathComponent(rel))
        }
        for rel in files(under: modelDir) {
            if rel == "definition.pbism" || rel == ".platform" || rel == ".pbi/cache.abf" { continue }
            if rel.hasPrefix("definition/"), rel.hasSuffix(".tmdl"), !rel.split(separator: "/").contains(where: { $0.hasPrefix(".") }) {
                tmdlFiles[String(rel.dropFirst("definition/".count))] = try String(contentsOf: modelDir.appendingPathComponent(rel), encoding: .utf8)
            } else {
                unmanaged.append("\(modelDir.lastPathComponent)/\(rel)")
            }
        }
        let cache = try? Data(contentsOf: modelDir.appendingPathComponent(".pbi/cache.abf"))
        var project = PBIPProject(name: name, reportFiles: reportFiles, tmdlFiles: tmdlFiles, cacheABF: cache,
                                  reportPlatform: platform(reportDir), modelPlatform: platform(modelDir),
                                  unmanaged: unmanaged.sorted(), enableAutoRecovery: autoRecovery)
        let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path + "/"
        let modelFull = modelDir.standardizedFileURL.resolvingSymlinksInPath().path
        project.reportPath = reportPath
        if modelFull.hasPrefix(rootPath) {
            project.modelPath = String(modelFull.dropFirst(rootPath.count))
        } else {
            project.externalModelReference = modelRef
        }
        return project
    }

    /// Tệp thường dưới `dir` (đường dẫn tương đối, đã sắp xếp).
    public static func files(under dir: URL) -> [String] {
        guard let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.isRegularFileKey]) else { return [] }
        let base = dir.standardizedFileURL.resolvingSymlinksInPath().path
        var out: [String] = []
        for case let url as URL in e where (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
            let full = url.standardizedFileURL.resolvingSymlinksInPath().path
            guard full.hasPrefix(base + "/") else { continue }
            out.append(String(full.dropFirst(base.count + 1)))
        }
        return out.sorted()
    }

    private static func platform(_ dir: URL) -> PBIPPlatform? {
        guard let object = (try? JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent(".platform")))) as? [String: Any],
              let metadata = object["metadata"] as? [String: Any], let config = object["config"] as? [String: Any],
              let id = config["logicalId"] as? String else { return nil }
        return PBIPPlatform(type: metadata["type"] as? String ?? "", displayName: metadata["displayName"] as? String ?? "", logicalId: id)
    }
}

public enum PBIPWriter {
    static let gitignore = "**/.pbi/localSettings.json\r\n**/.pbi/cache.abf"

    /// Ghi `project` vào thư mục của `pbipFileURL` (`<thư mục>/<X>.pbip`). Tên dự án lấy theo tên tệp.
    public static func write(_ project: PBIPProject, to pbipFileURL: URL) throws {
        let fm = FileManager.default
        var project = project
        project.name = pbipFileURL.deletingPathExtension().lastPathComponent
        let root = pbipFileURL.deletingLastPathComponent()
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let reportDir = root.appendingPathComponent(project.reportFolder, isDirectory: true)
        let modelReference = project.modelPath == nil ? project.externalModelReference : nil
        let modelDir = modelReference.map { reportDir.appendingPathComponent($0, isDirectory: true).standardizedFileURL }
            ?? root.appendingPathComponent(project.modelFolder, isDirectory: true)

        let ignore = root.appendingPathComponent(".gitignore")
        if !fm.fileExists(atPath: ignore.path) { try put(Data(gitignore.utf8), at: ignore) }
        try put(json(.object([
            ("version", .string("1.0")),
            ("artifacts", .array([.object([("report", .object([("path", .string(project.reportFolder))]))])])),
            ("settings", .object([("enableAutoRecovery", .bool(project.enableAutoRecovery))])),
        ])), at: pbipFileURL)

        // Báo cáo.
        let existingReport = Set(PBIPReader.files(under: reportDir))
        try put(platform(project.reportPlatform, type: "Report", name: project.name, existing: reportDir), at: reportDir.appendingPathComponent(".platform"))
        try put(json(.object([
            ("version", .string("4.0")),
            ("datasetReference", .object([("byPath", .object([("path", .string(modelReference
                ?? String(repeating: "../", count: project.reportFolder.split(separator: "/").count) + project.modelFolder))]))])),
        ])), at: reportDir.appendingPathComponent("definition.pbir"))
        for (rel, data) in project.reportFiles.sorted(by: { $0.key < $1.key }) {
            try check(rel)
            try put(data, at: reportDir.appendingPathComponent(rel))
        }
        let managedReport = ["definition/", "CustomVisuals/", "StaticResources/"]
        // So không phân biệt hoa thường: đĩa macOS mặc định coi `a` và `A` là một tệp, đổi tên chỉ khác hoa thường không được xoá
        // mất tệp vừa ghi (review 2026-12-09 #5).
        let reportKeep = Set(project.reportFiles.keys.map { $0.lowercased() })
        for rel in existingReport where managedReport.contains(where: rel.hasPrefix) && !reportKeep.contains(rel.lowercased()) {
            try fm.removeItem(at: reportDir.appendingPathComponent(rel))
        }
        for folder in managedReport { removeEmptyFolders(in: reportDir.appendingPathComponent(folder)) }

        // Mô hình.
        let existingModel = Set(PBIPReader.files(under: modelDir))
        // Mô hình dùng chung ngoài dự án: `.platform` (tên hiển thị) và `definition.pbism` là của mô hình, các báo cáo khác cũng dùng,
        // nên không ghi đè (review 2026-12-09 #6).
        let shared = modelReference != nil
        let modelPlatformURL = modelDir.appendingPathComponent(".platform"), pbismURL = modelDir.appendingPathComponent("definition.pbism")
        if !shared || !fm.fileExists(atPath: modelPlatformURL.path) {
            try put(platform(project.modelPlatform, type: "SemanticModel", name: project.name, existing: modelDir), at: modelPlatformURL)
        }
        if !shared || !fm.fileExists(atPath: pbismURL.path) {
            try put(json(.object([("version", .string("4.2")), ("settings", .object([]))])), at: pbismURL)
        }
        for (rel, text) in project.tmdlFiles.sorted(by: { $0.key < $1.key }) {
            try check(rel)
            try put(Data(text.utf8), at: modelDir.appendingPathComponent("definition/\(rel)"))
        }
        let modelKeep = Set(project.tmdlFiles.keys.map { $0.lowercased() })
        for rel in existingModel where rel.hasPrefix("definition/") && rel.hasSuffix(".tmdl")
            && !modelKeep.contains(String(rel.dropFirst("definition/".count)).lowercased()) {
            try fm.removeItem(at: modelDir.appendingPathComponent(rel))
        }
        removeEmptyFolders(in: modelDir.appendingPathComponent("definition"))
        if let cache = project.cacheABF { try put(cache, at: modelDir.appendingPathComponent(".pbi/cache.abf")) }
    }

    /// Xoá `cache.abf` (khi mô hình đổi mà không có dữ liệu mới tương ứng) `[SUY ĐOÁN]`.
    public static func removeCache(projectAt pbipFileURL: URL) {
        let name = pbipFileURL.deletingPathExtension().lastPathComponent
        let url = pbipFileURL.deletingLastPathComponent().appendingPathComponent("\(name).SemanticModel/.pbi/cache.abf")
        try? FileManager.default.removeItem(at: url)
    }

    private static func check(_ rel: String) throws {
        if rel.isEmpty || rel.hasPrefix("/") || rel.split(separator: "/").contains("..") {
            throw PBIPError.invalid(lt("đường dẫn không hợp lệ \(rel)", "invalid path \(rel)"))
        }
    }

    /// Ghi khi khác byte, qua tệp tạm rồi đổi tên.
    private static func put(_ data: Data, at url: URL) throws {
        if let current = try? Data(contentsOf: url), current == data { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url, options: .atomic)
    }

    private static func removeEmptyFolders(in dir: URL) {
        let fm = FileManager.default
        guard let e = fm.enumerator(at: dir, includingPropertiesForKeys: [.isDirectoryKey]) else { return }
        let folders = e.compactMap { $0 as? URL }.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
        for folder in folders.sorted(by: { $0.path.count > $1.path.count }) where (try? fm.contentsOfDirectory(atPath: folder.path))?.isEmpty == true {
            try? fm.removeItem(at: folder)
        }
    }

    private static func platform(_ given: PBIPPlatform?, type: String, name: String, existing dir: URL) throws -> Data {
        let onDisk = try? Data(contentsOf: dir.appendingPathComponent(".platform"))
        let id = given?.logicalId
            ?? onDisk.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
                .flatMap { ($0["config"] as? [String: Any])?["logicalId"] as? String }
            ?? UUID().uuidString.lowercased()
        return json(.object([
            ("$schema", .string("https://developer.microsoft.com/json-schemas/fabric/gitIntegration/platformProperties/2.0.0/schema.json")),
            ("metadata", .object([("type", .string(type)), ("displayName", .string(name))])),
            ("config", .object([("version", .string("2.0")), ("logicalId", .string(id))])),
        ]))
    }

    // MARK: JSON như Desktop

    indirect enum JSON {
        case object([(String, JSON)])
        case array([JSON])
        case string(String)
        case bool(Bool)
    }

    static func json(_ value: JSON) -> Data {
        func quote(_ s: String) -> String {
            String(decoding: (try? JSONSerialization.data(withJSONObject: s, options: [.fragmentsAllowed, .withoutEscapingSlashes])) ?? Data(), as: UTF8.self)
        }
        func render(_ v: JSON, _ indent: String) -> String {
            let inner = indent + "  "
            switch v {
            case .object(let pairs):
                if pairs.isEmpty { return "{}" }
                return "{\r\n" + pairs.map { inner + quote($0.0) + ": " + render($0.1, inner) }.joined(separator: ",\r\n") + "\r\n" + indent + "}"
            case .array(let items):
                if items.isEmpty { return "[]" }
                return "[\r\n" + items.map { inner + render($0, inner) }.joined(separator: ",\r\n") + "\r\n" + indent + "]"
            case .string(let s): return quote(s)
            case .bool(let b): return b ? "true" : "false"
            }
        }
        return Data(render(value, "").utf8)
    }
}
