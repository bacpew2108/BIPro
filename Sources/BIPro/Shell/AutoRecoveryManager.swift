// Phase O Nhóm 2 (O2-01): Quản lý tự động sao lưu nháp & khôi phục sau tắt đột ngột (AutoRecovery).
// Lưu atomic vào `~/Library/Application Support/BIPro/AutoRecovery/`, tuyệt đối không lưu mật khẩu hay token.
import Foundation

public struct AutoRecoveryEntry: Identifiable, Codable, Equatable, Sendable {
    public let documentID: UUID
    public let displayName: String
    public let originalPath: String?
    public let savedAt: Date
    public let snapshotFilename: String

    public var id: UUID { documentID }

    public init(documentID: UUID, displayName: String, originalPath: String?, savedAt: Date, snapshotFilename: String) {
        self.documentID = documentID
        self.displayName = displayName
        self.originalPath = originalPath
        self.savedAt = savedAt
        self.snapshotFilename = snapshotFilename
    }
}

@MainActor
public final class AutoRecoveryManager {
    public static let shared = AutoRecoveryManager()

    public let directoryURL: URL

    public init(directoryURL: URL? = nil) {
        if let directoryURL {
            self.directoryURL = directoryURL
        } else {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            self.directoryURL = appSupport
                .appendingPathComponent("BIPro", isDirectory: true)
                .appendingPathComponent("AutoRecovery", isDirectory: true)
        }
    }

    private func metadataURL(for documentID: UUID) -> URL {
        directoryURL.appendingPathComponent("\(documentID.uuidString).recovery.json")
    }

    public func snapshotURL(for entry: AutoRecoveryEntry) -> URL {
        directoryURL.appendingPathComponent(entry.snapshotFilename)
    }

    /// Ghi bản nháp khôi phục atomic. Lỗi ghi không làm sập phiên làm việc chính.
    @discardableResult
    public func saveSnapshot(
        documentID: UUID,
        displayName: String,
        originalURL: URL?,
        data: Data,
        now: Date = Date()
    ) -> AutoRecoveryEntry? {
        do {
            try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            let snapFile = "\(documentID.uuidString).pbix"
            let snapURL = directoryURL.appendingPathComponent(snapFile)
            try data.write(to: snapURL, options: .atomic)

            let entry = AutoRecoveryEntry(
                documentID: documentID,
                displayName: displayName,
                originalPath: originalURL?.path,
                savedAt: now,
                snapshotFilename: snapFile
            )
            let metaData = try JSONEncoder().encode(entry)
            try metaData.write(to: metadataURL(for: documentID), options: .atomic)
            return entry
        } catch {
            return nil
        }
    }

    /// Xoá bản nháp khi người dùng đã lưu sạch hoặc đóng tài liệu bình thường.
    public func clearSnapshot(documentID: UUID) {
        let metaURL = metadataURL(for: documentID)
        if let data = try? Data(contentsOf: metaURL),
           let entry = try? JSONDecoder().decode(AutoRecoveryEntry.self, from: data) {
            try? FileManager.default.removeItem(at: snapshotURL(for: entry))
        } else {
            try? FileManager.default.removeItem(at: directoryURL.appendingPathComponent("\(documentID.uuidString).pbix"))
        }
        try? FileManager.default.removeItem(at: metaURL)
    }

    /// Liệt kê các bản nháp khôi phục còn tồn tại (sắp mới nhất trước).
    public func pendingRecoveries() -> [AutoRecoveryEntry] {
        guard let files = try? FileManager.default.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil) else {
            return []
        }
        var results: [AutoRecoveryEntry] = []
        for file in files where file.lastPathComponent.hasSuffix(".recovery.json") {
            guard let data = try? Data(contentsOf: file),
                  let entry = try? JSONDecoder().decode(AutoRecoveryEntry.self, from: data),
                  FileManager.default.fileExists(atPath: snapshotURL(for: entry).path) else { continue }
            results.append(entry)
        }
        return results.sorted { $0.savedAt > $1.savedAt }
    }

    public func clearAll() {
        for entry in pendingRecoveries() {
            clearSnapshot(documentID: entry.documentID)
        }
    }
}
