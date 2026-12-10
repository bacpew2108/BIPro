import ColumnStore
import DAXEngine
import Foundation
import MEngine
import PBIXKit
import Testing
@testable import BIPro

/// Phase L Đợt 4 (T033): Data Groups/Binning, Numeric Range & Fields Parameters,
/// Calculation Groups (round-trip PBIX & TMDL), và Refresh tách Schema / Data.
@Suite("Phase L Đợt 4 — Modeling Nâng Cao & Refresh Tách Rời")
struct PhaseLDot4ModelingTests {

    @MainActor
    private static func makeSalesDocument() async throws -> (state: DocumentState, blankData: Data) {
        let blank = try NewDocument.blank()
        let workspace = try Workspace(data: blank)
        let state = DocumentState(workspace: workspace, fileName: "Dot4.pbix")
        var enter = EnterDataTable(name: "Sales")
        _ = try enter.paste("Region\tAmount\tQty\nNorth\t100\t2\nSouth\t250\t5\nEast\t300\t6\nWest\t450\t9")
        #expect(await state.loadEnterData(enter) == nil)
        #expect(state.modelEditor.apply(.addMeasure(NewMeasure(table: "Sales", name: "Total Amount", expression: "SUM(Sales[Amount])"))) == nil)
        #expect(state.modelEditor.apply(.addMeasure(NewMeasure(table: "Sales", name: "Total Qty", expression: "SUM(Sales[Qty])"))) == nil)
        return (state, blank)
    }

    // MARK: L4-01 — Data Groups & Binning

    @Test @MainActor func dataGroupsListAndBinCreateCalculatedColumnsAndUndo() async throws {
        let (state, _) = try await Self.makeSalesDocument()

        // 1. List mode với nhóm "Other"
        let listSpec = DataGroupSpec(
            name: "Region Group",
            sourceTable: "Sales",
            sourceColumn: "Region",
            mode: .list(
                groups: [DataGroupBucket(name: "Core", values: ["North", "South"])],
                includeOther: true,
                otherLabel: "Other"
            )
        )
        #expect(await state.createDataGroup(listSpec) == nil)
        let engine1 = try state.workspace.daxEngine()
        let listRes = try await engine1.execute("EVALUATE SUMMARIZECOLUMNS(Sales[Region Group], \"Amt\", [Total Amount])")
        let listPairs = Dictionary(uniqueKeysWithValues: (listRes.tables.first?.rows ?? []).compactMap { row -> (String, Double)? in
            guard row.count >= 2, case .string(let k) = row[0] else { return nil }
            if case .double(let d) = row[1] { return (k, d) }
            if case .integer(let i) = row[1] { return (k, Double(i)) }
            return nil
        })
        #expect(listPairs["Core"] == 350.0)
        #expect(listPairs["Other"] == 750.0)

        // 2. Bin mode theo binSize = 200 (100->0, 250->200, 300->200, 450->400)
        let binSpec = DataGroupSpec(
            name: "Amount (bins)",
            sourceTable: "Sales",
            sourceColumn: "Amount",
            mode: .binBySize(size: 200, min: nil, max: nil)
        )
        #expect(await state.createDataGroup(binSpec) == nil)
        let engine2 = try state.workspace.daxEngine()
        let binValues = try engine2.calculatedColumn(table: "Sales", expression: "Sales[Amount (bins)]")
        #expect(binValues.count == 4)
        #expect(binValues[0] == .integer(0) || binValues[0] == .double(0))
        #expect(binValues[1] == .integer(200) || binValues[1] == .double(200))
        #expect(binValues[3] == .integer(400) || binValues[3] == .double(400))

        // Undo gỡ cột Amount (bins)
        state.layout.undo()
        #expect(state.workspace.metadata?.columns.contains(where: { $0.name == "Amount (bins)" }) == false)
    }

    // MARK: L4-02 — Numeric Range & Fields Parameters

    @Test @MainActor func numericRangeParameterCreatesSeriesTableMeasureAndUndo() async throws {
        let (state, _) = try await Self.makeSalesDocument()
        let spec = ModelParameterSpec.numericRange(
            name: "Discount",
            dataType: .int64,
            min: 0,
            max: 20,
            increment: 5,
            defaultValue: 10,
            addSlicer: false
        )
        #expect(await state.createModelParameter(spec) == nil)
        #expect(state.workspace.userTables.contains(where: { $0.name == "Discount" }))
        #expect(state.workspace.metadata?.measures.contains(where: { $0.tableName == "Discount" && $0.name == "Discount Value" }) == true)

        let engine = try state.workspace.daxEngine()
        let defVal = try await engine.evaluate(measure: "Discount Value", table: "Discount", filters: [])
        #expect(defVal == .integer(10) || defVal == .double(10))

        let rows = try await engine.execute("EVALUATE Discount")
        #expect(rows.tables.first?.rows.count == 5) // 0, 5, 10, 15, 20

        state.layout.undo()
        #expect(state.workspace.userTables.contains(where: { $0.name == "Discount" }) == false)
    }

    @Test @MainActor func fieldsParameterCreatesMetadataAndDynamicallyResolvesVisualSpec() async throws {
        let (state, _) = try await Self.makeSalesDocument()
        let spec = ModelParameterSpec.fields(
            name: "Metric Choice",
            items: [
                FieldParameterItem(displayName: "Revenue", table: "Sales", field: "Total Amount", isMeasure: true, ordinal: 0),
                FieldParameterItem(displayName: "Units", table: "Sales", field: "Total Qty", isMeasure: true, ordinal: 1),
            ],
            addSlicer: false
        )
        #expect(await state.createModelParameter(spec) == nil)

        let meta = try #require(state.workspace.metadata)
        let defs = FieldsParameterDefinition.loadAll(from: meta)
        #expect(defs.count == 1)
        #expect(defs[0].tableName == "Metric Choice")
        #expect(defs[0].items.map(\.nameOfValue) == ["'Sales'[Total Amount]", "'Sales'[Total Qty]"])

        // Tạo VisualQuerySpec dùng cột Fields Parameter ở measures, kèm bộ lọc chọn "Units"
        let engine = try state.workspace.daxEngine()
        let paramMeasure = QueryMeasure(
            field: FieldInfo(queryRef: "Metric Choice.Metric Choice", displayName: "Metric Choice", role: "Y", formatString: nil, isMeasure: false),
            table: "Metric Choice",
            measure: "Metric Choice",
            resultName: "Metric Choice",
            ignore: false,
            purpose: .value,
            aggregation: nil
        )
        var visualSpec = VisualQuerySpec(visualID: "v1", visualType: "card")
        visualSpec.shape = .card
        visualSpec.measures = [paramMeasure]
        visualSpec.filters = [QueryFilter(tableExpression: "FILTER(KEEPFILTERS(VALUES('Metric Choice'[Metric Choice])), 'Metric Choice'[Metric Choice] IN {\"Units\"})")]

        let resolved = await FieldsParameterResolver.resolve(spec: visualSpec, metadata: meta, engine: engine)
        #expect(resolved.measures.count == 1)
        #expect(resolved.measures[0].table == "Sales")
        #expect(resolved.measures[0].measure == "Total Qty")
        #expect(resolved.measures[0].field.isMeasure == true)
    }

    // MARK: L4-03 — Calculation Group PBIX Round-Trip & TMDL

    /// specs/025 T014 (FR-004, FR-010, FR-011): nhóm tính toán thật như Desktop 2.160.
    @Test @MainActor func calculationGroupRoundTripsThroughPBIXAndTMDL() async throws {
        let (state, blank) = try await Self.makeSalesDocument()
        // Tên mặc định như Desktop (QUAN-SAT §7).
        let first = state.defaultCalculationGroup()
        #expect(first.tableName == "Calculation group" && first.columnName == "Calculation group column" && first.precedence == 0)
        #expect(first.items.map(\.name) == ["Calculation item"] && first.items.map(\.expression) == ["SELECTEDMEASURE()"])
        #expect(DocumentState.nextCalculationItemName(in: ["Calculation item"]) == "Calculation item 2")

        // Mô hình chưa bật implicit-measures: cần đồng ý (Cancel thì không tạo gì).
        #expect(state.calculationGroupNeedsImplicitMeasuresConsent)
        let group = ModelMetadata.CalculationGroupDefinition(
            tableName: "Time Intel",
            columnName: "Calculation",
            precedence: 10,
            items: [
                .init(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0),
                .init(name: "Double", expression: "SELECTEDMEASURE() * 2", ordinal: 1, formatStringExpression: "\"#,##0\""),
            ]
        )
        #expect(state.upsertCalculationGroup(previousName: nil, group: group) != nil)
        #expect(state.workspace.metadata?.calculationGroupDefinitions.isEmpty == true)
        #expect(state.upsertCalculationGroup(previousName: nil, group: group, discouragingImplicitMeasures: true) == nil)
        #expect(state.workspace.metadata?.discourageImplicitMeasures == true)
        #expect(!state.calculationGroupNeedsImplicitMeasuresConsent)

        // Chỉ phát thao tác nhóm (không addTable/updateColumn riêng).
        let sent = try state.layout.makeChanges(archive: state.workspace.pbix.archive).modelEdits.items
        #expect(sent.contains(.setDiscourageImplicitMeasures(true)))
        #expect(!sent.contains { if case .addTable(let t) = $0 { t.name == "Time Intel" } else { false } })
        #expect(!sent.contains { if case .updateColumn(let t, _, _) = $0 { t == "Time Intel" } else { false } })

        // Nhóm thứ hai: tên và precedence mặc định theo nhóm đã có.
        let second = state.defaultCalculationGroup()
        #expect(second.tableName == "Calculation group" && second.precedence == 11)

        // 1. Đánh giá trực tiếp qua DAXEngine của workspace
        let engine = try state.workspace.daxEngine()
        let res = try await engine.execute("EVALUATE ROW(\"V\", CALCULATE([Total Amount], 'Time Intel'[Calculation] = \"Double\"))")
        #expect(res.tables.first?.rows.first?.first == .double(2200.0) || res.tables.first?.rows.first?.first == .integer(2200))

        // 2. TMDLWriter ghi khối calculationGroup như Desktop
        let meta = try #require(state.workspace.metadata)
        let tmdlDocs = TMDLWriter.documents(for: meta)
        let cgDoc = try #require(tmdlDocs.first(where: { $0.path == "tables/Time Intel.tmdl" }))
        #expect(cgDoc.text.contains("\tcalculationGroup\n\t\tprecedence: 10\n"))
        #expect(cgDoc.text.contains("calculationItem Double = SELECTEDMEASURE() * 2"))
        #expect(cgDoc.text.contains("formatStringDefinition = \"#,##0\""))
        #expect(cgDoc.text.contains("partition 'Time Intel' = calculationGroup"))
        #expect(!cgDoc.text.contains("ordinal:"))
        #expect(meta.modelAnnotations[ModelMetadata.CalculationGroupDefinition.annotationKey] == nil)

        // 3. Round-trip lưu .pbix và mở lại bảo toàn đầy đủ CalculationGroupDefinition
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-dot4-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let srcURL = tempDir.appendingPathComponent("src.pbix")
        let outURL = tempDir.appendingPathComponent("calcgroup.pbix")
        try blank.write(to: srcURL)
        var changes = try state.layout.makeChanges(archive: state.workspace.pbix.archive)
        changes.modelEdits = try TableLoader.writable(changes.modelEdits)
        _ = try PBIXWriter.save(source: srcURL, to: outURL, changes: changes)

        let reopened = try Workspace(data: Data(contentsOf: outURL))
        let reopenedMeta = try #require(reopened.metadata)
        #expect(reopenedMeta.calculationGroupDefinitions == meta.calculationGroupDefinitions)
        #expect(reopenedMeta.discourageImplicitMeasures)
        #expect(reopenedMeta.legacyCalculationGroupTables.isEmpty)

        // 4. Xoá Calculation Group: giữ discourageImplicitMeasures như Desktop.
        #expect(state.deleteCalculationGroup(tableName: "Time Intel") == nil)
        #expect(state.workspace.metadata?.calculationGroupDefinitions.isEmpty == true)
        #expect(state.workspace.metadata?.discourageImplicitMeasures == true)
        #expect(state.workspace.metadata?.tables.contains { $0.name == "Time Intel" } == false)

        // 5. ⌘Z: hoàn tác xoá rồi hoàn tác tạo, mỗi lần một bước.
        state.layout.undo()
        #expect(state.workspace.metadata?.calculationGroupDefinitions.map(\.tableName) == ["Time Intel"])
        state.layout.undo()
        #expect(state.workspace.metadata?.calculationGroupDefinitions.isEmpty == true)
        #expect(state.workspace.metadata?.discourageImplicitMeasures == false)
    }

    /// specs/025 FR-010: precedence trùng nhóm khác thì Desktop lặng lẽ giữ giá trị cũ; nhóm mới nhận lớn nhất + 1.
    @Test @MainActor func calculationGroupPrecedenceClashKeepsOldValue() async throws {
        let (state, _) = try await Self.makeSalesDocument()
        let a = ModelMetadata.CalculationGroupDefinition(tableName: "Scenario", columnName: "Scenario", precedence: 10,
                                                         items: [.init(name: "Current", expression: "SELECTEDMEASURE()", ordinal: 0)])
        let b = ModelMetadata.CalculationGroupDefinition(tableName: "Scale", columnName: "Scale", precedence: 11,
                                                         items: [.init(name: "Thousands", expression: "SELECTEDMEASURE() / 1000", ordinal: 0)])
        #expect(state.upsertCalculationGroup(previousName: nil, group: a, discouragingImplicitMeasures: true) == nil)
        #expect(state.upsertCalculationGroup(previousName: nil, group: b) == nil)
        let clash = ModelMetadata.CalculationGroupDefinition(tableName: b.tableName, columnName: b.columnName, precedence: 10, items: b.items)
        #expect(state.upsertCalculationGroup(previousName: "Scale", group: clash) == nil)
        #expect(state.workspace.metadata?.calculationGroupDefinitions.map(\.precedence) == [10, 11])
        let base = state.defaultCalculationGroup()
        let fresh = ModelMetadata.CalculationGroupDefinition(tableName: base.tableName, columnName: base.columnName, precedence: 10, items: base.items)
        #expect(state.upsertCalculationGroup(previousName: nil, group: fresh) == nil)
        #expect(state.workspace.metadata?.calculationGroupDefinitions.map(\.precedence) == [10, 11, 12])
    }

    // MARK: L4-04 — Refresh Scope (Schema / Data)

    @Test func refreshScopeSchemaOnlyAndDataOnlyBehaveDistinctly() throws {
        let current = try TableData(columns: [
            TableColumn(name: "ID", data: ColumnBuilder.integers([1, 2])),
            TableColumn(name: "Name", data: ColumnBuilder.strings(["A", "B"])),
        ])
        // Nguồn mới đổi dữ liệu hàng VÀ thêm cột Extra
        let freshWithNewCol = try TableData(columns: [
            TableColumn(name: "ID", data: ColumnBuilder.integers([10, 20, 30])),
            TableColumn(name: "Name", data: ColumnBuilder.strings(["X", "Y", "Z"])),
            TableColumn(name: "Extra", data: ColumnBuilder.doubles([1.5, 2.5, 3.5])),
        ])
        // Nguồn mới chỉ đổi dữ liệu hàng, giữ nguyên lược đồ
        let freshSameSchema = try TableData(columns: [
            TableColumn(name: "ID", data: ColumnBuilder.integers([10, 20])),
            TableColumn(name: "Name", data: ColumnBuilder.strings(["X", "Y"])),
        ])

        // 1. schemaOnly khi lược đồ KHÔNG đổi -> changed == false, giữ nguyên dữ liệu cũ
        let schemaUnchanged = RefreshCoordinator.applyScope(.schemaOnly, fresh: freshSameSchema, current: current)
        #expect(schemaUnchanged.changed == false)
        #expect(schemaUnchanged.table.rowCount == 2)
        #expect(schemaUnchanged.table.columns[0].data.value(at: 0) == .integer(1))

        // 2. schemaOnly khi lược đồ CÓ cột mới -> thêm cột Extra, giữ nguyên 2 dòng dữ liệu hiện có của ID & Name
        let schemaUpdated = RefreshCoordinator.applyScope(.schemaOnly, fresh: freshWithNewCol, current: current)
        #expect(schemaUpdated.changed == true)
        #expect(schemaUpdated.table.columns.map(\.name) == ["ID", "Name", "Extra"])
        #expect(schemaUpdated.table.rowCount == 2)
        #expect(schemaUpdated.table.columns[0].data.value(at: 0) == .integer(1))
        #expect(schemaUpdated.table.columns[2].data.value(at: 0) == .blank)

        // 3. dataOnly khi nguồn có thêm cột Extra -> giữ nguyên 2 cột cũ (ID, Name), nạp 3 dòng mới
        let dataUpdated = RefreshCoordinator.applyScope(.dataOnly, fresh: freshWithNewCol, current: current)
        #expect(dataUpdated.changed == true)
        #expect(dataUpdated.table.columns.map(\.name) == ["ID", "Name"])
        #expect(dataUpdated.table.rowCount == 3)
        #expect(dataUpdated.table.columns[0].data.value(at: 0) == .integer(10))
        #expect(dataUpdated.table.columns[1].data.value(at: 2) == .string("Z"))
    }

    // MARK: Ribbon Wiring Đợt 4

    @Test func wave4RibbonCommandsAndRefreshMenuAreActive() {
        for id: RibbonCommandID in [.dataGroups, .groups, .newParameter, .calculationGroup] {
            #expect(RibbonActions.actionKind(for: id) == .active)
        }
        #expect(RibbonMenus.refreshEntries.count == 3)
        #expect(RibbonMenus.refreshEntries.allSatisfy { $0.enabled })
    }
}
