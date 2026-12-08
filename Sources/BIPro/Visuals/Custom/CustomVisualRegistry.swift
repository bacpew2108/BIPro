// Đợt 022 (US1): gói custom visual biết được trong tiến trình, theo guid. Ô trường (`VisualCatalog.wells`, `WellRules`) chỉ có
// `ReportVisual` trong tay nên tra gói ở đây. Guid của gói là duy nhất; nhập lại cùng guid thì gói mới thay gói cũ `[SUY ĐOÁN]`.
import Foundation
import PBIXKit
import Synchronization

enum CustomVisualRegistry {
    private static let packages = Mutex<[String: PBIVizPackage]>([:])

    static func register(_ package: PBIVizPackage) {
        packages.withLock { $0[package.guid] = package }
    }

    static func register<S: Sequence>(_ list: S) where S.Element == PBIVizPackage {
        packages.withLock { store in for p in list { store[p.guid] = p } }
    }

    static func package(_ guid: String) -> PBIVizPackage? {
        packages.withLock { $0[guid] }
    }
}
