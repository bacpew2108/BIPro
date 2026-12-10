import ColumnStore
import Foundation
import PBIXKit

/// Dấu vết của một file trên đĩa (ngày sửa và cỡ), để biết file có bị chương trình khác đổi sau lúc mở không.
struct FileStamp: Equatable, Sendable {
    var modified: Date
    var size: Int

    static func of(_ url: URL) throws -> FileStamp {
        // `attributesOfItem` đọc lại từ đĩa; `URL.resourceValues` có thể trả giá trị đã nhớ.
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        return FileStamp(modified: attributes[.modificationDate] as? Date ?? .distantPast,
                         size: (attributes[.size] as? NSNumber)?.intValue ?? 0)
    }
}

enum SaveError: Error, Equatable, CustomStringConvertible {
    /// Đích nằm dưới thư mục gốc chỉ đọc (mặc định `~/Downloads`).
    case readOnlyOriginal(URL)
    /// File nguồn đã bị đổi ngoài app kể từ lúc mở.
    case modifiedExternally
    /// File dựng xong không khớp trạng thái cần lưu; file đích còn nguyên.
    case verificationFailed(String)
    case backupFailed(String)
    case writeFailed(String)

    var description: String {
        switch self {
        case .readOnlyOriginal: biN("File trong Downloads là bản gốc, chỉ đọc. Hãy lưu thành bản mới.", "The file in Downloads is the original and read-only. Save it as a new copy.")
        case .modifiedExternally: biN("File đã bị thay đổi bởi chương trình khác.", "The file was changed by another program.")
        case .verificationFailed(let why): biN("File mới không qua kiểm tra, file cũ được giữ nguyên. (\(why))", "The new file failed verification; the old file was left unchanged. (\(why))")
        case .backupFailed: biN("Không tạo được bản sao lưu, chưa ghi gì.", "Couldn't create a backup; nothing was written.")
        case .writeFailed(let why): biN("Không ghi được file. (\(why))", "Couldn't write the file. (\(why))")
        }
    }
}

struct SaveOutcome: Equatable {
    /// `false` khi không có thay đổi nào để ghi.
    var didWrite: Bool
    var newStamp: FileStamp?
}

/// Đường lưu T1 theo `specs/002-d1-canvas-luu-t1/contracts/save-pipeline.md`.
@MainActor
enum DocumentSaver {
    /// File dưới các thư mục này là bản gốc chỉ đọc (Hiến pháp IV): `~/Downloads`.
    nonisolated static func defaultReadOnlyRoots() -> [URL] {
        [FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)]
    }

    /// Bản sao lưu nằm ngoài thư mục của người dùng: `~/Library/Application Support/BI Pro/Backups`.
    nonisolated static func defaultBackupDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/BI Pro/Backups", isDirectory: true)
    }

    nonisolated private static func normalized(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    nonisolated static func isReadOnlyOriginal(_ url: URL, roots: [URL]) -> Bool {
        let path = normalized(url)
        return roots.contains { root in
            let base = normalized(root)
            return path == base || path.hasPrefix(base + "/")
        }
    }

    /// Lưu bố cục đã sửa của `editor`. `source` là file đang mở, `destination` có thể là chính nó hoặc một file mới.
    /// Không có thay đổi thì không ghi gì vào chính file đang mở; sang file khác thì chép nguyên. Mỗi bước lỗi đều dừng và để file
    /// đích nguyên vẹn.
    @discardableResult
    static func save(editor: LayoutEditor, source: URL, to destination: URL, expectedStamp: FileStamp?,
                     readOnlyRoots: [URL] = defaultReadOnlyRoots(),
                     backupDirectory: URL = defaultBackupDirectory()) throws -> SaveOutcome {
        let sameFile = normalized(destination) == normalized(source)
        guard editor.needsSave || !sameFile else { return SaveOutcome(didWrite: false, newStamp: expectedStamp) }

        // 1. Chặn ghi vào bản gốc chỉ đọc.
        if isReadOnlyOriginal(destination, roots: readOnlyRoots) { throw SaveError.readOnlyOriginal(destination) }

        // Không có thay đổi mà lưu sang tệp khác (Lưu thành): chép nguyên tệp đang mở (review 2026-12-08 #1).
        if !editor.needsSave {
            do {
                try PBIXWriter.write(try Data(contentsOf: source), to: destination, backup: .directory(backupDirectory))
            } catch {
                throw SaveError.writeFailed("\(error)")
            }
            return SaveOutcome(didWrite: true, newStamp: try? FileStamp.of(destination))
        }

        // 2. File nguồn không được đổi ngoài app (dùng nó làm nền cho phần giữ nguyên).
        if let expectedStamp, (try? FileStamp.of(source)) != expectedStamp { throw SaveError.modifiedExternally }

        // 3. Dựng, kiểm trong bộ nhớ.
        let archive: ZipArchive
        let result: PBIXWriter.Result
        do {
            archive = try ZipArchive(url: source)
            let changes = try editor.makeChanges(archive: archive)
            result = try PBIXWriter.build(source: source, changes: changes)
        } catch let error as WriteError {
            throw SaveError.verificationFailed("\(error)")
        }
        try verifyLayout(result.data, editor: editor)
        try verifyModel(result.data, editor: editor, model: result.model)
        try verifyTables(result.data, editor: editor, model: result.model)

        // 4. Ghi tạm, mở lại, sao lưu, thay.
        do {
            try PBIXWriter.write(result.data, to: destination, backup: .directory(backupDirectory))
        } catch let error as WriteError {
            switch error {
            case .backupFailed(let why): throw SaveError.backupFailed(why)
            case .verificationFailed(let why): throw SaveError.verificationFailed(why)
            case .invalid(let why): throw SaveError.writeFailed(why)   // lý do đã là tiếng Việt, không kèm "invalid write request:"
            default: throw SaveError.writeFailed("\(error)")
            }
        } catch {
            throw SaveError.writeFailed(error.localizedDescription)
        }

        // 5. Sau lưu. Nhóm dạng cũ đã chuyển trong tệp: mốc mô hình là bản đã chuyển, lần lưu sau không chuyển lại (R8).
        if editor.hasLegacyCalculationGroups { editor.modelBase = try? editor.savingModelBase() }
        editor.markSaved()
        return SaveOutcome(didWrite: true, newStamp: try? FileStamp.of(destination))
    }

    /// Lần lưu đầu của tài liệu mới (`UntitledDocuments`, T077): ghi ra `destination` cả khi chưa sửa gì (tài liệu trống vẫn lưu
    /// được, FR-053). Có thay đổi thì đi đúng đường `save`; bản tạm `source` không bị ghi.
    @discardableResult
    static func saveUntitled(editor: LayoutEditor, source: URL, to destination: URL,
                             readOnlyRoots: [URL] = defaultReadOnlyRoots(),
                             backupDirectory: URL = defaultBackupDirectory()) throws -> SaveOutcome {
        if editor.isDirty {
            return try save(editor: editor, source: source, to: destination, expectedStamp: nil,
                            readOnlyRoots: readOnlyRoots, backupDirectory: backupDirectory)
        }
        if isReadOnlyOriginal(destination, roots: readOnlyRoots) { throw SaveError.readOnlyOriginal(destination) }
        do {
            try PBIXWriter.write(try Data(contentsOf: source), to: destination, backup: .directory(backupDirectory))
        } catch {
            throw SaveError.writeFailed("\(error)")
        }
        return SaveOutcome(didWrite: true, newStamp: try? FileStamp.of(destination))
    }

    /// Bảng nạp từ Get Data (T3): đọc lại từng ô từ file đã dựng, phải bằng `TableData` trong bộ nhớ (FR-050, FR-051). Sai một ô là từ chối lưu.
    /// `model` là DataModel `PBIXWriter.verify` đã giải nén từ chính `data` (tránh giải nén lại); nil thì đọc từ `data`.
    static func verifyTables(_ data: Data, editor: LayoutEditor, model: ABFBackup? = nil) throws {
        let tables: [NewTable] = editor.modelEdits.collapsingTableEdits().items.compactMap {
            switch $0 {
            case .addTable(let table), .replaceTable(_, let table):
                return table.enableLoad && table.attachment is TableData ? table : nil
            default: return nil
            }
        }
        guard !tables.isEmpty else { return }
        let abf: ABFBackup, metadata: ModelMetadata
        do {
            abf = try model ?? PBIXFile(data: data).loadDataModel().0
            metadata = try ModelMetadata(sqlite: try abf.contents(named: "metadata.sqlitedb"))
        } catch { throw SaveError.verificationFailed(biN("không đọc lại được mô hình: \(error)", "couldn't read the model back: \(error)")) }
        for table in tables {
            guard let source = table.attachment as? TableData else { continue }
            let decoded: [DecodedColumn]
            do { decoded = try VertiPaq.decodeTable(table.name, metadata: metadata, abf: abf) } catch {
                throw SaveError.verificationFailed(biN("không đọc lại được bảng «\(table.name)»: \(error)", "couldn't read table «\(table.name)» back: \(error)"))
            }
            let byName = Dictionary(decoded.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })
            for (index, column) in source.columns.enumerated() {
                guard let written = byName[column.name], written.count == source.rowCount else {
                    throw SaveError.verificationFailed(biN("bảng «\(table.name)» đọc lại thiếu cột «\(column.name)» hoặc sai số dòng", "table «\(table.name)» read back is missing column «\(column.name)» or has the wrong row count"))
                }
                for row in 0..<source.rowCount {
                    let expected: CellValue
                    switch source.value(row: row, column: index) {
                    case .blank: expected = .null
                    case .integer(let v): expected = .int(v)
                    case .double(let v): expected = .double(v == 0 ? 0 : v)
                    case .dateTime(let v): expected = .dateTime(v)
                    case .string(let v): expected = .string(v)
                    case .boolean(let v): expected = .bool(v)
                    case .currency(let v): expected = .decimal(Double(v) / 10_000)
                    }
                    guard written[row] == expected else {
                        throw SaveError.verificationFailed(biN("bảng «\(table.name)», cột «\(column.name)», dòng \(row + 1) đọc lại khác dữ liệu trong bộ nhớ", "table «\(table.name)», column «\(column.name)», row \(row + 1) read back differs from the data in memory"))
                    }
                }
            }
        }
    }

    /// Mô hình đọc lại từ bytes đã dựng phải bằng mô hình hiệu lực của `editor` (Phase E): measure, quan hệ, cột.
    static func verifyModel(_ data: Data, editor: LayoutEditor, model: ABFBackup? = nil) throws {
        guard editor.modelBase != nil, !editor.modelEdits.isEmpty || !editor.savedModelEdits.isEmpty || editor.hasLegacyCalculationGroups else { return }
        let written: ModelMetadata
        let expected: ModelMetadata
        let base: ModelMetadata
        do {
            let abf = try model ?? PBIXFile(data: data).loadDataModel().0
            written = try ModelMetadata(sqlite: try abf.contents(named: "metadata.sqlitedb"))
            guard let saving = try editor.savingModelBase() else { return }
            base = saving
            expected = try base.applying(editor.modelEdits)
        } catch {
            throw SaveError.verificationFailed(biN("không đọc lại được mô hình: \(error)", "couldn't read the model back: \(error)"))
        }
        func measures(_ m: ModelMetadata) -> [String] {
            m.measures.map { "\($0.tableName)|\($0.name)|\($0.expression)|\($0.formatString ?? "-")|\($0.displayFolder ?? "-")|\($0.description ?? "-")|\($0.isHidden)|\($0.dataType.rawValue)" }.sorted()
        }
        guard measures(written) == measures(expected) else { throw SaveError.verificationFailed(bi("measure đọc lại khác mô hình đang sửa", "measures read back differ from the model being edited")) }
        guard written.tables.filter(\.isUserTable).map({ "\($0.name)|\($0.isHidden)" }) == expected.tables.filter(\.isUserTable).map({ "\($0.name)|\($0.isHidden)" }) else {
            throw SaveError.verificationFailed(bi("bảng đọc lại khác mô hình đang sửa", "tables read back differ from the model being edited"))
        }
        // Thứ tự dòng Relationship theo ID trong file, còn mô hình đang sửa thêm vào cuối: so sánh theo tập.
        guard Set(written.relationships) == Set(expected.relationships), written.relationships.count == expected.relationships.count else {
            throw SaveError.verificationFailed(bi("quan hệ đọc lại khác mô hình đang sửa", "relationships read back differ from the model being edited"))
        }
        // Bảng mới (T3): ID do bộ ghi cấp, thêm cột RowNumber và bảng `H$`, nên so theo tên, kiểu, ẩn, cách tổng hợp; ô thì `verifyTables` so.
        // Bảng thay dữ liệu (T063b) cũng vậy: cột mới được cấp ID mới, cột cũ giữ ID và thuộc tính (so theo tên, kiểu, ẩn, tổng hợp).
        var replacedNames = Set<String>()
        for case .replaceTable(_, let table) in editor.modelEdits.items { replacedNames.insert(table.name) }
        // Bảng tính toán sửa công thức (T116): ghi lại như thay dữ liệu.
        for case .updateCalculatedTable(let name, _, _) in editor.modelEdits.items { replacedNames.insert(name) }
        // Nhóm tính toán (specs/025): thêm hoặc sửa ghi lại cả bảng như thay dữ liệu.
        for case .upsertCalculationGroup(_, let group) in editor.modelEdits.items { replacedNames.insert(group.tableName) }
        guard written.calculationGroupDefinitions == expected.calculationGroupDefinitions else {
            throw SaveError.verificationFailed(bi("nhóm tính toán đọc lại khác mô hình đang sửa", "calculation groups read back differ from the model being edited"))
        }
        let newNames = Set(expected.tables.map(\.name)).subtracting(base.tables.map(\.name)).union(replacedNames)
        // Cột tính toán thêm vào bảng đã có (T084): ID do bộ ghi cấp, so theo tên, kiểu, loại và biểu thức.
        var calculatedKeys = Set<String>()
        for case .addCalculatedColumn(let table, let name, _, _) in editor.modelEdits.items { calculatedKeys.insert("\(table)|\(name)") }
        func userColumns(_ m: ModelMetadata) -> [ModelMetadata.Column] {
            m.columns.filter { !$0.tableName.hasPrefix("R$") && !$0.tableName.hasPrefix("H$") && !$0.tableName.hasPrefix("U$") && !newNames.contains($0.tableName)
                && !calculatedKeys.contains("\($0.tableName)|\($0.name)") }
        }
        func newColumns(_ m: ModelMetadata) -> [String] {
            m.columns.filter { (newNames.contains($0.tableName) || calculatedKeys.contains("\($0.tableName)|\($0.name)")) && $0.kind != .rowNumber }
                .map { "\($0.tableName)|\($0.name)|\($0.dataType.rawValue)|\($0.isHidden)|\($0.summarizeBy)|\($0.kind)|\($0.expression ?? "")" }.sorted()
        }
        guard userColumns(written) == userColumns(expected), newColumns(written) == newColumns(expected) else {
            let odd = Set(userColumns(written)).symmetricDifference(userColumns(expected)).map { "\($0.tableName)[\($0.name)]" }
                + Set(newColumns(written)).symmetricDifference(newColumns(expected))
            throw SaveError.verificationFailed(biN("cột đọc lại khác mô hình đang sửa (\(Set(odd).sorted().prefix(4).joined(separator: ", ")))", "columns read back differ from the model being edited (\(Set(odd).sorted().prefix(4).joined(separator: ", ")))"))
        }
    }

    /// Đọc lại bytes đã dựng: bố cục của mọi trang phải khớp với `editor` (cùng tập visual, cùng khung và `z`).
    static func verifyLayout(_ data: Data, editor: LayoutEditor) throws {
        let report: ReportDefinition
        let pbix: PBIXFile
        do {
            pbix = try PBIXFile(data: data)
            report = try pbix.loadReport()
        } catch {
            throw SaveError.verificationFailed(biN("không đọc lại được: \(error)", "couldn't read back: \(error)"))
        }
        try verifyPages(report: report, pbix: pbix, editor: editor)
        try verifyReportEdits(pbix: pbix, editor: editor)
        for page in editor.pages {
            guard let written = report.pages.first(where: { $0.id == page.id }) else {
                throw SaveError.verificationFailed(biN("thiếu trang \(page.id)", "missing page \(page.id)"))
            }
            let expected = editor.visuals(of: page.id)
            guard Set(expected.map(\.id)) == Set(written.visuals.map(\.id)) else {
                throw SaveError.verificationFailed(biN("tập visual của trang \(page.id) khác trạng thái đang sửa", "the visual set of page \(page.id) differs from the state being edited"))
            }
            for visual in expected {
                guard let actual = written.visuals.first(where: { $0.id == visual.id }),
                      Frame(actual) == Frame(visual), Int(actual.z) == Int(visual.z) else {
                    throw SaveError.verificationFailed(biN("vị trí của \(visual.id) trong trang \(page.id) khác trạng thái đang sửa", "the position of \(visual.id) on page \(page.id) differs from the state being edited"))
                }
                guard actual.type == visual.type else {
                    throw SaveError.verificationFailed(biN("loại của \(visual.id) trong trang \(page.id) khác trạng thái đang sửa", "the type of \(visual.id) on page \(page.id) differs from the state being edited"))
                }
                if visual.type == "textbox", LayoutEditor.paragraphTexts(of: actual.raw) != LayoutEditor.paragraphTexts(of: visual.raw) {
                    throw SaveError.verificationFailed(biN("nội dung hộp văn bản \(visual.id) trong trang \(page.id) khác trạng thái đang sửa", "the text box content of \(visual.id) on page \(page.id) differs from the state being edited"))
                }
                guard actual.objects.json == visual.objects.json, actual.containerObjects.json == visual.containerObjects.json else {
                    throw SaveError.verificationFailed(biN("định dạng của \(visual.id) trong trang \(page.id) khác trạng thái đang sửa", "the formatting of \(visual.id) on page \(page.id) differs from the state being edited"))
                }
                guard actual.fields == visual.fields else {
                    throw SaveError.verificationFailed(biN("các ô và trường của \(visual.id) trong trang \(page.id) khác trạng thái đang sửa", "the wells and fields of \(visual.id) on page \(page.id) differ from the state being edited"))
                }
            }
            try verifyGroups(written: written, editor: editor, expected: expected)
        }
    }

    /// Nhóm visual (D7, `contracts/group-editing.md`): cùng tập nhóm với `editor`, khung và `z` khớp; con đọc lại có đúng nhóm cha
    /// và vị trí tuyệt đối khớp (đã kiểm ở `verifyLayout`); nhóm mới tạo có ít nhất một con; con nằm trong khung nhóm (sai số 1 điểm).
    private static func verifyGroups(written: ReportPage, editor: LayoutEditor, expected: [ReportVisual]) throws {
        let groups = editor.groups(of: written.id)
        guard Set(groups.map(\.id)) == Set(written.groups.map(\.id)) else {
            throw SaveError.verificationFailed(biN("tập nhóm của trang \(written.id) khác trạng thái đang sửa", "the group set of page \(written.id) differs from the state being edited"))
        }
        let preexisting = Set(editor.basePage(written.id)?.groups.map(\.id) ?? [])
        for group in groups {
            guard let actual = written.groups.first(where: { $0.id == group.id }), Frame(actual) == Frame(group), Int(actual.z) == Int(group.z) else {
                throw SaveError.verificationFailed(biN("khung của nhóm \(group.id) trong trang \(written.id) khác trạng thái đang sửa", "the frame of group \(group.id) on page \(written.id) differs from the state being edited"))
            }
            guard actual.parentGroup == group.parentGroup else {
                throw SaveError.verificationFailed(biN("nhóm cha của nhóm \(group.id) trong trang \(written.id) khác trạng thái đang sửa", "the parent group of group \(group.id) on page \(written.id) differs from the state being edited"))
            }
            // Thành viên: visual con và nhóm lồng bên trong (VM-D8).
            let kids = (written.visuals + written.groups).filter { $0.parentGroup == group.id }
            if kids.isEmpty, !preexisting.contains(group.id) {
                throw SaveError.verificationFailed(biN("nhóm \(group.id) trong trang \(written.id) không có visual con", "group \(group.id) on page \(written.id) has no child visuals"))
            }
            // Chỉ kiểm phần editor đã đổi hoặc tạo: nhóm của Desktop có thể sẵn có con nằm ngoài khung.
            let baseGroup = editor.basePage(written.id)?.groups.first { $0.id == group.id }
            let basePage = editor.basePage(written.id)
            let baseKids = Dictionary(((basePage?.visuals ?? []) + (basePage?.groups ?? [])).map { ($0.id, Frame($0)) }, uniquingKeysWith: { first, _ in first })
            let groupChanged = baseGroup.map { Frame($0) != Frame(group) } ?? true
            for kid in kids where (groupChanged || baseKids[kid.id] != Frame(kid)) && (kid.x < actual.x - 1 || kid.y < actual.y - 1
                || kid.x + kid.width > actual.x + actual.width + 1 || kid.y + kid.height > actual.y + actual.height + 1) {
                throw SaveError.verificationFailed(biN("visual \(kid.id) nằm ngoài khung nhóm \(group.id)", "visual \(kid.id) lies outside the frame of group \(group.id)"))
            }
        }
        let known = Set(groups.map(\.id))
        for visual in expected {
            guard let actual = written.visuals.first(where: { $0.id == visual.id }) else { continue }
            if let parent = visual.parentGroup, known.contains(parent), actual.parentGroup != parent {
                throw SaveError.verificationFailed(biN("nhóm cha của \(visual.id) trong trang \(written.id) khác trạng thái đang sửa", "the parent group of \(visual.id) on page \(written.id) differs from the state being edited"))
            }
            if visual.parentGroup == nil, actual.parentGroup != nil {
                throw SaveError.verificationFailed(biN("\(visual.id) trong trang \(written.id) còn nằm trong nhóm sau khi bỏ nhóm", "\(visual.id) on page \(written.id) is still in a group after ungrouping"))
            }
        }
    }

    /// Bookmark và bộ lọc người dùng sửa (D6, `contracts/bookmark-filter-save.md`): bookmark đã ghi chỉ trỏ visual và trang có thật,
    /// tên hiển thị khớp; thẻ lọc đã ghi nằm đúng part, đúng loại, đọc lại được; thẻ đã bỏ không còn.
    private static func verifyReportEdits(pbix: PBIXFile, editor: LayoutEditor) throws {
        let edits = editor.reportEdits
        guard !edits.isEmpty else { return }
        let alive = Set(editor.pages.map(\.id))
        // Bookmark.
        var wanted: [String: String] = [:]   // mã → tên hiển thị
        for added in edits.bookmarks.added where !edits.bookmarks.deleted.contains(added.id) { wanted[added.id] = added.name }
        for (id, fresh) in edits.bookmarks.updated where !edits.bookmarks.deleted.contains(id) { wanted[id] = edits.bookmarks.renamed[id] ?? fresh.name }
        for (id, name) in edits.bookmarks.renamed where wanted[id] == nil && !edits.bookmarks.deleted.contains(id) { wanted[id] = name }
        for entry in pbix.archive.entries where entry.path.hasPrefix(LayoutEditor.bookmarksFolder) && entry.path.hasSuffix(".bookmark.json") {
            let data = try pbix.archive.read(entry)
            guard let value = try? JSONValue.parse(data), let name = value["name"]?.string else {
                throw SaveError.verificationFailed(biN("\(entry.path) không đọc lại được", "\(entry.path) couldn't be read back"))
            }
            if edits.bookmarks.deleted.contains(name) { throw SaveError.verificationFailed(biN("bookmark \(name) đã xoá vẫn còn trong file", "deleted bookmark \(name) is still in the file")) }
            guard let display = wanted[name] else { continue }
            if let shown = value["displayName"]?.string, shown != display {
                throw SaveError.verificationFailed(biN("tên bookmark \(name) trong file khác trạng thái đang sửa", "the name of bookmark \(name) in the file differs from the state being edited"))
            }
            let isWritten = edits.bookmarks.added.contains { $0.id == name } || edits.bookmarks.updated[name] != nil
            guard isWritten else { continue }
            for (pageID, section) in value["explorationState"]?["sections"]?.object ?? [:] {
                guard alive.contains(pageID) else { throw SaveError.verificationFailed(biN("bookmark \(name) trỏ tới trang \(pageID) không còn", "bookmark \(name) points to page \(pageID), which no longer exists")) }
                let ids = Set(editor.visuals(of: pageID).map(\.id))
                for visualID in (section["visualContainers"]?.object ?? [:]).keys where !ids.contains(visualID) {
                    throw SaveError.verificationFailed(biN("bookmark \(name) trỏ tới visual \(visualID) không có trong trang \(pageID)", "bookmark \(name) points to visual \(visualID), which isn't on page \(pageID)"))
                }
            }
        }
        // Bộ lọc.
        func cards(at path: String) -> [JSONValue] {
            guard let data = try? pbix.archive.read(path), let value = try? JSONValue.parse(data) else { return [] }
            return value["filterConfig"]?["filters"]?.array ?? []
        }
        for (key, change) in edits.filters {
            let path: String
            switch key.level {
            case .report: path = LayoutEditor.reportJSONPath
            case .page:
                guard alive.contains(key.scope) else { continue }
                path = LayoutEditor.pagePath(key.scope)
            case .visual:
                guard let page = editor.pages.first(where: { p in editor.visuals(of: p.id).contains { $0.id == key.scope } }) else { continue }
                path = LayoutEditor.visualPath(page: page.id, id: key.scope)
            }
            let found = cards(at: path)
            switch change {
            case .remove(let name):
                if let name, found.contains(where: { $0["name"]?.string == name }) {
                    throw SaveError.verificationFailed(biN("thẻ lọc \(name) đã bỏ vẫn còn trong \(path)", "removed filter card \(name) is still in \(path)"))
                }
            case .set(let filter):
                guard case .writable(let spec) = FilterExport.card(for: filter, key: key, decimal: editor.decimalColumns.contains("\(filter.column.table)[\(filter.column.column)]"), currency: editor.currencyColumns.contains("\(filter.column.table)[\(filter.column.column)]")) else { continue }
                guard let card = found.first(where: { $0["name"]?.string == spec.name }) else {
                    throw SaveError.verificationFailed(biN("thiếu thẻ lọc \(spec.name) trong \(path)", "filter card \(spec.name) is missing from \(path)"))
                }
                guard card["type"]?.string == spec.type else { throw SaveError.verificationFailed(biN("loại thẻ lọc \(spec.name) trong \(path) khác trạng thái đang sửa", "the type of filter card \(spec.name) in \(path) differs from the state being edited")) }
                if spec.type == "Categorical" {
                    let parsed = PBIXFile.filters(.array([card]), level: key.level).first.flatMap(UserFilter.from)
                    guard let parsed, Set(parsed.values) == Set(filter.values), parsed.exclude == filter.exclude || filter.values.isEmpty else {
                        throw SaveError.verificationFailed(biN("thẻ lọc \(spec.name) trong \(path) không khớp trạng thái đang sửa", "filter card \(spec.name) in \(path) doesn't match the state being edited"))
                    }
                }
            }
        }
    }

    /// Cấu trúc trang (D5): thứ tự và tên khớp `editor.pages`; bookmark không trỏ trang không còn và khớp `bookmarks.json`;
    /// không còn tham chiếu tới trang đã xoá (`contracts/page-save.md`).
    private static func verifyPages(report: ReportDefinition, pbix: PBIXFile, editor: LayoutEditor) throws {
        let expected = editor.pages
        guard report.pages.map(\.id) == expected.map(\.id) else {
            throw SaveError.verificationFailed(bi("thứ tự trang trong file khác trạng thái đang sửa", "page order in the file differs from the state being edited"))
        }
        for (written, wanted) in zip(report.pages, expected) where written.displayName != wanted.displayName {
            throw SaveError.verificationFailed(biN("tên trang \(wanted.id) trong file khác trạng thái đang sửa", "the name of page \(wanted.id) in the file differs from the state being edited"))
        }
        let alive = Set(expected.map(\.id))
        var bookmarkNames = Set<String>()
        for entry in pbix.archive.entries where entry.path.hasPrefix(LayoutEditor.bookmarksFolder) && entry.path.hasSuffix(".bookmark.json") {
            guard let info = BookmarkInfo(json: try pbix.archive.read(entry)) else { continue }
            bookmarkNames.insert(info.name)
            if let active = info.activeSection, !alive.contains(active) {
                throw SaveError.verificationFailed(biN("bookmark \(info.name) trỏ tới trang \(active) không còn", "bookmark \(info.name) points to page \(active), which no longer exists"))
            }
            if !info.sections.isSubset(of: alive) {
                throw SaveError.verificationFailed(biN("bookmark \(info.name) còn phần của trang không còn", "bookmark \(info.name) still has parts of a page that no longer exists"))
            }
        }
        if pbix.archive.entry(LayoutEditor.bookmarksJSONPath) != nil,
           let items = (try? JSONValue.parse(try pbix.archive.read(LayoutEditor.bookmarksJSONPath)))?["items"]?.array {
            // Nhóm bookmark (VM-D8 mục 5): mục có `children` đại diện cho các bookmark con, không phải một file.
            var listed = Set<String>()
            for item in items {
                // Con của nhóm là chuỗi mã, hoặc `{"name": …}` như bộ đọc `loadBookmarks` chấp nhận.
                if let children = item["children"]?.array { listed.formUnion(children.compactMap { $0.string ?? $0["name"]?.string }) }
                else if let name = item["name"]?.string { listed.insert(name) }
            }
            guard listed == bookmarkNames else {
                throw SaveError.verificationFailed(bi("bookmarks.json không khớp các file bookmark", "bookmarks.json doesn't match the bookmark files"))
            }
        }
        // Tham chiếu treo tới trang đã xoá, chỉ ở những chỗ là tham chiếu: thư mục trang, `activePageName` (bookmark đã kiểm
        // ở trên, `pageOrder` qua thứ tự trang). Chuỗi trùng mã trang ở chỗ khác (tên hiển thị, chữ trong visual) không phải
        // tham chiếu và không chặn lưu. Nút điều hướng trỏ trang đã xoá cũng không chặn: Desktop để nguyên nút (VM-D8).
        let gone = editor.usedPageIDs.subtracting(alive)
        guard !gone.isEmpty else { return }
        if pbix.archive.entry(LayoutEditor.pagesJSONPath) != nil,
           let active = (try? JSONValue.parse(try pbix.archive.read(LayoutEditor.pagesJSONPath)))?["activePageName"]?.string, gone.contains(active) {
            throw SaveError.verificationFailed(biN("pages.json còn mở trang đã xoá \(active)", "pages.json still opens the deleted page \(active)"))
        }
        for entry in pbix.archive.entries where entry.path.hasPrefix(LayoutEditor.pagesFolder) {
            if let id = gone.first(where: { entry.path.hasPrefix("\(LayoutEditor.pagesFolder)\($0)/") }) {
                throw SaveError.verificationFailed(biN("\(entry.path) còn là phần của trang đã xoá \(id)", "\(entry.path) is still part of the deleted page \(id)"))
            }
        }
    }
}

