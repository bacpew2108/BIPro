// Phase P Hướng C (P3-03): Theo dõi thay đổi tệp bên ngoài (Git / editor) trên thư mục dự án `.pbip` bằng DispatchSource thuần macOS.
import Darwin
import Foundation

@MainActor
final class PBIPFileWatcher {
    private var sources: [DispatchSourceFileSystemObject] = []
    private var debounceWork: DispatchWorkItem?
    private let debounceSeconds: TimeInterval
    private let onExternalChange: @MainActor () -> Void

    init(debounceSeconds: TimeInterval = 0.3, onExternalChange: @escaping @MainActor () -> Void) {
        self.debounceSeconds = debounceSeconds
        self.onExternalChange = onExternalChange
    }

    func watch(pbipFileURL: URL) {
        stop()
        let rootDir = pbipFileURL.deletingLastPathComponent()
        let baseName = pbipFileURL.deletingPathExtension().lastPathComponent
        let candidateDirs: [URL] = [
            rootDir,
            rootDir.appendingPathComponent("\(baseName).Report/definition", isDirectory: true),
            rootDir.appendingPathComponent("\(baseName).Report/definition/pages", isDirectory: true),
            rootDir.appendingPathComponent("\(baseName).SemanticModel/definition", isDirectory: true),
            rootDir.appendingPathComponent("\(baseName).SemanticModel/definition/tables", isDirectory: true),
        ]

        let fm = FileManager.default
        for dir in candidateDirs where fm.fileExists(atPath: dir.path) {
            addDirectorySource(at: dir)
        }
    }

    func stop() {
        debounceWork?.cancel()
        debounceWork = nil
        for src in sources {
            src.cancel()
        }
        sources.removeAll()
    }

    deinit {
        for src in sources {
            src.cancel()
        }
    }

    private func addDirectorySource(at url: URL) {
        let fd = Darwin.open(url.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename, .extend, .attrib],
            queue: DispatchQueue.main
        )
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                self?.scheduleNotify()
            }
        }
        source.setCancelHandler {
            Darwin.close(fd)
        }
        source.resume()
        sources.append(source)
    }

    private func scheduleNotify() {
        debounceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                self?.onExternalChange()
            }
        }
        debounceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + debounceSeconds, execute: work)
    }
}
