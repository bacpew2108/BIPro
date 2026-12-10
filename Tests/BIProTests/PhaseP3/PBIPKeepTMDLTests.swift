import Foundation
import PBIXKit
import Testing
@testable import BIPro

/// specs/023 US1: sửa mô hình rồi ⌘S về dự án Desktop 2.160 (`vm/pbip-desktop`, bản chép) chỉ đổi dòng của đối tượng bị sửa.
@Suite("Phase P3 — Lưu .pbip giữ TMDL của Desktop", .serialized)
@MainActor
struct PBIPKeepTMDLTests {
    static let definition = "cvproj.SemanticModel/definition/"
    static let fin = definition + "tables/Financials.tmdl"

    func openProject() async throws -> (DocumentState, URL) {
        let pbip = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop)
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        return (state, pbip)
    }

    func snapshot(_ root: URL) -> [String: Data] {
        var out: [String: Data] = [:]
        for rel in PBIPReader.files(under: root) where !rel.contains("/.pbi/") {
            out[rel] = try? Data(contentsOf: root.appendingPathComponent(rel))
        }
        return out
    }

    func text(_ snapshot: [String: Data], _ path: String) -> String { String(decoding: snapshot[path] ?? Data(), as: UTF8.self) }

    static func entry(_ list: [TMDLEntry], _ kind: String, _ name: String) -> TMDLEntry? {
        list.first { $0.key == "\(kind) \(name)" || $0.key == "\(kind) '\(name)'" }
    }

    static func isGUID(_ value: String?) -> Bool {
        value?.range(of: "^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", options: .regularExpression) != nil
    }

    // MARK: T013 — lineageTag cho đối tượng mới (research R2)

    @Test("Đối tượng mới có lineageTag GUID chữ thường sau khi lưu: measure, cột tính toán, bảng tính toán, phân cấp, cấp")
    func newObjectsGetLineageTags() async throws {
        let (state, pbip) = try await openProject()
        defer { PBIPOpener.discard(state.fileURL!) }
        let editor = try #require(state.modelEditor)
        #expect(editor.apply([
            .addMeasure(NewMeasure(table: "Financials", name: "Test M", expression: "[Total Sales] * 2")),
            .addCalculatedColumn(table: "Financials", name: "Double Sales", expression: "'Financials'[Sales] * 2", dataType: .double),
            .addCalculatedTable(name: "Countries", expression: "DISTINCT('Financials'[Country])",
                                columns: [ColumnSignature(name: "Country", dataType: .string)]),
            .addHierarchy(NewHierarchy(table: "Financials", name: "Geo",
                                       levels: [HierarchyLevel(name: "Country", column: "Country"), HierarchyLevel(name: "Product", column: "Product")])),
        ]) == nil)
        try state.saveToPBIPProject()
        let after = snapshot(pbip.deletingLastPathComponent())

        let table = try #require(TMDLDocumentTree.parse(text(after, Self.fin)).entries.first)
        #expect(Self.isGUID(Self.entry(table.children, "measure", "Test M")?.lineageTag))
        #expect(Self.isGUID(Self.entry(table.children, "column", "Double Sales")?.lineageTag))
        let geo = try #require(Self.entry(table.children, "hierarchy", "Geo"))
        #expect(Self.isGUID(geo.lineageTag))
        for level in ["Country", "Product"] { #expect(Self.isGUID(Self.entry(geo.children, "level", level)?.lineageTag), "\(level)") }

        let countries = try #require(TMDLDocumentTree.parse(text(after, Self.definition + "tables/Countries.tmdl")).entries.first)
        #expect(Self.isGUID(countries.lineageTag))
        #expect(Self.isGUID(Self.entry(countries.children, "column", "Country")?.lineageTag))
    }
    // MARK: T015 — SC-001/SC-002

    /// Sửa `edits`, lưu, trả (trước, sau, tệp đổi) của các tệp ngoài `.pbi/`.
    func saveAfter(_ edits: [ModelEdit], prepare: ((URL) throws -> Void)? = nil) async throws
        -> (before: [String: Data], after: [String: Data], changed: Set<String>, state: DocumentState) {
        try await saveAfter(prepare: prepare) { state in
            let editor = try #require(state.modelEditor)
            if !edits.isEmpty { #expect(editor.apply(edits) == nil) }
        }
    }

    func saveAfter(prepare: ((URL) throws -> Void)? = nil, edit: (DocumentState) async throws -> Void) async throws
        -> (before: [String: Data], after: [String: Data], changed: Set<String>, state: DocumentState) {
        let pbip = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop)
        try prepare?(pbip.deletingLastPathComponent())
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        defer { PBIPOpener.discard(opened.workingURL) }
        let root = pbip.deletingLastPathComponent()
        let before = snapshot(root)
        try await edit(state)
        try state.saveToPBIPProject()
        let after = snapshot(root)
        let changed = Set(Set(before.keys).union(after.keys).filter { before[$0] != after[$0] })
        return (before, after, changed, state)
    }

    static func lines(_ text: String) -> [String] { TMDLDocumentTree.splitKeepingTerminators(text) }

    /// Dòng khác nhau giữa hai bản cùng số dòng.
    static func differingLines(_ a: String, _ b: String) -> [String] {
        let la = lines(a), lb = lines(b)
        guard la.count == lb.count else { return ["số dòng \(la.count) → \(lb.count)"] }
        return zip(la, lb).filter { $0 != $1 }.map(\.1)
    }

    static func replacing(_ text: String, _ old: String, _ new: String) -> String {
        precondition(text.components(separatedBy: old).count == 2, "Không thấy đúng một chỗ \(old.debugDescription)")
        return text.replacingOccurrences(of: old, with: new)
    }

    @Test("Lưu không sửa gì: không tệp nào đổi")
    func noEditNoChange() async throws {
        let r = try await saveAfter([])
        #expect(r.changed.isEmpty, "\(r.changed.sorted())")
    }

    @Test("Thêm measure: chỉ khối measure mới xuất hiện sau measure cuối trong Financials.tmdl, tệp khác trùng byte")
    func addMeasure() async throws {
        let r = try await saveAfter([.addMeasure(NewMeasure(table: "Financials", name: "Test M", expression: "[Total Sales] * 2"))])
        #expect(r.changed == [Self.fin], "\(r.changed.sorted())")
        #expect(r.state.pbip.lastRewritten.isEmpty)
        let before = text(r.before, Self.fin), after = text(r.after, Self.fin)
        let table = try #require(TMDLDocumentTree.parse(after).entries.first)
        let added = try #require(Self.entry(table.children, "measure", "Test M"))
        let keys = table.children.map(\.key)
        #expect(keys.firstIndex(of: added.key) == keys.firstIndex(of: "measure 'Profit Margin %'").map { $0 + 1 })
        #expect(Self.replacing(after, added.render(), "") == before)
        #expect(added.render().hasPrefix("\r\n\tmeasure 'Test M' = [Total Sales] * 2\r\n"))
    }

    @Test("Sửa biểu thức, formatString của measure: đúng một dòng đổi")
    func updateMeasure() async throws {
        let expr = try await saveAfter([.updateMeasure(table: "Financials", name: "Total Sales", patch: MeasurePatch(expression: "SUM('Financials'[Sales]) + 0"))])
        #expect(expr.changed == [Self.fin])
        #expect(Self.differingLines(text(expr.before, Self.fin), text(expr.after, Self.fin)) == ["\tmeasure 'Total Sales' = SUM('Financials'[Sales]) + 0\r\n"])
        let format = try await saveAfter([.updateMeasure(table: "Financials", name: "Total Sales", patch: MeasurePatch(formatString: .set("$#,0.00")))])
        #expect(format.changed == [Self.fin])
        #expect(Self.differingLines(text(format.before, Self.fin), text(format.after, Self.fin)) == ["\t\tformatString: $#,0.00\r\n"])
    }

    @Test("Xoá measure: bỏ đúng khối của nó")
    func deleteMeasure() async throws {
        let r = try await saveAfter([.deleteMeasure(table: "Financials", name: "Profit Margin %")])
        #expect(r.changed == [Self.fin])
        let block = "\r\n\tmeasure 'Profit Margin %' = DIVIDE([Total Profit], [Total Sales], 0)\r\n\t\tformatString: 0.0%\r\n"
            + "\t\tlineageTag: 90e0b49c-89be-4ce8-ad5a-1177c5ee4de1\r\n"
        #expect(text(r.after, Self.fin) == Self.replacing(text(r.before, Self.fin), block, ""))
    }

    @Test("Đổi tên measure: chỉ dòng mở đổi, lineageTag và thuộc tính giữ")
    func renameMeasure() async throws {
        let r = try await saveAfter([.updateMeasure(table: "Financials", name: "Profit Margin %", patch: MeasurePatch(name: "Margin %"))])
        #expect(r.changed == [Self.fin])
        #expect(Self.differingLines(text(r.before, Self.fin), text(r.after, Self.fin)) == ["\tmeasure 'Margin %' = DIVIDE([Total Profit], [Total Sales], 0)\r\n"])
    }

    @Test("Đổi định dạng cột: thêm đúng một dòng formatString trong khối cột, variation còn")
    func columnFormat() async throws {
        let r = try await saveAfter([.updateColumn(table: "Financials", name: "Sales", patch: ColumnPatch(formatString: .set("#,0.00")))])
        #expect(r.changed == [Self.fin])
        let before = Self.lines(text(r.before, Self.fin)), after = Self.lines(text(r.after, Self.fin))
        let added = after.filter { !before.contains($0) }
        #expect(added == ["\t\tformatString: #,0.00\r\n"])
        #expect(after.count == before.count + 1)
        #expect(text(r.after, Self.fin).contains("variation Variation"))
    }

    @Test("Thêm bảng tính toán và quan hệ: quan hệ nối sau quan hệ của Desktop, ref table mới sau ref table cuối, Financials không đổi")
    func addRelationship() async throws {
        let r = try await saveAfter { state in
            #expect(await state.addCalculatedTable(formula: #"Countries = DATATABLE("Country", STRING, {{"Canada"}, {"France"}, {"Germany"}, {"Mexico"}, {"United States of America"}})"#) == nil)
            let editor = try #require(state.modelEditor)
            #expect(editor.apply(.addRelationship(NewRelationship(
                name: "rel-countries", fromTable: "Financials", fromColumn: "Country", toTable: "Countries", toColumn: "Country",
                fromMany: true, toMany: false, isActive: true, crossFilteringBehavior: 1))) == nil)
        }
        let rel = Self.definition + "relationships.tmdl", model = Self.definition + "model.tmdl"
        #expect(r.changed == [rel, model, Self.definition + "tables/Countries.tmdl"], "\(r.changed.sorted())")
        #expect(r.state.pbip.lastRewritten.isEmpty, "\(r.state.pbip.lastRewritten)")
        #expect(text(r.after, rel).hasPrefix(Self.replacing(text(r.before, rel), "\r\n\r\n", "\r\n")))
        #expect(text(r.after, rel).contains("\r\nrelationship 'rel-countries'\r\n"))
        #expect(text(r.after, model) == Self.replacing(text(r.before, model), "ref table LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454\r\n",
                                                        "ref table LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454\r\nref table Countries\r\n"))
    }

    @Test("Tệp được giữ (phần chưa áp dụng của đợt 022): thay đổi của BI Pro được chèn vào chữ dự án, phần chưa áp dụng còn")
    func protectedFileGetsMerged() async throws {
        let r = try await saveAfter([.updateMeasure(table: "Financials", name: "Total Sales", patch: MeasurePatch(formatString: .set("$#,0.00")))]) { root in
            let url = root.appendingPathComponent(Self.fin)
            let edited = Self.replacing(try String(contentsOf: url, encoding: .utf8), "sourceColumn: Segment\r\n", "sourceColumn: Segment2\r\n")
            try edited.write(to: url, atomically: true, encoding: .utf8)
        }
        #expect(r.state.pbip.protectedTMDL == ["tables/Financials.tmdl"])
        #expect(Self.differingLines(text(r.before, Self.fin), text(r.after, Self.fin)) == ["\t\tformatString: $#,0.00\r\n"])
        #expect(text(r.after, Self.fin).contains("sourceColumn: Segment2\r\n"))
    }

    /// FR-003: mỗi loại sửa còn lại một ca. Mỗi ca giữ mọi dòng chỉ Desktop có (`variation`, annotation, `ref table` bảng ngày, thuộc
    /// tính mô hình, `lineageTag`) và CRLF, trừ tệp báo ghi lại cả tệp (FR-005).
    @Test("Các loại sửa khác (FR-003) giữ phần chỉ Desktop có và CRLF", arguments: [
        "calculatedColumn", "hierarchy", "renameTable", "role", "calculationGroup",
    ])
    func otherEdits(_ kind: String) async throws {
        let r = try await saveAfter { state in
            let editor = try #require(state.modelEditor)
            switch kind {
            case "calculatedColumn":
                #expect(editor.apply(.addCalculatedColumn(table: "Financials", name: "Double Sales", expression: "'Financials'[Sales] * 2", dataType: .double)) == nil)
            case "hierarchy":
                #expect(editor.apply(.addHierarchy(NewHierarchy(table: "Financials", name: "Geo", levels: [HierarchyLevel(name: "Country", column: "Country")]))) == nil)
            case "renameTable":
                #expect(editor.apply(.updateTable(name: "Financials", patch: TablePatch(name: "Sales Data"))) == nil)
            case "role":
                #expect(editor.apply(.upsertRole(previousName: nil, role: ModelMetadata.RoleDefinition(name: "Canada", tablePermissions: [
                    ModelMetadata.TablePermission(tableName: "Financials", filterExpression: "[Country] = \"Canada\"")]))) == nil)
            default:
                #expect(state.upsertCalculationGroup(previousName: nil, group: ModelMetadata.CalculationGroupDefinition(
                    tableName: "Time Calc", items: [ModelMetadata.CalculationItemDefinition(name: "Current", expression: "SELECTEDMEASURE()")]),
                    discouragingImplicitMeasures: true) == nil)
            }
        }
        #expect(!r.changed.isEmpty)
        let rewritten = Set(r.state.pbip.lastRewritten.map { Self.definition + $0.path })
        let markers = ["variation", "relationship: e8e99", "defaultHierarchy", "sourceQueryCulture", "valueFilterBehavior", "dataAccessOptions",
                       "legacyRedirects", "returnErrorValuesAsNull", "annotation", "ref table DateTableTemplate", "ref table LocalDateTable", "lineageTag"]
        let afterTMDL = r.after.filter { $0.key.hasSuffix(".tmdl") && !rewritten.contains($0.key) }.map { String(decoding: $0.value, as: UTF8.self) }.joined()
        for (path, data) in r.before where path.hasSuffix(".tmdl") && !rewritten.contains(path) {
            // `PBI_QueryOrder` do BI Pro sửa (bảng mới vào thứ tự truy vấn) và từ specs/024 ra TMDL: không phải phần chỉ Desktop có.
            // `PBI_ProTooling`: nhóm tính toán thêm `CalcGroup` như Desktop (specs/025).
            for line in Self.lines(String(decoding: data, as: UTF8.self))
            where markers.contains(where: { line.contains($0) }) && !line.hasPrefix("annotation PBI_QueryOrder")
                && !(kind == "calculationGroup" && line.hasPrefix("annotation PBI_ProTooling")) {
                let renamed = kind == "renameTable" ? line.replacingOccurrences(of: "Financials", with: "'Sales Data'") : line
                #expect(afterTMDL.contains(line) || afterTMDL.contains(renamed), "\(kind): mất dòng \(line.debugDescription) của \(path)")
            }
        }
        for (path, data) in r.after where path.hasSuffix(".tmdl") {
            let bytes = [UInt8](data)
            let lone = bytes.indices.contains { bytes[$0] == 10 && ($0 == 0 || bytes[$0 - 1] != 13) }
            #expect(!lone, "\(kind): \(path) có dòng LF")
        }
        if !rewritten.isEmpty { print("[\(kind)] ghi lại cả tệp: \(r.state.pbip.lastRewritten)") }
    }

    // MARK: specs/024 T018, T021 — truy vấn, tham số, chú thích mô hình tới TMDL (FR-010, US2)

    static let model = definition + "model.tmdl"
    static let expressions = definition + "expressions.tmdl"

    @Test("setQuery tới expressions.tmdl (tệp mới, CRLF) và PBI_QueryOrder trong model.tmdl; tệp khác trùng byte")
    func queryReachesTMDL() async throws {
        let r = try await saveAfter([
            .setQuery(name: "Threshold", expression: "10 meta [IsParameterQuery=true, Type=\"Number\", IsParameterQueryRequired=true]"),
        ])
        #expect(r.changed == [Self.expressions, Self.model], "\(r.changed.sorted())")
        let added = text(r.after, Self.expressions)
        #expect(added.hasPrefix("expression Threshold = 10 meta [IsParameterQuery=true, Type=\"Number\", IsParameterQueryRequired=true]\r\n\tlineageTag: "))
        #expect(added.hasSuffix("\tannotation PBI_NavigationStepName = Navigation\r\n\r\n\tannotation PBI_ResultType = Number\r\n\r\n"))
        #expect(Self.differingLines(text(r.before, Self.model), text(r.after, Self.model))
                == ["annotation PBI_QueryOrder = [\"Financials\",\"Threshold\"]\r\n"])
    }

    @Test("Sửa giá trị chú thích mô hình có sẵn: đúng một dòng của model.tmdl đổi")
    func modelAnnotationValueChange() async throws {
        let r = try await saveAfter([.setModelAnnotation(name: "__PBI_TimeIntelligenceEnabled", value: "0")])
        #expect(r.changed == [Self.model], "\(r.changed.sorted())")
        #expect(Self.differingLines(text(r.before, Self.model), text(r.after, Self.model)) == ["annotation __PBI_TimeIntelligenceEnabled = 0\r\n"])
    }

    @Test("Thêm chú thích mô hình: khối mới sau chú thích cuối, cách một dòng trống, CRLF; mọi dòng khác giữ nguyên")
    func modelAnnotationAdded() async throws {
        let r = try await saveAfter([.setModelAnnotation(name: "BIProTest", value: "1")])
        #expect(r.changed == [Self.model], "\(r.changed.sorted())")
        #expect(text(r.after, Self.model) == Self.replacing(text(r.before, Self.model), "annotation PBI_ProTooling = [\"DevMode\"]\r\n\r\n",
                                                             "annotation PBI_ProTooling = [\"DevMode\"]\r\n\r\nannotation BIProTest = 1\r\n\r\n"))
    }

    /// specs/025 FR-011: nhóm tính toán thật tới TMDL như Desktop; không còn chú thích `BIPro_CalculationGroups`, không vào `PBI_QueryOrder`.
    @Test("Nhóm tính toán thật tới TMDL: tệp bảng calculationGroup; model.tmdl thêm discourageImplicitMeasures, CalcGroup, ref table")
    func calculationGroupReachesTMDL() async throws {
        let r = try await saveAfter { state in
            #expect(state.upsertCalculationGroup(previousName: nil, group: ModelMetadata.CalculationGroupDefinition(
                tableName: "Time Calc", items: [ModelMetadata.CalculationItemDefinition(name: "Current", expression: "SELECTEDMEASURE()")]),
                discouragingImplicitMeasures: true) == nil)
        }
        let table = Self.definition + "tables/Time Calc.tmdl"
        #expect(r.changed == [Self.model, table], "\(r.changed.sorted())")
        var expected = Self.replacing(text(r.before, Self.model), "\tdefaultPowerBIDataSourceVersion: powerBI_V3\r\n",
                                      "\tdefaultPowerBIDataSourceVersion: powerBI_V3\r\n\tdiscourageImplicitMeasures\r\n")
        expected = Self.replacing(expected, "annotation PBI_ProTooling = [\"DevMode\"]\r\n", "annotation PBI_ProTooling = [\"DevMode\",\"CalcGroup\"]\r\n")
        expected = Self.replacing(expected, "ref table LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454\r\n",
                                  "ref table LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454\r\nref table 'Time Calc'\r\n")
        #expect(text(r.after, Self.model) == expected)
        #expect(!text(r.after, Self.model).contains("BIPro_"))
        let file = text(r.after, table)
        #expect(file.contains("\tcalculationGroup\r\n\r\n\t\tcalculationItem Current = SELECTEDMEASURE()\r\n\r\n"))
        #expect(file.hasSuffix("\tpartition 'Time Calc' = calculationGroup\r\n\t\tmode: import\r\n\r\n"))
    }

    // MARK: T017 — hộp báo tệp không gộp được

    @Test("Hộp báo liệt kê từng tệp kèm lý do, phân biệt ghi lại cả tệp và giữ chữ dự án")
    func rewrittenFilesMessage() {
        let message = DocumentState.rewrittenFilesMessage([
            .init(path: "tables/A.tmdl", reason: .unlocatable, keptProjectText: false),
            .init(path: "tables/B.tmdl", reason: .semanticMismatch, keptProjectText: true),
        ])
        let lines = message.split(separator: "\n").map(String.init)
        #expect(lines.count == 2)
        #expect(lines[0].hasPrefix("• tables/A.tmdl: ") && lines[1].hasPrefix("• tables/B.tmdl: "))
        #expect(lines[0].dropFirst(17) != lines[1].dropFirst(17))
        #expect(AXID.examples.contains(AXID.pbipRewrittenFiles))
    }

    // MARK: Review 2026-12-09

    static let segment = "\tcolumn Segment\r\n\t\tdataType: string\r\n\t\tlineageTag: 6de8718f-9fc4-4ad8-ba6c-0224f31e2bcb\r\n"
        + "\t\tsummarizeBy: none\r\n\t\tsourceColumn: Segment\r\n\r\n"

    /// Dự án có cột Segment bị xoá ngoài (chưa áp dụng được → tệp được giữ) và BI Pro sửa định dạng Segment: gộp không được.
    func keptFailure() async throws -> (DocumentState, URL) {
        let pbip = try PhaseP2Fixtures.copyProject(PhaseP2Fixtures.pbipDesktop)
        let url = pbip.deletingLastPathComponent().appendingPathComponent(Self.fin)
        try Self.replacing(try String(contentsOf: url, encoding: .utf8), Self.segment, "").write(to: url, atomically: true, encoding: .utf8)
        let opened = try await PBIPOpener.open(pbipURL: pbip)
        let state = DocumentState(workspace: opened.workspace, fileName: pbip.lastPathComponent, fileURL: opened.workingURL)
        state.attachPBIPProject(url: pbip, project: opened.project, watch: false, protectedTMDL: opened.protectedTMDL)
        #expect(state.pbip.protectedTMDL.contains("tables/Financials.tmdl"))
        #expect(try #require(state.modelEditor).apply(.updateColumn(table: "Financials", name: "Segment", patch: ColumnPatch(formatString: .set("@")))) == nil)
        return (state, pbip)
    }

    @Test("Tệp được giữ không gộp được: giữ chữ dự án, mốc giữ bản cũ nên lần lưu sau vẫn báo (review #2)")
    func keptFileKeepsBaseline() async throws {
        let (state, pbip) = try await keptFailure()
        defer { PBIPOpener.discard(state.fileURL!) }
        let url = pbip.deletingLastPathComponent().appendingPathComponent(Self.fin)
        let before = try String(contentsOf: url, encoding: .utf8)
        let expected: [TMDLMergeOutcome.RewrittenFile] = [.init(path: "tables/Financials.tmdl", reason: .unlocatable, keptProjectText: true)]
        try state.saveToPBIPProject()
        #expect(state.pbip.lastRewritten == expected)
        #expect(try String(contentsOf: url, encoding: .utf8) == before)
        try state.saveToPBIPProject()
        #expect(state.pbip.lastRewritten == expected)
    }

    @Test("Lưu thành và lưu bản sao .pbip cũng trả tệp không gộp được để báo (review #3)")
    func saveAsReportsRewritten() async throws {
        let (state, pbip) = try await keptFailure()
        defer { PBIPOpener.discard(state.fileURL!) }
        let parent = pbip.deletingLastPathComponent().deletingLastPathComponent()
        let copy = try state.writePBIPCopy(to: parent.appendingPathComponent("copy/Copy.pbip"))
        #expect(copy.map(\.path) == ["tables/Financials.tmdl"])
        state.pbip.lastRewritten = []
        try state.write(as: .pbip, to: parent.appendingPathComponent("saveas/SaveAs.pbip"))
        #expect(state.pbip.lastRewritten.map(\.path) == ["tables/Financials.tmdl"])
    }
}
