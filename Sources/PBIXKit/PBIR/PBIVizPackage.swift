// Đợt 022 (T016, QUAN-SAT §1): gói Power BI Custom Visual `.pbiviz` (ZIP: `package.json` + `resources/<guid>.pbiviz.json`).
// `rawPbivizJSON` giữ nguyên byte để nhúng vào báo cáo như Desktop (SC-004); `packageJSON` là dạng gọn Desktop ghi vào
// `Report/CustomVisuals/<guid>/package.json` (`vm/cv_file.pbix`).
import Foundation

public enum PBIVizError: Error, Equatable, Sendable, CustomStringConvertible {
    case notZip
    case missingDescriptor
    case invalidGUID
    case emptyScript

    public var description: String {
        switch self {
        case .notZip: lt("Tệp không phải gói .pbiviz (không phải ZIP).", "The file isn't a .pbiviz package (not a ZIP).")
        case .missingDescriptor: lt("Gói thiếu resources/*.pbiviz.json.", "The package has no resources/*.pbiviz.json.")
        case .invalidGUID: lt("Gói có guid rỗng hoặc chứa ký tự ngoài chữ và số.", "The package guid is empty or has characters other than letters and digits.")
        case .emptyScript: lt("Gói không có mã JavaScript.", "The package has no JavaScript code.")
        }
    }
}

public struct PBIVizDataRole: Equatable, Sendable {
    public var name: String
    public var displayName: String
    /// `Grouping`, `Measure` hoặc `GroupingOrMeasure`.
    public var kind: String
    public var description: String?

    public init(name: String, displayName: String, kind: String = "GroupingOrMeasure", description: String? = nil) {
        self.name = name
        self.displayName = displayName
        self.kind = kind
        self.description = description
    }
}

public struct PBIVizMapping: Equatable, Sendable {
    public enum Kind: String, Sendable { case categorical, single, table, matrix, unknown }
    public var kind: Kind
    /// Vai trò làm danh mục (`categories.for.in` / `categories.bind.to`).
    public var categoryRoles: [String]
    /// Vai trò làm giá trị (`values.select[].bind.to|for.in`, `single.role`, `table.rows.select[]`).
    public var valueRoles: [String]
    /// `conditions`: số trường tối đa cho từng vai trò.
    public var maxPerRole: [String: Int]

    public init(kind: Kind, categoryRoles: [String] = [], valueRoles: [String] = [], maxPerRole: [String: Int] = [:]) {
        self.kind = kind
        self.categoryRoles = categoryRoles
        self.valueRoles = valueRoles
        self.maxPerRole = maxPerRole
    }
}

public struct PBIVizCapabilities: Equatable, Sendable {
    public var dataRoles: [PBIVizDataRole]
    public var mappings: [PBIVizMapping]

    public init(dataRoles: [PBIVizDataRole] = [], mappings: [PBIVizMapping] = []) {
        self.dataRoles = dataRoles
        self.mappings = mappings
    }

    public init(json: Data) throws {
        guard let object = try JSONSerialization.jsonObject(with: json) as? [String: Any] else { throw PBIVizError.missingDescriptor }
        self.init(object: object)
    }

    init(object caps: [String: Any]) {
        self.init()
        for r in caps["dataRoles"] as? [[String: Any]] ?? [] {
            guard let name = r["name"] as? String else { continue }
            dataRoles.append(PBIVizDataRole(name: name, displayName: (r["displayName"] as? String) ?? name,
                                            kind: (r["kind"] as? String) ?? "GroupingOrMeasure", description: r["description"] as? String))
        }
        for m in caps["dataViewMappings"] as? [[String: Any]] ?? [] {
            var limits: [String: Int] = [:]
            for condition in m["conditions"] as? [[String: Any]] ?? [] {
                for (role, rule) in condition {
                    if let max = (rule as? [String: Any])?["max"] as? Int { limits[role] = Swift.max(limits[role] ?? 0, max) }
                }
            }
            if let c = m["categorical"] as? [String: Any] {
                mappings.append(PBIVizMapping(kind: .categorical, categoryRoles: Self.roles(c["categories"]),
                                              valueRoles: Self.roles(c["values"]), maxPerRole: limits))
            } else if let s = m["single"] as? [String: Any] {
                mappings.append(PBIVizMapping(kind: .single, valueRoles: [s["role"] as? String].compactMap { $0 }, maxPerRole: limits))
            } else if let t = m["table"] as? [String: Any] {
                mappings.append(PBIVizMapping(kind: .table, valueRoles: Self.roles(t["rows"]), maxPerRole: limits))
            } else if let x = m["matrix"] as? [String: Any] {
                mappings.append(PBIVizMapping(kind: .matrix, categoryRoles: Self.roles(x["rows"]) + Self.roles(x["columns"]),
                                              valueRoles: Self.roles(x["values"]), maxPerRole: limits))
            } else {
                mappings.append(PBIVizMapping(kind: .unknown, maxPerRole: limits))
            }
        }
    }

    /// Tên vai trò trong một khối ánh xạ: `for.in`, `bind.to`, `select[]`, `group.select[]`.
    private static func roles(_ node: Any?) -> [String] {
        guard let node = node as? [String: Any] else { return [] }
        var out: [String] = []
        if let name = (node["for"] as? [String: Any])?["in"] as? String { out.append(name) }
        if let name = (node["bind"] as? [String: Any])?["to"] as? String { out.append(name) }
        for item in node["select"] as? [[String: Any]] ?? [] { out += roles(item) }
        if let group = node["group"] { out += roles(group) }
        var seen = Set<String>()
        return out.filter { seen.insert($0).inserted }
    }
}

public struct PBIVizPackage: Equatable, Sendable {
    public var guid: String
    public var name: String
    public var displayName: String
    public var version: String
    public var author: String?
    public var apiVersion: String?
    public var iconBase64: String?
    public var javascript: String
    public var css: String
    public var capabilities: PBIVizCapabilities
    /// Byte gốc của `resources/<guid>.pbiviz.json`.
    public var rawPbivizJSON: Data
    /// `package.json` dạng Desktop ghi vào báo cáo.
    public var packageJSON: Data

    public var dataRoles: [PBIVizDataRole] { capabilities.dataRoles }
    /// Phần đầu của mapping đầu tiên: kiểu dữ liệu gửi cho visual.
    public var primaryMapping: PBIVizMapping? { capabilities.mappings.first }
}

public enum PBIVizReader {
    public static func read(url: URL) throws -> PBIVizPackage {
        try read(data: Data(contentsOf: url))
    }

    /// Đọc gói `.pbiviz`. Kiểm: là ZIP; có đúng một `*.pbiviz.json`; `visual.guid` không rỗng, chỉ gồm chữ/số; `content.js` không rỗng.
    public static func read(data: Data) throws -> PBIVizPackage {
        guard let archive = try? ZipArchive(data: data) else { throw PBIVizError.notZip }
        let descriptors = archive.entries.filter { $0.path.lowercased().hasSuffix(".pbiviz.json") }
        guard descriptors.count == 1, let descriptor = descriptors.first else { throw PBIVizError.missingDescriptor }
        let raw = try archive.read(descriptor)
        let packageJSON = archive.entry("package.json").flatMap { try? archive.read($0) }
        return try package(pbivizJSON: raw, packageJSON: packageJSON)
    }

    /// Gói từ hai phần đã nhúng trong báo cáo (`Report/CustomVisuals/<guid>/…`) hoặc từ gói `.pbiviz`.
    public static func package(pbivizJSON raw: Data, packageJSON: Data?) throws -> PBIVizPackage {
        guard let root = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any],
              let visual = root["visual"] as? [String: Any] else { throw PBIVizError.missingDescriptor }
        guard let guid = visual["guid"] as? String, !guid.isEmpty, guid.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            throw PBIVizError.invalidGUID
        }
        let content = root["content"] as? [String: Any] ?? [:]
        let js = content["js"] as? String ?? ""
        guard !js.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PBIVizError.emptyScript }
        let name = visual["name"] as? String ?? guid
        let packageObject = packageJSON.flatMap { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        let author = ((packageObject?["author"] ?? root["author"]) as? [String: Any])?["name"] as? String
        return PBIVizPackage(
            guid: guid, name: name, displayName: visual["displayName"] as? String ?? name,
            version: visual["version"] as? String ?? "1.0.0", author: author, apiVersion: root["apiVersion"] as? String,
            iconBase64: content["iconBase64"] as? String, javascript: js, css: content["css"] as? String ?? "",
            capabilities: PBIVizCapabilities(object: root["capabilities"] as? [String: Any] ?? [:]),
            rawPbivizJSON: raw,
            packageJSON: desktopPackageJSON(packageObject ?? defaultPackageObject(guid: guid, visual: visual, root: root)))
    }

    /// `package.json` như Desktop 2.160 ghi (`cv_file.pbix`): JSON gọn, khoá theo thứ tự cố định, `visual` sắp lại
    /// (guid, name, displayName, version, description, supportUrl, gitHubUrl, visualClassName). Khoá lạ để cuối theo bảng chữ.
    static func desktopPackageJSON(_ object: [String: Any]) -> Data {
        let order: [String: [String]] = [
            "": ["version", "author", "resources", "visual", "metadata"],
            "author": ["name", "email"],
            "resources": ["resourceId", "sourceType", "file"],
            "visual": ["guid", "name", "displayName", "version", "description", "supportUrl", "gitHubUrl", "visualClassName"],
        ]
        func encode(_ value: Any, key: String) -> String {
            switch value {
            case let dict as [String: Any]:
                let wanted = order[key] ?? []
                let keys = wanted.filter { dict[$0] != nil } + dict.keys.filter { !wanted.contains($0) }.sorted()
                return "{" + keys.map { k in scalar(k) + ":" + encode(dict[k]!, key: key.isEmpty ? k : (key == "resources" ? key : k)) }.joined(separator: ",") + "}"
            case let array as [Any]:
                return "[" + array.map { encode($0, key: key) }.joined(separator: ",") + "]"
            default:
                return scalar(value)
            }
        }
        func scalar(_ value: Any) -> String {
            guard let data = try? JSONSerialization.data(withJSONObject: value, options: [.fragmentsAllowed, .withoutEscapingSlashes]) else { return "null" }
            return String(decoding: data, as: UTF8.self)
        }
        return Data(encode(object, key: "").utf8)
    }

    private static func defaultPackageObject(guid: String, visual: [String: Any], root: [String: Any]) -> [String: Any] {
        [
            "version": visual["version"] as? String ?? "1.0.0",
            "author": root["author"] as? [String: Any] ?? [:],
            "resources": [["resourceId": "rId0", "sourceType": 5, "file": "resources/\(guid).pbiviz.json"]],
            "visual": visual,
            "metadata": ["pbivizjson": ["resourceId": "rId0"]],
        ]
    }
}
