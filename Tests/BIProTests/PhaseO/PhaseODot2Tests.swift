import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

@Suite("PhaseO — Nhóm 2: Options 13/22, AutoRecovery, TMDL Diff, NativeQuery & Calc Table Rename", .serialized)
@MainActor
struct PhaseODot2Tests {
    @Test("OptionsDialog mở khoá 13/22 mục cục bộ và AppPreferences lưu/đồng bộ bền vững")
    func optionsDialogAndPreferences() {
        let all = OptionsSection.global + OptionsSection.currentFile
        #expect(all.count == 22)
        let enabledCount = all.filter(\.available).count
        #expect(enabledCount >= 13)

        let suiteName = "bipro.test.phaseo2.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = AppPreferences(defaults: defaults)
        prefs.pythonInterpreterPath = "/opt/homebrew/bin/python3"
        prefs.rInterpreterPath = "/usr/local/bin/Rscript"
        prefs.pqEditorFontSize = 15
        prefs.pqPreviewRowLimit = 500
        prefs.autoRecoveryEnabled = true
        prefs.autoRecoveryIntervalMinutes = 1
        prefs.scriptTrustPolicy = .alwaysBlock
        prefs.fileLocaleIdentifier = "en-US"

        let reloaded = AppPreferences(defaults: defaults)
        #expect(reloaded.pythonInterpreterPath == "/opt/homebrew/bin/python3")
        #expect(reloaded.rInterpreterPath == "/usr/local/bin/Rscript")
        #expect(reloaded.pqEditorFontSize == 15)
        #expect(reloaded.pqPreviewRowLimit == 500)
        #expect(reloaded.autoRecoveryIntervalMinutes == 1)
        #expect(reloaded.scriptTrustPolicy == .alwaysBlock)
        #expect(reloaded.fileLocaleIdentifier == "en-US")
        #expect(MScriptRuntimeConfig.shared.currentPolicy() == .alwaysBlock)

        // Khôi phục lại mặc định để không ảnh hưởng test khác
        MScriptRuntimeConfig.shared.resetTrustForTesting()
    }

    @Test("AutoRecoveryManager lưu bản nháp atomic, liệt kê và dọn sạch khi đã lưu")
    func autoRecoveryLifecycle() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-recovery-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let mgr = AutoRecoveryManager(directoryURL: tempDir)
        let docID = UUID()
        let payload = Data("FAKE-PBIX-SNAPSHOT".utf8)

        let saved = try #require(mgr.saveSnapshot(documentID: docID, displayName: "Sales.pbix", originalURL: nil, data: payload))
        #expect(saved.displayName == "Sales.pbix")

        let pending = mgr.pendingRecoveries()
        #expect(pending.count == 1)
        #expect(pending[0].documentID == docID)
        let readBack = try Data(contentsOf: mgr.snapshotURL(for: pending[0]))
        #expect(readBack == payload)

        mgr.clearSnapshot(documentID: docID)
        #expect(mgr.pendingRecoveries().isEmpty)
    }

    @Test("TMDLDiffEngine tính chính xác dòng thêm/xoá/ngữ cảnh")
    func tmdlDiffAccuracy() {
        let old = """
        table Sales
        \tmeasure Total = SUM(Sales[Amount])
        \t\tformatString: $#,0
        """
        let new = """
        table Sales
        \tmeasure Total = SUM(Sales[NetAmount])
        \t\tformatString: $#,0
        \tmeasure Margin = 0.25
        """
        let diff = TMDLDiffEngine.diff(old: old, new: new, contextLines: 2)
        #expect(diff.contains { $0.kind == .removed && $0.text.contains("Sales[Amount]") })
        #expect(diff.contains { $0.kind == .added && $0.text.contains("Sales[NetAmount]") })
        #expect(diff.contains { $0.kind == .added && $0.text.contains("Margin") })
        #expect(TMDLDiffEngine.diff(old: old, new: old).isEmpty)
    }

    @Test("NativeQueryParameterizer gắn tham số vị trí & tên an toàn, không đụng literal hay comment hay cast ::")
    func nativeQueryParameterizerSafety() throws {
        // PostgreSQL positional + ::int cast + literal chứa $1 + comment chứa $2
        let pgSQL = "SELECT * FROM orders WHERE id = $1 AND tag = '$1' -- ignore $2\nAND status = $2::text"
        let boundPG = try SourceFunctions.NativeQueryParameterizer.bind(
            sql: pgSQL,
            parameters: .list([.number(42), .text("O'Brien")]),
            dialect: .postgres
        )
        #expect(boundPG == "SELECT * FROM orders WHERE id = 42 AND tag = '$1' -- ignore $2\nAND status = 'O''Brien'::text")

        // Named parameters (@region, :minAmt) + SQL Server N'...'
        let tsql = "SELECT * FROM sales WHERE region = @region AND amount >= :minAmt /* @region */"
        let boundTSQL = try SourceFunctions.NativeQueryParameterizer.bind(
            sql: tsql,
            parameters: .record([MField(name: "region", value: .text("Việt Nam")), MField(name: "minAmt", value: .number(100))]),
            dialect: .sqlServer
        )
        #expect(boundTSQL == "SELECT * FROM sales WHERE region = N'Việt Nam' AND amount >= 100 /* @region */")

        // SQLite / MySQL `?`
        let sqliteSQL = "SELECT * FROM t WHERE a = ? AND b = ?"
        let boundSQLite = try SourceFunctions.NativeQueryParameterizer.bind(
            sql: sqliteSQL,
            parameters: .list([.logical(true), .null]),
            dialect: .sqlite
        )
        #expect(boundSQLite == "SELECT * FROM t WHERE a = 1 AND b = NULL")
    }

    @Test("CalculatedEditor đổi tên bảng tính toán trực tiếp trên thanh công thức")
    func renameCalculatedTableFromFormulaBar() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("phaseo-calcrename-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let url = try UntitledDocuments.create(root: dir)
        let state = DocumentState(workspace: try Workspace(data: Data(contentsOf: url)), fileName: url.lastPathComponent, fileURL: url)
        #expect(state.loadSampleFinancialsDataset() == nil)

        // Tạo bảng tính toán CalcA rồi đổi tên sang CalcB trên formula bar
        let errCreate = await state.addCalculatedTable(formula: "CalcA = SUMMARIZE('Financials', 'Financials'[Country])")
        #expect(errCreate == nil)
        #expect(state.workspace.userTables.contains(where: { $0.name == "CalcA" }))

        let errRename = await state.updateCalculatedTable(name: "CalcA", formula: "CalcB = SUMMARIZE('Financials', 'Financials'[Country])")
        #expect(errRename == nil)
        #expect(!state.workspace.userTables.contains(where: { $0.name == "CalcA" }))
        #expect(state.workspace.userTables.contains(where: { $0.name == "CalcB" }))
    }
}
