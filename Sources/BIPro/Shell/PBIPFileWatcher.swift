// Đợt 022 (T041, research R9, SC-006): theo dõi thay đổi ngoài trong thư mục dự án `.pbip` bằng FSEvents (theo tệp, cả cây thư mục).
// Bỏ `.pbi/`, `.git/`, tệp ẩn. Sự kiện chỉ là gợi ý: tài liệu so vân tay (kích thước + SHA-256 nội dung) với lần ghi gần nhất để
// biết có thay đổi thật không, nên lần lưu của chính BI Pro không bật banner.
// specs/023 (research R7): theo dõi thêm thư mục mô hình dùng chung khi `definition.pbir` trỏ ra ngoài thư mục dự án.
import CoreServices
import CryptoKit
import Foundation
import PBIXKit

@MainActor
final class PBIPFileWatcher {
    private let rootURLs: [URL]
    private let latency: TimeInterval
    private let onChange: @MainActor ([String]) -> Void
    private var stream: FSEventStreamRef?

    /// `rootURLs`: thư mục dự án, và thư mục mô hình dùng chung nếu có. Đường dẫn báo về là tương đối với thư mục chứa nó.
    init(rootURLs: [URL], latency: TimeInterval = 1, onChange: @escaping @MainActor ([String]) -> Void) {
        self.rootURLs = rootURLs.map { $0.standardizedFileURL.resolvingSymlinksInPath() }
        self.latency = latency
        self.onChange = onChange
    }

    convenience init(rootURL: URL, latency: TimeInterval = 1, onChange: @escaping @MainActor ([String]) -> Void) {
        self.init(rootURLs: [rootURL], latency: latency, onChange: onChange)
    }

    func start() {
        stop()
        var context = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let watcher = Unmanaged<PBIPFileWatcher>.fromOpaque(info).takeUnretainedValue()
            let list = (unsafeBitCast(paths, to: NSArray.self) as? [String]) ?? []
            MainActor.assumeIsolated { watcher.receive(Array(list.prefix(count))) }
        }
        let flags = UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagUseCFTypes)
        guard let created = FSEventStreamCreate(kCFAllocatorDefault, callback, &context, rootURLs.map(\.path) as CFArray,
                                                FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency, flags) else { return }
        FSEventStreamSetDispatchQueue(created, DispatchQueue.main)
        FSEventStreamStart(created)
        stream = created
    }

    func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    isolated deinit { stop() }

    private func receive(_ paths: [String]) {
        let relevant = paths.compactMap { raw -> String? in
            let path = URL(fileURLWithPath: raw).standardizedFileURL.resolvingSymlinksInPath().path
            guard let base = rootURLs.map(\.path).first(where: { path.hasPrefix($0 + "/") }) else { return nil }
            let rel = String(path.dropFirst(base.count + 1))
            return PBIPFingerprint.isTracked(rel) ? rel : nil
        }
        if !relevant.isEmpty { onChange(relevant) }
    }
}

/// Vân tay thư mục dự án: đường dẫn tương đối → kích thước, thời điểm sửa, SHA-256. So bằng theo kích thước và SHA-256.
struct PBIPFingerprint: Equatable, Sendable {
    struct Entry: Sendable {
        var size: Int
        var modified: Date
        var sha256: String
    }

    var files: [String: Entry]

    static func == (a: PBIPFingerprint, b: PBIPFingerprint) -> Bool {
        a.files.count == b.files.count && a.files.allSatisfy { key, entry in
            b.files[key].map { $0.size == entry.size && $0.sha256 == entry.sha256 } ?? false
        }
    }

    /// Tệp được theo dõi: không nằm trong thư mục ẩn, không phải tệp ẩn (`.pbi/`, `.git/`, `.platform`, `.DS_Store`…).
    static func isTracked(_ rel: String) -> Bool {
        !rel.split(separator: "/").contains { $0.hasPrefix(".") }
    }

    /// Phạm vi của một dự án: tệp `.pbip` và hai thư mục báo cáo/mô hình (tương đối với thư mục gốc). Tệp khác trong cùng thư mục
    /// (README, dự án khác, kho Git) không làm bật banner và không bị băm.
    static func scope(for project: PBIPProject, pbipURL: URL) -> [String] {
        [pbipURL.lastPathComponent, project.reportFolder + "/", project.modelFolder + "/"]
    }

    /// Một gốc cần chụp: thư mục, phạm vi (như `take(root:previous:scope:)`), nhãn gắn trước khoá để tệp của các gốc không trùng.
    typealias Root = (url: URL, scope: [String]?, label: String)

    /// Nhãn khoá của mô hình dùng chung ngoài thư mục dự án.
    static let externalModelLabel = "<model>/"

    /// Thư mục mô hình khi `definition.pbir` trỏ ra ngoài thư mục dự án (đọc như `PBIPWriter`), nếu có.
    static func externalModelURL(for project: PBIPProject, pbipURL: URL) -> URL? {
        guard project.modelPath == nil, let reference = project.externalModelReference else { return nil }
        return pbipURL.deletingLastPathComponent().appendingPathComponent(project.reportFolder, isDirectory: true)
            .appendingPathComponent(reference, isDirectory: true).standardizedFileURL
    }

    /// Các gốc của một dự án: thư mục dự án theo `scope(for:pbipURL:)`, cộng mô hình dùng chung (TMDL dưới `definition/` và
    /// `definition.pbism`; tệp khác cạnh mô hình không tính, FR-010).
    static func scopes(for project: PBIPProject, pbipURL: URL) -> [Root] {
        var out: [Root] = [(pbipURL.deletingLastPathComponent(), scope(for: project, pbipURL: pbipURL), "")]
        if let model = externalModelURL(for: project, pbipURL: pbipURL) {
            out.append((model, ["definition/", "definition.pbism"], externalModelLabel))
        }
        return out
    }

    /// Chụp nhiều gốc; khoá của mỗi gốc mang nhãn của nó.
    static func take(roots: [Root], previous: PBIPFingerprint? = nil) -> PBIPFingerprint {
        var files: [String: Entry] = [:]
        for root in roots {
            let prior = previous.map { previous in
                PBIPFingerprint(files: Dictionary(uniqueKeysWithValues: previous.files.compactMap { key, entry -> (String, Entry)? in
                    if root.label.isEmpty { return key.hasPrefix(externalModelLabel) ? nil : (key, entry) }
                    return key.hasPrefix(root.label) ? (String(key.dropFirst(root.label.count)), entry) : nil
                }))
            }
            for (key, entry) in take(root: root.url, previous: prior, scope: root.scope).files { files[root.label + key] = entry }
        }
        return PBIPFingerprint(files: files)
    }

    /// `previous`: dùng lại SHA-256 của tệp cùng kích thước và thời điểm sửa. `scope`: chỉ tệp trùng một mục (tên tệp, hoặc tiền tố
    /// thư mục kết thúc bằng `/`); nil = cả thư mục.
    static func take(root: URL, previous: PBIPFingerprint? = nil, scope: [String]? = nil) -> PBIPFingerprint {
        let base = root.standardizedFileURL.resolvingSymlinksInPath()
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]
        var files: [String: Entry] = [:]
        // Có phạm vi thì chỉ duyệt các mục trong phạm vi (không duyệt cả thư mục gốc, có thể là kho lớn).
        var urls: [URL] = []
        if let scope {
            for item in scope {
                let url = base.appendingPathComponent(item)
                if item.hasSuffix("/") {
                    if let e = FileManager.default.enumerator(at: url, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) {
                        urls += e.compactMap { $0 as? URL }
                    }
                } else {
                    urls.append(url)
                }
            }
        } else if let e = FileManager.default.enumerator(at: base, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) {
            urls = e.compactMap { $0 as? URL }
        }
        for url in urls {
            guard let values = try? url.resourceValues(forKeys: Set(keys)), values.isRegularFile == true else { continue }
            let path = url.standardizedFileURL.resolvingSymlinksInPath().path
            guard path.hasPrefix(base.path + "/") else { continue }
            let rel = String(path.dropFirst(base.path.count + 1))
            guard isTracked(rel) else { continue }
            if let scope, !scope.contains(where: { $0.hasSuffix("/") ? rel.hasPrefix($0) : rel == $0 }) { continue }
            let size = values.fileSize ?? 0, modified = values.contentModificationDate ?? .distantPast
            if let old = previous?.files[rel], old.size == size, old.modified == modified {
                files[rel] = old
            } else if let data = try? Data(contentsOf: url) {
                files[rel] = Entry(size: size, modified: modified, sha256: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined())
            }
        }
        return PBIPFingerprint(files: files)
    }
}
