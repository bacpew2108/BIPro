import AppKit
import Foundation
import PBIXKit
import UniformTypeIdentifiers

// MARK: - Xuất PDF / PNG / CSV (US1, FR-001..FR-005)

extension DocumentState {
    var selectedVisual: ReportVisual? {
        guard let page, let visualID else { return nil }
        return page.visuals.first { $0.id == visualID }
    }

    /// Lý do mục "Dữ liệu visual ra CSV…" bị vô hiệu hoá; `nil` khi sẵn sàng xuất.
    var exportCSVDisabledReason: String? {
        guard let visual = selectedVisual else {
            return tr(.exportCSVDisabledNoSelection)
        }
        guard VisualContentView.liveTypes.contains(visual.type), interaction.isAvailable else {
            return tr(.exportCSVDisabledNoData)
        }
        if case .empty = interaction.loadedDataViews[visual.id] {
            return tr(.exportCSVDisabledNoData)
        }
        return nil
    }

    func openExportSheet(_ kind: ExportSheetKind) {
        exportError = nil
        exportProgress = ""
        isExporting = false
        exportSheetKind = kind
    }

    func closeExportSheet() {
        guard !isExporting else { return }
        exportSheetKind = nil
        exportError = nil
        exportProgress = ""
    }

    private func defaultExportName(suffix: String, ext: String) -> String {
        let base = (fileName as NSString).deletingPathExtension
        let safeSuffix = suffix.replacingOccurrences(of: "/", with: "-")
        return safeSuffix.isEmpty ? "\(base).\(ext)" : "\(base) - \(safeSuffix).\(ext)"
    }

    func runExportPDF(scope: ExportPDFScope) {
        let targetPages: [ReportPage]
        switch scope {
        case .allVisiblePages:
            targetPages = pages.filter { !$0.isHidden }
        case .currentPage:
            targetPages = page.map { [$0] } ?? []
        }
        guard !targetPages.isEmpty else {
            exportError = tr(.exportNoVisiblePages)
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = defaultExportName(suffix: scope == .currentPage ? (page?.displayName ?? "") : "", ext: "pdf")
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        isExporting = true
        exportError = nil
        exportProgress = tr(.exportProgressPreparing)

        Task { @MainActor in
            defer { isExporting = false }
            var preloadedByPage: [String: [String: LiveVisualData]] = [:]
            for (idx, p) in targetPages.enumerated() {
                exportProgress = trf(.exportProgressRenderingPageFormat, idx + 1, targetPages.count)
                preloadedByPage[p.id] = await ReportPageExporter.preload(page: p, interaction: interaction)
            }
            do {
                let data = try ReportPageExporter.renderPDF(
                    pages: targetPages,
                    workspace: workspace,
                    preloadedByPage: preloadedByPage,
                    interaction: interaction
                )
                try data.write(to: destination, options: .atomic)
                exportSheetKind = nil
                AccessibilityAnnouncer.announce(trf(.a11yAnnouncementExportedFormat, destination.lastPathComponent))
            } catch {
                exportError = error.localizedDescription
            }
        }
    }

    func runExportPNG(scale: ExportPNGScale) {
        guard let currentPage = page else {
            exportError = tr(.exportNoVisiblePages)
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = defaultExportName(suffix: currentPage.displayName, ext: "png")
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        isExporting = true
        exportError = nil
        exportProgress = tr(.exportProgressPreparing)

        Task { @MainActor in
            defer { isExporting = false }
            let preloaded = await ReportPageExporter.preload(page: currentPage, interaction: interaction)
            do {
                let data = try ReportPageExporter.renderPNG(
                    page: currentPage,
                    workspace: workspace,
                    preloaded: preloaded,
                    interaction: interaction,
                    scale: scale
                )
                try data.write(to: destination, options: .atomic)
                exportSheetKind = nil
                AccessibilityAnnouncer.announce(trf(.a11yAnnouncementExportedFormat, destination.lastPathComponent))
            } catch {
                exportError = error.localizedDescription
            }
        }
    }

    func exportSelectedVisualToCSV() {
        guard let currentPage = page, let visual = selectedVisual else { return }
        if let cached = interaction.loadedDataViews[visual.id] {
            exportVisualToCSV(visual: visual, view: cached)
            return
        }
        Task { @MainActor in
            do {
                let loaded = try await interaction.load(page: currentPage, visual: visual, state: interaction.state(for: currentPage))
                exportVisualToCSV(visual: visual, view: loaded.view)
            } catch {
                _ = Alerts.ask(tr(.exportErrorTitle), error.localizedDescription, buttons: [tr(.close)], style: .critical)
            }
        }
    }

    func exportVisualToCSV(visual: ReportVisual, view: DataView) {
        do {
            let csvData = try VisualCSVExporter.export(view)
            let title = visual.containerObjects.string("title", "text")
                ?? visual.fields.first?.label
                ?? visual.type
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.commaSeparatedText]
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = defaultExportName(suffix: title, ext: "csv")
            guard panel.runModal() == .OK, let destination = panel.url else { return }
            try csvData.write(to: destination, options: .atomic)
            AccessibilityAnnouncer.announce(trf(.a11yAnnouncementExportedFormat, destination.lastPathComponent))
        } catch {
            _ = Alerts.ask(tr(.exportErrorTitle), error.localizedDescription, buttons: [tr(.close)], style: .critical)
        }
    }

    // MARK: - Phase O Nhóm 4: Xuất Excel (.xlsx), .pbip & .pbit

    func exportSelectedVisualToXLSX() {
        guard let currentPage = page, let visual = selectedVisual else { return }
        if let cached = interaction.loadedDataViews[visual.id] {
            exportVisualToXLSX(visual: visual, view: cached)
            return
        }
        Task { @MainActor in
            do {
                let loaded = try await interaction.load(page: currentPage, visual: visual, state: interaction.state(for: currentPage))
                exportVisualToXLSX(visual: visual, view: loaded.view)
            } catch {
                _ = Alerts.ask(tr(.exportErrorTitle), error.localizedDescription, buttons: [tr(.close)], style: .critical)
            }
        }
    }

    func exportVisualToXLSX(visual: ReportVisual, view: DataView) {
        do {
            let title = visual.containerObjects.string("title", "text")
                ?? visual.fields.first?.label
                ?? visual.type
            let xlsxData = try XLSXExporter.export(dataView: view, sheetName: title)
            let panel = NSSavePanel()
            if let ct = UTType(filenameExtension: "xlsx") {
                panel.allowedContentTypes = [ct]
            }
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = defaultExportName(suffix: title, ext: "xlsx")
            guard panel.runModal() == .OK, let destination = panel.url else { return }
            try xlsxData.write(to: destination, options: .atomic)
            AccessibilityAnnouncer.announce(trf(.a11yAnnouncementExportedFormat, destination.lastPathComponent))
        } catch {
            _ = Alerts.ask(tr(.exportErrorTitle), error.localizedDescription, buttons: [tr(.close)], style: .critical)
        }
    }

    /// Lưu báo cáo và mô hình hiện tại sang cấu trúc dự án Git-friendly `.pbip` (O4-01).
    @discardableResult
    func exportPBIPProject() -> String? {
        let baseName = (fileName as NSString).deletingPathExtension
        let panel = NSSavePanel()
        panel.title = bi("Lưu thành dự án Power BI (.pbip)", "Save as Power BI Project (.pbip)")
        panel.allowedContentTypes = [.data]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "\(baseName.isEmpty ? "Report" : baseName).pbip"
        guard panel.runModal() == .OK, let destination = panel.url else { return nil }
        do {
            Self.showPBIPRewrittenFiles(try writePBIPCopy(to: destination))
            return bi("Đã lưu dự án .pbip vào \(destination.lastPathComponent).",
                      "Saved .pbip project to \(destination.lastPathComponent).")
        } catch {
            _ = Alerts.ask(tr(.exportErrorTitle), "\(error)", buttons: [tr(.close)], style: .critical)
            return nil
        }
    }

    /// Xuất mẫu báo cáo Power BI Template `.pbit` (schema + layout, không chứa DataModel nhị phân hay mật khẩu).
    @discardableResult
    func exportPBITTemplate() -> String? {
        let panel = NSSavePanel()
        panel.title = bi("Xuất mẫu Power BI Template (.pbit)", "Export Power BI Template (.pbit)")
        panel.allowedContentTypes = [.data]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = defaultExportName(suffix: "", ext: "pbit")
        guard panel.runModal() == .OK, let destination = panel.url else { return nil }
        do {
            let pkg = try PBITWriter.exportFromPBIX(archive: workspace.pbix.archive, metadata: workspace.metadata)
            try PBITWriter.write(pkg, to: destination)
            AccessibilityAnnouncer.announce(trf(.a11yAnnouncementExportedFormat, destination.lastPathComponent))
            return bi("Đã xuất mẫu .pbit tới \(destination.lastPathComponent).",
                      "Exported .pbit template to \(destination.lastPathComponent).")
        } catch {
            _ = Alerts.ask(tr(.exportErrorTitle), error.localizedDescription, buttons: [tr(.close)], style: .critical)
            return nil
        }
    }

    /// Backstage ▸ Nhập ▸ Mẫu `.pbit`: chọn tệp rồi mở như từ Finder (cửa sổ mẫu hỏi tham số, research R12).
    @discardableResult
    func importPBITTemplate() -> String? {
        let panel = NSOpenPanel()
        panel.title = bi("Nhập mẫu Power BI Template (.pbit)", "Import Power BI Template (.pbit)")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.pbit]
        guard panel.runModal() == .OK, let sourceURL = panel.url else { return nil }
        NSDocumentController.shared.openDocument(withContentsOf: sourceURL, display: true) { _, _, _ in }
        return bi("Đang mở mẫu \(sourceURL.lastPathComponent)…", "Opening template \(sourceURL.lastPathComponent)…")
    }

    /// Backstage ▸ Mở dự án `.pbip`: chọn tệp rồi mở như từ Finder (cửa sổ dự án, `PBIPDocumentRoot`).
    @discardableResult
    func importPBIPProject() -> String? {
        let panel = NSOpenPanel()
        panel.title = bi("Mở dự án Power BI (.pbip)", "Open Power BI Project (.pbip)")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.pbip]
        guard panel.runModal() == .OK, let sourceURL = panel.url else { return nil }
        NSDocumentController.shared.openDocument(withContentsOf: sourceURL, display: true) { _, _, _ in }
        return bi("Đang mở dự án \(sourceURL.lastPathComponent)…", "Opening project \(sourceURL.lastPathComponent)…")
    }

    // MARK: - Phase P Hướng C: Xuất PowerPoint (.pptx), .pbip Native Sync & Custom Visual (.pbiviz)

    func runExportPPTX(scope: ExportPDFScope) {
        let targetPages: [ReportPage]
        switch scope {
        case .allVisiblePages:
            targetPages = pages.filter { !$0.isHidden }
        case .currentPage:
            targetPages = page.map { [$0] } ?? []
        }
        guard !targetPages.isEmpty else {
            exportError = tr(.exportNoVisiblePages)
            return
        }

        let panel = NSSavePanel()
        if let ct = UTType(filenameExtension: "pptx") {
            panel.allowedContentTypes = [ct]
        }
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = defaultExportName(suffix: scope == .currentPage ? (page?.displayName ?? "") : "", ext: "pptx")
        guard panel.runModal() == .OK, let destination = panel.url else { return }

        isExporting = true
        exportError = nil
        exportProgress = tr(.exportProgressPreparing)

        Task { @MainActor in
            defer { isExporting = false }
            do {
                var slides: [PPTXSlideSpec] = []
                for (idx, p) in targetPages.enumerated() {
                    exportProgress = trf(.exportProgressRenderingPageFormat, idx + 1, targetPages.count)
                    let preloaded = await ReportPageExporter.preload(page: p, interaction: interaction)
                    let pngData = try ReportPageExporter.renderPNG(
                        page: p,
                        workspace: workspace,
                        preloaded: preloaded,
                        interaction: interaction,
                        scale: .x2
                    )
                    slides.append(PPTXSlideSpec(title: p.displayName, pngData: pngData))
                }
                let pptxData = try PPTXExporter.export(slides: slides, presentationTitle: (fileName as NSString).deletingPathExtension)
                try pptxData.write(to: destination, options: .atomic)
                exportSheetKind = nil
                AccessibilityAnnouncer.announce(trf(.a11yAnnouncementExportedFormat, destination.lastPathComponent))
            } catch {
                exportError = error.localizedDescription
            }
        }
    }
}
