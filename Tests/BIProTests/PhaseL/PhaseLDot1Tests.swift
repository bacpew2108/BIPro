import AppKit
import Connectors
import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase L — Đợt 1: Dọn 25 mục Cloud/Help & 17 Quick Wins")
struct PhaseLDot1Tests {
    // MARK: - L1-01: Removed 25 cloud/Windows/Help items

    private static let removedCloudCommandRawValues: Set<String> = [
        "oneLakeCatalog", "dataverse", "sensitivity", "publish", "prepDataForAI", "copilot",
        "paginatedReport", "powerApps", "powerAutomate",
        "changeDetection", "qnaSetup", "language", "linguisticSchema",
        "howToCreateTheme",
        "about", "guidedLearning", "trainingVideos", "documentation", "support",
        "powerBIBlog", "community", "powerBIForDevelopers", "submitAnIdea",
        "externalTools", "examples", "consultingServices",
    ]

    @Test("Không còn tab Help và không còn 25 mục cloud/Windows/web trên mọi WorkspaceMode")
    func removedItemsAbsentFromAllRibbonSpecs() {
        let allIDs = Set(RibbonCommandID.allCases.map(\.rawValue))
        for removed in Self.removedCloudCommandRawValues {
            #expect(!allIDs.contains(removed), "RibbonCommandID không được còn chứa mục đã gỡ \(removed)")
        }
        for mode in WorkspaceMode.allCases {
            let tabs = RibbonCatalog.tabs(mode: mode, visualSelected: true)
            #expect(!tabs.contains(.help), "Tab Help phải bị gỡ khỏi Ribbon ở mode \(mode)")
            for tab in tabs {
                guard let spec = RibbonCatalog.spec(for: tab, mode: mode) else { continue }
                let ids = spec.groups.flatMap(\.items).flatMap(\.leafItems).map(\.id.rawValue)
                for removed in Self.removedCloudCommandRawValues {
                    #expect(!ids.contains(removed), "Lệnh \(removed) phải bị gỡ khỏi tab \(tab) mode \(mode)")
                }
            }
        }
    }

    // MARK: - L1-02: Recent sources

    @Test("RecentSourceStore lưu bền vững, khử trùng, tối đa 15 mục và không lưu mật khẩu")
    @MainActor
    func recentSourceStorePersistenceAndSanitization() {
        let suite = "bipro.test.recentSources.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = RecentSourceStore(defaults: defaults, key: "recent")
        store.record(kind: .csv, location: "/tmp/sales.csv")
        store.record(kind: .excel, location: "/tmp/budget.xlsx")
        store.record(kind: .csv, location: "/tmp/sales.csv") // duplicate moves to top
        #expect(store.records.count == 2)
        #expect(store.records[0].location == "/tmp/sales.csv")
        #expect(store.records[1].location == "/tmp/budget.xlsx")

        // Sanitize password out of PostgreSQL URI & key=value
        store.record(kind: .postgres, location: "postgresql://alice:s3cr3t@db.local:5432/bi")
        #expect(!store.records[0].location.contains("s3cr3t"))

        // Max 15 items
        for i in 0..<20 {
            store.record(kind: .csv, location: "/tmp/file-\(i).csv")
        }
        #expect(store.records.count == RecentSourceStore.maxItems)

        // Reload from UserDefaults
        let reloaded = RecentSourceStore(defaults: defaults, key: "recent")
        #expect(reloaded.records.count == RecentSourceStore.maxItems)
        #expect(reloaded.records[0].location == "/tmp/file-19.csv")

        reloaded.clearAll()
        #expect(reloaded.records.isEmpty)
    }

    // MARK: - L1-03: Gridlines & Lock objects

    @Test("AppPreferences.showGridlines lưu bền vững trong UserDefaults")
    @MainActor
    func gridlinesPreferencePersistence() {
        let suite = "bipro.test.gridlines.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        let prefs = AppPreferences(defaults: defaults)
        #expect(prefs.showGridlines == false)
        prefs.showGridlines = true
        #expect(defaults.bool(forKey: AppPreferences.Keys.showGridlines) == true)

        let reloaded = AppPreferences(defaults: defaults)
        #expect(reloaded.showGridlines == true)
    }

    @Test("LayoutEditor.isObjectsLocked chặn di chuyển, đổi cỡ và xoá visual")
    @MainActor
    func lockObjectsBlocksMutations() {
        let visual = ReportVisual(id: "v1", type: "card", x: 40, y: 50, z: 0, width: 200, height: 120)
        let page = ReportPage(id: "p1", displayName: "Page 1", width: 1280, height: 720, visuals: [visual])
        let report = ReportDefinition(pages: [page])
        let editor = LayoutEditor(report: report)
        editor.showPage("p1")
        editor.select("v1")

        editor.isObjectsLocked = true
        editor.move(["v1"], dx: 50, dy: 50, snap: false)
        editor.delete(["v1"])
        let afterLocked = editor.page("p1")?.visuals.first
        #expect(afterLocked?.x == 40)
        #expect(afterLocked?.y == 50)
        #expect(editor.lockedReason == LayoutEditor.objectsLockedMessage)

        editor.isObjectsLocked = false
        editor.move(["v1"], dx: 50, dy: 20, snap: false)
        let afterUnlocked = editor.page("p1")?.visuals.first
        #expect(afterUnlocked?.x == 90)
        #expect(afterUnlocked?.y == 70)
    }

    // MARK: - L1-04: Switch to next level vs Expand next level

    @Test("VisualQuerySpecReader.applyDrill phân biệt Switch to next level (1 cấp) và Expand next level (nhiều cấp)")
    func switchToNextLevelVsExpand() {
        let year = GroupField(
            field: FieldInfo(queryRef: "Date.Year", displayName: "Year", role: "Category", formatString: nil, isMeasure: false),
            column: QueryColumn(table: "Date", column: "Year")
        )
        let quarter = GroupField(
            field: FieldInfo(queryRef: "Date.Quarter", displayName: "Quarter", role: "Category", formatString: nil, isMeasure: false),
            column: QueryColumn(table: "Date", column: "Quarter")
        )
        var expanded = VisualQuerySpec(visualID: "v1", visualType: "clusteredColumnChart", primary: [year])
        expanded.drillLevels = [year, quarter]
        VisualQuerySpecReader.applyDrill(&expanded, depth: 1, independentLevel: false)
        #expect(expanded.primary.count == 2)

        var switched = VisualQuerySpec(visualID: "v1", visualType: "clusteredColumnChart", primary: [year])
        switched.drillLevels = [year, quarter]
        VisualQuerySpecReader.applyDrill(&switched, depth: 1, independentLevel: true)
        #expect(switched.primary.count == 1)
        #expect(switched.primary[0].column.column == "Quarter")
    }

    // MARK: - L1-05: Decimal places & ColumnPatch.dataType

    @Test("ColumnFormatShortcut đặt số chữ số thập phân 0...9 và Tự động giữ nguyên đơn vị tiền tệ / %")
    func decimalPlacesShortcut() {
        #expect(ColumnFormatShortcut.setDecimalPlaces(0, current: "\\$#,0.00") == "\\$#,0")
        #expect(ColumnFormatShortcut.setDecimalPlaces(3, current: "\\$#,0.00") == "\\$#,0.000")
        #expect(ColumnFormatShortcut.setDecimalPlaces(1, current: "0.00%") == "0.0%")
        #expect(ColumnFormatShortcut.setDecimalPlaces(nil, current: "#,0.00") == nil)
        #expect(ColumnFormatShortcut.currentDecimalPlaces(from: "#,0.000") == 3)
        #expect(ColumnFormatShortcut.currentDecimalPlaces(from: "#,0") == 0)
        #expect(ColumnFormatShortcut.currentDecimalPlaces(from: nil) == nil)
    }

    // MARK: - L1-06: TMDLFormatter & CodeFindReplaceState

    @Test("TMDLFormatter chuẩn hoá thụt tab, xoá khoảng trắng cuối dòng, giữ nguyên khối code fence")
    func tmdlFormatterWorks() {
        let raw = "table Sales   \r\n    column Amount  \r\n\r\n\r\n    measure Total =   \r\n        ```\r\n          SUM(Sales[Amount])   \r\n        ```\r\n"
        let formatted = TMDLFormatter.format(raw)
        #expect(!formatted.contains("\r"))
        #expect(formatted.contains("\tcolumn Amount\n"))
        #expect(!formatted.contains("\n\n\n"))
        #expect(formatted.contains("          SUM(Sales[Amount])\n"))
        #expect(formatted.hasSuffix("\n"))
    }

    @Test("CodeFindReplaceState tìm khớp, phân biệt hoa thường, thay thế đơn và thay thế tất cả")
    @MainActor
    func codeFindReplaceWorks() {
        let sample = "EVALUATE SUMMARIZECOLUMNS(Sales[Region], \"Total\", [Total])"
        let ci = CodeFindReplaceState.matches(of: "total", in: sample, matchCase: false)
        #expect(ci.count == 2)
        let cs = CodeFindReplaceState.matches(of: "total", in: sample, matchCase: true)
        #expect(cs.isEmpty)

        let one = CodeFindReplaceState.replaceCurrent(in: sample, query: "Total", replacement: "Amount", matchCase: true, index: 0)
        #expect(one?.text == "EVALUATE SUMMARIZECOLUMNS(Sales[Region], \"Amount\", [Total])")

        let all = CodeFindReplaceState.replaceAll(in: sample, query: "Total", replacement: "Amount", matchCase: true)
        #expect(all.count == 2)
        #expect(all.text == "EVALUATE SUMMARIZECOLUMNS(Sales[Region], \"Amount\", [Amount])")
    }
}
