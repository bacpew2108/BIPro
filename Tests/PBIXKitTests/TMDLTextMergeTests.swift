import Foundation
import Testing
@testable import PBIXKit

/// specs/023: gộp ba chiều TMDL theo cây mục (research R1). Golden: TMDL do Desktop 2.160 ghi (`vm/pbip-desktop/`), chỉ đọc.
@Suite("Phase P3 — Gộp TMDL giữ chữ Desktop")
struct TMDLTextMergeTests {
    static let definition = PhaseP2Fixtures.evidence.appendingPathComponent("vm/pbip-desktop/cvproj.SemanticModel/definition", isDirectory: true)

    static func desktop(_ path: String) throws -> String {
        String(decoding: try PhaseP2Fixtures.data(definition.appendingPathComponent(path)), as: UTF8.self)
    }

    static func desktopFiles() throws -> [String: String] {
        var out: [String: String] = [:]
        for rel in PBIPReader.files(under: definition) where rel.hasSuffix(".tmdl") { out[rel] = try desktop(rel) }
        return out
    }

    // MARK: T003 — tách rồi ghép

    @Test("Tách rồi ghép mọi tệp TMDL của Desktop trả đúng từng byte (CRLF, dòng trống cuối)")
    func roundTripsDesktopFiles() throws {
        let files = try Self.desktopFiles()
        #expect(files.count >= 6)
        for (path, text) in files {
            #expect(Data(TMDLDocumentTree.parse(text).render().utf8) == Data(text.utf8), "\(path)")
        }
    }

    @Test("Tách rồi ghép giữ LF, thiếu dòng trống cuối, chú thích ///, biểu thức nhiều dòng có dòng trống và dấu cách")
    func roundTripsOtherShapes() {
        let samples = [
            "table T\n\tlineageTag: a\n\n\t/// mô tả\n\tmeasure M =\n\t\t\tVAR x = 1\n\n\t\t\t  RETURN x\n\t\tformatString: 0\n",
            "table T\n\tmeasure M = 1",
            "model Model\r\n\tculture: en-US\r\n\r\nref table T\r\n\r\n\r\n",
            "",
            "\n\n",
        ]
        for text in samples { #expect(TMDLDocumentTree.parse(text).render() == text, "\(text.debugDescription)") }
    }

    @Test("Khoá mục và lineageTag theo cây Desktop")
    func entryKeys() throws {
        let table = TMDLDocumentTree.parse(try Self.desktop("tables/Financials.tmdl"))
        let root = try #require(table.entries.first)
        #expect(root.key == "table Financials")
        #expect(root.lineageTag == "c0143ce3-f6af-4a08-8451-7e70cac41914")
        let keys = root.children.map(\.key)
        #expect(Array(keys.prefix(4)) == ["lineageTag", "measure 'Total Sales'", "measure 'Total Profit'", "measure 'Profit Margin %'"])
        #expect(keys.contains("column Date") && keys.contains("partition Financials"))
        let total = try #require(root.children.first { $0.key == "measure 'Total Sales'" })
        #expect(total.children.map(\.key) == ["formatString", "lineageTag"])
        #expect(total.lineageTag == "b84c5194-0332-42df-9d1b-e67d89e864e3")
        let date = try #require(root.children.first { $0.key == "column Date" })
        #expect(date.children.map(\.key).contains("variation Variation"))
        let partition = try #require(root.children.first { $0.key == "partition Financials" })
        #expect(partition.children.map(\.key) == ["mode", "source"])

        let model = TMDLDocumentTree.parse(try Self.desktop("model.tmdl"))
        let top = model.entries.map(\.key)
        #expect(top.first == "model Model")
        #expect(top.contains("ref table Financials") && top.contains("annotation PBI_QueryOrder"))
        let modelChildren = try #require(model.entries.first).children.map(\.key)
        #expect(modelChildren.contains("dataAccessOptions") && modelChildren.contains("sourceQueryCulture"))
    }

    // MARK: T005 — luật gộp một tệp

    /// Bảng kiểu Desktop (CRLF): annotation, `variation`, chú thích chỉ Desktop có.
    static let tableO = crlf("""
    table T
    \tlineageTag: t1

    \tmeasure A = 1
    \t\tformatString: 0
    \t\tlineageTag: a1

    \t\tannotation PBI_FormatHint = {"isGeneralNumber":true}

    \tmeasure B =
    \t\t\tVAR x = 1
    \t\t\tRETURN x
    \t\tlineageTag: b1

    \tcolumn Date
    \t\tdataType: dateTime
    \t\tlineageTag: d1

    \t\tvariation Variation
    \t\t\tisDefault
    \t\t\trelationship: rel1
    \t\t\tdefaultHierarchy: LocalDateTable_x.'Date Hierarchy'

    \t\tannotation SummarizationSetBy = Automatic

    \tpartition T = m
    \t\tmode: import
    \t\tsource = ...

    \tannotation PBI_ResultType = Table


    """)

    /// Cùng bảng do BI Pro dựng (LF, thiếu phần BI Pro không mang).
    static let tableB = """
    table T
    \tlineageTag: t1

    \tmeasure A = 1
    \t\tformatString: 0
    \t\tlineageTag: a1

    \tmeasure B =
    \t\t\tVAR x = 1
    \t\t\tRETURN x
    \t\tlineageTag: b1

    \tcolumn Date
    \t\tdataType: dateTime
    \t\tlineageTag: d1

    \t\tannotation SummarizationSetBy = Automatic

    \tpartition T = m
    \t\tmode: import
    \t\tsource = ...

    \tannotation PBI_ResultType = Table

    """

    static func crlf(_ text: String) -> String { text.replacingOccurrences(of: "\n", with: "\r\n") }

    static func replacing(_ text: String, _ old: String, _ new: String) -> String {
        precondition(text.components(separatedBy: old).count == 2, "Không thấy đúng một chỗ \(old.debugDescription)")
        return text.replacingOccurrences(of: old, with: new)
    }

    @Test("Bất biến: gộp không đổi trả O; O trùng B thì trả N")
    func invariants() throws {
        #expect(try TMDLTextMerge.merge(original: Self.tableO, base: Self.tableB, new: Self.tableB) == Self.tableO)
        let n = Self.replacing(Self.replacing(Self.tableB, "formatString: 0\n", "formatString: 0.00\n"),
                               "\t\tlineageTag: b1\n", "\t\tlineageTag: b1\n\n\tmeasure C = 3\n\t\tlineageTag: c1\n")
        #expect(try TMDLTextMerge.merge(original: Self.tableB, base: Self.tableB, new: n) == n)
    }

    @Test("Đổi formatString chỉ thay đúng dòng đó, giữ annotation riêng của Desktop, CRLF")
    func leafProperty() throws {
        let n = Self.replacing(Self.tableB, "formatString: 0\n", "formatString: 0.00\n")
        let out = try TMDLTextMerge.merge(original: Self.tableO, base: Self.tableB, new: n)
        #expect(out == Self.replacing(Self.tableO, "formatString: 0\r\n", "formatString: 0.00\r\n"))
    }

    @Test("Đổi biểu thức một dòng và nhiều dòng")
    func expressions() throws {
        let one = Self.replacing(Self.tableB, "measure A = 1\n", "measure A = 2\n")
        #expect(try TMDLTextMerge.merge(original: Self.tableO, base: Self.tableB, new: one)
                == Self.replacing(Self.tableO, "measure A = 1\r\n", "measure A = 2\r\n"))
        let multi = Self.replacing(Self.tableB, "\t\t\tVAR x = 1\n\t\t\tRETURN x\n", "\t\t\tVAR x = 2\n\n\t\t\tRETURN x * 2\n")
        #expect(try TMDLTextMerge.merge(original: Self.tableO, base: Self.tableB, new: multi)
                == Self.replacing(Self.tableO, "\t\t\tVAR x = 1\r\n\t\t\tRETURN x\r\n", "\t\t\tVAR x = 2\r\n\r\n\t\t\tRETURN x * 2\r\n"))
    }

    @Test("Measure mới chèn sau measure cuối, trước cột đầu tiên, cách một dòng trống (QUAN-SAT §5)")
    func insertedMeasure() throws {
        let n = Self.replacing(Self.tableB, "\t\tlineageTag: b1\n", "\t\tlineageTag: b1\n\n\tmeasure C = 3\n\t\tlineageTag: c1\n")
        let out = try TMDLTextMerge.merge(original: Self.tableO, base: Self.tableB, new: n)
        #expect(out == Self.replacing(Self.tableO, "\t\tlineageTag: b1\r\n", "\t\tlineageTag: b1\r\n\r\n\tmeasure C = 3\r\n\t\tlineageTag: c1\r\n"))
    }

    @Test("Thuộc tính mới của cột chèn sau thuộc tính đứng trước, giữ variation")
    func insertedProperty() throws {
        let n = Self.replacing(Self.tableB, "\t\tdataType: dateTime\n", "\t\tdataType: dateTime\n\t\tformatString: General Date\n")
        let out = try TMDLTextMerge.merge(original: Self.tableO, base: Self.tableB, new: n)
        #expect(out == Self.replacing(Self.tableO, "\t\tdataType: dateTime\r\n", "\t\tdataType: dateTime\r\n\t\tformatString: General Date\r\n"))
        #expect(out.contains("variation Variation"))
    }

    @Test("Xoá measure bỏ cả khối và dòng trống dẫn của nó")
    func deletedMeasure() throws {
        let n = Self.replacing(Self.tableB, "\n\tmeasure B =\n\t\t\tVAR x = 1\n\t\t\tRETURN x\n\t\tlineageTag: b1\n", "")
        let out = try TMDLTextMerge.merge(original: Self.tableO, base: Self.tableB, new: n)
        #expect(out == Self.replacing(Self.tableO, "\r\n\tmeasure B =\r\n\t\t\tVAR x = 1\r\n\t\t\tRETURN x\r\n\t\tlineageTag: b1\r\n", ""))
    }

    @Test("Mục chỉ Desktop có giữ nguyên: ref table bảng ngày, annotation, thuộc tính mô hình; ref table mới đi sau ref table cuối")
    func modelFile() throws {
        let o = try Self.desktop("model.tmdl")
        let b = "model Model\n\tculture: en-US\n\tdefaultPowerBIDataSourceVersion: powerBI_V3\n\nref table Financials\n\nref cultureInfo en-US\n\n"
        let n = Self.replacing(b, "ref table Financials\n", "ref table Financials\nref table NewT\n")
        let out = try TMDLTextMerge.merge(original: o, base: b, new: n)
        #expect(out == Self.replacing(o, "ref table LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454\r\n",
                                      "ref table LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454\r\nref table NewT\r\n"))
    }

    @Test("Dòng chèn theo kiểu xuống dòng của O: LF khi O dùng LF dù N dùng CRLF")
    func newlineFollowsOriginal() throws {
        let o = Self.tableO.replacingOccurrences(of: "\r\n", with: "\n")
        let b = Self.crlf(Self.tableB)
        let n = Self.replacing(b, "formatString: 0\r\n", "formatString: 0.00\r\n")
        #expect(try TMDLTextMerge.merge(original: o, base: b, new: n) == Self.replacing(o, "formatString: 0\n", "formatString: 0.00\n"))
    }

    @Test("Mục B không tìm được ở O ném unlocatable; khoá trùng ở O ném duplicateKey")
    func failures() {
        let n = Self.replacing(Self.tableB, "formatString: 0\n", "formatString: 0.00\n")
        let noA = Self.replacing(Self.tableO, "\tmeasure A = 1\r\n\t\tformatString: 0\r\n\t\tlineageTag: a1\r\n\r\n\t\tannotation PBI_FormatHint = {\"isGeneralNumber\":true}\r\n\r\n", "")
        #expect(throws: TMDLTextMerge.Failure.unlocatable("measure A")) {
            try TMDLTextMerge.merge(original: noA, base: Self.tableB, new: n)
        }
        let twice = Self.replacing(Self.tableO, "\tmeasure B =", "\tmeasure A = 9\r\n\r\n\tmeasure B =")
        #expect(throws: TMDLTextMerge.Failure.duplicateKey("measure A")) {
            try TMDLTextMerge.merge(original: twice, base: Self.tableB, new: n)
        }
    }
    // MARK: Bản BI Pro dựng (B) từ cache.abf của dự án golden

    static func biproFiles() throws -> [String: String] {
        let cache = try PhaseP2Fixtures.data(PhaseP2Fixtures.evidence.appendingPathComponent("vm/pbip-desktop/cvproj.SemanticModel/.pbi/cache.abf"))
        let (abf, _) = try DataModelStream.decompress(cache)
        let meta = try ModelMetadata(sqlite: try ABFBackup(data: abf).contents(named: "metadata.sqlitedb"))
        return Dictionary(TMDLWriter.documents(for: meta).map { ($0.path, $0.text) }, uniquingKeysWith: { a, _ in a })
    }

    static let fin = "tables/Financials.tmdl"
    static let variation = "\t\tvariation Variation\r\n\t\t\tisDefault\r\n\t\t\trelationship: e8e99fc4-eb78-4dfc-a2f3-bbe19f94fe8f\r\n"
        + "\t\t\tdefaultHierarchy: LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454.'Date Hierarchy'\r\n\r\n"

    // MARK: T007 — đổi tên theo lineageTag

    @Test("Đổi tên measure theo lineageTag: sửa dòng mở tại chỗ, giữ annotation riêng của O")
    func renamedMeasure() throws {
        let n = Self.replacing(Self.tableB, "measure A = 1\n", "measure 'A mới' = 1\n")
        #expect(try TMDLTextMerge.merge(original: Self.tableO, base: Self.tableB, new: n)
                == Self.replacing(Self.tableO, "measure A = 1\r\n", "measure 'A mới' = 1\r\n"))
    }

    @Test("Đổi tên bảng: tables/Financials.tmdl gộp sang tables/Sales.tmdl, tệp cũ bỏ, ref table đổi tại chỗ")
    func renamedTableFile() throws {
        let project = try Self.desktopFiles(), base = try Self.biproFiles()
        var new = base
        new[Self.fin] = nil
        new["tables/Sales.tmdl"] = Self.replacing(try #require(base[Self.fin]), "table Financials\n", "table Sales\n")
        new["model.tmdl"] = Self.replacing(try #require(base["model.tmdl"]), "ref table Financials\n", "ref table Sales\n")
        let out = TMDLTextMerge.mergeProject(project: project, base: base, new: new, protected: [])
        #expect(out.rewritten.isEmpty)
        #expect(out.files[Self.fin] == nil)
        #expect(out.files["tables/Sales.tmdl"] == Self.replacing(try #require(project[Self.fin]), "table Financials\r\n", "table Sales\r\n"))
        #expect(out.files["model.tmdl"] == Self.replacing(try #require(project["model.tmdl"]), "ref table Financials\r\n", "ref table Sales\r\n"))
    }

    // MARK: T009 — mục chỉ O có nhắc tới đối tượng đã xoá

    @Test("Xoá quan hệ thì bỏ variation chỉ Desktop có trỏ tới quan hệ đó, kể cả trong tệp BI Pro không đổi")
    func prunesVariationOfDeletedRelationship() throws {
        let project = try Self.desktopFiles()
        var base = try Self.biproFiles()
        base["relationships.tmdl"] = try #require(project["relationships.tmdl"]).replacingOccurrences(of: "\r\n", with: "\n")
        var new = base
        new["relationships.tmdl"] = nil
        let out = TMDLTextMerge.mergeProject(project: project, base: base, new: new, protected: [])
        #expect(out.rewritten.isEmpty)
        #expect(out.files["relationships.tmdl"] == nil)
        #expect(out.files[Self.fin] == Self.replacing(try #require(project[Self.fin]), Self.variation, ""))
        #expect(out.files["model.tmdl"] == project["model.tmdl"])
    }

    // MARK: T011 — gộp cả dự án

    @Test("Không đổi gì: trả đúng chữ dự án, kể cả tệp chỉ Desktop có")
    func unchangedProject() throws {
        let project = try Self.desktopFiles(), base = try Self.biproFiles()
        let out = TMDLTextMerge.mergeProject(project: project, base: base, new: base, protected: [])
        #expect(out.files == project)
        #expect(out.rewritten.isEmpty)
    }

    @Test("Đổi formatString trên dự án Desktop: chỉ một dòng đổi, tệp khác trùng byte")
    func changedProject() throws {
        let project = try Self.desktopFiles(), base = try Self.biproFiles()
        var new = base
        new[Self.fin] = Self.replacing(try #require(base[Self.fin]), "formatString: 0.0%\n", "formatString: 0.00%\n")
        let out = TMDLTextMerge.mergeProject(project: project, base: base, new: new, protected: [])
        #expect(out.rewritten.isEmpty)
        var expected = project
        expected[Self.fin] = Self.replacing(try #require(project[Self.fin]), "formatString: 0.0%\r\n", "formatString: 0.00%\r\n")
        #expect(out.files == expected)
    }

    @Test("Gộp lệch ngữ nghĩa so với N (bộ gộp bỏ mất thay đổi) thì quay về N theo CRLF của dự án, báo semanticMismatch")
    func semanticMismatchFallsBack() throws {
        let project = try Self.desktopFiles(), base = try Self.biproFiles()
        var new = base
        let n = Self.replacing(try #require(base[Self.fin]), "formatString: 0.0%\n", "formatString: 0.00%\n")
        new[Self.fin] = n
        let out = TMDLTextMerge.mergeProject(project: project, base: base, new: new, protected: [], merger: { o, _, _ in o })
        #expect(out.files[Self.fin] == Self.crlf(n))
        #expect(out.rewritten == [.init(path: Self.fin, reason: .semanticMismatch, keptProjectText: false)])
    }

    @Test("Khác biệt sẵn có giữa O và B (phần chưa áp dụng) không làm hỏng phép kiểm: thay đổi vẫn được gộp")
    func existingDivergenceStillMerges() throws {
        var project = try Self.desktopFiles()
        let base = try Self.biproFiles()
        project[Self.fin] = Self.replacing(try #require(project[Self.fin]), "SUM('Financials'[Sales])\r\n", "SUM('Financials'[Sales]) * 2\r\n")
        var new = base
        new[Self.fin] = Self.replacing(try #require(base[Self.fin]), "formatString: 0.0%\n", "formatString: 0.00%\n")
        let out = TMDLTextMerge.mergeProject(project: project, base: base, new: new, protected: [Self.fin])
        #expect(out.rewritten.isEmpty)
        #expect(out.files[Self.fin] == Self.replacing(try #require(project[Self.fin]), "formatString: 0.0%\r\n", "formatString: 0.00%\r\n"))
    }

    @Test("Không tìm được mục trong chữ dự án: quay về N, báo unlocatable; tệp được giữ thì giữ chữ dự án")
    func unlocatableFallsBack() throws {
        var project = try Self.desktopFiles()
        let base = try Self.biproFiles()
        let block = "\tmeasure 'Profit Margin %' = DIVIDE([Total Profit], [Total Sales], 0)\r\n\t\tformatString: 0.0%\r\n"
            + "\t\tlineageTag: 90e0b49c-89be-4ce8-ad5a-1177c5ee4de1\r\n\r\n"
        project[Self.fin] = Self.replacing(try #require(project[Self.fin]), block, "")
        var new = base
        let n = Self.replacing(try #require(base[Self.fin]), "formatString: 0.0%\n", "formatString: 0.00%\n")
        new[Self.fin] = n
        let out = TMDLTextMerge.mergeProject(project: project, base: base, new: new, protected: [])
        #expect(out.files[Self.fin] == Self.crlf(n))
        #expect(out.rewritten == [.init(path: Self.fin, reason: .unlocatable, keptProjectText: false)])

        let kept = TMDLTextMerge.mergeProject(project: project, base: base, new: new, protected: [Self.fin])
        #expect(kept.files[Self.fin] == project[Self.fin])
        #expect(kept.rewritten == [.init(path: Self.fin, reason: .unlocatable, keptProjectText: true)])
    }

    @Test("Tệp mới theo kiểu xuống dòng đa số của dự án; tệp được giữ mà dự án không có thì không dựng lại")
    func newFiles() throws {
        let project = try Self.desktopFiles(), base = try Self.biproFiles()
        var new = base
        new["tables/New.tmdl"] = "table New\n\tlineageTag: n1\n"
        new["tables/Gone.tmdl"] = "table Gone\n\tlineageTag: g1\n"
        let out = TMDLTextMerge.mergeProject(project: project, base: base, new: new, protected: ["tables/Gone.tmdl"])
        #expect(out.files["tables/New.tmdl"] == "table New\r\n\tlineageTag: n1\r\n")
        #expect(out.files["tables/Gone.tmdl"] == nil)
    }

    @Test("Tệp chỉ dự án có mà nay BI Pro mới dựng (quan hệ đầu tiên): giữ quan hệ của Desktop, nối quan hệ mới sau")
    func fileNewToBIPro() throws {
        let project = try Self.desktopFiles(), base = try Self.biproFiles()
        #expect(base["relationships.tmdl"] == nil)
        var new = base
        new["relationships.tmdl"] = "relationship r2\n\tfromColumn: Financials.Country\n\ttoColumn: Countries.Country\n"
        let out = TMDLTextMerge.mergeProject(project: project, base: base, new: new, protected: [])
        let desktop = try #require(project["relationships.tmdl"])
        #expect(out.files["relationships.tmdl"] == Self.replacing(desktop, "LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454.Date\r\n",
            "LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454.Date\r\n\r\nrelationship r2\r\n\tfromColumn: Financials.Country\r\n\ttoColumn: Countries.Country\r\n"))
    }

    // MARK: Review 2026-12-09

    /// `TMDLWriter` đặt tên có `-` trong nháy, Desktop thì không: khoá phải so sau khi bỏ nháy (review #1).
    @Test("Khoá so sau khi bỏ nháy: quan hệ Desktop viết không nháy vẫn ghép với bản BI Pro có nháy")
    func quotedNamesMatch() throws {
        let o = try Self.desktop("relationships.tmdl")
        let b = "relationship 'e8e99fc4-eb78-4dfc-a2f3-bbe19f94fe8f'\n\tfromColumn: Financials.Date\n"
            + "\ttoColumn: 'LocalDateTable_795b45b6-a3db-4f0c-bd8f-e6a07959c454'.Date\n"
        let n = Self.replacing(b, "'\n\tfromColumn", "'\n\tisActive: false\n\tfromColumn")
        #expect(try TMDLTextMerge.merge(original: o, base: b, new: n) == Self.replacing(o, "relationship e8e99fc4-eb78-4dfc-a2f3-bbe19f94fe8f\r\n",
                                                                                        "relationship e8e99fc4-eb78-4dfc-a2f3-bbe19f94fe8f\r\n\tisActive: false\r\n"))
        #expect(try !TMDLTextMerge.merge(original: o, base: b, new: "").contains("relationship"))
        #expect(TMDLDocumentTree.parse("measure 'it''s' = 1\n").entries.first?.matchKey == "measure it's")
    }

    /// Chữ dự án bộ đọc không đọc được thì không kiểm được ngữ nghĩa: coi như không đạt (review #4).
    @Test("Kiểm ngữ nghĩa không đạt khi chữ dự án không đọc được")
    func unparseableOriginalFailsCheck() throws {
        let base = try Self.biproFiles()
        let b = try #require(base[Self.fin])
        let broken = "table Financials\n\tmeasure 'Total Sales\n\t\tformatString: $#,0\n"
        #expect((try? TMDLParser.parse(documents: [(path: Self.fin, text: broken)])) == nil)
        #expect(!TMDLTextMerge.sameModel(new: base, base: base, path: Self.fin, merged: broken, basePath: Self.fin, original: broken))
        #expect(TMDLTextMerge.sameModel(new: base, base: base, path: Self.fin, merged: b, basePath: Self.fin, original: b))
    }
}
