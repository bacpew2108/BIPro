// Đợt 022 (T042, FR-010/011, research R9): tài liệu gắn dự án `.pbip`.
// Tài liệu sửa và lưu vào một `.pbix` làm việc (bản do `PBIPOpener` dựng trong thư mục tạm); ⌘S lưu bản đó rồi xuất về dự án:
// - báo cáo: phần `Report/` của bản làm việc (báo cáo cũ dạng `Layout` thì đổi sang PBIR);
// - TMDL: tệp nào BI Pro dựng ra không đổi so với lúc mở thì giữ nguyên chữ của dự án (không làm bẩn Git), tệp đổi thì ghi bản mới,
//   tệp mất thì xoá; tệp chỉ dự án có (`database.tmdl`, …) giữ nguyên;
// - `cache.abf` = phần `DataModel` của bản làm việc (cùng định dạng; không đổi byte thì không ghi lại) `[SUY ĐOÁN]`.
// Sau mỗi lần ghi chụp vân tay thư mục: sự kiện FSEvents chỉ bật banner khi vân tay khác lần ghi gần nhất.
import AppKit
import Foundation
import PBIXKit

/// Trạng thái gắn dự án (không quan sát).
struct PBIPAttachment {
    var project: PBIPProject?
    /// TMDL do BI Pro dựng từ bản làm việc lúc mở (hoặc lần lưu gần nhất) — mốc để biết tệp TMDL nào đã đổi.
    var baselineTMDL: [String: String] = [:]
    /// Tệp TMDL có phần BI Pro chưa áp dụng được khi mở: lưu giữ nguyên chữ của dự án.
    var protectedTMDL: Set<String> = []
    var fingerprint: PBIPFingerprint?
    var watcher: PBIPFileWatcher?
    /// Dựng tài liệu mới từ dự án (đặt bởi cửa sổ dự án) để thay tài liệu này khi tải lại.
    var replace: ((DocumentState) -> Void)?
}

extension DocumentState {
    /// Tiêu đề cửa sổ cho tài liệu gắn dự án (FR-010): chỉ tên dự án, như Desktop 2.160 (`MainWindowTitle` "cvproj", T067).
    var pbipTitle: String? {
        guard let url = pbipProjectURL else { return nil }
        return url.deletingPathExtension().lastPathComponent
    }

    /// Gắn tài liệu (mở từ `opened.workingURL`) với dự án `pbipURL` và bắt đầu theo dõi thư mục.
    func attachPBIPProject(url pbipURL: URL, project: PBIPProject, watch: Bool = true, protectedTMDL: Set<String> = []) {
        pbipProjectURL = pbipURL
        pbipHasExternalChanges = false
        pbip.project = project
        pbip.protectedTMDL = protectedTMDL
        pbip.baselineTMDL = Dictionary(workspace.tmdlDocuments.map { ($0.path, $0.text) }, uniquingKeysWith: { a, _ in a })
        let root = pbipURL.deletingLastPathComponent()
        pbip.fingerprint = PBIPFingerprint.take(root: root, scope: PBIPFingerprint.scope(for: project, pbipURL: pbipURL))
        pbip.watcher?.stop()
        pbip.watcher = nil
        guard watch else { return }
        let watcher = PBIPFileWatcher(rootURL: root) { [weak self] _ in self?.checkPBIPFolder() }
        watcher.start()
        pbip.watcher = watcher
    }

    func detachPBIPProject() {
        pbip.watcher?.stop()
        pbip = PBIPAttachment()
        pbipProjectURL = nil
        pbipHasExternalChanges = false
    }

    /// So vân tay thư mục với lần ghi gần nhất; khác thì bật banner.
    func checkPBIPFolder() {
        guard let url = pbipProjectURL else { return }
        let scope = pbip.project.map { PBIPFingerprint.scope(for: $0, pbipURL: url) }
        let now = PBIPFingerprint.take(root: url.deletingLastPathComponent(), previous: pbip.fingerprint, scope: scope)
        if now != pbip.fingerprint { pbipHasExternalChanges = true }
    }

    /// Lưu bản làm việc rồi ghi dự án vào `destination` (mặc định: dự án đang gắn). Ghi sang chỗ khác thì gắn sang dự án mới.
    /// Ghi về chính dự án mà thư mục đã đổi bên ngoài (banner): ném `PBIPSaveError.externalChanges`, trừ khi người dùng chọn ghi đè
    /// (`overwritingExternalChanges`; review 2026-12-08 #6).
    func saveToPBIPProject(at destination: URL? = nil, overwritingExternalChanges: Bool = false) throws {
        guard let target = destination ?? pbipProjectURL else { throw WriteError.invalid(lt("Tài liệu chưa gắn dự án .pbip", "The document isn't attached to a .pbip project")) }
        if target.standardizedFileURL == pbipProjectURL?.standardizedFileURL, !overwritingExternalChanges {
            checkPBIPFolder()
            if pbipHasExternalChanges { throw PBIPSaveError.externalChanges }
        }
        if DocumentSaver.isReadOnlyOriginal(target, roots: DocumentSaver.defaultReadOnlyRoots()) { throw SaveError.readOnlyOriginal(target) }
        guard !Self.isWorkingFolder(target) else {
            throw WriteError.invalid(lt("không lưu vào thư mục tạm của dự án đang mở", "can't save into the temporary folder of the open project"))
        }
        let attached = pbipProjectURL != nil && PBIPOpener.isWorkingCopy(fileURL)
        let sameProject = target.standardizedFileURL == pbipProjectURL?.standardizedFileURL
        let (project, generated) = try projectForWriting(pbixData: attached ? try saveWorkingCopy() : try currentPBIXBytes(), to: target,
                                                         newProject: !sameProject)

        pbip.watcher?.stop()
        defer { pbip.watcher?.start() }
        try PBIPWriter.write(project, to: target)
        if sameProject {
            pbip.project = project
            pbip.baselineTMDL = generated
            pbip.fingerprint = PBIPFingerprint.take(root: target.deletingLastPathComponent(), previous: pbip.fingerprint,
                                                    scope: PBIPFingerprint.scope(for: project, pbipURL: target))
            pbipHasExternalChanges = false
        } else if attached {
            // Lưu dự án sang chỗ mới: tài liệu gắn sang dự án mới (bản làm việc giữ nguyên).
            attachPBIPProject(url: target, project: try PBIPReader.read(pbipFileURL: target), watch: pbip.watcher != nil)
            pbip.baselineTMDL = generated
        }
        AccessibilityAnnouncer.announce(trf(.a11yAnnouncementSavedFormat, target.lastPathComponent))
    }

    /// Bytes `.pbix` gồm cả sửa đổi chưa lưu, không ghi gì vào tệp nguồn và không đánh dấu đã lưu.
    func currentPBIXBytes() throws -> Data {
        guard let source = fileURL else { throw WriteError.invalid(lt("Tài liệu không có tệp nguồn", "The document has no source file")) }
        guard layout.isDirty else { return try Data(contentsOf: source) }
        let changes = try layout.makeChanges(archive: try ZipArchive(url: source))
        return try PBIXWriter.build(source: source, changes: changes).data
    }

    /// Lưu bản làm việc của dự án (khi có sửa đổi) rồi đọc lại bytes.
    /// Lưu bản sao (Backstage ▸ Lưu bản sao ▸ .pbip): ghi dự án mới từ nội dung đang sửa, không lưu bản làm việc, không gắn tài liệu
    /// sang bản sao, không đổi trạng thái chưa lưu (review 2026-12-08 #9).
    func writePBIPCopy(to target: URL) throws {
        if DocumentSaver.isReadOnlyOriginal(target, roots: DocumentSaver.defaultReadOnlyRoots()) { throw SaveError.readOnlyOriginal(target) }
        guard !Self.isWorkingFolder(target) else {
            throw WriteError.invalid(lt("không lưu vào thư mục tạm của dự án đang mở", "can't save into the temporary folder of the open project"))
        }
        guard target.standardizedFileURL != pbipProjectURL?.standardizedFileURL else {
            throw WriteError.invalid(lt("bản sao phải ở chỗ khác dự án đang mở", "the copy must go somewhere other than the open project"))
        }
        try PBIPWriter.write(try projectForWriting(pbixData: try currentPBIXBytes(), to: target, newProject: true).project, to: target)
        AccessibilityAnnouncer.announce(trf(.a11yAnnouncementSavedFormat, target.lastPathComponent))
    }

    /// Dự án để ghi từ gói `.pbix` của tài liệu: phần báo cáo và cache từ gói, TMDL gộp với dự án đang gắn. `newProject`: thư mục
    /// theo tên tệp đích, `.platform` mới. Trả kèm TMDL BI Pro dựng (mốc cho lần lưu sau).
    private func projectForWriting(pbixData: Data, to target: URL, newProject: Bool) throws -> (project: PBIPProject, generated: [String: String]) {
        let archive = try ZipArchive(data: pbixData)
        let saved = try Workspace(data: pbixData)
        let generated = Dictionary(saved.tmdlDocuments.map { ($0.path, $0.text) }, uniquingKeysWith: { a, _ in a })
        var project = pbip.project ?? PBIPProject(name: target.deletingPathExtension().lastPathComponent, reportFiles: [:], tmdlFiles: [:])
        if newProject { project = project.asNewProject(); project.reportPlatform = nil; project.modelPlatform = nil }
        project.reportFiles = try Self.reportFiles(of: archive, format: saved.pbix.reportFormat)
        project.tmdlFiles = Self.mergedTMDL(project: pbip.project?.tmdlFiles ?? [:], baseline: pbip.baselineTMDL, generated: generated,
                                             protected: pbip.protectedTMDL)
        if let entry = archive.entry("DataModel") { project.cacheABF = try archive.read(entry) }
        return (project, generated)
    }

    private func saveWorkingCopy() throws -> Data {
        guard let source = fileURL else { throw WriteError.invalid(lt("Tài liệu không có tệp nguồn", "The document has no source file")) }
        if layout.isDirty {
            let backups = source.deletingLastPathComponent().appendingPathComponent("Backups", isDirectory: true)
            let outcome = try DocumentSaver.save(editor: layout, source: source, to: source, expectedStamp: nil, readOnlyRoots: [], backupDirectory: backups)
            openedStamp = outcome.newStamp
        }
        return try Data(contentsOf: source)
    }

    /// Tệp của `<X>.Report/` lấy từ phần `Report/` của gói. `definition.pbir` và `.platform` do `PBIPWriter` tự ghi nên không lấy
    /// (review 2026-12-08 #2: bản của bộ chuyển đổi trỏ `../SemanticModel` từng đè bản đúng). Định dạng cũ: phần PBIR chuyển từ
    /// `Report/Layout` cộng mọi tệp `Report/` khác (chủ đề, ảnh, custom visual).
    static func reportFiles(of archive: ZipArchive, format: PBIXFile.ReportFormat) throws -> [String: Data] {
        let writerOwned: Set<String> = ["definition.pbir", ".platform"]
        var files: [String: Data] = [:]
        for entry in archive.entries where entry.path.hasPrefix("Report/") && !entry.path.hasSuffix("/") {
            files[String(entry.path.dropFirst("Report/".count))] = try archive.read(entry)
        }
        if format == .legacyLayout, let entry = archive.entry("Report/Layout") {
            files["Layout"] = nil
            for (path, data) in try LegacyToPBIRConverter.convert(legacyLayoutData: try archive.read(entry)).pbirParts {
                files[path.hasPrefix("Report/") ? String(path.dropFirst("Report/".count)) : path] = data
            }
        }
        for path in writerOwned { files[path] = nil }
        return files
    }

    /// TMDL ghi ra: tệp BI Pro dựng không đổi so với mốc → giữ chữ của dự án; đổi hoặc mới → bản BI Pro; mất → bỏ;
    /// tệp chỉ dự án có (BI Pro không dựng) → giữ.
    /// `protected`: tệp có phần BI Pro chưa áp dụng được, luôn giữ chữ của dự án.
    static func mergedTMDL(project: [String: String], baseline: [String: String], generated: [String: String],
                           protected: Set<String> = []) -> [String: String] {
        var out: [String: String] = [:]
        for (path, text) in project where baseline[path] == nil || generated[path] != nil {
            out[path] = text
        }
        for (path, text) in generated where baseline[path] != text || project[path] == nil {
            out[path] = text
        }
        for path in protected { out[path] = project[path] }   // bảng xoá ngoài: không dựng lại tệp
        return out
    }

    /// Banner "Áp dụng thay đổi bên ngoài": hỏi khi còn thay đổi chưa lưu, rồi dựng lại tài liệu từ dự án (giữ trang đang xem nếu còn).
    /// Trả tài liệu mới (đã đưa cho `pbip.replace`), hoặc nil khi người dùng huỷ hay mở lỗi.
    @discardableResult
    func applyExternalPBIPChanges(confirm: @MainActor () -> Bool = DocumentState.confirmDiscardForPBIPReload,
                                  showWarnings: @MainActor ([String]) -> Void = DocumentState.showPBIPOpenWarnings) async -> DocumentState? {
        guard let url = pbipProjectURL else { return nil }
        if layout.isDirty, !confirm() { return nil }
        do {
            let opened = try await PBIPOpener.open(pbipURL: url)
            let next = DocumentState(workspace: opened.workspace, fileName: url.lastPathComponent, fileURL: opened.workingURL)
            next.attachPBIPProject(url: url, project: opened.project, watch: pbip.watcher != nil, protectedTMDL: opened.protectedTMDL)
            if let pageID, next.pages.contains(where: { $0.id == pageID }) { next.pageID = pageID }
            next.pbip.replace = pbip.replace
            let oldWorking = fileURL
            let replace = pbip.replace
            detachPBIPProject()
            replace?(next)
            if let oldWorking, PBIPOpener.isWorkingCopy(oldWorking) { PBIPOpener.discard(oldWorking) }
            showWarnings(opened.warnings)
            return next
        } catch {
            _ = Alerts.ask(biN("Không tải lại được dự án .pbip", "Couldn't reload the .pbip project"), "\(error)", buttons: [tr(.close)], style: .warning)
            return nil
        }
    }

    /// Báo những phần của dự án BI Pro chưa áp dụng hay chưa nạp được khi mở (review 2026-12-08 #7). Tệp TMDL có phần chưa áp dụng
    /// được thì khi lưu BI Pro giữ nguyên chữ của dự án.
    static func showPBIPOpenWarnings(_ warnings: [String]) {
        guard !warnings.isEmpty else { return }
        _ = Alerts.ask(bi("Một số phần của dự án chưa áp dụng được", "Some parts of the project couldn't be applied"),
                       warnings.map { "• \($0)" }.joined(separator: "\n") + "\n\n"
                           + bi("Khi lưu, BI Pro giữ nguyên các tệp TMDL này như trong dự án.", "When saving, BI Pro keeps these TMDL files as they are in the project."),
                       buttons: [tr(.close)], style: .warning, id: AXID.pbipOpenWarnings, buttonIDs: ["close"])
    }

    static func confirmDiscardForPBIPReload() -> Bool {
        Alerts.ask(bi("Áp dụng thay đổi bên ngoài?", "Apply external changes?"),
                   bi("Các thay đổi chưa lưu trong BI Pro sẽ mất.", "Your unsaved changes in BI Pro will be lost."),
                   buttons: [bi("Áp dụng", "Apply"), bi("Huỷ", "Cancel")]) == 0
    }
}

/// Lỗi lưu dự án cần người dùng quyết.
enum PBIPSaveError: Error, Equatable {
    /// Thư mục dự án đã đổi bên ngoài BI Pro từ lần đọc/ghi gần nhất.
    case externalChanges
}

// MARK: - Lưu thành theo kiểu tệp (T043, FR-011)

enum SaveFormat: String, CaseIterable {
    case pbix, pbit, pbip

    @MainActor var label: String {
        switch self {
        case .pbix: bi("Tệp Power BI (.pbix)", "Power BI file (.pbix)")
        case .pbit: bi("Mẫu Power BI (.pbit)", "Power BI template (.pbit)")
        case .pbip: bi("Dự án Power BI (.pbip)", "Power BI project (.pbip)")
        }
    }

    static func of(_ url: URL) -> SaveFormat { SaveFormat(rawValue: url.pathExtension.lowercased()) ?? .pbix }
}

extension DocumentState {
    /// Ghi tài liệu ra `destination` theo `format` (không hộp thoại). `.pbix`: bản sao, tài liệu giữ nguyên trạng thái (Lưu thành
    /// `.pbix` của ứng dụng đi `saveAs()`); `.pbit`: xuất mẫu, tài liệu giữ nguyên trạng thái; `.pbip`: ghi dự án (tài liệu gắn dự án
    /// thì gắn sang dự án mới).
    func write(as format: SaveFormat, to destination: URL) throws {
        if DocumentSaver.isReadOnlyOriginal(destination, roots: DocumentSaver.defaultReadOnlyRoots()) { throw SaveError.readOnlyOriginal(destination) }
        guard !Self.isWorkingFolder(destination) else {
            throw WriteError.invalid(lt("không lưu vào thư mục tạm của dự án đang mở", "can't save into the temporary folder of the open project"))
        }
        switch format {
        case .pbix:
            // Ghi bản sao có thay đổi đang sửa; tệp của tài liệu chưa được ghi nên không đánh dấu đã lưu (review 2026-12-08 #10).
            guard destination.standardizedFileURL != fileURL?.standardizedFileURL else {
                throw WriteError.invalid(lt("bản sao phải ở chỗ khác tệp đang mở", "the copy must go somewhere other than the open file"))
            }
            try PBIXWriter.write(try currentPBIXBytes(), to: destination, backup: .directory(DocumentSaver.defaultBackupDirectory()))
        case .pbit:
            let data = try currentPBIXBytes()
            let built = try Workspace(data: data)
            let package = try PBITWriter.exportFromPBIX(archive: built.pbix.archive, metadata: built.metadata)
            try PBITWriter.write(package, to: destination)
        case .pbip:
            try saveToPBIPProject(at: destination)
        }
    }
}
