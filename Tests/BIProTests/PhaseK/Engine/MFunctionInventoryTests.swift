import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

struct MFunctionInventoryTests {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["BIPRO_M_INVENTORY"] == "1"))
    func inventoryFromPBIXMetadata() throws {
        let fm = FileManager.default
        let docs = FFixtures.root.appendingPathComponent("docs", isDirectory: true)
        let files = try #require(fm.enumerator(at: docs, includingPropertiesForKeys: [.isRegularFileKey]))
        let samples = files.compactMap { $0 as? URL }.filter {
            $0.pathExtension.lowercased() == "pbix" && (try? $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
        }.sorted { $0.path < $1.path }
        #expect(!samples.isEmpty)
        var fixtures = samples.map { ($0, String($0.path.dropFirst(FFixtures.root.path.count + 1))) }
        if let nhom6 = FFixtures.nhom6 { fixtures.append((nhom6, "Nhom6")) }
        var uses: [String: Set<String>] = [:]
        var coverage: [String] = []
        let supported = Set(MLibrary.functions.keys).union(SourceFunctions.bindings.keys)
        let evaluator = MEvaluator(environment: MEnvironment())
        func isFunction(_ name: String) -> Bool {
            if supported.contains(name) { return true }
            if name.hasPrefix("#"), case .function? = try? evaluator.evaluateNow(source: name) { return true }
            return false
        }
        for (url, label) in fixtures {
            let backup = try PBIXFile(data: Data(contentsOf: url, options: .mappedIfSafe)).loadDataModel().0
            let model = try ModelMetadata(sqlite: backup.contents(named: "metadata.sqlitedb"))
            for body in Array(model.partitionQueries.values) + Array(model.expressionBodies.values) {
                let ast = try MParser.parse(body)
                let namedFunctions = ast.externalNames.filter(isFunction)
                for name in ast.externalCallNames.union(namedFunctions) { uses[name, default: []].insert(label) }
            }
            coverage.append("| `\(label)` | \(model.partitionQueries.count) | \(model.expressionBodies.count) |")
        }
        let rows = uses.keys.sorted().map { name in
            return "| `\(name)` | \(isFunction(name) ? "Có" : "Thiếu") | \(uses[name, default: []].sorted().joined(separator: ", ")) |"
        }
        let report = """
        # Kiểm kê hàm M trong PBIX mẫu

        Tạo lại bằng `BIPRO_M_INVENTORY=1 swift test --filter MFunctionInventoryTests`.
        Test chỉ đọc PBIX, phân tích cây cú pháp của `partitionQueries` và `expressionBodies`, rồi liệt kê lời gọi tên ngoài truy vấn và hàm thư viện được truyền dưới dạng giá trị.
        Trạng thái lấy từ thư viện M, hàm nguồn của Query Editor và giá trị dựng sẵn của ngôn ngữ tại thời điểm chạy.

        | Tệp | Partition | Expression |
        |---|---:|---:|
        \(coverage.joined(separator: "\n"))
        \(FFixtures.nhom6 == nil ? "\nThiếu fixture Nhom6.\n" : "")
        | Hàm | Hỗ trợ | PBIX |
        |---|---|---|
        \(rows.joined(separator: "\n"))

        Số hàm thiếu theo kiểm kê: \(uses.keys.filter { !isFunction($0) }.count).

        """
        let destination = docs.appendingPathComponent("phase-k-evidence/dot1/a/m-functions.md")
        try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try report.write(to: destination, atomically: true, encoding: .utf8)
        print("MFunctionInventory: \(fixtures.count) PBIX, \(rows.count) calls")
    }
}
