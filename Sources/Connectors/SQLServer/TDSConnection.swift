// Phase M (Hạng mục 2): Kết nối Microsoft SQL Server theo giao thức TDS 7.4 thuần Swift (zero external dependencies).
// Hỗ trợ PRELOGIN + thương lượng mã hoá TLS, LOGIN7 (xác thực SQL với mã hoá mật khẩu TDS), SQL_BATCH (ALL_HEADERS),
// giải mã token stream (COLMETADATA 0x81, ROW 0xD1, NBCROW 0xD2, ERROR 0xAA, LOGINACK 0xAD, DONE 0xFD/0xFE/0xFF).

import ColumnStore
import Foundation
import PBIXKit

public struct SQLServerAddress: Sendable, Equatable, Hashable {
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

    /// Hỗ trợ cả `host:1433` và chuẩn SQL Server `host,1433`.
    public var host: String {
        if server.hasPrefix("["), let end = server.firstIndex(of: "]") {
            return String(server[server.index(after: server.startIndex)..<end])
        }
        if let sep = server.firstIndex(where: { $0 == "," || $0 == ":" }) {
            return String(server[..<sep])
        }
        return server
    }

    public var port: Int {
        if let sep = server.lastIndex(where: { $0 == "," || $0 == ":" }),
           let value = Int(server[server.index(after: sep)...]) {
            return value
        }
        return 1433
    }
}

public enum TDSColumnValue: Sendable, Equatable {
    case null
    case int64(Int64)
    case double(Double)
    case bool(Bool)
    case date(Double) // OLE Automation days (1899-12-30)
    case string(String)
}

public struct TDSColumnMeta: Sendable, Equatable {
    public let name: String
    public let typeID: UInt8
    public let maxLength: Int
    public let precision: UInt8
    public let scale: UInt8

    public init(name: String, typeID: UInt8, maxLength: Int = 0, precision: UInt8 = 0, scale: UInt8 = 0) {
        self.name = name
        self.typeID = typeID
        self.maxLength = maxLength
        self.precision = precision
        self.scale = scale
    }
}

public struct TDSParsedResult: Sendable, Equatable {
    public var columns: [TDSColumnMeta]
    public var rows: [[TDSColumnValue]]
    public var errors: [(number: Int32, message: String)]
    public var loginAck: Bool

    public init(columns: [TDSColumnMeta] = [], rows: [[TDSColumnValue]] = [], errors: [(Int32, String)] = [], loginAck: Bool = false) {
        self.columns = columns
        self.rows = rows
        self.errors = errors
        self.loginAck = loginAck
    }

    public static func == (lhs: TDSParsedResult, rhs: TDSParsedResult) -> Bool {
        lhs.columns == rhs.columns && lhs.rows == rhs.rows && lhs.loginAck == rhs.loginAck
            && lhs.errors.count == rhs.errors.count
            && zip(lhs.errors, rhs.errors).allSatisfy { $0.number == $1.number && $0.message == $1.message }
    }
}

/// Mã hoá / giải mã gói tin TDS 7.4 thuần Swift (tách riêng để unit test độc lập 100%).
public enum TDSProtocol {
    public static let pktSQLBatch: UInt8 = 0x01
    public static let pktTabularResult: UInt8 = 0x04
    public static let pktTDS7Login: UInt8 = 0x10
    public static let pktPreLogin: UInt8 = 0x12

    public static let encryptOff: UInt8 = 0x00
    public static let encryptOn: UInt8 = 0x01
    public static let encryptNotSup: UInt8 = 0x02
    public static let encryptReq: UInt8 = 0x03

    public static func framePackets(type: UInt8, payload: [UInt8], maxPacketSize: Int = 4096) -> [UInt8] {
        let chunkMax = max(64, maxPacketSize - 8)
        var out: [UInt8] = []
        var offset = 0
        var packetID: UInt8 = 1
        repeat {
            let end = min(payload.count, offset + chunkMax)
            let chunk = Array(payload[offset..<end])
            let isLast = end >= payload.count
            let totalLen = UInt16(chunk.count + 8)
            out.append(type)
            out.append(isLast ? 0x01 : 0x00) // EOM
            out.append(UInt8((totalLen >> 8) & 0xFF))
            out.append(UInt8(totalLen & 0xFF))
            out.append(0x00); out.append(0x00) // SPID
            out.append(packetID)
            out.append(0x00) // Window
            out.append(contentsOf: chunk)
            offset = end
            packetID &+= 1
        } while offset < payload.count
        return out
    }

    public static func buildPreLogin(encryption: UInt8 = encryptOff) -> [UInt8] {
        // 2 option headers (VERSION=0x00, ENCRYPTION=0x01) + terminator (0xFF) = 11 bytes
        // VERSION payload: 6 bytes (at offset 11), ENCRYPTION payload: 1 byte (at offset 17)
        return [
            0x00, 0x00, 11, 0x00, 6, // VERSION
            0x01, 0x00, 17, 0x00, 1, // ENCRYPTION
            0xFF,                     // TERMINATOR
            0x00, 0x01, 0x00, 0x00, 0x00, 0x00, // version bytes
            encryption,
        ]
    }

    public static func parsePreLoginEncryption(_ payload: [UInt8]) -> UInt8 {
        var i = 0
        while i + 5 <= payload.count && payload[i] != 0xFF {
            let token = payload[i]
            let off = (Int(payload[i + 1]) << 8) | Int(payload[i + 2])
            let len = (Int(payload[i + 3]) << 8) | Int(payload[i + 4])
            if token == 0x01 && len >= 1 && off < payload.count {
                return payload[off]
            }
            i += 5
        }
        return encryptNotSup
    }

    /// Mã hoá mật khẩu chuẩn TDS7: mỗi byte UTF-16LE hoán đổi nibble rồi XOR `0xA5`.
    public static func obfuscatePassword(_ password: String) -> [UInt8] {
        let utf16 = utf16LE(password)
        return utf16.map { b in
            let swapped = ((b & 0x0F) << 4) | ((b & 0xF0) >> 4)
            return swapped ^ 0xA5
        }
    }

    public static func utf16LE(_ s: String) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(s.utf16.count * 2)
        for u in s.utf16 {
            out.append(UInt8(u & 0xFF))
            out.append(UInt8((u >> 8) & 0xFF))
        }
        return out
    }

    public static func buildLogin7(
        hostName: String = "BIProMac",
        userName: String,
        password: String,
        appName: String = "BI Pro",
        serverName: String,
        database: String
    ) -> [UInt8] {
        let fixedSize = 94 // TDS 7.4 Login7 fixed header
        let hostBytes = utf16LE(hostName)
        let userBytes = utf16LE(userName)
        let passBytes = obfuscatePassword(password)
        let appBytes = utf16LE(appName)
        let srvBytes = utf16LE(serverName)
        let cltBytes = utf16LE("BIProTDS")
        let dbBytes = utf16LE(database)

        var variable: [UInt8] = []
        func alloc(_ bytes: [UInt8]) -> (offset: UInt16, chars: UInt16) {
            let off = UInt16(fixedSize + variable.count)
            variable.append(contentsOf: bytes)
            return (off, UInt16(bytes.count / 2))
        }

        let hostPos = alloc(hostBytes)
        let userPos = alloc(userBytes)
        let passPos = alloc(passBytes)
        let appPos = alloc(appBytes)
        let srvPos = alloc(srvBytes)
        let extPos = (offset: UInt16(fixedSize + variable.count), chars: UInt16(0))
        let cltPos = alloc(cltBytes)
        let langPos = (offset: UInt16(fixedSize + variable.count), chars: UInt16(0))
        let dbPos = alloc(dbBytes)
        let sspiPos = (offset: UInt16(fixedSize + variable.count), chars: UInt16(0))
        let atchPos = (offset: UInt16(fixedSize + variable.count), chars: UInt16(0))
        let chgPos = (offset: UInt16(fixedSize + variable.count), chars: UInt16(0))

        let totalLength = UInt32(fixedSize + variable.count)
        var hdr: [UInt8] = []
        hdr.reserveCapacity(fixedSize)
        appendUInt32LE(totalLength, to: &hdr)
        appendUInt32LE(0x7400_0004, to: &hdr) // TDS 7.4
        appendUInt32LE(4096, to: &hdr)        // PacketSize
        appendUInt32LE(0x0700_0000, to: &hdr) // ClientProgVer
        appendUInt32LE(1, to: &hdr)           // ClientPID
        appendUInt32LE(0, to: &hdr)           // ConnectionID
        hdr.append(0xE0)                      // OptionFlags1: USE_DB + INIT_LANG + WARN
        hdr.append(0x03)                      // OptionFlags2: ODBC_ON + INIT_LANG_FATAL
        hdr.append(0x00)                      // TypeFlags
        hdr.append(0x00)                      // OptionFlags3
        appendUInt32LE(0, to: &hdr)           // ClientTimeZone
        appendUInt32LE(0x0000_0409, to: &hdr) // ClientLCID (en-US)

        func writePos(_ p: (offset: UInt16, chars: UInt16)) {
            appendUInt16LE(p.offset, to: &hdr)
            appendUInt16LE(p.chars, to: &hdr)
        }
        writePos(hostPos)
        writePos(userPos)
        writePos(passPos)
        writePos(appPos)
        writePos(srvPos)
        writePos(extPos)
        writePos(cltPos)
        writePos(langPos)
        writePos(dbPos)
        hdr.append(contentsOf: [UInt8](repeating: 0, count: 6)) // ClientID (MAC)
        writePos(sspiPos)
        writePos(atchPos)
        writePos(chgPos)
        appendUInt32LE(0, to: &hdr) // cbSSPILong

        hdr.append(contentsOf: variable)
        return hdr
    }

    /// Dựng gói `SQL_BATCH` (TDS 7.2+ bắt buộc kèm `ALL_HEADERS` Transaction Descriptor 22 byte).
    public static func buildSQLBatch(_ sql: String) -> [UInt8] {
        var out: [UInt8] = []
        // ALL_HEADERS: TotalLength (4) = 22, HeaderLength (4) = 18, HeaderType (2) = 0x0002 (TransactionDescriptor),
        // TransactionDescriptor (8) = 0, OutstandingRequestCount (4) = 1
        appendUInt32LE(22, to: &out)
        appendUInt32LE(18, to: &out)
        appendUInt16LE(0x0002, to: &out)
        out.append(contentsOf: [UInt8](repeating: 0, count: 8))
        appendUInt32LE(1, to: &out)
        out.append(contentsOf: utf16LE(sql))
        return out
    }

    /// Giải mã luồng token TDS trả về từ SQL Server (`COLMETADATA`, `ROW`, `NBCROW`, `ERROR`, `INFO`, `LOGINACK`, `ENVCHANGE`, `DONE`).
    public static func parseTokenStream(_ data: [UInt8]) throws -> TDSParsedResult {
        var res = TDSParsedResult()
        var i = 0
        while i < data.count {
            let token = data[i]; i += 1
            switch token {
            case 0x81: // COLMETADATA
                guard i + 2 <= data.count else { return res }
                let count = Int(readUInt16LE(data, at: i)); i += 2
                if count == 0xFFFF { continue }
                var cols: [TDSColumnMeta] = []
                cols.reserveCapacity(count)
                for _ in 0..<count {
                    guard i + 7 <= data.count else { break }
                    i += 4 // UserType (4 bytes in TDS 7.2+)
                    i += 2 // Flags (2 bytes)
                    let typeID = data[i]; i += 1
                    var maxLen = 0
                    var prec: UInt8 = 0
                    var scale: UInt8 = 0
                    switch typeID {
                    case 0x1F, 0x30, 0x32, 0x34, 0x38, 0x3A, 0x3B, 0x3C, 0x3D, 0x3E, 0x7A, 0x7F:
                        break // fixed-length types
                    case 0x24, 0x26, 0x68, 0x6D, 0x6E, 0x6F: // GUID, INTN, BITN, FLTN, MONEYN, DATETIMN
                        if i < data.count { maxLen = Int(data[i]); i += 1 }
                    case 0x28: // DATE (no length byte)
                        break
                    case 0x29, 0x2A, 0x2B: // TIME, DATETIME2, DATETIMEOFFSET -> 1 byte scale
                        if i < data.count { scale = data[i]; i += 1 }
                    case 0x6A, 0x6C: // DECIMALN, NUMERICN -> maxLen(1), prec(1), scale(1)
                        if i + 3 <= data.count {
                            maxLen = Int(data[i]); prec = data[i + 1]; scale = data[i + 2]; i += 3
                        }
                    case 0xA5, 0xAD: // BIGVARBINARY, BIGBINARY -> 2-byte length
                        if i + 2 <= data.count { maxLen = Int(readUInt16LE(data, at: i)); i += 2 }
                    case 0xA7, 0xAF, 0xE7, 0xEF: // BIGVARCHAR, BIGCHAR, NVARCHAR, NCHAR -> 2-byte length + 5-byte collation
                        if i + 7 <= data.count {
                            maxLen = Int(readUInt16LE(data, at: i)); i += 7
                        }
                    default:
                        if i < data.count { maxLen = Int(data[i]); i += 1 }
                    }
                    guard i < data.count else { break }
                    let nameChars = Int(data[i]); i += 1
                    let nameByteLen = nameChars * 2
                    let name: String
                    if i + nameByteLen <= data.count {
                        name = decodeUTF16LE(Array(data[i..<(i + nameByteLen)]))
                        i += nameByteLen
                    } else {
                        name = ""
                    }
                    cols.append(TDSColumnMeta(name: name, typeID: typeID, maxLength: maxLen, precision: prec, scale: scale))
                }
                res.columns = cols

            case 0xD1: // ROW
                var row: [TDSColumnValue] = []
                row.reserveCapacity(res.columns.count)
                for col in res.columns {
                    row.append(readColumnValue(col, from: data, offset: &i))
                }
                res.rows.append(row)

            case 0xD2: // NBCROW (Null Bitmap Compressed Row)
                let bitmapLen = (res.columns.count + 7) / 8
                guard i + bitmapLen <= data.count else { return res }
                let bitmap = Array(data[i..<(i + bitmapLen)]); i += bitmapLen
                var row: [TDSColumnValue] = []
                row.reserveCapacity(res.columns.count)
                for (colIdx, col) in res.columns.enumerated() {
                    let isNull = (bitmap[colIdx / 8] & (1 << (colIdx % 8))) != 0
                    if isNull {
                        row.append(.null)
                    } else {
                        row.append(readColumnValue(col, from: data, offset: &i))
                    }
                }
                res.rows.append(row)

            case 0xAA, 0xAB: // ERROR / INFO
                guard i + 2 <= data.count else { return res }
                let len = Int(readUInt16LE(data, at: i)); i += 2
                let end = min(data.count, i + len)
                if token == 0xAA && i + 8 <= end {
                    let errNum = Int32(bitPattern: readUInt32LE(data, at: i))
                    let msgChars = Int(readUInt16LE(data, at: i + 6))
                    let msgStart = i + 8
                    let msgEnd = min(end, msgStart + msgChars * 2)
                    let msg = decodeUTF16LE(Array(data[msgStart..<msgEnd]))
                    res.errors.append((errNum, msg))
                }
                i = end

            case 0xAD: // LOGINACK
                guard i + 2 <= data.count else { return res }
                let len = Int(readUInt16LE(data, at: i)); i += 2
                res.loginAck = true
                i = min(data.count, i + len)

            case 0xE3, 0xED: // ENVCHANGE / SSPI
                guard i + 2 <= data.count else { return res }
                let len = Int(readUInt16LE(data, at: i)); i += 2
                i = min(data.count, i + len)

            case 0xFD, 0xFE, 0xFF: // DONE / DONEPROC / DONEINPROC (12 bytes in TDS 7.2+)
                i = min(data.count, i + 12)

            case 0x79: // RETURNSTATUS (4 bytes)
                i = min(data.count, i + 4)

            default:
                // Token không xác định: dừng an toàn
                return res
            }
        }
        return res
    }

    private static func readColumnValue(_ col: TDSColumnMeta, from data: [UInt8], offset i: inout Int) -> TDSColumnValue {
        switch col.typeID {
        case 0x30: // INT1
            guard i + 1 <= data.count else { return .null }
            let v = Int64(data[i]); i += 1; return .int64(v)
        case 0x32: // BIT
            guard i + 1 <= data.count else { return .null }
            let v = data[i] != 0; i += 1; return .bool(v)
        case 0x34: // INT2
            guard i + 2 <= data.count else { return .null }
            let v = Int64(Int16(bitPattern: readUInt16LE(data, at: i))); i += 2; return .int64(v)
        case 0x38: // INT4
            guard i + 4 <= data.count else { return .null }
            let v = Int64(Int32(bitPattern: readUInt32LE(data, at: i))); i += 4; return .int64(v)
        case 0x7F: // INT8
            guard i + 8 <= data.count else { return .null }
            let v = Int64(bitPattern: readUInt64LE(data, at: i)); i += 8; return .int64(v)
        case 0x3B: // FLT4
            guard i + 4 <= data.count else { return .null }
            let v = Double(Float(bitPattern: readUInt32LE(data, at: i))); i += 4; return .double(v)
        case 0x3E: // FLT8
            guard i + 8 <= data.count else { return .null }
            let v = Double(bitPattern: readUInt64LE(data, at: i)); i += 8; return .double(v)
        case 0x26: // INTN
            guard i < data.count else { return .null }
            let len = Int(data[i]); i += 1
            guard len > 0, i + len <= data.count else { return .null }
            defer { i += len }
            switch len {
            case 1: return .int64(Int64(data[i]))
            case 2: return .int64(Int64(Int16(bitPattern: readUInt16LE(data, at: i))))
            case 4: return .int64(Int64(Int32(bitPattern: readUInt32LE(data, at: i))))
            case 8: return .int64(Int64(bitPattern: readUInt64LE(data, at: i)))
            default: return .null
            }
        case 0x68: // BITN
            guard i < data.count else { return .null }
            let len = Int(data[i]); i += 1
            guard len == 1, i < data.count else { return .null }
            let v = data[i] != 0; i += 1; return .bool(v)
        case 0x6D: // FLTN
            guard i < data.count else { return .null }
            let len = Int(data[i]); i += 1
            guard len > 0, i + len <= data.count else { return .null }
            defer { i += len }
            if len == 4 { return .double(Double(Float(bitPattern: readUInt32LE(data, at: i)))) }
            if len == 8 { return .double(Double(bitPattern: readUInt64LE(data, at: i))) }
            return .null
        case 0x6A, 0x6C: // DECIMALN / NUMERICN
            guard i < data.count else { return .null }
            let len = Int(data[i]); i += 1
            guard len >= 5, i + len <= data.count else { i = min(data.count, i + len); return .null }
            let sign: Double = data[i] == 1 ? 1.0 : -1.0
            var mag: Double = 0
            var mult: Double = 1
            for b in 1..<len {
                mag += Double(data[i + b]) * mult
                mult *= 256.0
            }
            i += len
            let scaleDiv = pow(10.0, Double(col.scale))
            return .double(sign * mag / scaleDiv)
        case 0x28: // DATE (1-byte len = 3 or 0, days since 0001-01-01)
            guard i < data.count else { return .null }
            let len = Int(data[i]); i += 1
            guard len == 3, i + 3 <= data.count else { return .null }
            let days = Int(data[i]) | (Int(data[i + 1]) << 8) | (Int(data[i + 2]) << 16)
            i += 3
            // 1899-12-30 là ngày thứ 693594 tính từ 0001-01-01
            return .date(Double(days - 693_594))
        case 0xE7, 0xEF: // NVARCHAR / NCHAR
            guard i + 2 <= data.count else { return .null }
            let len = readUInt16LE(data, at: i); i += 2
            if len == 0xFFFF { return .null }
            let byteCount = Int(len)
            guard i + byteCount <= data.count else { return .null }
            let s = decodeUTF16LE(Array(data[i..<(i + byteCount)]))
            i += byteCount
            return .string(s)
        case 0xA7, 0xAF: // BIGVARCHAR / BIGCHAR
            guard i + 2 <= data.count else { return .null }
            let len = readUInt16LE(data, at: i); i += 2
            if len == 0xFFFF { return .null }
            let byteCount = Int(len)
            guard i + byteCount <= data.count else { return .null }
            let s = String(decoding: data[i..<(i + byteCount)], as: UTF8.self)
            i += byteCount
            return .string(s)
        case 0x24: // UNIQUEIDENTIFIER
            guard i < data.count else { return .null }
            let len = Int(data[i]); i += 1
            guard len == 16, i + 16 <= data.count else { i = min(data.count, i + len); return .null }
            let b = Array(data[i..<(i + 16)]); i += 16
            let uuid = String(format: "%02X%02X%02X%02X-%02X%02X-%02X%02X-%02X%02X-%02X%02X%02X%02X%02X%02X",
                              b[3], b[2], b[1], b[0], b[5], b[4], b[7], b[6], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15])
            return .string(uuid)
        default:
            return .null
        }
    }

    public static func decodeUTF16LE(_ bytes: [UInt8]) -> String {
        var units: [UInt16] = []
        units.reserveCapacity(bytes.count / 2)
        var j = 0
        while j + 1 < bytes.count {
            units.append(UInt16(bytes[j]) | (UInt16(bytes[j + 1]) << 8))
            j += 2
        }
        return String(decoding: units, as: UTF16.self)
    }

    static func readUInt16LE(_ b: [UInt8], at i: Int) -> UInt16 {
        UInt16(b[i]) | (UInt16(b[i + 1]) << 8)
    }

    static func readUInt32LE(_ b: [UInt8], at i: Int) -> UInt32 {
        UInt32(b[i]) | (UInt32(b[i + 1]) << 8) | (UInt32(b[i + 2]) << 16) | (UInt32(b[i + 3]) << 24)
    }

    static func readUInt64LE(_ b: [UInt8], at i: Int) -> UInt64 {
        var v: UInt64 = 0
        for k in 0..<8 { v |= UInt64(b[i + k]) << (k * 8) }
        return v
    }

    static func appendUInt16LE(_ v: UInt16, to b: inout [UInt8]) {
        b.append(UInt8(v & 0xFF))
        b.append(UInt8((v >> 8) & 0xFF))
    }

    static func appendUInt32LE(_ v: UInt32, to b: inout [UInt8]) {
        b.append(UInt8(v & 0xFF))
        b.append(UInt8((v >> 8) & 0xFF))
        b.append(UInt8((v >> 16) & 0xFF))
        b.append(UInt8((v >> 24) & 0xFF))
    }
}

final class TDSConnection {
    private let address: SQLServerAddress
    private let session: URLSession
    private let task: URLSessionStreamTask
    private var buffer: [UInt8] = []
    private var cursor = 0
    private var closed = false

    private init(address: SQLServerAddress) {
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
        task.closeRead()
        task.closeWrite()
        session.invalidateAndCancel()
    }

    static func open(_ address: SQLServerAddress, credential: PostgresCredential) async throws -> TDSConnection {
        guard !address.host.isEmpty else {
            throw SourceError.unreadable(lt("Chưa nhập máy chủ SQL Server.", "No SQL Server host entered."))
        }
        guard !address.database.isEmpty else {
            throw SourceError.unreadable(lt("Chưa nhập tên cơ sở dữ liệu SQL Server.", "No SQL Server database entered."))
        }
        let conn = TDSConnection(address: address)
        conn.task.resume()
        do {
            try await conn.login(credential: credential)
            return conn
        } catch {
            conn.close()
            throw error
        }
    }

    private func login(credential: PostgresCredential) async throws {
        // 1. PRELOGIN
        let reqEnc = credential.allowUnencrypted ? TDSProtocol.encryptOff : TDSProtocol.encryptOn
        let pre = TDSProtocol.framePackets(type: TDSProtocol.pktPreLogin, payload: TDSProtocol.buildPreLogin(encryption: reqEnc))
        try await writeBytes(pre)
        let preResp = try await readFullMessage()
        let srvEnc = TDSProtocol.parsePreLoginEncryption(preResp)
        if srvEnc == TDSProtocol.encryptNotSup && !credential.allowUnencrypted {
            throw SourceError.insecureConnection(lt(
                "Máy chủ SQL Server \(address.server) không hỗ trợ kết nối mã hoá TLS.",
                "SQL Server \(address.server) doesn't support TLS encryption."
            ))
        }
        if srvEnc == TDSProtocol.encryptOn || srvEnc == TDSProtocol.encryptReq {
            task.startSecureConnection()
        }

        // 2. LOGIN7
        let loginPayload = TDSProtocol.buildLogin7(
            userName: credential.user,
            password: credential.password,
            serverName: address.server,
            database: address.database
        )
        try await writeBytes(TDSProtocol.framePackets(type: TDSProtocol.pktTDS7Login, payload: loginPayload))
        let loginResp = try await readFullMessage()
        let parsed = try TDSProtocol.parseTokenStream(loginResp)
        if let err = parsed.errors.first, !parsed.loginAck {
            if err.number == 18456 || err.number == 18452 {
                throw SourceError.authentication(lt(
                    "SQL Server từ chối đăng nhập: \(err.message)",
                    "SQL Server login failed: \(err.message)"
                ))
            }
            throw SourceError.unreadable(err.message)
        }
        guard parsed.loginAck else {
            throw SourceError.authentication(lt("SQL Server không xác nhận đăng nhập.", "SQL Server didn't acknowledge login."))
        }
    }

    func executeBatch(_ sql: String) async throws -> TDSParsedResult {
        let payload = TDSProtocol.buildSQLBatch(sql)
        try await writeBytes(TDSProtocol.framePackets(type: TDSProtocol.pktSQLBatch, payload: payload))
        let resp = try await readFullMessage()
        let parsed = try TDSProtocol.parseTokenStream(resp)
        if let err = parsed.errors.first {
            throw SourceError.unreadable(err.message)
        }
        return parsed
    }

    private func writeBytes(_ bytes: [UInt8]) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            task.write(Data(bytes), timeout: 30) { error in
                if let error {
                    cont.resume(throwing: SourceError.unreadable(lt(
                        "Lỗi ghi dữ liệu tới SQL Server: \(error.localizedDescription)",
                        "Failed writing to SQL Server: \(error.localizedDescription)"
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
                            "Lỗi đọc dữ liệu từ SQL Server: \(error.localizedDescription)",
                            "Failed reading from SQL Server: \(error.localizedDescription)"
                        )))
                    } else if let data, !data.isEmpty {
                        cont.resume(returning: data)
                    } else if eof {
                        cont.resume(throwing: SourceError.unreadable(lt("Kết nối SQL Server đã đóng.", "SQL Server connection closed.")))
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

    private func readFullMessage() async throws -> [UInt8] {
        var out: [UInt8] = []
        while true {
            let hdr = try await readExact(8)
            let status = hdr[1]
            let totalLen = (Int(hdr[2]) << 8) | Int(hdr[3])
            let bodyLen = max(0, totalLen - 8)
            if bodyLen > 0 {
                out.append(contentsOf: try await readExact(bodyLen))
            }
            if (status & 0x01) != 0 { break } // EOM
        }
        return out
    }
}
