// Phase M (Hạng mục 2): Nguồn Web / REST API (`Web.Contents`) thuần Swift, hỗ trợ JSON, CSV, XML và xác thực Keychain (Anonymous / Bearer / API Key / Basic).
// Secret (token / API key / mật khẩu) chỉ đi qua `CredentialVault.web` (Keychain/phiên), không bao giờ ghi plaintext vào `.pbix` hay mã M.

import ColumnStore
import Foundation
import PBIXKit

public enum WebResponseFormat: String, Sendable, Equatable, CaseIterable, Codable {
    case auto
    case json
    case csv
    case xml
}

public enum WebAuthMode: String, Sendable, Equatable, CaseIterable, Codable {
    case anonymous
    case bearer
    case apiKey
    case basic
}

public struct WebAuthConfig: Sendable, Equatable, Codable {
    public var mode: WebAuthMode
    /// Tên header dùng cho `.apiKey` (mặc định `"X-API-Key"`) hoặc tên người dùng cho `.basic`.
    public var keyOrUser: String
    /// Token / API key / mật khẩu — chỉ nằm trong bộ nhớ/Keychain.
    public var secret: String

    public init(mode: WebAuthMode = .anonymous, keyOrUser: String = "", secret: String = "") {
        self.mode = mode
        self.keyOrUser = keyOrUser
        self.secret = secret
    }

    /// Chuyển đổi sang `PostgresCredential` để lưu thống nhất trong `CredentialVault.web` (Keychain macOS).
    public func toVaultCredential() -> PostgresCredential {
        let encodedUser = "\(mode.rawValue)|\(keyOrUser)"
        return PostgresCredential(user: encodedUser, password: secret, allowUnencrypted: true)
    }

    public static func fromVaultCredential(_ cred: PostgresCredential) -> WebAuthConfig {
        let parts = cred.user.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let mode = parts.first.flatMap(WebAuthMode.init(rawValue:)) ?? .anonymous
        let keyOrUser = parts.count > 1 ? parts[1] : ""
        return WebAuthConfig(mode: mode, keyOrUser: keyOrUser, secret: cred.password)
    }

    public func apply(to request: inout URLRequest) {
        switch mode {
        case .anonymous:
            break
        case .bearer:
            if !secret.isEmpty {
                request.setValue("Bearer \(secret)", forHTTPHeaderField: "Authorization")
            }
        case .apiKey:
            let header = keyOrUser.trimmingCharacters(in: .whitespacesAndNewlines)
            let name = header.isEmpty ? "X-API-Key" : header
            if !secret.isEmpty {
                request.setValue(secret, forHTTPHeaderField: name)
            }
        case .basic:
            let raw = "\(keyOrUser):\(secret)"
            let b64 = Data(raw.utf8).base64EncodedString()
            request.setValue("Basic \(b64)", forHTTPHeaderField: "Authorization")
        }
    }
}

public struct WebHTTPResponse: Sendable {
    public let data: Data
    public let statusCode: Int
    public let contentType: String?

    public init(data: Data, statusCode: Int = 200, contentType: String? = nil) {
        self.data = data
        self.statusCode = statusCode
        self.contentType = contentType
    }
}

/// Giao thức tải HTTP có thể thay thế bằng mock trong unit test ngoại tuyến.
public protocol WebTransport: Sendable {
    func fetch(_ request: URLRequest) async throws -> WebHTTPResponse
}

public struct URLSessionWebTransport: WebTransport {
    public static let shared = URLSessionWebTransport()
    public init() {}

    public func fetch(_ request: URLRequest) async throws -> WebHTTPResponse {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 120
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        do {
            let (data, response) = try await session.data(for: request)
            let http = response as? HTTPURLResponse
            let status = http?.statusCode ?? 200
            let ct = http?.value(forHTTPHeaderField: "Content-Type")
            return WebHTTPResponse(data: data, statusCode: status, contentType: ct)
        } catch is CancellationError {
            throw SourceError.cancelled
        } catch let err as URLError where err.code == .cancelled {
            throw SourceError.cancelled
        } catch {
            throw SourceError.unreadable(lt(
                "Không kết nối được tới địa chỉ Web: \(error.localizedDescription)",
                "Couldn't connect to the Web URL: \(error.localizedDescription)"
            ))
        }
    }
}

public struct WebSource: DataSource {
    public let kind: SourceKind = .web
    public let url: URL
    public let headers: [String: String]
    public let format: WebResponseFormat
    public let auth: WebAuthConfig
    public let transport: any WebTransport

    public init(
        url: URL,
        headers: [String: String] = [:],
        format: WebResponseFormat = .auto,
        auth: WebAuthConfig = WebAuthConfig(),
        transport: any WebTransport = URLSessionWebTransport.shared
    ) {
        self.url = url
        self.headers = headers
        self.format = format
        self.auth = auth
        self.transport = transport
    }

    public static func credentialKey(for url: URL) -> String {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return url.absoluteString.lowercased() }
        if let port = url.port { return "\(host):\(port)" }
        return host
    }

    /// Tải payload nhị phân nguyên văn từ URL (dùng bởi cả `WebSource` và `Web.Contents` trong M).
    public func fetchRaw() async throws -> WebHTTPResponse {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw SourceError.unreadable(lt(
                "Địa chỉ Web phải bắt đầu bằng http:// hoặc https://.",
                "The Web URL must start with http:// or https://."
            ))
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("BIPro/1.0", forHTTPHeaderField: "User-Agent")
        for (k, v) in headers {
            request.setValue(v, forHTTPHeaderField: k)
        }
        auth.apply(to: &request)
        let response = try await transport.fetch(request)
        if response.statusCode == 401 || response.statusCode == 403 {
            throw SourceError.authentication(lt(
                "Máy chủ Web từ chối xác thực (HTTP \(response.statusCode)). Hãy kiểm tra token / API key hoặc tài khoản.",
                "The Web server rejected the credentials (HTTP \(response.statusCode)). Check your token, API key, or login."
            ))
        }
        guard (200...299).contains(response.statusCode) else {
            throw SourceError.unreadable(lt(
                "Máy chủ Web trả về lỗi HTTP \(response.statusCode).",
                "The Web server returned HTTP error \(response.statusCode)."
            ))
        }
        guard !response.data.isEmpty else { throw SourceError.empty }
        return response
    }

    public func items() async throws -> [any SourceItem] {
        let response = try await fetchRaw()
        let detected = Self.resolveFormat(requested: format, contentType: response.contentType, url: url, data: response.data)
        let baseName = Self.defaultTableName(for: url)
        return [WebItem(name: baseName, url: url, data: response.data, format: detected)]
    }

    public static func resolveFormat(requested: WebResponseFormat, contentType: String?, url: URL, data: Data) -> WebResponseFormat {
        if requested != .auto { return requested }
        let ct = (contentType ?? "").lowercased()
        if ct.contains("json") { return .json }
        if ct.contains("csv") || ct.contains("tab-separated") { return .csv }
        if ct.contains("xml") { return .xml }
        let ext = url.pathExtension.lowercased()
        if ext == "json" { return .json }
        if ext == "csv" || ext == "tsv" || ext == "txt" { return .csv }
        if ext == "xml" { return .xml }
        // Dò theo ký tự không phải khoảng trắng đầu tiên
        if let first = data.first(where: { $0 != 0x20 && $0 != 0x09 && $0 != 0x0A && $0 != 0x0D && $0 != 0xEF && $0 != 0xBB && $0 != 0xBF }) {
            if first == UInt8(ascii: "{") || first == UInt8(ascii: "[") { return .json }
            if first == UInt8(ascii: "<") { return .xml }
        }
        return .csv
    }

    public static func defaultTableName(for url: URL) -> String {
        let last = url.deletingPathExtension().lastPathComponent
        if !last.isEmpty && last != "/" { return last }
        return url.host ?? "WebData"
    }
}

public struct WebItem: SourceItem {
    public let name: String
    public let kind: SourceItemKind = .file
    public let url: URL
    public let data: Data
    public let format: WebResponseFormat
    public var columns: [SourceColumn]? { nil }
    public var rowCountHint: Int? { nil }

    public init(name: String, url: URL, data: Data, format: WebResponseFormat) {
        self.name = name
        self.url = url
        self.data = data
        self.format = format
    }

    public func preview(limit: Int) async throws -> TableData {
        let full = try await load(progress: nil)
        guard full.rowCount > limit else { return full }
        return try Self.slice(full, limit: limit)
    }

    public func load(progress: SourceProgress?) async throws -> TableData {
        try Task.checkCancellation()
        progress?(0.3)
        let table: TableData
        switch format {
        case .json, .auto:
            table = try Self.parseJSONTable(data)
        case .csv:
            let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("bipro-web-\(UUID().uuidString).csv")
            try data.write(to: tmp)
            defer { try? FileManager.default.removeItem(at: tmp) }
            let items = try await CSVSource(url: tmp).items()
            guard let first = items.first else { throw SourceError.empty }
            table = try await first.load(progress: nil)
        case .xml:
            table = try Self.parseXMLTable(data)
        }
        progress?(1.0)
        return table
    }

    /// Chuyển payload JSON (mảng object, hoặc object bọc mảng như `{"data":[...]}`, hoặc 1 object đơn) thành `TableData`.
    public static func parseJSONTable(_ data: Data) throws -> TableData {
        guard let root = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            throw SourceError.encoding(lt("Nội dung phản hồi không phải JSON hợp lệ.", "The response body isn't valid JSON."))
        }
        let rows: [[String: Any]]
        if let arr = root as? [[String: Any]] {
            rows = arr
        } else if let arr = root as? [Any] {
            rows = arr.map { elem in
                if let dict = elem as? [String: Any] { return dict }
                return ["Value": elem]
            }
        } else if let dict = root as? [String: Any] {
            // Ưu tiên mảng object lớn nhất bên trong (mẫu REST API phổ biến: data/items/results/records/value)
            let preferredKeys = ["data", "items", "results", "records", "value", "rows"]
            if let hitKey = preferredKeys.first(where: { (dict[$0] as? [[String: Any]])?.isEmpty == false }),
               let arr = dict[hitKey] as? [[String: Any]] {
                rows = arr
            } else if let firstArr = dict.values.compactMap({ $0 as? [[String: Any]] }).max(by: { $0.count < $1.count }), !firstArr.isEmpty {
                rows = firstArr
            } else {
                rows = [dict]
            }
        } else {
            rows = [["Value": root]]
        }
        guard !rows.isEmpty else { throw SourceError.empty }
        return try buildTable(fromRecords: rows)
    }

    /// Chuyển tài liệu XML đơn giản (`<root><row><col>val</col>...</row></root>`) thành `TableData` dùng `XMLParser` hệ thống.
    public static func parseXMLTable(_ data: Data) throws -> TableData {
        let delegate = SimpleXMLTableParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        guard parser.parse(), !delegate.rows.isEmpty else {
            throw SourceError.encoding(lt("Không trích được bảng từ tài liệu XML.", "Couldn't extract a table from the XML document."))
        }
        return try buildTable(fromRecords: delegate.rows)
    }

    private static func buildTable(fromRecords records: [[String: Any]]) throws -> TableData {
        var colOrder: [String] = []
        var seen = Set<String>()
        for row in records {
            for key in row.keys.sorted() where seen.insert(key).inserted {
                colOrder.append(key)
            }
        }
        guard !colOrder.isEmpty else { throw SourceError.empty }

        var columns: [TableColumn] = []
        for col in colOrder {
            var allBool = true
            var allInt = true
            var allDouble = true
            var hasNonNull = false
            for row in records {
                guard let val = row[col], !(val is NSNull) else { continue }
                hasNonNull = true
                if let num = val as? NSNumber {
                    if CFGetTypeID(num) == CFBooleanGetTypeID() {
                        allInt = false; allDouble = false
                    } else {
                        allBool = false
                        let d = num.doubleValue
                        if d.rounded() != d || d < Double(Int64.min) || d > Double(Int64.max) {
                            allInt = false
                        }
                    }
                } else {
                    allBool = false; allInt = false; allDouble = false
                }
            }
            if hasNonNull && allBool {
                let vals: [Bool?] = records.map { ($0[col] as? NSNumber).map { $0.boolValue } }
                columns.append(TableColumn(name: col, data: ColumnBuilder.booleans(vals)))
            } else if hasNonNull && allInt {
                let vals: [Int64?] = records.map { ($0[col] as? NSNumber).map { $0.int64Value } }
                columns.append(TableColumn(name: col, data: ColumnBuilder.integers(vals)))
            } else if hasNonNull && allDouble {
                let vals: [Double?] = records.map { ($0[col] as? NSNumber).map { $0.doubleValue } }
                columns.append(TableColumn(name: col, data: ColumnBuilder.doubles(vals)))
            } else {
                let vals: [String?] = records.map { row in
                    guard let val = row[col], !(val is NSNull) else { return nil }
                    if let s = val as? String { return s }
                    if JSONSerialization.isValidJSONObject(val),
                       let jd = try? JSONSerialization.data(withJSONObject: val, options: [.sortedKeys]),
                       let js = String(data: jd, encoding: .utf8) {
                        return js
                    }
                    return String(describing: val)
                }
                columns.append(TableColumn(name: col, data: ColumnBuilder.strings(vals)))
            }
        }
        return try TableData(columns: columns)
    }

    private static func slice(_ table: TableData, limit: Int) throws -> TableData {
        let count = max(0, min(limit, table.rowCount))
        let cols: [TableColumn] = table.columns.map { col in
            switch col.data.type {
            case .integer:
                let vals: [Int64?] = (0..<count).map { if case .integer(let v) = col.data.value(at: $0) { v } else { nil } }
                return TableColumn(name: col.name, data: ColumnBuilder.integers(vals))
            case .currency:
                let vals: [Int64?] = (0..<count).map { if case .currency(let v) = col.data.value(at: $0) { v } else { nil } }
                return TableColumn(name: col.name, data: ColumnBuilder.currency(vals))
            case .double:
                let vals: [Double?] = (0..<count).map { if case .double(let v) = col.data.value(at: $0) { v } else { nil } }
                return TableColumn(name: col.name, data: ColumnBuilder.doubles(vals))
            case .boolean:
                let vals: [Bool?] = (0..<count).map { if case .boolean(let v) = col.data.value(at: $0) { v } else { nil } }
                return TableColumn(name: col.name, data: ColumnBuilder.booleans(vals))
            case .dateTime:
                let vals: [Double?] = (0..<count).map { if case .dateTime(let v) = col.data.value(at: $0) { v } else { nil } }
                return TableColumn(name: col.name, data: ColumnBuilder.dateTimes(vals))
            case .string:
                let vals: [String?] = (0..<count).map { if case .string(let v) = col.data.value(at: $0) { v } else { nil } }
                return TableColumn(name: col.name, data: ColumnBuilder.strings(vals))
            }
        }
        return try TableData(columns: cols)
    }
}

private final class SimpleXMLTableParser: NSObject, XMLParserDelegate {
    var rows: [[String: Any]] = []
    private var depth = 0
    private var currentRow: [String: Any]?
    private var currentField: String?
    private var currentText = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        depth += 1
        if depth == 2 {
            var row: [String: Any] = [:]
            for (k, v) in attributeDict { row["@\(k)"] = v }
            currentRow = row
        } else if depth == 3 {
            currentField = elementName
            currentText = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if depth >= 3, currentField != nil {
            currentText.append(string)
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        if depth == 3, let field = currentField {
            let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
            currentRow?[field] = trimmed
            currentField = nil
            currentText = ""
        } else if depth == 2, let row = currentRow {
            if !row.isEmpty { rows.append(row) }
            currentRow = nil
        }
        depth = max(0, depth - 1)
    }
}
