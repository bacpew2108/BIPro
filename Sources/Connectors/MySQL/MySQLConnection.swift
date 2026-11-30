// Phase M (Hạng mục 2): Kết nối MySQL / MariaDB theo giao thức Client/Server Protocol v10 thuần Swift (zero external dependencies).
// Hỗ trợ nâng cấp TLS (SSLRequest -> URLSessionStreamTask.startSecureConnection), xác thực `mysql_native_password` (SHA-1)
// và `caching_sha2_password` (SHA-256), COM_QUERY, Length-Encoded Int/String, ColumnDefinition41, Text Resultset Row.

import ColumnStore
import CryptoKit
import Foundation
import PBIXKit

public struct MySQLAddress: Sendable, Equatable, Hashable {
    public let server: String
    public let database: String

    public init(server: String, database: String) {
        self.server = server.trimmingCharacters(in: .whitespaces)
        self.database = database.trimmingCharacters(in: .whitespaces)
    }

    public init?(location: String) {
        guard let cut = location.lastIndex(of: ";") else { return nil }
        self.init(server: String(location[..<cut]), database: String(location[location.index(after: cut)...]))
    }

    public var location: String { "\(server);\(database)" }

    public var host: String {
        if server.hasPrefix("["), let end = server.firstIndex(of: "]") {
            return String(server[server.index(after: server.startIndex)..<end])
        }
        if server.filter({ $0 == ":" }).count == 1, let colon = server.firstIndex(of: ":") {
            return String(server[..<colon])
        }
        return server
    }

    public var port: Int {
        if let colon = server.lastIndex(of: ":"), server.filter({ $0 == ":" }).count == 1 || server.hasPrefix("["),
           let value = Int(server[server.index(after: colon)...]) {
            return value
        }
        return 3306
    }
}

public struct MySQLColumnDef: Sendable, Equatable {
    public let name: String
    public let fieldType: UInt8
    public let flags: UInt16
    public let decimals: UInt8

    public init(name: String, fieldType: UInt8, flags: UInt16 = 0, decimals: UInt8 = 0) {
        self.name = name
        self.fieldType = fieldType
        self.flags = flags
        self.decimals = decimals
    }
}

public struct MySQLHandshakeV10: Sendable, Equatable {
    public let serverVersion: String
    public let connectionID: UInt32
    public let capabilityFlags: UInt32
    public let authPluginData: [UInt8]
    public let authPluginName: String
}

/// Các hàm thuần Swift mã hoá/giải mã gói tin MySQL Protocol v10 (tách riêng để unit test độc lập 100%).
public enum MySQLProtocol {
    // Capability flags chuẩn MySQL Protocol v10
    public static let clientLongPassword: UInt32 = 0x0000_0001
    public static let clientLongFlag: UInt32 = 0x0000_0004
    public static let clientConnectWithDB: UInt32 = 0x0000_0008
    public static let clientProtocol41: UInt32 = 0x0000_0200
    public static let clientSSL: UInt32 = 0x0000_0800
    public static let clientTransactions: UInt32 = 0x0000_2000
    public static let clientSecureConnection: UInt32 = 0x0000_8000
    public static let clientPluginAuth: UInt32 = 0x0008_0000
    public static let clientDeprecateEOF: UInt32 = 0x0100_0000

    public static func framePacket(payload: [UInt8], sequence: UInt8) -> [UInt8] {
        let len = payload.count
        var out: [UInt8] = [
            UInt8(len & 0xFF),
            UInt8((len >> 8) & 0xFF),
            UInt8((len >> 16) & 0xFF),
            sequence,
        ]
        out.append(contentsOf: payload)
        return out
    }

    public static func parseHandshake(_ payload: [UInt8]) throws -> MySQLHandshakeV10 {
        guard payload.count > 10 else {
            throw SourceError.unreadable(lt("Gói bắt tay MySQL quá ngắn.", "MySQL handshake packet is too short."))
        }
        guard payload[0] == 10 else {
            throw SourceError.unsupported(lt("Chỉ hỗ trợ giao thức MySQL v10 (nhận v\(payload[0])).", "Only MySQL protocol v10 is supported (received v\(payload[0]))."))
        }
        var i = 1
        let verStart = i
        while i < payload.count && payload[i] != 0 { i += 1 }
        let version = String(decoding: payload[verStart..<i], as: UTF8.self)
        i += 1
        guard i + 4 + 8 + 1 + 2 <= payload.count else {
            throw SourceError.unreadable(lt("Gói bắt tay MySQL không hợp lệ.", "Invalid MySQL handshake packet."))
        }
        let connID = readUInt32LE(payload, at: i); i += 4
        var authData = Array(payload[i..<(i + 8)]); i += 8
        i += 1 // filler 0x00
        let capLow = UInt32(readUInt16LE(payload, at: i)); i += 2
        var caps = capLow
        var authLen = 0
        if i < payload.count {
            i += 1 // charset
            if i + 2 <= payload.count { i += 2 } // status flags
            if i + 2 <= payload.count {
                let capHigh = UInt32(readUInt16LE(payload, at: i)); i += 2
                caps |= (capHigh << 16)
            }
            if i < payload.count {
                authLen = Int(payload[i]); i += 1
            }
            if i + 10 <= payload.count { i += 10 } // reserved
            if (caps & clientSecureConnection) != 0 {
                let remain = max(13, authLen - 8)
                if i + remain <= payload.count {
                    let part2 = Array(payload[i..<(i + remain)])
                    // Bỏ byte NUL kết thúc nếu có (scramble chuẩn 20 byte)
                    authData.append(contentsOf: part2.prefix(12))
                    i += remain
                }
            }
        }
        var pluginName = "mysql_native_password"
        if (caps & clientPluginAuth) != 0, i < payload.count {
            let pStart = i
            while i < payload.count && payload[i] != 0 { i += 1 }
            let raw = String(decoding: payload[pStart..<i], as: UTF8.self)
            if !raw.isEmpty { pluginName = raw }
        }
        return MySQLHandshakeV10(
            serverVersion: version,
            connectionID: connID,
            capabilityFlags: caps,
            authPluginData: authData,
            authPluginName: pluginName
        )
    }

    /// Xác thực `mysql_native_password`: `SHA1(password) XOR SHA1(scramble || SHA1(SHA1(password)))`.
    public static func nativePasswordResponse(password: String, scramble: [UInt8]) -> [UInt8] {
        guard !password.isEmpty else { return [] }
        let stage1 = Array(Insecure.SHA1.hash(data: Data(password.utf8)))
        let stage2 = Array(Insecure.SHA1.hash(data: Data(stage1)))
        var combined = Array(scramble.prefix(20))
        combined.append(contentsOf: stage2)
        let stage3 = Array(Insecure.SHA1.hash(data: Data(combined)))
        return zip(stage1, stage3).map { $0 ^ $1 }
    }

    /// Xác thực `caching_sha2_password`: `XOR(SHA256(password), SHA256(SHA256(SHA256(password)) || scramble))`.
    public static func cachingSha2Response(password: String, scramble: [UInt8]) -> [UInt8] {
        guard !password.isEmpty else { return [] }
        let stage1 = Array(SHA256.hash(data: Data(password.utf8)))
        let stage2 = Array(SHA256.hash(data: Data(stage1)))
        var combined = stage2
        combined.append(contentsOf: scramble.prefix(20))
        let stage3 = Array(SHA256.hash(data: Data(combined)))
        return zip(stage1, stage3).map { $0 ^ $1 }
    }

    public static func buildSSLRequest(capabilities: UInt32) -> [UInt8] {
        var buf: [UInt8] = []
        appendUInt32LE(capabilities | clientSSL, to: &buf)
        appendUInt32LE(16 * 1024 * 1024, to: &buf)
        buf.append(45) // utf8mb4_general_ci
        buf.append(contentsOf: [UInt8](repeating: 0, count: 23))
        return buf
    }

    public static func buildHandshakeResponse(
        user: String,
        password: String,
        database: String,
        handshake: MySQLHandshakeV10,
        useSSL: Bool
    ) -> [UInt8] {
        var caps = clientLongPassword | clientLongFlag | clientProtocol41 | clientTransactions | clientSecureConnection | clientPluginAuth
        if !database.isEmpty { caps |= clientConnectWithDB }
        if useSSL { caps |= clientSSL }
        let plugin = handshake.authPluginName
        let authResp: [UInt8] = plugin == "caching_sha2_password"
            ? cachingSha2Response(password: password, scramble: handshake.authPluginData)
            : nativePasswordResponse(password: password, scramble: handshake.authPluginData)

        var buf: [UInt8] = []
        appendUInt32LE(caps, to: &buf)
        appendUInt32LE(16 * 1024 * 1024, to: &buf)
        buf.append(45) // utf8mb4
        buf.append(contentsOf: [UInt8](repeating: 0, count: 23))
        buf.append(contentsOf: user.utf8)
        buf.append(0)
        buf.append(UInt8(min(255, authResp.count)))
        buf.append(contentsOf: authResp)
        if !database.isEmpty {
            buf.append(contentsOf: database.utf8)
            buf.append(0)
        }
        buf.append(contentsOf: plugin.utf8)
        buf.append(0)
        return buf
    }

    public static func parseErrorPacket(_ payload: [UInt8]) -> (code: UInt16, message: String) {
        guard payload.count >= 3, payload[0] == 0xFF else { return (0, "Unknown MySQL error") }
        let code = readUInt16LE(payload, at: 1)
        var offset = 3
        if offset < payload.count && payload[offset] == UInt8(ascii: "#") && offset + 6 <= payload.count {
            offset += 6 // '#' + 5-byte SQLSTATE
        }
        let msg = offset < payload.count ? String(decoding: payload[offset...], as: UTF8.self) : "MySQL error \(code)"
        return (code, msg)
    }

    public static func readLenEncInt(_ data: [UInt8], offset: inout Int) -> UInt64? {
        guard offset < data.count else { return nil }
        let first = data[offset]; offset += 1
        switch first {
        case 0..<0xFB: return UInt64(first)
        case 0xFC:
            guard offset + 2 <= data.count else { return nil }
            let v = UInt64(readUInt16LE(data, at: offset)); offset += 2
            return v
        case 0xFD:
            guard offset + 3 <= data.count else { return nil }
            let v = UInt64(data[offset]) | (UInt64(data[offset + 1]) << 8) | (UInt64(data[offset + 2]) << 16)
            offset += 3
            return v
        case 0xFE:
            guard offset + 8 <= data.count else { return nil }
            var v: UInt64 = 0
            for b in 0..<8 { v |= UInt64(data[offset + b]) << (b * 8) }
            offset += 8
            return v
        default:
            return nil // 0xFB = NULL
        }
    }

    public static func readLenEncString(_ data: [UInt8], offset: inout Int) -> String? {
        guard offset < data.count else { return nil }
        if data[offset] == 0xFB {
            offset += 1
            return nil
        }
        guard let len = readLenEncInt(data, offset: &offset), offset + Int(len) <= data.count else { return nil }
        let end = offset + Int(len)
        let str = String(decoding: data[offset..<end], as: UTF8.self)
        offset = end
        return str
    }

    public static func parseColumnDefinition41(_ payload: [UInt8]) -> MySQLColumnDef {
        var offset = 0
        _ = readLenEncString(payload, offset: &offset) // catalog
        _ = readLenEncString(payload, offset: &offset) // schema
        _ = readLenEncString(payload, offset: &offset) // table
        _ = readLenEncString(payload, offset: &offset) // org_table
        let name = readLenEncString(payload, offset: &offset) ?? ""
        _ = readLenEncString(payload, offset: &offset) // org_name
        _ = readLenEncInt(payload, offset: &offset) // fixed fields length (0x0c)
        var fieldType: UInt8 = 0xFD
        var flags: UInt16 = 0
        var decimals: UInt8 = 0
        if offset + 12 <= payload.count {
            // charset (2) + columnLength (4) + type (1) + flags (2) + decimals (1) + filler (2)
            fieldType = payload[offset + 6]
            flags = readUInt16LE(payload, at: offset + 7)
            decimals = payload[offset + 9]
        }
        return MySQLColumnDef(name: name, fieldType: fieldType, flags: flags, decimals: decimals)
    }

    public static func parseTextRow(_ payload: [UInt8], columnCount: Int) -> [String?] {
        var offset = 0
        var out: [String?] = []
        out.reserveCapacity(columnCount)
        for _ in 0..<columnCount {
            if offset >= payload.count {
                out.append(nil)
            } else if payload[offset] == 0xFB {
                offset += 1
                out.append(nil)
            } else {
                out.append(readLenEncString(payload, offset: &offset))
            }
        }
        return out
    }

    static func readUInt16LE(_ b: [UInt8], at i: Int) -> UInt16 {
        UInt16(b[i]) | (UInt16(b[i + 1]) << 8)
    }

    static func readUInt32LE(_ b: [UInt8], at i: Int) -> UInt32 {
        UInt32(b[i]) | (UInt32(b[i + 1]) << 8) | (UInt32(b[i + 2]) << 16) | (UInt32(b[i + 3]) << 24)
    }

    static func appendUInt32LE(_ v: UInt32, to b: inout [UInt8]) {
        b.append(UInt8(v & 0xFF))
        b.append(UInt8((v >> 8) & 0xFF))
        b.append(UInt8((v >> 16) & 0xFF))
        b.append(UInt8((v >> 24) & 0xFF))
    }
}

final class MySQLConnection {
    private let address: MySQLAddress
    private let session: URLSession
    private let task: URLSessionStreamTask
    private var buffer: [UInt8] = []
    private var cursor = 0
    private var closed = false

    private init(address: MySQLAddress) {
        self.address = address
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 600
        self.session = URLSession(configuration: config)
        self.task = session.streamTask(withHostName: address.host, port: address.port)
    }

    deinit { if !closed { task.cancel(); session.invalidateAndCancel() } }

    func close() {
        guard !closed else { return }
        closed = true
        let quit = MySQLProtocol.framePacket(payload: [0x01], sequence: 0)
        task.write(Data(quit), timeout: 1) { _ in }
        task.closeRead()
        task.closeWrite()
        session.invalidateAndCancel()
    }

    static func open(_ address: MySQLAddress, credential: PostgresCredential) async throws -> MySQLConnection {
        guard !address.host.isEmpty else {
            throw SourceError.unreadable(lt("Chưa nhập máy chủ MySQL.", "No MySQL server entered."))
        }
        guard !address.database.isEmpty else {
            throw SourceError.unreadable(lt("Chưa nhập tên cơ sở dữ liệu MySQL.", "No MySQL database name entered."))
        }
        let conn = MySQLConnection(address: address)
        conn.task.resume()
        do {
            try await conn.handshake(credential: credential)
            return conn
        } catch {
            conn.close()
            throw error
        }
    }

    private func handshake(credential: PostgresCredential) async throws {
        let (firstPayload, _) = try await readPacket()
        if firstPayload.first == 0xFF {
            let err = MySQLProtocol.parseErrorPacket(firstPayload)
            throw SourceError.unreadable(err.message)
        }
        let hs = try MySQLProtocol.parseHandshake(firstPayload)
        var seq: UInt8 = 1
        var useSSL = false
        if (hs.capabilityFlags & MySQLProtocol.clientSSL) != 0 {
            let sslReq = MySQLProtocol.buildSSLRequest(capabilities: MySQLProtocol.clientProtocol41 | MySQLProtocol.clientLongPassword)
            try await writeBytes(MySQLProtocol.framePacket(payload: sslReq, sequence: seq))
            seq &+= 1
            task.startSecureConnection()
            useSSL = true
        } else if !credential.allowUnencrypted {
            throw SourceError.insecureConnection(lt(
                "Máy chủ MySQL \(address.server) không hỗ trợ kết nối mã hoá TLS.",
                "MySQL server \(address.server) doesn't support TLS encryption."
            ))
        }

        let resp = MySQLProtocol.buildHandshakeResponse(
            user: credential.user,
            password: credential.password,
            database: address.database,
            handshake: hs,
            useSSL: useSSL
        )
        try await writeBytes(MySQLProtocol.framePacket(payload: resp, sequence: seq))
        seq &+= 1

        while true {
            let (pkt, pktSeq) = try await readPacket()
            guard let tag = pkt.first else {
                throw SourceError.unreadable(lt("Kết nối MySQL đóng bất ngờ khi xác thực.", "MySQL connection closed unexpectedly during authentication."))
            }
            if tag == 0x00 { return } // OK
            if tag == 0xFF {
                let err = MySQLProtocol.parseErrorPacket(pkt)
                if err.code == 1045 || err.code == 1044 || err.code == 1698 {
                    throw SourceError.authentication(lt(
                        "MySQL từ chối đăng nhập: \(err.message)",
                        "MySQL authentication failed: \(err.message)"
                    ))
                }
                throw SourceError.unreadable(err.message)
            }
            if tag == 0x01 && pkt.count >= 2 {
                // caching_sha2_password fast auth result
                if pkt[1] == 0x03 { continue } // fast auth OK -> next packet is OK
                if pkt[1] == 0x04 {
                    // Full auth: trên TLS gửi mật khẩu NUL-terminated; không TLS cần RSA (từ chối gọn)
                    if useSSL {
                        var pwdBytes = Array(credential.password.utf8)
                        pwdBytes.append(0)
                        try await writeBytes(MySQLProtocol.framePacket(payload: pwdBytes, sequence: pktSeq &+ 1))
                        continue
                    } else {
                        throw SourceError.authentication(lt(
                            "Tài khoản MySQL dùng caching_sha2_password yêu cầu TLS.",
                            "This MySQL account uses caching_sha2_password which requires TLS."
                        ))
                    }
                }
            }
            if tag == 0xFE {
                // AuthSwitchRequest
                var i = 1
                while i < pkt.count && pkt[i] != 0 { i += 1 }
                let nextPlugin = String(decoding: pkt[1..<i], as: UTF8.self)
                let nextScramble = (i + 1 < pkt.count) ? Array(pkt[(i + 1)...]) : []
                let nextResp = nextPlugin == "caching_sha2_password"
                    ? MySQLProtocol.cachingSha2Response(password: credential.password, scramble: nextScramble)
                    : MySQLProtocol.nativePasswordResponse(password: credential.password, scramble: nextScramble)
                try await writeBytes(MySQLProtocol.framePacket(payload: nextResp, sequence: pktSeq &+ 1))
                continue
            }
        }
    }

    func query(_ sql: String, onColumns: ([MySQLColumnDef]) -> Void, onRow: ([String?]) throws -> Bool) async throws {
        var payload: [UInt8] = [0x03] // COM_QUERY
        payload.append(contentsOf: sql.utf8)
        try await writeBytes(MySQLProtocol.framePacket(payload: payload, sequence: 0))

        let (first, _) = try await readPacket()
        guard let tag = first.first else { throw SourceError.empty }
        if tag == 0xFF {
            let err = MySQLProtocol.parseErrorPacket(first)
            throw SourceError.unreadable(err.message)
        }
        if tag == 0x00 { return } // OK without resultset

        var offset = 0
        let colCount = Int(MySQLProtocol.readLenEncInt(first, offset: &offset) ?? 0)
        guard colCount > 0 else { return }

        var cols: [MySQLColumnDef] = []
        cols.reserveCapacity(colCount)
        for _ in 0..<colCount {
            let (colPkt, _) = try await readPacket()
            cols.append(MySQLProtocol.parseColumnDefinition41(colPkt))
        }
        // EOF sau danh sách cột
        let (eofCols, _) = try await readPacket()
        if eofCols.first == 0xFF {
            throw SourceError.unreadable(MySQLProtocol.parseErrorPacket(eofCols).message)
        }
        onColumns(cols)

        while true {
            try Task.checkCancellation()
            let (rowPkt, _) = try await readPacket()
            guard let rTag = rowPkt.first else { break }
            if rTag == 0xFE && rowPkt.count < 9 { break } // EOF
            if rTag == 0xFF {
                throw SourceError.unreadable(MySQLProtocol.parseErrorPacket(rowPkt).message)
            }
            let row = MySQLProtocol.parseTextRow(rowPkt, columnCount: colCount)
            if try !onRow(row) { break }
        }
    }

    func rows(_ sql: String) async throws -> [[String?]] {
        var result: [[String?]] = []
        try await query(sql, onColumns: { _ in }, onRow: { row in
            result.append(row)
            return true
        })
        return result
    }

    private func writeBytes(_ bytes: [UInt8]) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            task.write(Data(bytes), timeout: 30) { error in
                if let error {
                    cont.resume(throwing: SourceError.unreadable(lt(
                        "Lỗi ghi dữ liệu tới MySQL: \(error.localizedDescription)",
                        "Failed writing to MySQL: \(error.localizedDescription)"
                    )))
                } else {
                    cont.resume()
                }
            }
        }
    }

    private func readExact(_ count: Int) async throws -> [UInt8] {
        while buffer.count - cursor < count {
            try Task.checkCancellation()
            if cursor > 0 && cursor == buffer.count {
                buffer.removeAll(keepingCapacity: true)
                cursor = 0
            } else if cursor > 65536 {
                buffer.removeFirst(cursor)
                cursor = 0
            }
            let chunk: Data = try await withCheckedThrowingContinuation { cont in
                task.readData(ofMinLength: 1, maxLength: 65536, timeout: 60) { data, eof, error in
                    if let error {
                        cont.resume(throwing: SourceError.unreadable(lt(
                            "Lỗi đọc dữ liệu từ MySQL: \(error.localizedDescription)",
                            "Failed reading from MySQL: \(error.localizedDescription)"
                        )))
                    } else if let data, !data.isEmpty {
                        cont.resume(returning: data)
                    } else if eof {
                        cont.resume(throwing: SourceError.unreadable(lt("Kết nối MySQL đã đóng.", "MySQL connection closed.")))
                    } else {
                        cont.resume(returning: Data())
                    }
                }
            }
            buffer.append(contentsOf: chunk)
        }
        let slice = Array(buffer[cursor..<(cursor + count)])
        cursor += count
        return slice
    }

    private func readPacket() async throws -> ([UInt8], UInt8) {
        var full: [UInt8] = []
        var lastSeq: UInt8 = 0
        while true {
            let header = try await readExact(4)
            let len = Int(header[0]) | (Int(header[1]) << 8) | (Int(header[2]) << 16)
            lastSeq = header[3]
            let part = len > 0 ? try await readExact(len) : []
            full.append(contentsOf: part)
            if len < 0xFF_FFFF { break }
        }
        return (full, lastSeq)
    }
}
