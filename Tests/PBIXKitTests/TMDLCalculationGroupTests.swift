import Foundation
import Testing
@testable import PBIXKit

/// specs/025 T006: `TMDLParser.parse` đọc khối `calculationGroup` (hợp đồng T1, T2, research R5) trên golden Desktop 2.160.
@Suite("025 — TMDLParser đọc nhóm tính toán")
struct TMDLCalculationGroupTests {
    typealias Item = TMDLModel.CalculationGroup.Item

    static let share = "DIVIDE(SELECTEDMEASURE(), CALCULATE(SELECTEDMEASURE(), ALL(Financials)))"

    /// Mọi tệp `.tmdl` dưới `definition/` (đường dẫn tương đối → chữ).
    static func documents(_ dir: URL) throws -> [(path: String, text: String)] {
        try #require(FileManager.default.fileExists(atPath: dir.path), "Thiếu golden \(dir.path)")
        var out: [(path: String, text: String)] = []
        let walker = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)
        while let url = walker?.nextObject() as? URL {
            guard url.pathExtension == "tmdl" else { continue }
            let rel = String(url.standardizedFileURL.path.dropFirst(dir.standardizedFileURL.path.count + 1))
            out.append((rel, try String(contentsOf: url, encoding: .utf8)))
        }
        return out.sorted { $0.path < $1.path }
    }

    static func parse(step: String) throws -> TMDLModel {
        try TMDLParser.parse(documents: try documents(CalcGroupSteps.definition(step)))
    }

    /// Nhóm tính toán theo tên bảng: (precedence, các mục).
    static func groups(_ model: TMDLModel) -> [String: (precedence: Int, items: [Item])] {
        var out: [String: (precedence: Int, items: [Item])] = [:]
        for table in model.tables {
            if let group = table.calculationGroup { out[table.name] = (group.precedence, group.items) }
        }
        return out
    }

    static func item(_ name: String, _ expression: String, format: String? = nil) -> Item {
        Item(name: name, expression: expression, formatStringDefinition: format)
    }

    @Test("pbip-calcgroup: một mục mặc định, precedence 0, không còn trong opaque, discourageImplicitMeasures")
    func desktopDefaultGroup() throws {
        let dir = PhaseP2Fixtures.evidence.appendingPathComponent("vm/pbip-calcgroup/definition", isDirectory: true)
        let model = try TMDLParser.parse(documents: try Self.documents(dir))
        let table = try #require(model.tables.first { $0.name == "Calculation group" })
        let group = try #require(table.calculationGroup)
        #expect(group.precedence == 0)
        #expect(group.items == [Self.item("Calculation item", "SELECTEDMEASURE()")])
        #expect(!table.opaque.contains { $0.hasPrefix("calculationGroup") })
        #expect(table.partitions.map(\.kind) == ["calculationGroup"])
        #expect(model.discourageImplicitMeasures)
    }

    @Test("Mọi bước calcgroup-steps: nhóm, precedence, mục theo thứ tự khối, chuỗi định dạng động",
          arguments: CalcGroupSteps.steps)
    func steps(step: String) throws {
        let model = try Self.parse(step: step)
        let current = Self.item("Current", "SELECTEDMEASURE()")
        let share = Self.item("Share", Self.share, format: "\"0.00%\"")
        let expected: [String: (precedence: Int, items: [Item])]
        switch step {
        case "01-group-new":
            expected = ["Calculation group": (0, [Self.item("Calculation item", "SELECTEDMEASURE()")])]
        case "02-items":
            expected = ["Calculation group": (0, [current, Self.item("Double", "SELECTEDMEASURE() * 2"), share])]
        case "03-item-reorder":
            expected = ["Calculation group": (0, [current, share, Self.item("Double", "SELECTEDMEASURE() * 2")])]
        case "04-item-edit":
            expected = ["Calculation group": (0, [current, share, Self.item("Double", "SELECTEDMEASURE() * 3")])]
        case "05-rename":
            expected = ["Scenario": (0, [current, share, Self.item("Double", "SELECTEDMEASURE() * 3")])]
        case "06-precedence":
            expected = ["Scenario": (10, [current, share, Self.item("Double", "SELECTEDMEASURE() * 3")])]
        case "07-group2":
            expected = ["Scenario": (10, [current, share, Self.item("Double", "SELECTEDMEASURE() * 3")]),
                        "Scale": (11, [Self.item("Thousands", "SELECTEDMEASURE() / 1000")])]
        case "08-item-delete":
            expected = ["Scenario": (10, [current, share]), "Scale": (11, [Self.item("Thousands", "SELECTEDMEASURE() / 1000")])]
        case "09-group-delete":
            expected = ["Scenario": (10, [current, share])]
        default:
            expected = [:]
        }
        let actual = Self.groups(model)
        #expect(Set(actual.keys) == Set(expected.keys))
        for (name, group) in expected {
            #expect(actual[name]?.precedence == group.precedence, "\(name)")
            #expect(actual[name]?.items == group.items, "\(name)")
        }
        #expect(model.tables.allSatisfy { table in !table.opaque.contains { $0.hasPrefix("calculationGroup") } })
        // Desktop giữ thuộc tính này cả khi đã xoá hết nhóm (10-all-delete).
        #expect(model.discourageImplicitMeasures)
        #expect(!(model.otherDocuments["model.tmdl"] ?? "").contains("discourageImplicitMeasures"))
    }

    @Test("Biểu thức nhiều dòng, ordinal, mô tả ///, chuỗi định dạng nhiều dòng, thuộc tính lạ vào other")
    func syntheticForms() throws {
        let text = """
            table Periods
            \tlineageTag: 1

            \tcalculationGroup
            \t\tprecedence: 3
            \t\tmultipleOrEmptySelectionExpression = BLANK()

            \t\t/// Năm đến nay
            \t\tcalculationItem YTD =
            \t\t\t\tVAR x = SELECTEDMEASURE()
            \t\t\t\tRETURN
            \t\t\t\t    CALCULATE(x, DATESYTD('Date'[Date]))
            \t\t\tordinal: 1

            \t\t\tformatStringDefinition =
            \t\t\t\t\tIF(ISSELECTEDMEASURE([Sales]), "$#,0",
            \t\t\t\t\t    SELECTEDMEASUREFORMATSTRING())

            \t\tcalculationItem 'Same period' = SELECTEDMEASURE()
            \t\t\tordinal: 0

            \tcolumn Name
            \t\tdataType: string
            \t\tsourceColumn: Name

            \tpartition Periods = calculationGroup
            \t\tmode: import

            """
        let model = try TMDLParser.parse(documents: [("tables/Periods.tmdl", text)])
        let group = try #require(model.tables.first?.calculationGroup)
        #expect(group.precedence == 3)
        #expect(group.other["multipleOrEmptySelectionExpression"] == "BLANK()")
        #expect(group.items.map(\.name) == ["YTD", "Same period"])
        #expect(group.items.map(\.ordinal) == [1, 0])
        let ytd = group.items[0]
        #expect(ytd.description == "Năm đến nay")
        #expect(ytd.expression == "VAR x = SELECTEDMEASURE()\nRETURN\n    CALCULATE(x, DATESYTD('Date'[Date]))")
        #expect(ytd.formatStringDefinition == "IF(ISSELECTEDMEASURE([Sales]), \"$#,0\",\n    SELECTEDMEASUREFORMATSTRING())")
        #expect(group.items[1].expression == "SELECTEDMEASURE()")
        #expect(group.items[1].formatStringDefinition == nil)
        #expect(model.discourageImplicitMeasures == false)
    }
}

extension CalcGroupSteps {
    /// Mô hình đọc từ `cache.abf` của dự án `.pbip` Desktop ghi ở bước đó (mọi bước đều có).
    static func cacheMetadata(_ step: String) throws -> ModelMetadata {
        let cache = try PhaseP2Fixtures.data(root.appendingPathComponent("\(step)/cvproj.SemanticModel/.pbi/cache.abf"))
        let (abf, _) = try DataModelStream.decompress(cache)
        return try ModelMetadata(sqlite: try ABFBackup(data: abf).contents(named: "metadata.sqlitedb"))
    }

    static func files(_ step: String) throws -> [String: String] {
        let dir = definition(step)
        var out: [String: String] = [:]
        let walker = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)
        while let url = walker?.nextObject() as? URL {
            guard url.pathExtension == "tmdl" else { continue }
            out[String(url.standardizedFileURL.path.dropFirst(dir.standardizedFileURL.path.count + 1))] = try String(contentsOf: url, encoding: .utf8)
        }
        return out
    }
}

/// specs/025 T012: `TMDLWriter` ghi nhóm tính toán như Desktop 2.160 (hợp đồng T1, T2).
@Suite("025 — TMDLWriter ghi nhóm tính toán")
struct TMDLCalculationGroupWriterTests {
    static func written(_ model: ModelMetadata) -> [String: String] {
        Dictionary(TMDLWriter.documents(for: model).map { ($0.path, $0.text) }, uniquingKeysWith: { a, _ in a })
    }
    static func lf(_ text: String) -> String { text.replacingOccurrences(of: "\r\n", with: "\n") }

    static let groupTables: [String: [String]] = [
        "01-group-new": ["Calculation group"], "02-items": ["Calculation group"], "03-item-reorder": ["Calculation group"],
        "04-item-edit": ["Calculation group"], "05-rename": ["Scenario"], "06-precedence": ["Scenario"],
        "07-group2": ["Scenario", "Scale"], "08-item-delete": ["Scenario", "Scale"], "09-group-delete": ["Scenario"],
    ]

    @Test("T1: tệp bảng nhóm dựng từ cache.abf trùng từng byte tệp Desktop (bỏ CRLF)", arguments: groupTables.keys.sorted())
    func tableFileMatchesDesktop(step: String) throws {
        let ours = Self.written(try CalcGroupSteps.cacheMetadata(step)), desktop = try CalcGroupSteps.files(step)
        for table in Self.groupTables[step] ?? [] {
            let path = "tables/\(table).tmdl"
            let mine = try #require(ours[path], "\(step) \(path)"), theirs = Self.lf(try #require(desktop[path]))
            #expect(mine == theirs, "\(step) \(path)\n--- ours\n\(mine)\n--- Desktop\n\(theirs)")
        }
    }

    @Test("T2: model.tmdl có discourageImplicitMeasures ngay sau defaultPowerBIDataSourceVersion; chú thích và ref table như Desktop",
          arguments: ["01-group-new", "07-group2", "10-all-delete"])
    func modelFileMatchesDesktop(step: String) throws {
        let mine = try #require(Self.written(try CalcGroupSteps.cacheMetadata(step))["model.tmdl"])
        let theirs = Self.lf(try #require(try CalcGroupSteps.files(step)["model.tmdl"]))
        #expect(mine.contains("\tdefaultPowerBIDataSourceVersion: powerBI_V3\n\tdiscourageImplicitMeasures\n"))
        func parts(_ text: String) -> [String] {
            // `ref table` của bảng ngày tự động: bộ ghi không ghi, luật gộp của 023 giữ từ tệp Desktop.
            TMDLDocumentTree.parse(text).entries.filter { $0.kind == "annotation" || $0.kind == "ref table" }.map { $0.render() }
                .filter { !$0.contains("DateTableTemplate_") && !$0.contains("LocalDateTable_") }
                .map { $0.trimmingCharacters(in: .newlines) }
        }
        #expect(parts(mine) == parts(theirs), "\(step)")
    }

    @Test("Đọc lại bản dựng ra đủ nhóm; tên có nháy và chữ Việt")
    func roundTrip() throws {
        let groups = [
            ModelMetadata.CalculationGroupDefinition(tableName: "Kịch bản 'A'", columnName: "Lựa chọn", precedence: 3, items: [
                .init(name: "Hiện tại", expression: "SELECTEDMEASURE()", ordinal: 0),
                .init(name: "Tỉ lệ 'x'", expression: "DIVIDE(\n\tSELECTEDMEASURE(),\n\t2\n)", ordinal: 1, formatStringExpression: "\"0.0%\""),
            ]),
        ]
        var writer = try MetadataWriter(sqlite: try CalcGroupSteps.sqlite("07-group2"))
        try writer.apply(.upsertCalculationGroup(previousName: nil, group: groups[0]))
        let model = try ModelMetadata(sqlite: try writer.serialize())
        let docs = TMDLWriter.documents(for: model)
        let parsed = try TMDLParser.parse(documents: docs.map { ($0.path, $0.text) })
        let table = try #require(parsed.tables.first { $0.name == "Kịch bản 'A'" })
        let group = try #require(table.calculationGroup)
        #expect(group.precedence == 3)
        #expect(group.items.map(\.name) == ["Hiện tại", "Tỉ lệ 'x'"])
        #expect(group.items.map(\.expression) == ["SELECTEDMEASURE()", "DIVIDE(\n\tSELECTEDMEASURE(),\n\t2\n)"])
        #expect(group.items.map(\.formatStringDefinition) == [nil, "\"0.0%\""])
        #expect(parsed.discourageImplicitMeasures)
    }

    @Test("Gộp vào tệp Desktop giữ thứ tự mục của N: đổi tên mục đầu rồi thêm (01→02), kéo lên (02→03); ra đúng tệp Desktop",
          arguments: [("01-group-new", "02-items"), ("02-items", "03-item-reorder"), ("03-item-reorder", "04-item-edit")])
    func mergeKeepsItemOrder(previous: String, step: String) throws {
        let path = "tables/Calculation group.tmdl"
        let original = try #require(try CalcGroupSteps.files(previous)[path])
        let base = try #require(Self.written(try CalcGroupSteps.cacheMetadata(previous))[path])
        let new = try #require(Self.written(try CalcGroupSteps.cacheMetadata(step))[path])
        let merged = try TMDLTextMerge.merge(original: original, base: base, new: new)
        #expect(merged == (try CalcGroupSteps.files(step)[path]), "\(previous) → \(step)")
    }

    @Test("Gộp model.tmdl qua nhiều bước trong một lần lưu (02 → 07: đổi tên nhóm rồi thêm nhóm): ref table theo thứ tự tạo như Desktop")
    func mergeRefsAcrossSteps() throws {
        let path = "model.tmdl"
        let original = try #require(try CalcGroupSteps.files("02-items")[path])
        let base = try #require(Self.written(try CalcGroupSteps.cacheMetadata("02-items"))[path])
        let new = try #require(Self.written(try CalcGroupSteps.cacheMetadata("07-group2"))[path])
        let merged = try TMDLTextMerge.merge(original: original, base: base, new: new)
        #expect(merged == (try CalcGroupSteps.files("07-group2")[path]))
    }
}

/// specs/025 T019: `TMDLParser.edits` đổi khác của nhóm tính toán giữa hai bộ tệp thành thao tác (hợp đồng T4).
@Suite("025 — TMDLParser.edits áp nhóm tính toán")
struct TMDLCalculationGroupEditsTests {
    typealias Group = ModelMetadata.CalculationGroupDefinition
    typealias Item = ModelMetadata.CalculationItemDefinition

    static let share = "DIVIDE(SELECTEDMEASURE(), CALCULATE(SELECTEDMEASURE(), ALL(Financials)))"
    static func docs(_ step: String) throws -> [(path: String, text: String)] {
        try CalcGroupSteps.files(step).sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }
    static func scenario(_ precedence: Int, _ items: [Item]) -> Group {
        Group(tableName: "Scenario", columnName: "Scenario", precedence: precedence, items: items)
    }
    static let current = Item(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0)
    static func shareItem(_ i: Int) -> Item { Item(name: "Share", expression: share, ordinal: i, formatStringExpression: "\"0.00%\"") }
    static func double(_ n: Int, _ i: Int) -> Item { Item(name: "Double", expression: "SELECTEDMEASURE() * \(n)", ordinal: i) }

    static let cases: [(from: String, to: String, edits: [ModelEdit])] = [
        ("02-items", "03-item-reorder", [.upsertCalculationGroup(previousName: "Calculation group", group: Group(
            tableName: "Calculation group", columnName: "Calculation group column", precedence: 0, items: [current, shareItem(1), double(2, 2)]))]),
        ("03-item-reorder", "04-item-edit", [.upsertCalculationGroup(previousName: "Calculation group", group: Group(
            tableName: "Calculation group", columnName: "Calculation group column", precedence: 0, items: [current, shareItem(1), double(3, 2)]))]),
        ("04-item-edit", "05-rename", [.upsertCalculationGroup(previousName: "Calculation group", group: scenario(0, [current, shareItem(1), double(3, 2)]))]),
        ("05-rename", "06-precedence", [.upsertCalculationGroup(previousName: "Scenario", group: scenario(10, [current, shareItem(1), double(3, 2)]))]),
        ("06-precedence", "07-group2", [.upsertCalculationGroup(previousName: nil, group: Group(
            tableName: "Scale", columnName: "Scale", precedence: 11, items: [Item(name: "Thousands", expression: "SELECTEDMEASURE() / 1000", ordinal: 0)]))]),
        ("07-group2", "08-item-delete", [.upsertCalculationGroup(previousName: "Scenario", group: scenario(10, [current, shareItem(1)]))]),
        ("08-item-delete", "09-group-delete", [.deleteCalculationGroup(tableName: "Scale")]),
        ("09-group-delete", "10-all-delete", [.deleteCalculationGroup(tableName: "Scenario")]),
    ]

    @Test("Thay đổi nhóm giữa hai bước Desktop thành đúng thao tác, không issue", arguments: cases.indices)
    func stepEdits(index: Int) throws {
        let c = Self.cases[index]
        let result = TMDLParser.edits(old: try Self.docs(c.from), new: try Self.docs(c.to))
        #expect(result.issues.isEmpty, "\(c.from) → \(c.to): \(result.issues)")
        #expect(result.edits.items == c.edits, "\(c.from) → \(c.to)")
    }

    @Test("Bước tạo nhóm đầu (dự án 03-query-add → 01): bật discourageImplicitMeasures trước khi thêm nhóm; PBI_ProTooling đổi")
    func firstGroup() throws {
        let old = try ParamsSteps.files("03-query-add").sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
        let result = TMDLParser.edits(old: old, new: try Self.docs("01-group-new"))
        #expect(result.issues.isEmpty, "\(result.issues)")
        let items = result.edits.items
        let on = try #require(items.firstIndex(of: .setDiscourageImplicitMeasures(true)))
        let group = try #require(items.firstIndex(of: .upsertCalculationGroup(previousName: nil, group: Group(
            tableName: "Calculation group", columnName: "Calculation group column", precedence: 0,
            items: [Item(name: "Calculation item", expression: "SELECTEDMEASURE()", ordinal: 0)]))))
        #expect(on < group)
        #expect(items.contains(.setModelAnnotation(name: "PBI_ProTooling", value: #"["DevMode","CalcGroup"]"#)))
    }

    @Test("Bỏ discourageImplicitMeasures khi còn nhóm: issue, không thao tác (Desktop từ chối mở); hết nhóm thì tắt được")
    func turnOffDiscourage() throws {
        func without(_ docs: [(path: String, text: String)]) -> [(path: String, text: String)] {
            docs.map { $0.path == "model.tmdl" ? ($0.path, $0.text.replacingOccurrences(of: "\tdiscourageImplicitMeasures\r\n", with: "")) : $0 }
        }
        let grouped = try Self.docs("08-item-delete")
        let refused = TMDLParser.edits(old: grouped, new: without(grouped))
        #expect(!refused.issues.isEmpty && refused.edits.isEmpty)
        let empty = try Self.docs("10-all-delete")
        let allowed = TMDLParser.edits(old: empty, new: without(empty))
        #expect(allowed.issues.isEmpty, "\(allowed.issues)")
        #expect(allowed.edits.items == [.setDiscourageImplicitMeasures(false)])
    }

    @Test("Thuộc tính con chưa hiểu của nhóm hay mục: unrepresented")
    func unknownProperty() throws {
        let old = try Self.docs("08-item-delete")
        let path = "tables/Scenario.tmdl"
        let new = old.map { doc in
            doc.path == path ? (doc.path, doc.text.replacingOccurrences(of: "\t\tcalculationItem Current = SELECTEDMEASURE()\r\n",
                                                                     with: "\t\tcalculationItem Current = SELECTEDMEASURE()\r\n\t\t\tstate: ready\r\n")) : doc
        }
        let result = TMDLParser.edits(old: old, new: new)
        #expect(result.issues.contains { $0.unrepresented && $0.path == path }, "\(result.issues)")
    }
}


@Suite("025 — review: TMDLParser.edits")
struct TMDLCalculationGroupReviewTests {
    static func swapped() throws -> [(path: String, text: String)] {
        try TMDLCalculationGroupEditsTests.docs("07-group2").map { doc in
            switch doc.path {
            case "tables/Scenario.tmdl": (doc.path, doc.text.replacingOccurrences(of: "precedence: 10", with: "precedence: 11"))
            case "tables/Scale.tmdl": (doc.path, doc.text.replacingOccurrences(of: "precedence: 11", with: "precedence: 10"))
            default: doc
            }
        }
    }

    @Test("Tráo precedence hai nhóm trong một lần áp được, cả đường ghi lẫn bộ nhớ")
    func swapPrecedence() throws {
        let result = TMDLParser.edits(old: try TMDLCalculationGroupEditsTests.docs("07-group2"), new: try Self.swapped())
        #expect(result.issues.isEmpty, "\(result.issues)")
        let sqlite = try CalcGroupSteps.sqlite("07-group2")
        var writer = try MetadataWriter(sqlite: sqlite)
        for edit in result.edits.items { try writer.apply(edit) }
        let written = try ModelMetadata(sqlite: try writer.serialize())
        let applied = try ModelMetadata(sqlite: sqlite).applying(result.edits)
        for model in [written, applied] {
            #expect(model.calculationGroupDefinitions.map { "\($0.tableName)=\($0.precedence)" }.sorted() == ["Scale=10", "Scenario=11"])
        }
    }

    @Test("Sửa cột của bảng nhóm (ẩn Ordinal, mô tả cột tên) không bị bỏ im lặng")
    func columnEditsReported() throws {
        let old = try TMDLCalculationGroupEditsTests.docs("07-group2").map { (path: $0.path, text: $0.text.replacingOccurrences(of: "\r\n", with: "\n")) }
        for (find, replace) in [("\t\tsortByColumn: Ordinal\n", "\t\tsortByColumn: Ordinal\n\t\tisHidden\n"),
                                ("\tcolumn Ordinal\n", "\tcolumn Ordinal\n\t\tdisplayFolder: X\n")] {
            let new: [(path: String, text: String)] = old.map { $0.path == "tables/Scale.tmdl" ? (path: $0.path, text: $0.text.replacingOccurrences(of: find, with: replace)) : $0 }
            #expect(new.map(\.text) != old.map(\.text), "mẫu \(find) không có trong tệp")
            let result = TMDLParser.edits(old: old, new: new)
            #expect(!result.issues.isEmpty || !result.edits.items.isEmpty, "\(replace) bị bỏ im lặng")
        }
    }

    @Test("Gộp giữ thứ tự mục người dùng đổi trực tiếp trong dự án khi BI Pro không đổi thứ tự")
    func mergeKeepsProjectOnlyReorder() throws {
        let path = "tables/Calculation group.tmdl"
        let base = try #require(TMDLCalculationGroupWriterTests.written(try CalcGroupSteps.cacheMetadata("02-items"))[path])
        let reordered = try #require(try CalcGroupSteps.files("03-item-reorder")[path])
        // BI Pro chỉ sửa biểu thức Double (thứ tự B = N); dự án đã kéo Share lên trên.
        let new = base.replacingOccurrences(of: "SELECTEDMEASURE() * 2", with: "SELECTEDMEASURE() * 5")
        #expect(new != base)
        let merged = try TMDLTextMerge.merge(original: reordered, base: base, new: new)
        #expect(merged == reordered.replacingOccurrences(of: "SELECTEDMEASURE() * 2", with: "SELECTEDMEASURE() * 5"))
    }
}

