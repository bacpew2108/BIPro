import AppKit
import Connectors
import Foundation
import MEngine
import SwiftUI
import Testing
@testable import BIPro

@Suite("PhaseK — Đợt 4: Ảnh PNG kiểm chứng 5 hộp thoại mới")
@MainActor
struct PhaseKDot4SnapshotsTests {
    private static let outputDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("build/k-out/dot4", isDirectory: true)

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

    @Test("Kết xuất PNG 5 hộp thoại Đợt 4 (Light & Dark)")
    func renderDot4Dialogs() throws {
        let prevLang = AppPreferences.shared.language
        defer { AppPreferences.shared.language = prevLang }
        AppPreferences.shared.language = .vi

        let state = QueryEditorState()
        _ = state.addParameter(QueryParameter(name: "pMinAmount", description: "Ngưỡng doanh số", type: .column(.decimal), currentValue: "100"))
        _ = state.addParameter(QueryParameter(name: "pRegion", type: .column(.text), currentValue: "\"North\""))
        state.addQuery(QueryModel(
            name: "Sales",
            steps: [QueryStep(name: "Source", expression: #"Csv.Document(File.Contents("/data/sales_2025.csv"))"#, kind: StepKind.source)],
            enableLoad: true, lockedStepCount: 0
        ), base: nil)
        state.recordRecentSource(kind: .csv, location: .file(path: "/data/sales_2025.csv"))
        state.recordRecentSource(kind: .folder, location: .folder(path: "/data/monthly_exports"))

        // 1. Manage Parameters
        let paramsView = ManageParametersDialog(state: state, onClose: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(paramsView, size: CGSize(width: 600, height: 420), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "manage-parameters-\(tag).png", isDark: scheme == .dark)
        }

        // 2. Data Source Settings
        let dsView = DataSourceSettingsDialog(state: state, onClose: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(dsView, size: CGSize(width: 560, height: 390), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "data-source-settings-\(tag).png", isDark: scheme == .dark)
        }

        // 3. Recent Sources
        let recentView = RecentSourcesDialog(state: state, onClose: {})
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(recentView, size: CGSize(width: 500, height: 320), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "recent-sources-\(tag).png", isDark: scheme == .dark)
        }

        // 4. Combine Files
        let combineView = CombineFilesDialog(
            availableColumns: ["Content"],
            sampleFileNames: ["jan.csv", "feb.csv"],
            onCommit: { _ in },
            onCancel: {}
        )
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(combineView, size: CGSize(width: 450, height: 340), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "combine-files-\(tag).png", isDark: scheme == .dark)
        }

        // 5. Diagnostic Options
        let diagView = DiagnosticOptionsDialog(
            options: QueryDiagnosticsOptions(includePreview: true, includeApply: true),
            onCommit: { _ in },
            onCancel: {}
        )
        for (scheme, tag) in [(ColorScheme.light, "light"), (ColorScheme.dark, "dark")] {
            let (d, rep) = try renderPNG(diagView, size: CGSize(width: 420, height: 230), colorScheme: scheme)
            try verifyAndSave(d, rep, filename: "diagnostic-options-\(tag).png", isDark: scheme == .dark)
        }
    }
}
