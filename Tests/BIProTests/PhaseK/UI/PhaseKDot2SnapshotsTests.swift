import AppKit
import ColumnStore
import Foundation
import MEngine
import SwiftUI
import Testing
@testable import BIPro

@Suite("PhaseK — Đợt 2: Ảnh PNG kiểm chứng hộp thoại mới")
@MainActor
struct PhaseKDot2SnapshotsTests {
    private static let outputDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("build/k-out/dot2", isDirectory: true)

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
        #expect(w >= 400 && h >= 220, "\(filename): kích thước bất thường \(w)x\(h)")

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

    @Test("Kết xuất PNG 5 hộp thoại Đợt 2 (Light & Dark)")
    func renderDot2Dialogs() throws {
        let prevLang = AppPreferences.shared.language
        defer { AppPreferences.shared.language = prevLang }
        AppPreferences.shared.language = .vi

        // 1. Merge Columns Dialog
        var mergeModel = MergeColumnsDialogModel(
            columns: ["First", "Last"],
            allColumns: ["ID", "First", "Last", "Score"],
            keepSourceColumns: false
        )
        mergeModel.preset = .space
        mergeModel.newColumnName = "FullName"
        let mergeView = MergeColumnsDialog(model: mergeModel, onCommit: { _ in }, onCancel: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(mergeView, size: CGSize(width: 440, height: 290), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "merge-columns-\(tag).png", isDark: scheme == .dark)
        }

        // 2. Split by Delimiter Dialog
        var splitModel = SplitByDelimiterDialogModel(
            column: "Tags",
            allColumns: ["ID", "Tags"],
            sampleValues: ["a,b,c", "d,e"]
        )
        splitModel.position = .everyOccurrence
        splitModel.target = .columns
        let splitView = SplitByDelimiterDialog(model: splitModel, onCommit: { _ in }, onCancel: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(splitView, size: CGSize(width: 480, height: 360), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "split-by-delimiter-\(tag).png", isDark: scheme == .dark)
        }

        // 3. Add Prefix / Suffix Dialog
        var affixModel = AffixDialogModel(column: "Code", allColumns: ["ID", "Code"], isSuffix: false, isAddColumn: true)
        affixModel.value = "VN-"
        let affixView = AffixDialog(model: affixModel, onCommit: { _ in }, onCancel: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(affixView, size: CGSize(width: 420, height: 230), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "affix-\(tag).png", isDark: scheme == .dark)
        }

        // 4. Index Custom Dialog
        let indexModel = IndexCustomDialogModel(startingIndexText: "10", incrementText: "5")
        let indexView = IndexCustomDialog(model: indexModel, onCommit: { _ in }, onCancel: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(indexView, size: CGSize(width: 400, height: 250), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "index-custom-\(tag).png", isDark: scheme == .dark)
        }

        // 5. Numeric Operand Dialog (Add Column ▸ Standard ▸ Multiply)
        var numModel = NumericOperandDialogModel(
            kind: .arithmetic(.multiply),
            column: "Price",
            allColumns: ["ID", "Price", "Qty"],
            numericColumns: ["Price", "Qty"],
            isAddColumn: true
        )
        numModel.valueText = "1.1"
        let numView = NumericOperandDialog(model: numModel, onCommit: { _ in }, onCancel: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(numView, size: CGSize(width: 440, height: 270), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "numeric-operand-\(tag).png", isDark: scheme == .dark)
        }
    }
}
