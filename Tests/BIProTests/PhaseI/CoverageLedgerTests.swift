import Foundation
import Testing
@testable import BIPro

/// Phase I (T045, SC-012): thêm lệnh/loại visual/phím vào mã nguồn mà quên sổ phủ `docs/ui-test/COVERAGE.tsv` thì trượt ngay ở
/// `swift test`. Chế độ thường (cho phép `pending`); chế độ chốt `--final` chạy ở `scripts/ui-test.sh --full`.
@Suite("PhaseI — Sổ phủ khớp mã nguồn")
struct CoverageLedgerTests {
    private func python3() -> URL? {
        ["/usr/bin/python3", "/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
            .map { URL(fileURLWithPath: $0) }.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    @Test("ui_coverage.py selftest đạt")
    func selftestPasses() throws {
        guard let python = python3() else { return }   // thiếu python3: bỏ qua
        let result = try run(python, ["scripts/ui_coverage.py", "selftest"])
        #expect(result.status == 0, "\(result.output)")
    }

    @Test("Sổ phủ khớp mã nguồn (chế độ thường)")
    func ledgerMatchesSources() throws {
        guard let python = python3() else { return }
        try RibbonCatalogDumpTests.writeCatalog()   // catalog mới nhất, không gọi lại `swift test` lồng nhau
        let result = try run(python, ["scripts/ui_coverage.py", "check", "--no-regen"])
        #expect(result.status == 0, "Sổ phủ lệch mã nguồn. Sửa docs/ui-test/COVERAGE.tsv (zsh scripts/ui-coverage.sh skeleton):\n\(result.output)")
    }

    private func run(_ python: URL, _ args: [String]) throws -> (status: Int32, output: String) {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let process = Process()
        process.executableURL = python
        process.arguments = args
        process.currentDirectoryURL = root
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
}
