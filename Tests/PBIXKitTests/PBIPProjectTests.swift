import Foundation
import Testing
@testable import PBIXKit

/// T032/T033 (specs/022, QUAN-SAT §2.2): đọc và ghi dự án `.pbip` theo cấu trúc Desktop 2.160 (`vm/pbip-desktop/`).
@Suite("Phase P2 — Dự án .pbip (PBIXKit)")
struct PBIPProjectTests {
    static let guid = "biproProbe39C6EF64846D483990E134FAF1AE1D60"

    private func desktopProject() throws -> URL {
        try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop)
    }

    @Test("Đọc dự án Desktop: tệp báo cáo, TMDL, cache.abf, .platform, tệp không quản lý")
    func readsDesktopProject() throws {
        let project = try PBIPReader.read(pbipFileURL: try desktopProject())
        #expect(project.name == "cvproj")
        #expect(project.reportFiles.keys.contains("definition/report.json"))
        #expect(project.reportFiles.keys.contains("definition/pages/pages.json"))
        #expect(project.reportFiles.keys.contains("CustomVisuals/\(Self.guid)/package.json"))
        #expect(project.reportFiles.keys.contains("StaticResources/SharedResources/BaseThemes/Fluent2-CY26SU10.json"))
        #expect(!project.reportFiles.keys.contains { $0.hasPrefix(".") || $0 == "definition.pbir" })
        #expect(Set(project.tmdlFiles.keys).isSuperset(of: ["database.tmdl", "model.tmdl", "relationships.tmdl", "tables/Financials.tmdl", "cultures/en-US.tmdl"]))
        let cache = try #require(project.cacheABF)
        #expect(DataModelStream.detect(cache) != nil)
        #expect(project.reportPlatform?.logicalId == "b810f609-2874-4596-baa8-adad06ac4dbd")
        #expect(project.modelPlatform?.logicalId == "8d378ce0-1cef-4045-910c-38c918ce5412")
        #expect(project.unmanaged.contains("cvproj.SemanticModel/.pbi/editorSettings.json"))
        #expect(project.unmanaged.contains("cvproj.SemanticModel/diagramLayout.json"))
    }

    @Test("Thiếu thư mục mô hình hoặc definition.pbir trỏ sai → lỗi có tên đường dẫn")
    func missingFoldersThrow() throws {
        let pbip = try desktopProject()
        let root = pbip.deletingLastPathComponent()
        let pbir = root.appendingPathComponent("cvproj.Report/definition.pbir")
        try Data(#"{"version":"4.0","datasetReference":{"byPath":{"path":"../nowhere.SemanticModel"}}}"#.utf8).write(to: pbir)
        #expect { try PBIPReader.read(pbipFileURL: pbip) } throws: { error in
            "\(error)".contains("nowhere.SemanticModel")
        }
        try FileManager.default.removeItem(at: root.appendingPathComponent("cvproj.Report"))
        #expect { try PBIPReader.read(pbipFileURL: pbip) } throws: { error in "\(error)".contains("cvproj.Report") }
    }

    @Test("Ghi dự án mới như Desktop: .gitignore, .platform, không $schema, pbism 4.2, CRLF")
    func writesNewProjectLikeDesktop() throws {
        let desktop = try PBIPReader.read(pbipFileURL: try desktopProject())
        var project = desktop.asNewProject()
        project.name = "fresh"
        project.reportPlatform = nil
        project.modelPlatform = nil
        project.cacheABF = nil
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-p2-pbip-\(UUID().uuidString)", isDirectory: true)
        let pbip = dir.appendingPathComponent("fresh.pbip")
        try PBIPWriter.write(project, to: pbip)

        func text(_ rel: String) throws -> String { try String(contentsOf: dir.appendingPathComponent(rel), encoding: .utf8) }
        #expect(try text(".gitignore") == "**/.pbi/localSettings.json\r\n**/.pbi/cache.abf")
        #expect(try text("fresh.pbip") == "{\r\n  \"version\": \"1.0\",\r\n  \"artifacts\": [\r\n    {\r\n      \"report\": {\r\n        \"path\": \"fresh.Report\"\r\n      }\r\n    }\r\n  ],\r\n  \"settings\": {\r\n    \"enableAutoRecovery\": true\r\n  }\r\n}")
        #expect(try text("fresh.Report/definition.pbir") == "{\r\n  \"version\": \"4.0\",\r\n  \"datasetReference\": {\r\n    \"byPath\": {\r\n      \"path\": \"../fresh.SemanticModel\"\r\n    }\r\n  }\r\n}")
        #expect(try text("fresh.SemanticModel/definition.pbism") == "{\r\n  \"version\": \"4.2\",\r\n  \"settings\": {}\r\n}")
        let platform = try text("fresh.Report/.platform")
        #expect(platform.contains("\"type\": \"Report\""))
        #expect(platform.contains("\"displayName\": \"fresh\""))
        #expect(platform.range(of: #""logicalId": "[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}""#, options: .regularExpression) != nil)
        #expect(try text("fresh.SemanticModel/.platform").contains("\"type\": \"SemanticModel\""))
        #expect(try text("fresh.SemanticModel/definition/tables/Financials.tmdl") == desktop.tmdlFiles["tables/Financials.tmdl"])
        #expect(try Data(contentsOf: dir.appendingPathComponent("fresh.Report/CustomVisuals/\(Self.guid)/package.json"))
                == desktop.reportFiles["CustomVisuals/\(Self.guid)/package.json"])

        let reread = try PBIPReader.read(pbipFileURL: pbip)
        #expect(reread.reportFiles == desktop.reportFiles)
        #expect(reread.tmdlFiles == desktop.tmdlFiles)
    }

    @Test("Ghi đè dự án có sẵn: giữ tệp không quản lý và .gitignore, giữ logicalId, xoá trang đã bỏ, không ghi lại tệp không đổi")
    func overwritesExistingProject() throws {
        let pbip = try desktopProject()
        let root = pbip.deletingLastPathComponent()
        let fm = FileManager.default
        try Data("# riêng\n".utf8).write(to: root.appendingPathComponent(".gitignore"))
        let editor = root.appendingPathComponent("cvproj.SemanticModel/.pbi/editorSettings.json")
        let editorBytes = try Data(contentsOf: editor)
        let diagram = root.appendingPathComponent("cvproj.SemanticModel/diagramLayout.json")
        let diagramBytes = try Data(contentsOf: diagram)
        let reportJSON = root.appendingPathComponent("cvproj.Report/definition/report.json")
        let old = Date(timeIntervalSince1970: 1_000_000)
        try fm.setAttributes([.modificationDate: old], ofItemAtPath: reportJSON.path)

        var project = try PBIPReader.read(pbipFileURL: pbip)
        let pageID = "2b830d99f17c7f1c7d9b"
        for key in project.reportFiles.keys where key.hasPrefix("definition/pages/\(pageID)/") { project.reportFiles[key] = nil }
        project.reportFiles["definition/pages/aaaaaaaaaaaaaaaaaaaa/page.json"] = Data(#"{"name":"aaaaaaaaaaaaaaaaaaaa","displayName":"New"}"#.utf8)
        try PBIPWriter.write(project, to: pbip)

        #expect(try String(contentsOf: root.appendingPathComponent(".gitignore"), encoding: .utf8) == "# riêng\n")
        #expect(try Data(contentsOf: editor) == editorBytes)
        #expect(try Data(contentsOf: diagram) == diagramBytes)
        #expect(!fm.fileExists(atPath: root.appendingPathComponent("cvproj.Report/definition/pages/\(pageID)").path))
        #expect(fm.fileExists(atPath: root.appendingPathComponent("cvproj.Report/definition/pages/aaaaaaaaaaaaaaaaaaaa/page.json").path))
        #expect((try fm.attributesOfItem(atPath: reportJSON.path)[.modificationDate] as? Date) == old)
        let reread = try PBIPReader.read(pbipFileURL: pbip)
        #expect(reread.reportPlatform?.logicalId == "b810f609-2874-4596-baa8-adad06ac4dbd")
        #expect(reread.cacheABF == project.cacheABF)
    }

    @Test("Đổi tên tệp .pbip mà giữ thư mục cũ: ghi về đúng thư mục đã đọc, không tạo bộ thư mục thứ hai")
    func keepsFolderPathsThatWereRead() throws {
        let original = try desktopProject()
        let root = original.deletingLastPathComponent()
        let renamed = root.appendingPathComponent("Sales2.pbip")
        try FileManager.default.moveItem(at: original, to: renamed)
        var project = try PBIPReader.read(pbipFileURL: renamed)
        #expect(project.reportFolder == "cvproj.Report")
        #expect(project.modelFolder == "cvproj.SemanticModel")
        project.reportFiles["definition/pages/aaaaaaaaaaaaaaaaaaaa/page.json"] = Data(#"{"name":"aaaaaaaaaaaaaaaaaaaa","displayName":"New"}"#.utf8)
        try PBIPWriter.write(project, to: renamed)
        let fm = FileManager.default
        #expect(!fm.fileExists(atPath: root.appendingPathComponent("Sales2.Report").path))
        #expect(!fm.fileExists(atPath: root.appendingPathComponent("Sales2.SemanticModel").path))
        #expect(fm.fileExists(atPath: root.appendingPathComponent("cvproj.Report/definition/pages/aaaaaaaaaaaaaaaaaaaa/page.json").path))
        let reread = try PBIPReader.read(pbipFileURL: renamed)
        #expect(reread.reportFolder == "cvproj.Report")

        // Dự án mới (Lưu thành chỗ khác): thư mục theo tên tệp mới.
        let other = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-pbip-new-\(UUID().uuidString)/New.pbip")
        try PBIPWriter.write(project.asNewProject(), to: other)
        #expect(fm.fileExists(atPath: other.deletingLastPathComponent().appendingPathComponent("New.Report/definition.pbir").path))
        #expect(try PBIPReader.read(pbipFileURL: other).modelFolder == "New.SemanticModel")
    }

    /// Review 2026-12-08 #8: `definition.pbir` trỏ tới mô hình ngoài thư mục dự án (mô hình dùng chung). Lưu tại chỗ ghi về đúng mô
    /// hình đó, giữ `byPath`, không tạo `<X>.SemanticModel` mới.
    @Test("Mô hình ngoài thư mục dự án: lưu tại chỗ ghi về mô hình đó, giữ byPath")
    func keepsExternalModelReference() throws {
        let original = try desktopProject()
        let fm = FileManager.default
        let root = original.deletingLastPathComponent()
        let shared = root.deletingLastPathComponent().appendingPathComponent("shared-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: shared, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: shared) }
        try fm.moveItem(at: root.appendingPathComponent("cvproj.SemanticModel"), to: shared.appendingPathComponent("Shared.SemanticModel"))
        let byPath = "../../\(shared.lastPathComponent)/Shared.SemanticModel"
        let pbir = root.appendingPathComponent("cvproj.Report/definition.pbir")
        try Data(#"{"version":"4.0","datasetReference":{"byPath":{"path":"\#(byPath)"}}}"#.utf8).write(to: pbir)

        var project = try PBIPReader.read(pbipFileURL: original)
        project.tmdlFiles["expressions.tmdl"] = "expression P = 1\n"
        try PBIPWriter.write(project, to: original)
        #expect(!fm.fileExists(atPath: root.appendingPathComponent("cvproj.SemanticModel").path))
        #expect(fm.fileExists(atPath: shared.appendingPathComponent("Shared.SemanticModel/definition/expressions.tmdl").path))
        let written = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: pbir)) as? [String: Any])
        #expect(((written["datasetReference"] as? [String: Any])?["byPath"] as? [String: Any])?["path"] as? String == byPath)
        #expect(try PBIPReader.read(pbipFileURL: original).tmdlFiles["expressions.tmdl"] == "expression P = 1\n")

        // Lưu thành dự án mới: mô hình chép vào dự án mới.
        let other = fm.temporaryDirectory.appendingPathComponent("bipro-pbip-ext-\(UUID().uuidString)/New.pbip")
        try PBIPWriter.write(project.asNewProject(), to: other)
        #expect(fm.fileExists(atPath: other.deletingLastPathComponent().appendingPathComponent("New.SemanticModel/definition/expressions.tmdl").path))
    }

    /// Review 2026-12-09 #5: đĩa macOS không phân biệt hoa thường; đổi tên bảng chỉ khác hoa thường không được xoá mất tệp vừa ghi.
    @Test("Đổi tên bảng chỉ khác hoa thường: tệp mới còn trên đĩa")
    func caseOnlyRenameKeepsFile() throws {
        let original = try desktopProject()
        var project = try PBIPReader.read(pbipFileURL: original)
        project.tmdlFiles["tables/sales.tmdl"] = "table sales\n"
        try PBIPWriter.write(project, to: original)
        project.tmdlFiles["tables/sales.tmdl"] = nil
        project.tmdlFiles["tables/Sales.tmdl"] = "table Sales\n"
        try PBIPWriter.write(project, to: original)
        let read = try PBIPReader.read(pbipFileURL: original).tmdlFiles
        #expect(read.first { $0.key.lowercased() == "tables/sales.tmdl" }?.value == "table Sales\n")
    }

    /// Review 2026-12-09 #6: lưu vào mô hình dùng chung không ghi đè `.platform` và `definition.pbism` của nó.
    @Test("Mô hình ngoài: .platform và definition.pbism giữ nguyên byte khi lưu")
    func externalModelKeepsPlatformAndPbism() throws {
        let original = try desktopProject()
        let fm = FileManager.default
        let root = original.deletingLastPathComponent()
        let shared = root.deletingLastPathComponent().appendingPathComponent("shared-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: shared, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: shared) }
        let model = shared.appendingPathComponent("Shared.SemanticModel")
        try fm.moveItem(at: root.appendingPathComponent("cvproj.SemanticModel"), to: model)
        try Data(#"{"version":"4.0","datasetReference":{"byPath":{"path":"../../\#(shared.lastPathComponent)/Shared.SemanticModel"}}}"#.utf8)
            .write(to: root.appendingPathComponent("cvproj.Report/definition.pbir"))
        let platform = try Data(contentsOf: model.appendingPathComponent(".platform"))
        let pbism = try Data(contentsOf: model.appendingPathComponent("definition.pbism"))
        try PBIPWriter.write(try PBIPReader.read(pbipFileURL: original), to: original)
        #expect(try Data(contentsOf: model.appendingPathComponent(".platform")) == platform)
        #expect(try Data(contentsOf: model.appendingPathComponent("definition.pbism")) == pbism)
    }
}
