import XCTest

/// Báo cáo mẫu và tệp nguồn dữ liệu: luôn dùng **bản sao** trong thư mục làm việc, không bao giờ ghi vào tệp gốc.
enum Fixtures {
    /// Báo cáo mẫu Nhom6 (gốc chỉ đọc). Ca cần nó bị bỏ qua nếu thiếu.
    static func nhom6(in workDir: URL) throws -> URL {
        let home = AppLauncher.realHome
        let candidates = [
            home.appendingPathComponent("Downloads/bipro-golden/Nhom6_work.pbix"),
            home.appendingPathComponent("Downloads/bipro-golden/nhom6/Nhom6_work.pbix"),
        ]
        guard let source = candidates.first(where: { FileManager.default.fileExists(atPath: $0.path) }) else {
            throw XCTSkip("Thiếu Nhom6_work.pbix trong ~/Downloads/bipro-golden/")
        }
        return try copy(source, to: workDir)
    }

    /// Tệp nguồn dữ liệu mẫu (CSV, Excel, JSON, SQLite, Parquet) lấy từ `build/f-out/samples/`.
    static func sample(_ name: String, in workDir: URL) throws -> URL {
        let source = AppLauncher.repoRoot.appendingPathComponent("build/f-out/samples/\(name)")
        guard FileManager.default.fileExists(atPath: source.path) else {
            throw XCTSkip("Thiếu tệp mẫu build/f-out/samples/\(name)")
        }
        return try copy(source, to: workDir)
    }

    /// Bằng chứng Phase P trong repo (`docs/phase-p-evidence/<rel>`), chép vào thư mục làm việc (đợt 022).
    static func phaseP(_ rel: String, in workDir: URL) throws -> URL {
        let source = AppLauncher.repoRoot.appendingPathComponent("docs/phase-p-evidence/\(rel)")
        guard FileManager.default.fileExists(atPath: source.path) else { throw XCTSkip("Thiếu docs/phase-p-evidence/\(rel)") }
        return try copy(source, to: workDir)
    }

    private static func copy(_ source: URL, to dir: URL) throws -> URL {
        let target = dir.appendingPathComponent(source.lastPathComponent)
        if FileManager.default.fileExists(atPath: target.path) { try FileManager.default.removeItem(at: target) }
        try FileManager.default.copyItem(at: source, to: target)
        return target
    }
}
