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
            var reportFiles: [String: Data] = [:]
            if workspace.pbix.reportFormat == .legacyLayout,
               let layoutEntry = workspace.pbix.archive.entry("Report/Layout"),
               let legacyData = try? workspace.pbix.archive.read(layoutEntry) {
                let converted = try LegacyToPBIRConverter.convert(legacyLayoutData: legacyData)
                reportFiles = converted.pbirParts
            } else {
                for entry in workspace.pbix.archive.entries where entry.path.hasPrefix("Report/") {
                    if let bytes = try? workspace.pbix.archive.read(entry) {
                        reportFiles[entry.path] = bytes
                    }
                }
            }
            var tmdlFiles: [String: String] = [:]
            for doc in workspace.tmdlDocuments {
                tmdlFiles[doc.path] = doc.text
            }
            let projectName = destination.deletingPathExtension().lastPathComponent
            let doc = PBIPDocument(name: projectName, reportFiles: reportFiles, tmdlFiles: tmdlFiles)
            try PBIPWriter.write(doc, to: destination)
            return bi("Đã lưu dự án .pbip vào \(destination.lastPathComponent).",
                      "Saved .pbip project to \(destination.lastPathComponent).")
        } catch {
            _ = Alerts.ask(tr(.exportErrorTitle), error.localizedDescription, buttons: [tr(.close)], style: .critical)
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

    /// Nhập tệp mẫu `.pbit` thành một tài liệu mới (khôi phục layout + schema + tham số).
    @discardableResult
    func importPBITTemplate() -> String? {
        let panel = NSOpenPanel()
        panel.title = bi("Nhập mẫu Power BI Template (.pbit)", "Import Power BI Template (.pbit)")
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        if let ct = UTType(filenameExtension: "pbit") {
            panel.allowedContentTypes = [ct]
        }
        guard panel.runModal() == .OK, let sourceURL = panel.url else { return nil }
        do {
            let pkg = try PBITReader.read(pbitURL: sourceURL)
            if !pkg.parameters.isEmpty {
                pendingPBITImport = (url: sourceURL, package: pkg)
                return bi("Đang chờ nhập \(pkg.parameters.count) tham số cho \(sourceURL.lastPathComponent)…",
                          "Waiting for \(pkg.parameters.count) parameters for \(sourceURL.lastPathComponent)…")
            }
            return try openPBITPackage(pkg, sourceURL: sourceURL, parameterValues: [:])
        } catch {
            _ = Alerts.ask(biN("Không nhập được tệp .pbit", "Couldn't import .pbit file"),
                           error.localizedDescription, buttons: [tr(.close)], style: .warning)
            return nil
        }
    }

    @discardableResult
    func completePBITImport(parameterValues: [String: String]) -> String? {
        guard let pending = pendingPBITImport else { return nil }
        pendingPBITImport = nil
        do {
            return try openPBITPackage(pending.package, sourceURL: pending.url, parameterValues: parameterValues)
        } catch {
            _ = Alerts.ask(biN("Không nhập được tệp .pbit", "Couldn't import .pbit file"),
                           error.localizedDescription, buttons: [tr(.close)], style: .warning)
            return nil
        }
    }

    private func openPBITPackage(_ pkg: PBITPackage, sourceURL: URL, parameterValues: [String: String]) throws -> String {
        let injectedSchema = PBITParameterInjector.inject(values: parameterValues, into: pkg.dataModelSchemaJSON)
        let tempPBIX = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(sourceURL.deletingPathExtension().lastPathComponent)-\(UUID().uuidString.prefix(6)).pbix")
        var members: [(path: String, source: ZipWriter.Source)] = [
            ("Version", .bytes("1.32".data(using: .utf16LittleEndian) ?? Data("1.32".utf8), method: 8)),
            ("DataModelSchema", .bytes(injectedSchema, method: 8)),
        ]
        for (path, data) in pkg.reportParts.sorted(by: { $0.key < $1.key }) {
            let lower = path.lowercased()
            if lower == "version" || lower == "datamodelschema" { continue }
            members.append((path, .bytes(data, method: 8)))
        }
        let pbixData = try ZipWriter.write(members)
        try pbixData.write(to: tempPBIX, options: .atomic)
        NSDocumentController.shared.openDocument(withContentsOf: tempPBIX, display: true) { _, _, _ in }
        return bi("Đã nhập mẫu \(sourceURL.lastPathComponent) (\(pkg.parameters.count) tham số).",
                  "Imported template \(sourceURL.lastPathComponent) (\(pkg.parameters.count) parameters).")
    }

    /// Mở một dự án `.pbip` cục bộ thành tài liệu báo cáo trong BI Pro.
    @discardableResult
    func importPBIPProject() -> String? {
        let panel = NSOpenPanel()
        panel.title = bi("Mở dự án Power BI (.pbip)", "Open Power BI Project (.pbip)")
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let sourceURL = panel.url else { return nil }
        do {
            let doc = try PBIPReader.read(pbipFileURL: sourceURL)
            let tempPBIX = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(doc.name)-\(UUID().uuidString.prefix(6)).pbix")
            var members: [(path: String, source: ZipWriter.Source)] = [
                ("Version", .bytes(Data("1.28".utf8), method: 8)),
            ]
            for (relPath, bytes) in doc.reportFiles.sorted(by: { $0.key < $1.key }) {
                members.append(("Report/\(relPath)", .bytes(bytes, method: 8)))
            }
            let pbixData = try ZipWriter.write(members)
            try pbixData.write(to: tempPBIX, options: .atomic)
            NSDocumentController.shared.openDocument(withContentsOf: tempPBIX, display: true) { _, _, _ in }
            return bi("Đã mở dự án .pbip \(doc.name) (\(doc.reportFiles.count) tệp PBIR, \(doc.tmdlFiles.count) tệp TMDL).",
                      "Opened .pbip project \(doc.name) (\(doc.reportFiles.count) PBIR files, \(doc.tmdlFiles.count) TMDL files).")
        } catch {
            _ = Alerts.ask(biN("Không mở được dự án .pbip", "Couldn't open .pbip project"),
                           error.localizedDescription, buttons: [tr(.close)], style: .warning)
            return nil
        }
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

    /// Gắn dự án `.pbip` gốc và bật `PBIPFileWatcher` theo dõi thay đổi từ Git/editor ngoài (Phase P3-03).
    func attachPBIPProject(url: URL) {
        pbipProjectURL = url
        pbipHasExternalChanges = false
        let watcher = PBIPFileWatcher { [weak self] in
            self?.pbipHasExternalChanges = true
        }
        watcher.watch(pbipFileURL: url)
        pbipWatcher = watcher
    }

    /// Lưu trực tiếp thay đổi báo cáo & TMDL về lại thư mục `.pbip` gốc (không qua `.pbix` trung gian).
    func saveToPBIPProject(at destination: URL? = nil) throws {
        guard let target = destination ?? pbipProjectURL else {
            throw WriteError.invalid("No .pbip project URL attached")
        }
        // Tạm dừng watcher trong lúc tự ghi để tránh kích hoạt báo thay đổi ngoài
        pbipWatcher?.stop()
        defer {
            if pbipProjectURL != nil { attachPBIPProject(url: target) }
        }
        var reportFiles: [String: Data] = [:]
        for entry in workspace.pbix.archive.entries where entry.path.hasPrefix("Report/") {
            if let bytes = try? workspace.pbix.archive.read(entry) {
                reportFiles[entry.path] = bytes
            }
        }
        // Áp dụng các thay đổi bố cục mới nhất từ LayoutEditor nếu có
        if let changes = try? layout.makeChanges(archive: workspace.pbix.archive) {
            for (path, bytes) in changes.reportParts where path.hasPrefix("Report/") {
                reportFiles[path] = bytes
            }
            for (path, bytes) in changes.addedParts where path.hasPrefix("Report/") {
                reportFiles[path] = bytes
            }
            for path in changes.removedParts {
                reportFiles.removeValue(forKey: path)
            }
        }
        var tmdlFiles: [String: String] = [:]
        for doc in workspace.tmdlDocuments {
            tmdlFiles[doc.path] = doc.text
        }
        let name = target.deletingPathExtension().lastPathComponent
        let doc = PBIPDocument(name: name, reportFiles: reportFiles, tmdlFiles: tmdlFiles)
        try PBIPWriter.write(doc, to: target)
        pbipHasExternalChanges = false
    }

    /// Tải lại báo cáo từ thư mục `.pbip` đang gắn sau khi phát hiện thay đổi từ bên ngoài.
    func reloadFromPBIPProject() {
        guard let target = pbipProjectURL else { return }
        pbipHasExternalChanges = false
        do {
            let doc = try PBIPReader.read(pbipFileURL: target)
            let tempPBIX = FileManager.default.temporaryDirectory
                .appendingPathComponent("\(doc.name)-reload-\(UUID().uuidString.prefix(6)).pbix")
            var members: [(path: String, source: ZipWriter.Source)] = [
                ("Version", .bytes("1.32".data(using: .utf16LittleEndian) ?? Data("1.32".utf8), method: 8)),
            ]
            for (relPath, bytes) in doc.reportFiles.sorted(by: { $0.key < $1.key }) {
                members.append(("Report/\(relPath)", .bytes(bytes, method: 8)))
            }
            let pbixData = try ZipWriter.write(members)
            try pbixData.write(to: tempPBIX, options: .atomic)
            NSDocumentController.shared.openDocument(withContentsOf: tempPBIX, display: true) { _, _, _ in }
        } catch {
            _ = Alerts.ask(biN("Không tải lại được dự án .pbip", "Couldn't reload .pbip project"),
                           error.localizedDescription, buttons: [tr(.close)], style: .warning)
        }
    }

    /// Nhập một gói Custom Visual `.pbiviz` cục bộ vào phiên hiện tại (Phase P3-01).
    @discardableResult
    func importCustomVisualPBIViz(from url: URL) throws -> PBIVizPackage {
        let pkg = try PBIVizReader.read(url: url)
        importedCustomVisuals[pkg.guid] = pkg
        return pkg
    }
}
