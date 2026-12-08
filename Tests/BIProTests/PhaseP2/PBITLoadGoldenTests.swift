import DAXEngine
import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// T049 — golden SC-005 (specs/022): Load `dot4-desktop.pbit` với `pMinAmount = 200`, `pRegion = North` trong BI Pro phải ra đúng số dòng
/// và từng giá trị như Desktop 2.160 nạp cùng giá trị (`docs/phase-p-evidence/vm/dot4-golden/<bảng>.tsv`, chép từ DAX Query View
/// `EVALUATE '<bảng>'`, T002). So khớp theo `docs/PHASE_B_PLAN.md` §5.3: số so theo giá trị (sai số tương đối 1e-9), chữ so chính xác,
/// thứ tự dòng không tính. Chạy với `BIPRO_HEAVY=1`.
@Suite("Phase P2 — Golden Load .pbit (SC-005)")
@MainActor
struct PBITLoadGoldenTests {
    static let tables = ["T_ParamFiltered", "T_EnteredData", "T_ParamScaled"]

    @Test("dot4 200/North khớp Desktop", .enabled(if: ProcessInfo.processInfo.environment["BIPRO_HEAVY"] == "1"))
    func dot4MatchesDesktop() async throws {
        let pkg = try PBITReader.read(data: try PhaseP2Fixtures.data(PhaseP2Fixtures.dot4PBIT))
        let loaded = try await PBITTemplateLoader.load(pkg, values: ["pMinAmount": "200", "pRegion": "North"], progress: nil)
        defer { UntitledDocuments.discard(loaded.url) }
        #expect(loaded.tableErrors.isEmpty)
        #expect(UntitledDocuments.isUntitled(loaded.url))   // FR-018: tài liệu mới chưa đặt tên
        let workspace = try Workspace(data: try Data(contentsOf: loaded.url))

        for table in Self.tables {
            let golden = try Self.readGolden(PhaseP2Fixtures.dot4Golden.appendingPathComponent("\(table).tsv"))
            let result = try await workspace.daxEngine().execute("EVALUATE '\(table)'")
            let ours = try #require(result.tables.first)
            #expect(ours.columns.map(Self.bare) == golden.header, "cột của \(table)")
            #expect(ours.rows.count == golden.rows.count, "số dòng của \(table)")
            let mine = ours.rows.map { $0.map(Self.cell) }.sorted { $0.joined(separator: "\t") < $1.joined(separator: "\t") }
            let theirs = golden.rows.map { $0.map(Self.normalize) }.sorted { $0.joined(separator: "\t") < $1.joined(separator: "\t") }
            #expect(mine == theirs, "giá trị của \(table)")
        }
    }

    /// Tệp golden: dòng đầu là tên cột (`Bảng[Cột]` hoặc `[Cột]` như DAX Query View chép ra), các dòng sau là giá trị, cách nhau bởi tab.
    static func readGolden(_ url: URL) throws -> (header: [String], rows: [[String]]) {
        let text = try String(contentsOf: url, encoding: .utf8).replacingOccurrences(of: "\r\n", with: "\n")
        var lines = text.split(separator: "\n", omittingEmptySubsequences: true).map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
        let header = lines.removeFirst().map(bare)
        return (header, lines)
    }

    static func bare(_ name: String) -> String {
        guard let open = name.lastIndex(of: "["), name.hasSuffix("]") else { return name }
        return String(name[name.index(after: open)..<name.index(before: name.endIndex)])
    }

    static func cell(_ value: Value) -> String {
        switch value {
        case .blank: ""
        case .integer(let v): normalize(String(v))
        case .double(let v): normalize(String(v))
        case .currency(let v): normalize(String(Double(v) / 10_000))
        case .string(let s): s
        case .boolean(let b): b ? "True" : "False"
        case .dateTime(let d): normalize(String(d))
        }
    }

    /// Số về dạng chuẩn (12 chữ số có nghĩa) để `300` và `300.0` bằng nhau; chữ giữ nguyên.
    static func normalize(_ text: String) -> String {
        guard let number = Double(text.replacingOccurrences(of: ",", with: "")) else { return text }
        return String(format: "%.12g", number)
    }
}
