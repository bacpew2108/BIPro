import AppKit
import ColumnStore
import Foundation
import MEngine
import SwiftUI
import Testing
@testable import BIPro

@Suite("PhaseK — Đợt 1: Ảnh PNG kiểm chứng giao diện mới")
@MainActor
struct PhaseKDot1SnapshotsTests {
    private static let outputDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("build/k-out/dot1", isDirectory: true)

    private func renderPNG(
        _ view: some View,
        size: CGSize,
        colorScheme: ColorScheme
    ) throws -> (Data, NSBitmapImageRep) {
        let bg: Color = colorScheme == .dark ? Color(red: 0.12, green: 0.12, blue: 0.13) : Color(red: 0.96, green: 0.96, blue: 0.97)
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

    private func verifySnapshot(_ rep: NSBitmapImageRep, name: String, isDark: Bool, minColors: Int = 10) {
        let w = rep.pixelsWide
        let h = rep.pixelsHigh
        #expect(w >= 400 && h >= 300, "\(name): kích thước bất thường \(w)x\(h)")

        var colors = Set<UInt32>()
        var luminanceSum = 0.0
        var samples = 0
        let step = max(1, Int(sqrt(Double(w * h) / 2500.0)))
        for y in stride(from: 0, to: h, by: step) {
            for x in stride(from: 0, to: w, by: step) {
                if let c = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) {
                    let r = c.redComponent, g = c.greenComponent, b = c.blueComponent
                    luminanceSum += 0.2126 * r + 0.7152 * g + 0.0722 * b
                    samples += 1
                    let key = (UInt32((r * 255).rounded()) << 16)
                        | (UInt32((g * 255).rounded()) << 8)
                        | UInt32((b * 255).rounded())
                    colors.insert(key)
                }
            }
        }
        let avgLum = samples > 0 ? luminanceSum / Double(samples) : 0.5
        #expect(colors.count >= minColors, "\(name): quá ít sắc độ (\(colors.count))")
        if isDark {
            #expect(avgLum < 0.35, "\(name): nền Dark Mode quá sáng (avgLum=\(String(format: "%.3f", avgLum)))")
        } else {
            #expect(avgLum > 0.55, "\(name): nền Light Mode quá tối (avgLum=\(String(format: "%.3f", avgLum)))")
        }
    }

    @Test("Kết xuất ảnh PNG cho Filter Rows (Basic/Advanced), Column Filter, Go to Column và Advanced Editor ở Light/Dark & VI/EN")
    func renderPhaseKDot1Dialogs() throws {
        try FileManager.default.createDirectory(at: Self.outputDir, withIntermediateDirectories: true)

        let prevLang = AppPreferences.shared.language
        let prevApp = AppPreferences.shared.appearance
        defer {
            AppPreferences.shared.language = prevLang
            AppPreferences.shared.appearance = prevApp
        }

        let columnsMeta = [
            FilterRowsColumnMeta(name: "ID", daxType: .integer, sourceType: nil, suggestions: ["1", "2", "3"]),
            FilterRowsColumnMeta(name: "Label", daxType: .string, sourceType: nil, suggestions: ["Alpha", "alphabet", "beta"]),
            FilterRowsColumnMeta(name: "Qty", daxType: .double, sourceType: nil, suggestions: ["0", "1.5", "3"]),
            FilterRowsColumnMeta(name: "Day", daxType: .dateTime, sourceType: .date, suggestions: ["2025-01-01", "2025-01-02"]),
        ]

        // 1. Filter Rows Basic (Light, VI)
        do {
            AppPreferences.shared.language = .vi
            AppPreferences.shared.appearance = .light
            var model = FilterRowsDialogModel(
                primaryColumn: "Qty",
                columns: columnsMeta,
                initialOperator: .greaterThanOrEqual,
                secondOperator: .lessThanOrEqual,
                initialMode: .basic
            )
            model.rows[0].valueText = "0"
            model.rows[1].valueText = "3"
            let view = FilterRowsDialog(model: model, scrollable: false, onCommit: { _ in }, onCancel: {})
            let (data, rep) = try renderPNG(view, size: CGSize(width: 560, height: 340), colorScheme: .light)
            verifySnapshot(rep, name: "filter-rows-basic-light-vi.png", isDark: false)
            try data.write(to: Self.outputDir.appendingPathComponent("filter-rows-basic-light-vi.png"))
        }

        // 2. Filter Rows Advanced (Light, EN) — mẫu quan sát W0: Qty >= 0 And Qty <= 3 Or Label = "beta"
        do {
            AppPreferences.shared.language = .en
            AppPreferences.shared.appearance = .light
            var model = FilterRowsDialogModel(
                primaryColumn: "Qty",
                columns: columnsMeta,
                initialOperator: .greaterThanOrEqual,
                secondOperator: .lessThanOrEqual,
                initialMode: .advanced
            )
            model.rows[0].valueText = "0"
            model.rows[1].valueText = "3"
            model.addClause()
            model.rows[2].join = .or
            model.setColumn("Label", at: 2)
            model.rows[2].op = .equals
            model.rows[2].valueText = "beta"
            let view = FilterRowsDialog(model: model, scrollable: false, onCommit: { _ in }, onCancel: {})
            let (data, rep) = try renderPNG(view, size: CGSize(width: 736, height: 340), colorScheme: .light)
            verifySnapshot(rep, name: "filter-rows-advanced-light-en.png", isDark: false)
            try data.write(to: Self.outputDir.appendingPathComponent("filter-rows-advanced-light-en.png"))
        }

        // 3. Filter Rows Advanced (Dark, EN)
        do {
            AppPreferences.shared.language = .en
            AppPreferences.shared.appearance = .dark
            var model = FilterRowsDialogModel(
                primaryColumn: "Qty",
                columns: columnsMeta,
                initialOperator: .greaterThanOrEqual,
                secondOperator: .lessThanOrEqual,
                initialMode: .advanced
            )
            model.rows[0].valueText = "0"
            model.rows[1].valueText = "3"
            model.addClause()
            model.rows[2].join = .or
            model.setColumn("Label", at: 2)
            model.rows[2].op = .equals
            model.rows[2].valueText = "beta"
            let view = FilterRowsDialog(model: model, scrollable: false, onCommit: { _ in }, onCancel: {})
            let (data, rep) = try renderPNG(view, size: CGSize(width: 736, height: 340), colorScheme: .dark)
            verifySnapshot(rep, name: "filter-rows-advanced-dark-en.png", isDark: true)
            try data.write(to: Self.outputDir.appendingPathComponent("filter-rows-advanced-dark-en.png"))
        }

        // 4. Column Filter Popover (Light, VI — preview chưa đủ + Load more + trạng thái trung gian)
        do {
            AppPreferences.shared.language = .vi
            AppPreferences.shared.appearance = .light
            let options = [
                ColumnFilterOption(id: 0, label: "(null)", literal: .null, count: 1),
                ColumnFilterOption(id: 1, label: "(trống)", literal: .text(""), count: 1),
                ColumnFilterOption(id: 2, label: "Alpha", literal: .text("Alpha"), count: 2),
                ColumnFilterOption(id: 3, label: "alphabet", literal: .text("alphabet"), count: 1),
                ColumnFilterOption(id: 4, label: "beta", literal: .text("beta"), count: 1),
            ]
            let model = ColumnFilterModel(
                columnName: "Label",
                daxType: .string,
                previewOptions: options,
                previewRowCount: 1000,
                hasActiveFilter: true,
                canClearCurrentStep: true
            )
            model.toggleOption(2) // Bỏ chọn Alpha -> tri-state checkbox + OK bật
            let view = ColumnFilterPopover(
                model: model,
                scrollable: false,
                onSort: { _ in },
                onClearStep: {},
                onRemoveEmpty: {},
                onOpenFilterRows: { _, _ in },
                onCommit: { _ in },
                onCancel: {}
            )
            let (data, rep) = try renderPNG(view, size: CGSize(width: 330, height: 540), colorScheme: .light)
            verifySnapshot(rep, name: "column-filter-light-vi.png", isDark: false)
            try data.write(to: Self.outputDir.appendingPathComponent("column-filter-light-vi.png"))
        }

        // 5. Column Filter Popover (Dark, EN — giới hạn 1.000 giá trị phân biệt)
        do {
            AppPreferences.shared.language = .en
            AppPreferences.shared.appearance = .dark
            let options = (1...8).map { i in
                ColumnFilterOption(id: i - 1, label: "\(i)", literal: .number(Double(i)), count: 1)
            }
            let model = ColumnFilterModel(
                columnName: "ID",
                daxType: .integer,
                previewOptions: options,
                previewRowCount: 1000,
                distinctLimit: 8
            )
            model.toggleOption(0)
            let view = ColumnFilterPopover(
                model: model,
                scrollable: false,
                onSort: { _ in },
                onClearStep: {},
                onRemoveEmpty: {},
                onOpenFilterRows: { _, _ in },
                onCommit: { _ in },
                onCancel: {}
            )
            let (data, rep) = try renderPNG(view, size: CGSize(width: 330, height: 540), colorScheme: .dark)
            verifySnapshot(rep, name: "column-filter-limit-dark-en.png", isDark: true)
            try data.write(to: Self.outputDir.appendingPathComponent("column-filter-limit-dark-en.png"))
        }

        // 6. Go to Column (Light, EN — đang tìm "d")
        do {
            AppPreferences.shared.language = .en
            AppPreferences.shared.appearance = .light
            let view = GoToColumnDialog(
                columns: ["ID", "Label", "Qty", "Day", "Input"],
                initialSelection: "ID",
                initialSearch: "d",
                scrollable: false,
                onCommit: { _ in },
                onCancel: {}
            )
            let (data, rep) = try renderPNG(view, size: CGSize(width: 400, height: 390), colorScheme: .light)
            verifySnapshot(rep, name: "go-to-column-light-en.png", isDark: false)
            try data.write(to: Self.outputDir.appendingPathComponent("go-to-column-light-en.png"))
        }

        // 7. Go to Column (Dark, VI — sắp xếp A-Z)
        do {
            AppPreferences.shared.language = .vi
            AppPreferences.shared.appearance = .dark
            let view = GoToColumnDialog(
                columns: ["ID", "Label", "Qty", "Day", "Input"],
                initialSelection: "Day",
                initialSortOrder: .alphabetical,
                scrollable: false,
                onCommit: { _ in },
                onCancel: {}
            )
            let (data, rep) = try renderPNG(view, size: CGSize(width: 400, height: 390), colorScheme: .dark)
            verifySnapshot(rep, name: "go-to-column-dark-vi.png", isDark: true)
            try data.write(to: Self.outputDir.appendingPathComponent("go-to-column-dark-vi.png"))
        }

        // Filter Rows với bộ lọc ngày tương đối: số và đơn vị (EN), kỳ và sớm nhất (VI, nền tối)
        for (name, language, scheme, first, second) in [
            ("filter-rows-date-next-light-en.png", AppLanguage.en, ColorScheme.light, FilterOperator.isInNext, FilterOperator.isInPrevious),
            ("filter-rows-date-period-dark-vi.png", .vi, .dark, .isInYear, .isEarliest),
        ] {
            AppPreferences.shared.language = language
            AppPreferences.shared.appearance = scheme == .dark ? .dark : .light
            var model = FilterRowsDialogModel(primaryColumn: "Day", columns: columnsMeta, initialOperator: first, secondOperator: second)
            model.rows[0].valueText = "3"
            model.rows[1].unit = .week
            let view = FilterRowsDialog(model: model, scrollable: false, onCommit: { _ in }, onCancel: {})
            let (data, rep) = try renderPNG(view, size: CGSize(width: 560, height: 340), colorScheme: scheme)
            verifySnapshot(rep, name: name, isDark: scheme == .dark)
            try data.write(to: Self.outputDir.appendingPathComponent(name))
        }

        // 8. Advanced Editor với lỗi cú pháp trực tiếp (Light, VI)
        do {
            AppPreferences.shared.language = .vi
            AppPreferences.shared.appearance = .light
            let brokenM = """
            let
                Source = #table({"ID", "Label"}, {{1, "Alpha"}}),
                Staged =
            in
                Staged
            """
            let view = AdvancedEditorContent(
                queryName: "Query1",
                initialSource: brokenM,
                scrollable: false,
                onApply: { _ in nil },
                onCancel: {}
            )
            let (data, rep) = try renderPNG(view, size: CGSize(width: 800, height: 560), colorScheme: .light)
            verifySnapshot(rep, name: "advanced-editor-error-light-vi.png", isDark: false)
            try data.write(to: Self.outputDir.appendingPathComponent("advanced-editor-error-light-vi.png"))
        }
    }
}
