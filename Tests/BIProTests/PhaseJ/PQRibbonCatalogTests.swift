import Testing
@testable import BIPro

/// Phase J (T015, FR-006): Ribbon Power Query đúng 6 tab, nhóm và nút theo thứ tự quan sát trên Power BI Desktop 2.159
/// (`specs/018-j-chinh-giao-dien/spec.md`, mục "Quan sát Power BI"); không mất lệnh BI Pro nào; nút chưa làm có lý do song ngữ.
@Suite("PhaseJ — Catalog Ribbon Power Query")
struct PQRibbonCatalogTests {
    /// Nhóm và tên nút (tiếng Anh) theo ảnh Power BI; `Sort` chỉ có hai nút biểu tượng.
    private static let expected: [QueryRibbonTab: [(group: String, items: [String])]] = [
        .home: [
            ("Close", ["Close & Apply"]),
            ("New Query", ["New Source", "Recent Sources", "Enter Data"]),
            ("Data Sources", ["Data source settings"]),
            ("Parameters", ["Manage Parameters"]),
            ("Output Data", ["Export query results"]),
            ("Query", ["Refresh Preview", "Properties", "Advanced Editor", "Manage"]),
            ("Manage Columns", ["Choose Columns", "Remove Columns"]),
            ("Reduce Rows", ["Keep Rows", "Remove Rows"]),
            ("Sort", ["Sort Ascending", "Sort Descending"]),
            ("Transform", ["Split Column", "Group By", "Data Type", "Use First Row as Headers", "Replace Values"]),
            ("Combine", ["Merge Queries", "Append Queries", "Combine Files"]),
        ],
        .transform: [
            ("Table", ["Group By", "Use First Row as Headers", "Transpose", "Reverse Rows", "Count Rows"]),
            ("Any Column", ["Data Type", "Detect Data Type", "Rename", "Replace Values", "Fill", "Pivot Column",
                            "Unpivot Columns", "Move", "Convert to List"]),
            ("Text Column", ["Split Column", "Format", "Merge Columns", "Extract", "Parse"]),
            ("Number Column", ["Statistics", "Standard", "Scientific", "Trigonometry", "Rounding", "Information"]),
            ("Date & Time Column", ["Date", "Time", "Duration"]),
            ("Scripts", ["Run R script", "Run Python script"]),
        ],
        .addColumn: [
            ("General", ["Column From Examples", "Custom Column", "Invoke Custom Function", "Conditional Column",
                         "Index Column", "Duplicate Column"]),
            ("General", ["Format", "Merge Columns", "Extract", "Parse"]),
            ("From Number", ["Statistics", "Standard", "Scientific", "Trigonometry", "Rounding", "Information"]),
            ("From Date & Time", ["Date", "Time", "Duration"]),
        ],
        .view: [
            ("Layout", ["Query Settings", "Formula Bar"]),
            ("Data Preview", ["Monospaced", "Show whitespace", "Column quality", "Column distribution", "Column profile"]),
            ("Parameters", ["Always allow"]),
            ("Columns", ["Go to Column"]),
            ("Advanced", ["Advanced Editor"]),
            ("Dependencies", ["Query Dependencies"]),
        ],
        .tools: [
            ("Step Diagnostics", ["Diagnose Step"]),
            ("Session Diagnostics", ["Start Diagnostics", "Stop Diagnostics"]),
            ("Diagnostic Options", ["Diagnostic Options"]),
        ],
        .help: [
            ("Help", ["Guided Learning", "Documentation", "Training Videos", "Support", "About"]),
            ("Community", ["Power BI Blog", "Community", "Power BI for developers", "Samples", "Community Galleries", "Submit an Idea"]),
        ],
    ]

    @Test("Sáu tab theo thứ tự của Power BI")
    func tabs() {
        #expect(QueryRibbonTab.allCases == [.home, .transform, .addColumn, .view, .tools, .help])
        #expect(QueryRibbonTab.allCases.map { $0.localizedTitle(language: .en) } == ["Home", "Transform", "Add Column", "View", "Tools", "Help"])
    }

    @Test("Mỗi tab có đúng nhóm và nút theo thứ tự quan sát", arguments: QueryRibbonTab.allCases)
    func groupsAndItems(tab: QueryRibbonTab) throws {
        let want = try #require(Self.expected[tab])
        let got = PQRibbonCatalog.groups(for: tab)
        #expect(got.map(\.title.en) == want.map(\.group))
        for (group, expectation) in zip(got, want) {
            #expect(group.items.map(\.title.en) == expectation.items, "nhóm \(expectation.group) của tab \(tab.rawValue)")
        }
    }

    @Test("Mọi lệnh Power Query hiện có đều còn chỗ trên Ribbon")
    func everyCommandIsReachable() {
        let reachable = Set(PQRibbonCatalog.allItems.flatMap(\.commands))
        let missing = QueryRibbonCommand.allCases.filter { !reachable.contains($0) }
        #expect(missing.isEmpty, "Thiếu: \(missing.map(\.rawValue).joined(separator: ", "))")
    }

    @Test("Các hành động ngoài bước biến đổi đều còn chỗ trên Ribbon")
    func everyActionIsReachable() {
        let reachable = Set(PQRibbonCatalog.allItems.flatMap(\.actions))
        #expect(reachable == Set(PQAction.allCases))
        let toggles = Set(PQRibbonCatalog.allItems.compactMap(\.toggle))
        #expect(toggles == Set(PQViewToggle.allCases))
    }

    @Test("Nút chưa làm có lý do song ngữ; nút đã làm có việc để làm; mã không trùng")
    func reasonsAndIdentifiers() {
        let items = PQRibbonCatalog.allItems
        for item in items {
            if let reason = item.disabledReason {
                #expect(!reason.vi.isEmpty && !reason.en.isEmpty && reason.vi != reason.en, Comment(rawValue: item.id))
                #expect(item.commands.isEmpty && item.actions.isEmpty && item.toggle == nil, Comment(rawValue: item.id))
            } else {
                #expect(!(item.commands.isEmpty && item.actions.isEmpty && item.toggle == nil), Comment(rawValue: item.id))
            }
            #expect(!item.title.vi.isEmpty && !item.title.en.isEmpty && !item.symbol.isEmpty, Comment(rawValue: item.id))
        }
        let ids = items.map(\.id)
        #expect(Set(ids).count == ids.count, "mã trùng")
    }

    @Test("Tên nhóm và mục menu đều song ngữ")
    func bilingualGroupsAndMenus() {
        for tab in QueryRibbonTab.allCases {
            #expect(!tab.localizedTitle(language: .vi).isEmpty && !tab.localizedTitle(language: .en).isEmpty)
            for group in PQRibbonCatalog.groups(for: tab) {
                #expect(!group.title.vi.isEmpty && !group.title.en.isEmpty && group.title.vi != group.title.en, Comment(rawValue: group.id))
                for item in group.items {
                    guard case .menu(let entries) = item.kind else { continue }
                    for entry in entries { #expect(!entry.title.vi.isEmpty && !entry.title.en.isEmpty, Comment(rawValue: item.id)) }
                }
            }
        }
    }

    @Test("Chạy R/Python, chẩn đoán và Help bị vô hiệu kèm lý do")
    func unsupportedExamples() {
        let byID = Dictionary(uniqueKeysWithValues: PQRibbonCatalog.allItems.map { ($0.id, $0) })
        for id in ["transform.runRScript", "transform.runPythonScript", "tools.startDiagnostics", "help.documentation", "help.about"] {
            #expect(byID[id]?.disabledReason != nil, Comment(rawValue: id))
        }
        #expect(byID["home.closeApply"]?.disabledReason == nil)
    }
}
