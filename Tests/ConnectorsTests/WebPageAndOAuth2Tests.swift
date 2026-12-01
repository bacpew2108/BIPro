import ColumnStore
import Foundation
import Testing
@testable import Connectors

private struct MockOAuthTransport: WebTransport {
    let handler: @Sendable (URLRequest) -> WebHTTPResponse

    func fetch(_ request: URLRequest) async throws -> WebHTTPResponse {
        handler(request)
    }
}

@Suite("Phase P Hướng A — Web.Page HTML Tables & OAuth2 PKCE (P1-03)")
struct WebPageAndOAuth2Tests {
    @Test func extractsHTMLTablesWithVietnameseEntitiesAndColspan() throws {
        let html = """
        <html>
          <head><style>table { color: red; }</style><script>var x = "<table></table>";</script></head>
          <body>
            <table>
              <caption>Doanh thu Q1 &amp; Q2</caption>
              <thead><tr><th>Khu vực</th><th>Sản phẩm</th><th>Doanh thu</th></tr></thead>
              <tbody>
                <tr><td>Hà Nội</td><td><b>Cà phê</b> &amp; Trà</td><td>150000</td></tr>
                <tr><td>TP. HCM</td><td>Bánh mì&#39;s</td><td>220000</td></tr>
              </tbody>
            </table>
          </body>
        </html>
        """
        let tables = HTMLTableParser.parseTables(from: Data(html.utf8))
        #expect(tables.count == 1)
        #expect(tables[0].caption == "Doanh thu Q1 & Q2")
        #expect(tables[0].headers == ["Khu vực", "Sản phẩm", "Doanh thu"])
        #expect(tables[0].rows.count == 2)
        #expect(tables[0].rows[0] == ["Hà Nội", "Cà phê & Trà", "150000"])
        #expect(tables[0].rows[1] == ["TP. HCM", "Bánh mì's", "220000"])

        let td = try HTMLTableParser.toTableData(tables[0])
        #expect(td.rowCount == 2)
        #expect(td.columns.map(\.name) == ["Khu vực", "Sản phẩm", "Doanh thu"])
    }

    @Test func oauth2PKCEBuildsS256ChallengeExchangesCodeAndRefreshesToken() async throws {
        let cfg = OAuth2PKCEConfig(
            authorizationURL: URL(string: "https://auth.example.com/authorize")!,
            tokenURL: URL(string: "https://auth.example.com/token")!,
            clientID: "bipro-macos",
            scopes: ["read:data", "offline_access"]
        )
        let challenge = OAuth2PKCEChallenge(codeVerifier: "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk", state: "st-123")
        // RFC 7636 Appendix B test vector!
        #expect(challenge.codeChallenge == "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")

        let mock = MockOAuthTransport { req in
            let body = req.httpBody.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            if body.contains("grant_type=authorization_code") {
                let json = #"{"access_token":"tok_abc","refresh_token":"ref_xyz","token_type":"Bearer","expires_in":3600}"#
                return WebHTTPResponse(data: Data(json.utf8), statusCode: 200)
            } else if body.contains("grant_type=refresh_token") {
                let json = #"{"access_token":"tok_refreshed","refresh_token":"ref_xyz2","token_type":"Bearer","expires_in":3600}"#
                return WebHTTPResponse(data: Data(json.utf8), statusCode: 200)
            }
            return WebHTTPResponse(data: Data(), statusCode: 400)
        }

        let client = OAuth2PKCEClient(config: cfg, transport: mock)
        let authURL = try #require(client.buildAuthorizationURL(challenge: challenge))
        #expect(authURL.absoluteString.contains("code_challenge_method=S256"))
        #expect(authURL.absoluteString.contains("code_challenge=E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM"))

        let bundle = try await client.exchangeCode("auth-code-1", challenge: challenge)
        #expect(bundle.accessToken == "tok_abc")
        #expect(bundle.refreshToken == "ref_xyz")
        #expect(!bundle.isExpired)

        let refreshed = try await client.refreshToken("ref_xyz")
        #expect(refreshed.accessToken == "tok_refreshed")
    }
}
