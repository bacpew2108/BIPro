import ColumnStore
import Connectors
import Foundation
import Testing

@Suite("Phase M — Enterprise Connectors (Web/REST API, MySQL v10, SQL Server TDS 7.4)")
struct EnterpriseConnectorsTests {

    // MARK: - 1. Web / REST API Connector

    struct MockWebTransport: WebTransport {
        let handler: @Sendable (URLRequest) throws -> WebHTTPResponse
        func fetch(_ request: URLRequest) async throws -> WebHTTPResponse {
            try handler(request)
        }
    }

    @Test func webSourceParsesWrappedJSONCSVXMLAndAppliesAuthHeaders() async throws {
        // 1a. Wrapped REST JSON + Bearer token
        let jsonBody = #"{"status":"ok","data":[{"id":1,"region":"North","amount":120.5,"active":true},{"id":2,"region":"South","amount":250.0,"active":false}]}"#
        let auth = WebAuthConfig(mode: .bearer, secret: "tok_secret_123")
        let transport = MockWebTransport { req in
            #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer tok_secret_123")
            #expect(req.value(forHTTPHeaderField: "X-Custom") == "yes")
            return WebHTTPResponse(data: Data(jsonBody.utf8), statusCode: 200, contentType: "application/json")
        }
        let src = WebSource(
            url: URL(string: "https://api.example.com/v1/sales")!,
            headers: ["X-Custom": "yes"],
            format: .auto,
            auth: auth,
            transport: transport
        )
        let items = try await src.items()
        #expect(items.count == 1)
        #expect(items[0].name == "sales")
        let table = try await items[0].load(progress: nil)
        #expect(table.rowCount == 2)
        #expect(table.columns.count == 4)

        // 1b. API Key auth + HTTP 401 -> SourceError.authentication
        let unauthTransport = MockWebTransport { req in
            #expect(req.value(forHTTPHeaderField: "X-My-Key") == "k999")
            return WebHTTPResponse(data: Data("Unauthorized".utf8), statusCode: 401, contentType: "text/plain")
        }
        let unauthSrc = WebSource(
            url: URL(string: "https://api.example.com/private")!,
            auth: WebAuthConfig(mode: .apiKey, keyOrUser: "X-My-Key", secret: "k999"),
            transport: unauthTransport
        )
        await #expect(throws: SourceError.self) {
            _ = try await unauthSrc.items()
        }

        // 1c. XML table extraction
        let xml = "<rows><item><Name>Alpha</Name><Score>95</Score></item><item><Name>Beta</Name><Score>88</Score></item></rows>"
        let xmlTable = try WebItem.parseXMLTable(Data(xml.utf8))
        #expect(xmlTable.rowCount == 2)
        #expect(xmlTable.columns.map(\.name).contains("Name"))

        // 1d. Credential round-trip & secret masking
        let vaultCred = auth.toVaultCredential()
        #expect(!vaultCred.description.contains("tok_secret_123"))
        #expect(WebAuthConfig.fromVaultCredential(vaultCred) == auth)
    }

    // MARK: - 2. MySQL Wire Protocol v10

    @Test func mysqlProtocolParsesHandshakeAuthColumnAndRows() throws {
        // Dựng gói Initial Handshake v10 chuẩn
        var hs: [UInt8] = [10] // protocol v10
        hs.append(contentsOf: "8.0.36".utf8); hs.append(0)
        hs.append(contentsOf: [0x2A, 0x00, 0x00, 0x00]) // connID = 42
        let part1: [UInt8] = [1, 2, 3, 4, 5, 6, 7, 8]
        hs.append(contentsOf: part1)
        hs.append(0) // filler
        hs.append(contentsOf: [0xFF, 0xF7]) // cap low
        hs.append(45) // utf8mb4
        hs.append(contentsOf: [0x02, 0x00]) // status
        hs.append(contentsOf: [0x08, 0x00]) // cap high (CLIENT_PLUGIN_AUTH)
        hs.append(21) // auth len
        hs.append(contentsOf: [UInt8](repeating: 0, count: 10))
        let part2: [UInt8] = [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 0]
        hs.append(contentsOf: part2)
        hs.append(contentsOf: "caching_sha2_password".utf8); hs.append(0)

        let parsed = try MySQLProtocol.parseHandshake(hs)
        #expect(parsed.serverVersion == "8.0.36")
        #expect(parsed.connectionID == 42)
        #expect(parsed.authPluginData.count == 20)
        #expect(parsed.authPluginName == "caching_sha2_password")

        // Auth hash lengths (20 bytes SHA-1, 32 bytes SHA-256)
        let nativeResp = MySQLProtocol.nativePasswordResponse(password: "secret", scramble: parsed.authPluginData)
        #expect(nativeResp.count == 20)
        let sha2Resp = MySQLProtocol.cachingSha2Response(password: "secret", scramble: parsed.authPluginData)
        #expect(sha2Resp.count == 32)

        // Frame packet & error parsing
        let framed = MySQLProtocol.framePacket(payload: [0x01, 0x02, 0x03], sequence: 7)
        #expect(framed == [3, 0, 0, 7, 1, 2, 3])
        var errPkt: [UInt8] = [0xFF, 0x15, 0x04] // code 1045
        errPkt.append(contentsOf: "#28000Access denied".utf8)
        let err = MySQLProtocol.parseErrorPacket(errPkt)
        #expect(err.code == 1045)
        #expect(err.message == "Access denied")

        // Text row with NULL (0xFB) + MySQLTableBuilder
        var rowPkt: [UInt8] = []
        rowPkt.append(2); rowPkt.append(contentsOf: "42".utf8)
        rowPkt.append(5); rowPkt.append(contentsOf: "North".utf8)
        rowPkt.append(0xFB) // NULL
        rowPkt.append(10); rowPkt.append(contentsOf: "2026-05-15".utf8)
        let cells = MySQLProtocol.parseTextRow(rowPkt, columnCount: 4)
        #expect(cells == ["42", "North", nil, "2026-05-15"])

        var builder = MySQLTableBuilder(columns: [
            MySQLColumnDef(name: "id", fieldType: 0x03),       // LONG
            MySQLColumnDef(name: "region", fieldType: 0xFD),   // VAR_STRING
            MySQLColumnDef(name: "ratio", fieldType: 0x05),    // DOUBLE
            MySQLColumnDef(name: "created", fieldType: 0x0A),  // DATE
        ])
        builder.append(cells)
        let tbl = try builder.finish()
        #expect(tbl.rowCount == 1)
        #expect(tbl.columns[0].data.value(at: 0) == .integer(42))
        #expect(tbl.columns[1].data.value(at: 0) == .string("North"))
        #expect(tbl.columns[2].data.value(at: 0) == .blank)
        if case .dateTime = tbl.columns[3].data.value(at: 0) {} else { Issue.record("Expected dateTime value") }

        // Address parsing
        let addr = try #require(MySQLAddress(location: "db.local:3307;analytics"))
        #expect(addr.host == "db.local")
        #expect(addr.port == 3307)
        #expect(addr.database == "analytics")
    }

    // MARK: - 3. SQL Server TDS 7.4 Wire Protocol

    @Test func tdsProtocolHandlesPreLoginLogin7BatchAndTokenStream() throws {
        // Address parsing cả host,port và host:port
        let a1 = try #require(SQLServerAddress(location: "sql.corp.local,1434;SalesDW"))
        #expect(a1.host == "sql.corp.local")
        #expect(a1.port == 1434)
        #expect(a1.database == "SalesDW")

        // PreLogin round-trip
        let pre = TDSProtocol.buildPreLogin(encryption: TDSProtocol.encryptOn)
        #expect(TDSProtocol.parsePreLoginEncryption(pre) == TDSProtocol.encryptOn)

        // Password obfuscation (nibble swap + XOR 0xA5)
        let obf = TDSProtocol.obfuscatePassword("A") // 'A' = 0x41, 0x00 -> swap: 0x14, 0x00 -> xor A5: 0xB1, 0xA5
        #expect(obf == [0xB1, 0xA5])

        // Login7 & SQL_BATCH framing
        let login = TDSProtocol.buildLogin7(userName: "sa", password: "pw", serverName: "localhost", database: "master")
        #expect(login.count >= 94)
        let batch = TDSProtocol.buildSQLBatch("SELECT 1")
        let framed = TDSProtocol.framePackets(type: TDSProtocol.pktSQLBatch, payload: batch)
        #expect(framed[0] == TDSProtocol.pktSQLBatch)
        #expect(framed[1] == 0x01) // EOM

        // Token stream: LOGINACK + COLMETADATA (2 cols: INT4 'Id', NVARCHAR 'Name') + ROW + NBCROW (Name=NULL) + DONE
        var stream: [UInt8] = []
        // LOGINACK (0xAD, len=1, body=0)
        stream.append(contentsOf: [0xAD, 0x01, 0x00, 0x01])
        // COLMETADATA (0x81, count=2)
        stream.append(contentsOf: [0x81, 0x02, 0x00])
        // Col 0: INT4 (0x38), name "Id" (2 chars)
        stream.append(contentsOf: [0, 0, 0, 0, 0, 0, 0x38, 2])
        stream.append(contentsOf: TDSProtocol.utf16LE("Id"))
        // Col 1: NVARCHAR (0xE7), maxLen=100, 5-byte collation, name "Name" (4 chars)
        stream.append(contentsOf: [0, 0, 0, 0, 0, 0, 0xE7, 100, 0, 0, 0, 0, 0, 0, 4])
        stream.append(contentsOf: TDSProtocol.utf16LE("Name"))
        // ROW (0xD1): Id=7, Name="VN"
        stream.append(0xD1)
        stream.append(contentsOf: [7, 0, 0, 0])
        stream.append(contentsOf: [4, 0]) // 4 bytes UTF-16LE
        stream.append(contentsOf: TDSProtocol.utf16LE("VN"))
        // NBCROW (0xD2): bitmap=0b10 (col 1 is NULL), Id=9
        stream.append(contentsOf: [0xD2, 0x02, 9, 0, 0, 0])
        // DONE (0xFD, 12 bytes)
        stream.append(0xFD)
        stream.append(contentsOf: [UInt8](repeating: 0, count: 12))

        let parsed = try TDSProtocol.parseTokenStream(stream)
        #expect(parsed.loginAck == true)
        #expect(parsed.columns.count == 2)
        #expect(parsed.rows.count == 2)

        let tbl = try SQLServerItem.buildTable(from: parsed)
        #expect(tbl.rowCount == 2)
        #expect(tbl.columns[0].data.value(at: 0) == .integer(7))
        #expect(tbl.columns[1].data.value(at: 0) == .string("VN"))
        #expect(tbl.columns[0].data.value(at: 1) == .integer(9))
        #expect(tbl.columns[1].data.value(at: 1) == .blank)
    }
}
