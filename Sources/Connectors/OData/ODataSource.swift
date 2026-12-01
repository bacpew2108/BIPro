// Phase O Nhóm 4 (O4-02): Nguồn dữ liệu OData Feed (v3 & v4) thuần Swift (`OData.Feed`).
// Hỗ trợ phân tích `$metadata` EDMX XML (`Foundation.XMLParser`), đọc JSON `value` / `d.results` và tự động phân trang `@odata.nextLink` / `d.__next`.
import ColumnStore
import Foundation
import PBIXKit

public struct ODataEntitySet: Sendable, Equatable, Identifiable {
    public var id: String { name }
    public let name: String
    public let entityType: String

    public init(name: String, entityType: String) {
        self.name = name
        self.entityType = entityType
    }
}

public protocol ODataTransport: Sendable {
    func fetch(url: URL, headers: [String: String], auth: WebAuthConfig) async throws -> WebHTTPResponse
}

public struct URLSessionODataTransport: ODataTransport {
    public init() {}

    public func fetch(url: URL, headers: [String: String], auth: WebAuthConfig) async throws -> WebHTTPResponse {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json;odata.metadata=minimal, application/xml;q=0.9", forHTTPHeaderField: "Accept")
        for (k, v) in headers { request.setValue(v, forHTTPHeaderField: k) }
        auth.apply(to: &request)
        let (data, response) = try await URLSession.shared.data(for: request)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 200
        if status == 401 || status == 403 {
            throw SourceError.authentication(lt("Dịch vụ OData yêu cầu xác thực (HTTP \(status)).", "OData service requires authentication (HTTP \(status))."))
        }
        guard (200...299).contains(status) else {
            throw SourceError.unreadable(lt("Dịch vụ OData trả về lỗi HTTP \(status).", "OData service returned HTTP \(status)."))
        }
        return WebHTTPResponse(data: data, statusCode: status, contentType: http?.value(forHTTPHeaderField: "Content-Type"))
    }
}

public struct ODataSource: DataSource, Sendable {
    public let kind: SourceKind = .odata
    public let serviceURL: URL
    public let auth: WebAuthConfig
    public let headers: [String: String]
    public let maxPages: Int
    private let transport: any ODataTransport

    public init(
        serviceURL: URL,
        auth: WebAuthConfig = WebAuthConfig(),
        headers: [String: String] = [:],
        maxPages: Int = 500,
        transport: any ODataTransport = URLSessionODataTransport()
    ) {
        self.serviceURL = serviceURL
        self.auth = auth
        self.headers = headers
        self.maxPages = max(1, maxPages)
        self.transport = transport
    }

    public func listEntitySets() async throws -> [ODataEntitySet] {
        // 1. Thử đọc $metadata XML chuẩn EDMX
        let metadataURL = appendPath("$metadata", to: serviceURL)
        if let metaResp = try? await transport.fetch(url: metadataURL, headers: headers, auth: auth),
           !metaResp.data.isEmpty {
            let parsed = ODataMetadataParser.parse(metaResp.data)
            if !parsed.isEmpty { return parsed }
        }
        // 2. Fallback: đọc service document JSON (OData v4 `{ "value": [{ "name": ..., "url": ... }] }`)
        let docResp = try await transport.fetch(url: serviceURL, headers: headers, auth: auth)
        if let obj = try? JSONSerialization.jsonObject(with: docResp.data) as? [String: Any],
           let list = obj["value"] as? [[String: Any]] {
            let sets = list.compactMap { item -> ODataEntitySet? in
                guard let name = item["name"] as? String else { return nil }
                let kind = (item["kind"] as? String) ?? "EntitySet"
                return ODataEntitySet(name: name, entityType: kind)
            }
            if !sets.isEmpty { return sets }
        }
        // 3. Nếu URL trỏ thẳng vào 1 entity set trả mảng `value`
        return [ODataEntitySet(name: serviceURL.lastPathComponent.isEmpty ? "Feed" : serviceURL.lastPathComponent, entityType: "EntitySet")]
    }

    public func items() async throws -> [any SourceItem] {
        let sets = try await listEntitySets()
        return sets.map { entitySet in
            ODataSourceItem(
                name: entitySet.name,
                entityURL: entitySet.name == serviceURL.lastPathComponent ? serviceURL : appendPath(entitySet.name, to: serviceURL),
                auth: auth,
                headers: headers,
                maxPages: maxPages,
                transport: transport
            )
        }
    }

    public func fetchEntitySet(_ name: String) async throws -> TableData {
        let url = appendPath(name, to: serviceURL)
        return try await ODataFeedLoader.load(url: url, auth: auth, headers: headers, maxPages: maxPages, limit: nil, transport: transport)
    }

    private func appendPath(_ segment: String, to base: URL) -> URL {
        var str = base.absoluteString
        while str.hasSuffix("/") { str.removeLast() }
        return URL(string: "\(str)/\(segment)") ?? base.appendingPathComponent(segment)
    }
}

public struct ODataSourceItem: SourceItem, Sendable {
    public let name: String
    public let kind: SourceItemKind = .table
    public let columns: [SourceColumn]? = nil
    public let rowCountHint: Int? = nil

    private let entityURL: URL
    private let auth: WebAuthConfig
    private let headers: [String: String]
    private let maxPages: Int
    private let transport: any ODataTransport

    init(name: String, entityURL: URL, auth: WebAuthConfig, headers: [String: String], maxPages: Int, transport: any ODataTransport) {
        self.name = name
        self.entityURL = entityURL
        self.auth = auth
        self.headers = headers
        self.maxPages = maxPages
        self.transport = transport
    }

    public func preview(limit: Int) async throws -> TableData {
        try await ODataFeedLoader.load(url: entityURL, auth: auth, headers: headers, maxPages: min(maxPages, 5), limit: limit, transport: transport)
    }

    public func load(progress: SourceProgress?) async throws -> TableData {
        let table = try await ODataFeedLoader.load(url: entityURL, auth: auth, headers: headers, maxPages: maxPages, limit: nil, transport: transport)
        progress?(1.0)
        return table
    }
}

public enum ODataFeedLoader {
    /// Đọc JSON OData v4 (`value` + `@odata.nextLink`) và OData v3 (`d.results` + `d.__next`) có chặn vòng lặp.
    public static func load(
        url: URL,
        auth: WebAuthConfig,
        headers: [String: String],
        maxPages: Int,
        limit: Int?,
        transport: any ODataTransport
    ) async throws -> TableData {
        var visited = Set<String>()
        var nextURL: URL? = url
        var pageCount = 0
        var records: [[String: Any]] = []

        while let currentURL = nextURL, pageCount < maxPages {
            try Task.checkCancellation()
            let key = currentURL.absoluteString
            guard visited.insert(key).inserted else { break }
            pageCount += 1

            let resp = try await transport.fetch(url: currentURL, headers: headers, auth: auth)
            guard let json = try JSONSerialization.jsonObject(with: resp.data) as? [String: Any] else {
                throw SourceError.unreadable(lt("Phản hồi OData không phải đối tượng JSON hợp lệ.", "OData response is not a valid JSON object."))
            }

            let pageItems: [[String: Any]]
            let nextLinkRaw: String?

            if let v4Items = json["value"] as? [[String: Any]] {
                pageItems = v4Items
                nextLinkRaw = (json["@odata.nextLink"] as? String) ?? (json["odata.nextLink"] as? String)
            } else if let dObj = json["d"] as? [String: Any], let v3Items = dObj["results"] as? [[String: Any]] {
                pageItems = v3Items
                nextLinkRaw = dObj["__next"] as? String
            } else {
                // Single entity object fallback
                pageItems = [json]
                nextLinkRaw = nil
            }

            records.append(contentsOf: pageItems)
            if let limit, records.count >= limit {
                records = Array(records.prefix(limit))
                break
            }
            if let link = nextLinkRaw, !link.isEmpty {
                nextURL = URL(string: link, relativeTo: currentURL)?.absoluteURL
            } else {
                nextURL = nil
            }
        }

        return try buildTable(from: records)
    }

    private static func buildTable(from records: [[String: Any]]) throws -> TableData {
        guard !records.isEmpty else { return try TableData(columns: []) }
        var colOrder: [String] = []
        var colSeen = Set<String>()
        for rec in records {
            for k in rec.keys.sorted() where !k.hasPrefix("@odata.") && k != "__metadata" {
                if colSeen.insert(k).inserted { colOrder.append(k) }
            }
        }
        guard !colOrder.isEmpty else { return try TableData(columns: []) }

        var columns: [TableColumn] = []
        for colName in colOrder {
            var allInt = true
            var allDouble = true
            var allBool = true
            var hasNonNull = false

            for rec in records {
                let raw = rec[colName]
                if raw == nil || raw is NSNull { continue }
                hasNonNull = true
                if let num = raw as? NSNumber {
                    if CFGetTypeID(num) == CFBooleanGetTypeID() {
                        allInt = false; allDouble = false
                    } else {
                        allBool = false
                        let d = num.doubleValue
                        if d.rounded() != d || abs(d) >= Double(Int64.max / 2) { allInt = false }
                    }
                } else {
                    allInt = false; allDouble = false; allBool = false
                }
            }

            let data: ColumnData
            if hasNonNull && allBool {
                let vals: [Bool?] = records.map { ($0[colName] as? NSNumber).map { $0.boolValue } }
                data = ColumnBuilder.booleans(vals)
            } else if hasNonNull && allInt {
                let vals: [Int64?] = records.map { ($0[colName] as? NSNumber).map { $0.int64Value } }
                data = ColumnBuilder.integers(vals)
            } else if hasNonNull && allDouble {
                let vals: [Double?] = records.map { ($0[colName] as? NSNumber).map { $0.doubleValue } }
                data = ColumnBuilder.doubles(vals)
            } else {
                let vals: [String?] = records.map { rec -> String? in
                    guard let raw = rec[colName], !(raw is NSNull) else { return nil }
                    if let s = raw as? String { return s }
                    if let n = raw as? NSNumber { return n.stringValue }
                    if let d = try? JSONSerialization.data(withJSONObject: raw), let s = String(data: d, encoding: .utf8) { return s }
                    return String(describing: raw)
                }
                data = ColumnBuilder.strings(vals)
            }
            columns.append(TableColumn(name: colName, data: data))
        }
        return try TableData(columns: columns)
    }
}

/// Bộ đọc `$metadata` EDMX XML thuần Foundation (`XMLParser`) liệt kê toàn bộ `EntitySet`.
public enum ODataMetadataParser {
    public static func parse(_ xmlData: Data) -> [ODataEntitySet] {
        let delegate = Delegate()
        let parser = XMLParser(data: xmlData)
        parser.delegate = delegate
        parser.parse()
        return delegate.entitySets
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        var entitySets: [ODataEntitySet] = []

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                    qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            let local = elementName.split(separator: ":").last.map(String.init) ?? elementName
            if local == "EntitySet", let name = attributeDict["Name"], !name.isEmpty {
                let entityType = attributeDict["EntityType"] ?? "Entity"
                entitySets.append(ODataEntitySet(name: name, entityType: entityType))
            }
        }
    }
}
