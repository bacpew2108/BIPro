// Phase P Hướng C (P3-01): Đọc & đóng gói tệp Power BI Custom Visual (`.pbiviz` ZIP) thuần Swift.
import Foundation

public struct PBIVizDataRole: Codable, Equatable, Sendable {
    public var name: String
    public var displayName: String
    public var kind: String

    public init(name: String, displayName: String, kind: String = "GroupingOrMeasure") {
        self.name = name
        self.displayName = displayName
        self.kind = kind
    }
}

public struct PBIVizPackage: Equatable, Sendable {
    public var guid: String
    public var name: String
    public var displayName: String
    public var version: String
    public var author: String?
    public var iconBase64: String?
    public var javascript: String
    public var css: String
    public var dataRoles: [PBIVizDataRole]

    public init(
        guid: String,
        name: String,
        displayName: String,
        version: String = "1.0.0",
        author: String? = nil,
        iconBase64: String? = nil,
        javascript: String,
        css: String = "",
        dataRoles: [PBIVizDataRole] = []
    ) {
        self.guid = guid
        self.name = name
        self.displayName = displayName
        self.version = version
        self.author = author
        self.iconBase64 = iconBase64
        self.javascript = javascript
        self.css = css
        self.dataRoles = dataRoles
    }
}

public enum PBIVizReader {
    /// Giải nén và đọc tệp `.pbiviz` (gói ZIP chứa `package.json` và `resources/<guid>.pbiviz.json`).
    public static func read(url: URL) throws -> PBIVizPackage {
        try read(data: Data(contentsOf: url))
    }

    public static func read(data: Data) throws -> PBIVizPackage {
        let archive = try ZipArchive(data: data)
        guard let pbivizEntry = archive.entries.first(where: { $0.path.lowercased().hasSuffix(".pbiviz.json") }) else {
            throw WriteError.invalid("Not a valid .pbiviz package: missing resources/*.pbiviz.json")
        }
        let pbivizBytes = try archive.read(pbivizEntry)
        guard let root = try JSONSerialization.jsonObject(with: pbivizBytes) as? [String: Any],
              let visual = root["visual"] as? [String: Any],
              let guid = visual["guid"] as? String, !guid.isEmpty else {
            throw WriteError.invalid("Invalid .pbiviz.json: missing visual.guid")
        }

        let name = (visual["name"] as? String) ?? guid
        let displayName = (visual["displayName"] as? String) ?? name
        let version = (visual["version"] as? String) ?? "1.0.0"

        var author: String? = nil
        if let pkgEntry = archive.entry("package.json"),
           let pkgBytes = try? archive.read(pkgEntry),
           let pkgObj = try? JSONSerialization.jsonObject(with: pkgBytes) as? [String: Any],
           let authObj = pkgObj["author"] as? [String: Any] {
            author = authObj["name"] as? String
        }

        let content = (root["content"] as? [String: Any]) ?? [:]
        let js = (content["js"] as? String) ?? ""
        let css = (content["css"] as? String) ?? ""
        let icon = content["iconBase64"] as? String

        var roles: [PBIVizDataRole] = []
        if let caps = root["capabilities"] as? [String: Any],
           let rawRoles = caps["dataRoles"] as? [[String: Any]] {
            for r in rawRoles {
                guard let rName = r["name"] as? String else { continue }
                let disp = (r["displayName"] as? String) ?? rName
                let kind = (r["kind"] as? String) ?? "GroupingOrMeasure"
                roles.append(PBIVizDataRole(name: rName, displayName: disp, kind: kind))
            }
        }

        return PBIVizPackage(
            guid: guid,
            name: name,
            displayName: displayName,
            version: version,
            author: author,
            iconBase64: icon,
            javascript: js,
            css: css,
            dataRoles: roles
        )
    }

    /// Đóng gói một `PBIVizPackage` thành tệp ZIP `.pbiviz` chuẩn (dùng để lưu vào PBIR `Report/CustomVisuals/` và kiểm thử).
    public static func pack(_ pkg: PBIVizPackage) throws -> Data {
        let packageJSON: [String: Any] = [
            "version": pkg.version,
            "author": ["name": pkg.author ?? "BI Pro User"],
            "resources": [
                ["resourceId": "rId0", "sourceType": 5, "file": "resources/\(pkg.guid).pbiviz.json"],
            ],
            "visual": [
                "name": pkg.name,
                "displayName": pkg.displayName,
                "guid": pkg.guid,
                "version": pkg.version,
            ],
        ]
        var contentObj: [String: Any] = [
            "js": pkg.javascript,
            "css": pkg.css,
        ]
        if let icon = pkg.iconBase64 { contentObj["iconBase64"] = icon }
        let pbivizJSON: [String: Any] = [
            "visual": [
                "name": pkg.name,
                "displayName": pkg.displayName,
                "guid": pkg.guid,
                "version": pkg.version,
            ],
            "content": contentObj,
            "capabilities": [
                "dataRoles": pkg.dataRoles.map { ["name": $0.name, "displayName": $0.displayName, "kind": $0.kind] },
            ],
        ]
        let pkgBytes = try JSONSerialization.data(withJSONObject: packageJSON, options: [.sortedKeys])
        let vizBytes = try JSONSerialization.data(withJSONObject: pbivizJSON, options: [.sortedKeys])
        return try ZipWriter.write([
            ("package.json", .bytes(pkgBytes, method: 8)),
            ("resources/\(pkg.guid).pbiviz.json", .bytes(vizBytes, method: 8)),
        ])
    }
}
