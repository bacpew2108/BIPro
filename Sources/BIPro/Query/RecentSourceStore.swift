import Connectors
import Foundation
import Observation

/// Một nguồn dữ liệu đã mở gần đây (lưu cục bộ, không lưu mật khẩu).
struct RecentSourceRecord: Codable, Identifiable, Hashable, Sendable {
    let id: String
    let kindRaw: String
    let location: String
    let displayName: String
    var lastUsed: Date

    var kind: SourceKind {
        SourceKind(rawValue: kindRaw) ?? .csv
    }

    init(kind: SourceKind, location: String, displayName: String? = nil, lastUsed: Date = Date()) {
        let sanitized = Self.sanitize(location: location, kind: kind)
        self.kindRaw = kind.rawValue
        self.location = sanitized
        self.id = "\(kind.rawValue)|\(sanitized)"
        self.displayName = displayName ?? Self.makeDisplayName(kind: kind, location: sanitized)
        self.lastUsed = lastUsed
    }

    /// Loại bỏ mật khẩu khỏi chuỗi kết nối trước khi lưu ra đĩa / UserDefaults.
    static func sanitize(location: String, kind: SourceKind) -> String {
        let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
        guard kind == .postgres || kind == .mysql || kind == .sqlServer || kind == .web || kind == .odata else { return trimmed }
        if var components = URLComponents(string: trimmed), components.password != nil {
            components.password = nil
            if let cleaned = components.string { return cleaned }
        }
        // Dạng key=value (`host=... password=...`)
        let parts = trimmed.split(separator: " ").filter { part in
            let lower = part.lowercased()
            return !lower.hasPrefix("password=") && !lower.hasPrefix("pwd=")
        }
        return parts.joined(separator: " ")
    }

    private static func makeDisplayName(kind: SourceKind, location: String) -> String {
        if kind == .postgres || kind == .mysql || kind == .sqlServer {
            let prefix = kind == .postgres ? "PostgreSQL" : (kind == .mysql ? "MySQL" : "SQL Server")
            if let components = URLComponents(string: location), let host = components.host {
                let db = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                return db.isEmpty ? "\(prefix): \(host)" : "\(prefix): \(host)/\(db)"
            }
            return location.isEmpty ? prefix : "\(prefix): \(location)"
        }
        if kind == .web || kind == .odata {
            let prefix = kind == .odata ? "OData" : "Web"
            if let url = URL(string: location), let host = url.host {
                return "\(prefix): \(host)\(url.path)"
            }
            return location.isEmpty ? prefix : location
        }
        let url = URL(fileURLWithPath: location)
        let name = url.lastPathComponent
        return name.isEmpty ? location : name
    }
}

/// Lưu tối đa 15 nguồn dữ liệu đã mở gần đây trong `UserDefaults` (Đợt 1 — L1-02).
@MainActor
@Observable
final class RecentSourceStore {
    static let shared = RecentSourceStore()
    nonisolated static let defaultKey = "bipro.recentSources.v1"
    nonisolated static let maxItems = 15

    private let defaults: UserDefaults
    private let key: String
    private(set) var records: [RecentSourceRecord] = []

    init(defaults: UserDefaults = AppDefaults.store, key: String = RecentSourceStore.defaultKey) {
        self.defaults = defaults
        self.key = key
        self.records = Self.load(from: defaults, key: key)
    }

    func record(kind: SourceKind, location: String, displayName: String? = nil, now: Date = Date()) {
        let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let entry = RecentSourceRecord(kind: kind, location: trimmed, displayName: displayName, lastUsed: now)
        var next = records.filter { $0.id != entry.id }
        next.insert(entry, at: 0)
        if next.count > Self.maxItems {
            next = Array(next.prefix(Self.maxItems))
        }
        records = next
        save()
    }

    func remove(id: String) {
        let before = records.count
        records.removeAll { $0.id == id }
        if records.count != before { save() }
    }

    func clearAll() {
        guard !records.isEmpty else { return }
        records = []
        defaults.removeObject(forKey: key)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(records) else { return }
        defaults.set(data, forKey: key)
    }

    private static func load(from defaults: UserDefaults, key: String) -> [RecentSourceRecord] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([RecentSourceRecord].self, from: data) else {
            return []
        }
        return Array(decoded.prefix(maxItems))
    }
}
