import Foundation
import PBIXKit
import Testing
@testable import BIPro

@Suite("Phase P Hướng C — .pbip Native Save & File Watcher (P3-03)")
struct PBIPNativeWorkflowTests {
    @Test @MainActor func savesDirectlyToAttachedPBIPProjectFolder() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("bipro-pbip-native-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let blank = try NewDocument.blank()
        let ws = try Workspace(data: blank)
        let state = DocumentState(workspace: ws, fileName: "GitDemo.pbix")
        state.mode = .report
        state.editMode = true

        let pbipURL = dir.appendingPathComponent("GitDemo.pbip")
        state.attachPBIPProject(url: pbipURL)
        _ = state.insertVisual("card")

        try state.saveToPBIPProject()
        #expect(FileManager.default.fileExists(atPath: pbipURL.path))
        #expect(state.pbipHasExternalChanges == false)

        let loaded = try PBIPReader.read(pbipFileURL: pbipURL)
        #expect(loaded.name == "GitDemo")
        #expect(loaded.reportFiles.keys.contains { $0.contains("visual.json") })

        state.pbipWatcher?.stop()
    }
}
