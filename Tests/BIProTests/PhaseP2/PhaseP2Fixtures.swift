import Foundation
import Testing

/// Golden Desktop 2.160 của đợt hoàn thiện Phase P (`docs/phase-p-evidence/`). Chỉ đọc: test sửa trên bản chép trong thư mục tạm.
enum PhaseP2Fixtures {
    static let repoRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    static let evidence = repoRoot.appendingPathComponent("docs/phase-p-evidence", isDirectory: true)

    static var cvFilePBIX: URL { evidence.appendingPathComponent("vm/cv_file.pbix") }
    static var pbipDesktop: URL { evidence.appendingPathComponent("vm/pbip-desktop/cvproj.pbip") }
    static var dot4PBIT: URL { evidence.appendingPathComponent("vm/dot4-desktop.pbit") }
    static var probePBIViz: URL { evidence.appendingPathComponent("pbiviz/biproProbe.pbiviz") }
    static var dot4Golden: URL { evidence.appendingPathComponent("vm/dot4-golden", isDirectory: true) }

    /// Dữ liệu một golden; dừng test (không đỏ giả) khi tệp không có trong bản checkout.
    static func data(_ url: URL) throws -> Data {
        try #require(FileManager.default.fileExists(atPath: url.path), "Thiếu golden \(url.path)")
        return try Data(contentsOf: url)
    }

    /// Chép tệp hoặc thư mục golden vào một thư mục tạm mới, trả đường dẫn bản chép.
    static func copy(_ url: URL) throws -> URL {
        try #require(FileManager.default.fileExists(atPath: url.path), "Thiếu golden \(url.path)")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-p2-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let target = dir.appendingPathComponent(url.lastPathComponent)
        try FileManager.default.copyItem(at: url, to: target)
        return target
    }

    /// Chép cả thư mục dự án `.pbip` (thư mục cha của tệp `.pbip`), trả đường dẫn tệp `.pbip` trong bản chép.
    static func copyProject(_ pbip: URL) throws -> URL {
        let folder = try copy(pbip.deletingLastPathComponent())
        return folder.appendingPathComponent(pbip.lastPathComponent)
    }
}
