import AppKit
import ColumnStore
import Foundation
import MEngine
import SwiftUI
import Testing
@testable import BIPro

@Suite("PhaseK — Đợt 3: Ảnh PNG kiểm chứng hộp thoại mới")
@MainActor
struct PhaseKDot3SnapshotsTests {
    private static let outputDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("build/k-out/dot3", isDirectory: true)

    private func renderPNG(
        _ view: some View,
        size: CGSize,
        colorScheme: ColorScheme
    ) throws -> (Data, NSBitmapImageRep) {
        let bg: Color = colorScheme == .dark
            ? Color(red: 0.12, green: 0.12, blue: 0.13)
            : Color(red: 0.96, green: 0.96, blue: 0.97)
        let content = ZStack {
            bg
            view
        }
        .frame(width: size.width, height: size.height)
        .environment(\.colorScheme, colorScheme)
        .environment(\.isSnapshotRender, true)

        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(size)
        renderer.scale = 2
        let cg = try #require(renderer.cgImage)
        let rep = NSBitmapImageRep(cgImage: cg)
        let data = try #require(rep.representation(using: .png, properties: [:]))
        #expect(data.prefix(4) == Data([0x89, 0x50, 0x4E, 0x47]))
        return (data, rep)
    }

    private func verifyAndSave(_ data: Data, _ rep: NSBitmapImageRep, filename: String, isDark: Bool) throws {
        let w = rep.pixelsWide
        let h = rep.pixelsHigh
        #expect(w >= 400 && h >= 250, "\(filename): kích thước bất thường \(w)x\(h)")

        var luminanceSum = 0.0
        var samples = 0
        let step = max(1, Int(sqrt(Double(w * h) / 2500.0)))
        for y in stride(from: 0, to: h, by: step) {
            for x in stride(from: 0, to: w, by: step) {
                if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) {
                    luminanceSum += 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent
                    samples += 1
                }
            }
        }
        let meanLum = samples > 0 ? luminanceSum / Double(samples) : 0.5
        if isDark {
            #expect(meanLum < 0.45, "\(filename) (Dark): nền quá sáng (\(meanLum))")
        } else {
            #expect(meanLum > 0.55, "\(filename) (Light): nền quá tối (\(meanLum))")
        }

        try FileManager.default.createDirectory(at: Self.outputDir, withIntermediateDirectories: true)
        try data.write(to: Self.outputDir.appendingPathComponent(filename))
    }

    @Test("Kết xuất PNG hộp thoại Query Properties, Conditional Column, Invoke Custom Function, Column From Examples (Light & Dark)")
    func renderDot3Dialogs() throws {
        let prevLang = AppPreferences.shared.language
        defer { AppPreferences.shared.language = prevLang }
        AppPreferences.shared.language = .vi

        // 1. Conditional Column Dialog (nhiều nhánh: so giá trị & so cột)
        let condModel = ConditionalColumnDialogModel(
            columnName: "Tier",
            availableColumns: ["Amount", "Target", "Region"],
            clauses: [
                .init(column: "Amount", op: .greaterThanOrEqual, compareMode: .column, compareColumn: "Target", outputMode: .value, outputText: "Above Target"),
                .init(column: "Amount", op: .greaterThan, compareMode: .value, compareText: "100", outputMode: .value, outputText: "Standard")
            ],
            otherwiseMode: .value,
            otherwiseText: "Low"
        )
        let condView = ConditionalColumnDialog(model: condModel, isEditing: false, onCommit: { _ in }, onCancel: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(condView, size: CGSize(width: 780, height: 390), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "conditional-column-\(tag).png", isDark: scheme == .dark)
        }

        // 2. Query Properties Dialog
        let sampleQuery = QueryModel(
            name: "Orders",
            steps: [QueryStep(name: "Source", expression: "#table({\"ID\"}, {{1}})")],
            enableLoad: true,
            loadedTableName: "Orders",
            queryDescription: "Bảng đơn hàng chính theo tháng",
            includeInRefresh: true
        )
        let propsView = QueryPropertiesDialog(query: sampleQuery, isFunctionQuery: false, onCommit: { _, _ in nil }, onCancel: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(propsView, size: CGSize(width: 480, height: 350), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "query-properties-\(tag).png", isDark: scheme == .dark)
        }

        // 3. Invoke Custom Function Dialog
        let fnModel = InvokeFunctionDialogModel(
            newColumnName: "DiscountedPrice",
            availableFunctions: [.init(name: "fnCalcPrice", parameters: ["amount", "rate"])],
            availableColumns: ["Amount", "TaxRate", "Region"],
            selectedFunction: "fnCalcPrice"
        )
        let fnView = InvokeFunctionDialog(model: fnModel, onCommit: { _ in }, onCancel: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(fnView, size: CGSize(width: 540, height: 360), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "invoke-function-\(tag).png", isDark: scheme == .dark)
        }

        // 4. Column From Examples Dialog
        let editorState = QueryEditorState()
        let peopleQuery = QueryModel(
            name: "People",
            steps: [QueryStep(name: "Source", expression: #"#table({"First", "Last"}, {{"An", "Nguyễn"}, {"Bình", "Trần"}, {"Châu", "Lê"}})"#, kind: StepKind.source)],
            enableLoad: true,
            lockedStepCount: 0
        )
        editorState.addQuery(peopleQuery, base: nil)
        editorState.selectQuery(peopleQuery.id)
        let cfeView = ColumnFromExamplesDialog(
            state: editorState,
            sourceColumns: ["First", "Last"],
            fromSelectionOnly: false,
            onCommit: { _ in },
            onCancel: {}
        )
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(cfeView, size: CGSize(width: 680, height: 480), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "column-from-examples-\(tag).png", isDark: scheme == .dark)
        }
    }
}
