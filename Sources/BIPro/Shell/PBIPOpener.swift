// Đợt 022 (T038, research R1, QUAN-SAT §2): mở dự án `.pbip` thành workspace, như Power BI Desktop:
// - có `<X>.SemanticModel/.pbi/cache.abf` → dữ liệu lấy từ cache (cùng định dạng phần `DataModel` của `.pbix`), mô hình theo TMDL:
//   TMDL khác mô hình trong cache (ví dụ measure sửa ngoài) thì áp phần làm được (measure, cột, quan hệ); phần chưa áp được thành
//   cảnh báo `[SUY ĐOÁN]`;
// - không có cache → dựng lại từ TMDL (`ModelDefinition(tmdl:)` + `ModelBuilder`, chạy lại truy vấn M).
// Kết quả ghi thành một `.pbix` làm việc trong thư mục tạm: tài liệu sửa và lưu vào bản này như thường, rồi ⌘S xuất về dự án.
import Foundation
import PBIXKit

@MainActor
enum PBIPOpener {
    struct Opened {
        let workspace: Workspace
        let project: PBIPProject
        /// Bản `.pbix` làm việc (nguồn cho `DocumentSaver`).
        let workingURL: URL
        let warnings: [String]
        /// Tệp TMDL có phần BI Pro chưa áp dụng được: lưu giữ nguyên chữ của dự án (review 2026-12-08 #7).
        var protectedTMDL: Set<String> = []
    }

    static var workRoot: URL { FileManager.default.temporaryDirectory.appendingPathComponent("BIPro-PBIP", isDirectory: true) }

    static func open(pbipURL: URL, progress: RefreshProgressState? = nil) async throws -> Opened {
        let project = try PBIPReader.read(pbipFileURL: pbipURL)
        let reportParts = Dictionary(uniqueKeysWithValues: project.reportFiles.map { ("Report/\($0.key)", $0.value) })
        let tmdl = project.tmdlFiles.sorted { $0.key < $1.key }.map { (path: $0.key, text: $0.value) }
        var warnings: [String] = []
        var protected: Set<String> = []
        let data: Data
        if let cache = project.cacheABF, DataModelStream.detect(cache) != nil {
            data = try applyTMDL(tmdl, to: try ModelBuilder.baseDocument(reportParts: reportParts, dataModel: cache), warnings: &warnings,
                             protected: &protected)
        } else {
            let definition = try ModelDefinition(tmdl: try TMDLParser.parse(documents: tmdl))
            let built = try await ModelBuilder.build(definition, reportParts: reportParts, progress: progress)
            warnings += built.warnings + built.tableErrors.map { "\($0.key): \($0.value)" }.sorted()
            data = built.data
        }
        let dir = workRoot.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let working = dir.appendingPathComponent("\(project.name).pbix")
        try data.write(to: working, options: .atomic)
        return Opened(workspace: try Workspace(data: data), project: project, workingURL: working, warnings: warnings, protectedTMDL: protected)
    }

    /// Xoá bản làm việc khi đóng cửa sổ.
    static func discard(_ workingURL: URL) {
        guard workingURL.standardizedFileURL.path.hasPrefix(workRoot.standardizedFileURL.path) else { return }
        try? FileManager.default.removeItem(at: workingURL.deletingLastPathComponent())
    }

    static func isWorkingCopy(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.standardizedFileURL.path.hasPrefix(workRoot.standardizedFileURL.path + "/")
    }

    /// Áp phần TMDL khác mô hình trong cache lên `pbix`; không có gì khác thì trả nguyên.
    private static func applyTMDL(_ tmdl: [(path: String, text: String)], to pbix: Data, warnings: inout [String],
                                  protected: inout Set<String>) throws -> Data {
        let workspace = try Workspace(data: pbix)
        let old = workspace.fileTMDLDocuments.map { (path: $0.path, text: $0.text) }
        let result = TMDLParser.edits(old: old, new: tmdl, lenient: true)
        // Báo phần dự án BI Pro chưa áp dụng được (bảng/cột/quan hệ đổi ngoài); bỏ phần TMDL của BI Pro không mang (luôn khác TMDL
        // của Desktop) và bảng ngày tự động (có trong cache, ẩn khỏi TMDL của BI Pro). Review 2026-12-08 #7.
        let real = result.issues.filter { issue in
            !issue.unrepresented && !issue.path.isEmpty
                && !ModelDefinition.isAutoDateTableName(URL(fileURLWithPath: issue.path).deletingPathExtension().lastPathComponent)
        }
        warnings += real.map(\.description)
        protected.formUnion(real.map(\.path))
        if result.edits.items.isEmpty { return pbix }
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("BIPro-PBIPApply-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: work) }
        let base = work.appendingPathComponent("base.pbix")
        try pbix.write(to: base)
        let state = DocumentState(workspace: workspace, fileName: base.lastPathComponent, fileURL: base)
        // Bảng ngày tự động và quan hệ tới chúng đã có trong cache (metadata ẩn chúng): không thêm lại.
        let edits = result.edits.items.filter { edit in
            if case .addRelationship(let r) = edit {
                return ![r.fromTable, r.toTable].contains(where: ModelDefinition.isAutoDateTableName)
            }
            return true
        }
        if edits.isEmpty { return pbix }
        for edit in edits {
            if let refusal = state.modelEditor.apply(edit) { warnings.append(refusal) }
        }
        guard state.layout.isDirty else { return pbix }
        let out = work.appendingPathComponent("applied.pbix")
        try DocumentSaver.save(editor: state.layout, source: base, to: out, expectedStamp: nil, readOnlyRoots: [], backupDirectory: work)
        return try Data(contentsOf: out)
    }
}
