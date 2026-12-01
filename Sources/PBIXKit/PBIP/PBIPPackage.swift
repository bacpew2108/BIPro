// Phase O Nhóm 4 (O4-01): Đọc/ghi thư mục dự án Power BI Project (`.pbip`) chuẩn Power BI Desktop 2.160.1151.0.
// Gồm `<Name>.pbip` + `<Name>.Report/definition/**` (PBIR) + `<Name>.SemanticModel/definition/*.tmdl` (TMDL).
import Foundation

public struct PBIPManifest: Codable, Equatable, Sendable {
    public struct Artifact: Codable, Equatable, Sendable {
        public struct ReportRef: Codable, Equatable, Sendable {
            public var path: String
            public init(path: String) { self.path = path }
        }
        public var report: ReportRef
        public init(report: ReportRef) { self.report = report }
    }

    public struct Settings: Codable, Equatable, Sendable {
        public var enableAutoRecovery: Bool
        public init(enableAutoRecovery: Bool = true) { self.enableAutoRecovery = enableAutoRecovery }
    }

    public var schema: String
    public var version: String
    public var artifacts: [Artifact]
    public var settings: Settings

    enum CodingKeys: String, CodingKey {
        case schema = "$schema"
        case version, artifacts, settings
    }

    public init(reportFolderName: String, enableAutoRecovery: Bool = true) {
        self.schema = "https://developer.microsoft.com/json-schemas/fabric/pbip/pbipProperties/1.0.0/schema.json"
        self.version = "1.0"
        self.artifacts = [Artifact(report: .init(path: reportFolderName))]
        self.settings = Settings(enableAutoRecovery: enableAutoRecovery)
    }
}

public struct PBIPDocument: Sendable, Equatable {
    public var name: String
    public var manifest: PBIPManifest
    /// Đường dẫn tương đối bên trong `<Name>.Report/` (vd. `"definition/report.json"`, `"definition/pages/pages.json"`).
    public var reportFiles: [String: Data]
    /// Đường dẫn tương đối bên trong `<Name>.SemanticModel/definition/` (vd. `"model.tmdl"`, `"tables/Financials.tmdl"`).
    public var tmdlFiles: [String: String]

    public init(name: String, manifest: PBIPManifest? = nil, reportFiles: [String: Data], tmdlFiles: [String: String]) {
        self.name = name
        self.manifest = manifest ?? PBIPManifest(reportFolderName: "\(name).Report")
        self.reportFiles = reportFiles
        self.tmdlFiles = tmdlFiles
    }
}

public enum PBIPWriter {
    /// Ghi trọn bộ cấu trúc `.pbip` ra thư mục chứa `pbipFileURL` (vd. `/path/Sales.pbip` → tạo `Sales.pbip`, `Sales.Report/`, `Sales.SemanticModel/`).
    public static func write(_ document: PBIPDocument, to pbipFileURL: URL) throws {
        let fm = FileManager.default
        let rootDir = pbipFileURL.deletingLastPathComponent()
        try fm.createDirectory(at: rootDir, withIntermediateDirectories: true)

        let baseName = pbipFileURL.deletingPathExtension().lastPathComponent
        let reportFolderName = document.manifest.artifacts.first?.report.path ?? "\(baseName).Report"
        let modelFolderName = "\(baseName).SemanticModel"

        // 1. Ghi <Name>.pbip
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let manifestData = try encoder.encode(document.manifest)
        try manifestData.write(to: pbipFileURL, options: .atomic)

        // 2. Ghi <Name>.Report/definition.pbir + toàn bộ reportFiles
        let reportDir = rootDir.appendingPathComponent(reportFolderName, isDirectory: true)
        try fm.createDirectory(at: reportDir, withIntermediateDirectories: true)
        let pbirObj: [String: Any] = [
            "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/report/definitionProperties/2.0.0/schema.json",
            "version": "4.0",
            "datasetReference": [
                "byPath": ["path": "../\(modelFolderName)"],
            ],
        ]
        let pbirBytes = try JSONSerialization.data(withJSONObject: pbirObj, options: [.prettyPrinted, .sortedKeys])
        try pbirBytes.write(to: reportDir.appendingPathComponent("definition.pbir"), options: .atomic)

        for (relPath, data) in document.reportFiles.sorted(by: { $0.key < $1.key }) {
            let cleaned = relPath.hasPrefix("Report/") ? String(relPath.dropFirst("Report/".count)) : relPath
            let dest = reportDir.appendingPathComponent(cleaned)
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: dest, options: .atomic)
        }

        // 3. Ghi <Name>.SemanticModel/definition.pbism + definition/*.tmdl
        let modelDir = rootDir.appendingPathComponent(modelFolderName, isDirectory: true)
        let defDir = modelDir.appendingPathComponent("definition", isDirectory: true)
        try fm.createDirectory(at: defDir, withIntermediateDirectories: true)
        let pbismObj: [String: Any] = [
            "$schema": "https://developer.microsoft.com/json-schemas/fabric/item/semanticModel/definitionProperties/1.0.0/schema.json",
            "version": "4.0",
            "settings": [:],
        ]
        let pbismBytes = try JSONSerialization.data(withJSONObject: pbismObj, options: [.prettyPrinted, .sortedKeys])
        try pbismBytes.write(to: modelDir.appendingPathComponent("definition.pbism"), options: .atomic)

        for (relPath, text) in document.tmdlFiles.sorted(by: { $0.key < $1.key }) {
            let cleaned = relPath.hasPrefix("definition/") ? String(relPath.dropFirst("definition/".count)) : relPath
            let dest = defDir.appendingPathComponent(cleaned)
            try fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: dest, atomically: true, encoding: .utf8)
        }
    }
}

public enum PBIPReader {
    /// Đọc dự án `.pbip` từ tệp `<Name>.pbip` (hoặc thư mục chứa một tệp `.pbip`).
    public static func read(pbipFileURL: URL) throws -> PBIPDocument {
        let fm = FileManager.default
        var targetFile = pbipFileURL
        var isDir: ObjCBool = false
        if fm.fileExists(atPath: pbipFileURL.path, isDirectory: &isDir), isDir.boolValue {
            let items = try fm.contentsOfDirectory(at: pbipFileURL, includingPropertiesForKeys: nil)
            guard let found = items.first(where: { $0.pathExtension.lowercased() == "pbip" }) else {
                throw WriteError.invalid("Folder does not contain a .pbip manifest file")
            }
            targetFile = found
        }

        let manifestData = try Data(contentsOf: targetFile)
        let manifest = try JSONDecoder().decode(PBIPManifest.self, from: manifestData)
        let rootDir = targetFile.deletingLastPathComponent()
        let baseName = targetFile.deletingPathExtension().lastPathComponent

        let reportFolderName = manifest.artifacts.first?.report.path ?? "\(baseName).Report"
        let reportDir = rootDir.appendingPathComponent(reportFolderName, isDirectory: true)
        var reportFiles: [String: Data] = [:]
        if let enumerator = fm.enumerator(at: reportDir, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let fileURL as URL in enumerator {
                let vals = try? fileURL.resourceValues(forKeys: [.isRegularFileKey])
                guard vals?.isRegularFile == true else { continue }
                let rel = relativePath(of: fileURL, base: reportDir)
                if rel == "definition.pbir" || rel.hasPrefix(".") { continue }
                reportFiles[rel] = try Data(contentsOf: fileURL)
            }
        }

        // Xác định thư mục SemanticModel từ definition.pbir nếu có, hoặc mặc định <Name>.SemanticModel
        var modelDir = rootDir.appendingPathComponent("\(baseName).SemanticModel", isDirectory: true)
        let pbirURL = reportDir.appendingPathComponent("definition.pbir")
        if let pbirData = try? Data(contentsOf: pbirURL),
           let pbirObj = try? JSONSerialization.jsonObject(with: pbirData) as? [String: Any],
           let dsRef = pbirObj["datasetReference"] as? [String: Any],
           let byPath = dsRef["byPath"] as? [String: Any],
           let relModel = byPath["path"] as? String {
            modelDir = reportDir.appendingPathComponent(relModel).standardizedFileURL
        }

        let defDir = modelDir.appendingPathComponent("definition", isDirectory: true)
        var tmdlFiles: [String: String] = [:]
        if let enumerator = fm.enumerator(at: defDir, includingPropertiesForKeys: [.isRegularFileKey]) {
            for case let fileURL as URL in enumerator {
                guard fileURL.pathExtension.lowercased() == "tmdl" else { continue }
                let rel = relativePath(of: fileURL, base: defDir)
                tmdlFiles[rel] = try String(contentsOf: fileURL, encoding: .utf8)
            }
        }

        return PBIPDocument(name: baseName, manifest: manifest, reportFiles: reportFiles, tmdlFiles: tmdlFiles)
    }

    private static func relativePath(of url: URL, base: URL) -> String {
        let basePath = base.standardizedFileURL.path
        let fullPath = url.standardizedFileURL.path
        if fullPath.hasPrefix(basePath + "/") {
            return String(fullPath.dropFirst(basePath.count + 1))
        }
        return url.lastPathComponent
    }
}
