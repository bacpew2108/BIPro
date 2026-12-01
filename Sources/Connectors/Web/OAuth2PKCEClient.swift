// Phase P Hướng A (P1-03): Xác thực OAuth2 Authorization Code + PKCE (SHA-256 CryptoKit) cục bộ.
// Token CHỈ lưu trong `CredentialVault.web` (macOS Keychain), tuyệt đối không ghi vào `.pbix`/`.pbit`/log.
import CryptoKit
import Foundation
import PBIXKit
import Security

public struct OAuth2PKCEConfig: Sendable, Equatable, Codable {
    public var authorizationURL: URL
    public var tokenURL: URL
    public var clientID: String
    public var redirectURI: String
    public var scopes: [String]

    public init(
        authorizationURL: URL,
        tokenURL: URL,
        clientID: String,
        redirectURI: String = "bipro-oauth://callback",
        scopes: [String] = []
    ) {
        self.authorizationURL = authorizationURL
        self.tokenURL = tokenURL
        self.clientID = clientID
        self.redirectURI = redirectURI
        self.scopes = scopes
    }
}

public struct OAuth2PKCEChallenge: Sendable, Equatable {
    public let codeVerifier: String
    public let codeChallenge: String
    public let state: String

    public init(codeVerifier: String? = nil, state: String? = nil) {
        let verifier = codeVerifier ?? Self.randomURLSafeString(byteCount: 32)
        self.codeVerifier = verifier
        let digest = SHA256.hash(data: Data(verifier.utf8))
        self.codeChallenge = Self.base64URLEncode(Data(digest))
        self.state = state ?? Self.randomURLSafeString(byteCount: 16)
    }

    public static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private static func randomURLSafeString(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        return base64URLEncode(Data(bytes))
    }
}

public struct OAuth2TokenBundle: Sendable, Equatable, Codable {
    public let accessToken: String
    public let refreshToken: String?
    public let tokenType: String
    public let expiresAt: Date?

    public init(accessToken: String, refreshToken: String? = nil, tokenType: String = "Bearer", expiresAt: Date? = nil) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.tokenType = tokenType
        self.expiresAt = expiresAt
    }

    public var isExpired: Bool {
        guard let expiresAt else { return false }
        return Date() >= expiresAt.addingTimeInterval(-30)
    }
}

public struct OAuth2PKCEClient: Sendable {
    public let config: OAuth2PKCEConfig
    private let transport: any WebTransport

    public init(config: OAuth2PKCEConfig, transport: any WebTransport = URLSessionWebTransport.shared) {
        self.config = config
        self.transport = transport
    }

    /// Tạo URL ủy quyền chuẩn RFC 7636 (`code_challenge_method=S256`).
    public func buildAuthorizationURL(challenge: OAuth2PKCEChallenge) -> URL? {
        guard var comps = URLComponents(url: config.authorizationURL, resolvingAgainstBaseURL: false) else { return nil }
        var items = comps.queryItems ?? []
        items.append(contentsOf: [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: config.clientID),
            URLQueryItem(name: "redirect_uri", value: config.redirectURI),
            URLQueryItem(name: "code_challenge", value: challenge.codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "state", value: challenge.state),
        ])
        if !config.scopes.isEmpty {
            items.append(URLQueryItem(name: "scope", value: config.scopes.joined(separator: " ")))
        }
        comps.queryItems = items
        return comps.url
    }

    /// Đổi authorization `code` lấy `OAuth2TokenBundle`.
    public func exchangeCode(_ code: String, challenge: OAuth2PKCEChallenge) async throws -> OAuth2TokenBundle {
        let params: [(String, String)] = [
            ("grant_type", "authorization_code"),
            ("code", code),
            ("client_id", config.clientID),
            ("redirect_uri", config.redirectURI),
            ("code_verifier", challenge.codeVerifier),
        ]
        return try await postForm(params)
    }

    /// Làm mới access token bằng `refresh_token`.
    public func refreshToken(_ refreshToken: String) async throws -> OAuth2TokenBundle {
        let params: [(String, String)] = [
            ("grant_type", "refresh_token"),
            ("refresh_token", refreshToken),
            ("client_id", config.clientID),
        ]
        return try await postForm(params)
    }

    /// Lưu token an toàn vào `CredentialVault` dưới dạng `WebAuthConfig(mode: .bearer)` (mật khẩu/token không bao giờ rời Keychain).
    public func saveToVault(_ bundle: OAuth2TokenBundle, key: String, vault: CredentialVault = .web, persist: Bool = true) throws {
        let auth = WebAuthConfig(mode: .bearer, keyOrUser: bundle.refreshToken ?? "", secret: bundle.accessToken)
        try vault.set(auth.toVaultCredential(), for: key, persist: persist)
    }

    private func postForm(_ fields: [(String, String)]) async throws -> OAuth2TokenBundle {
        var req = URLRequest(url: config.tokenURL)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let body = fields.map { k, v in
            let ek = k.addingPercentEncoding(withAllowedCharacters: allowed) ?? k
            let ev = v.addingPercentEncoding(withAllowedCharacters: allowed) ?? v
            return "\(ek)=\(ev)"
        }.joined(separator: "&")
        req.httpBody = Data(body.utf8)

        let resp = try await transport.fetch(req)
        guard (200...299).contains(resp.statusCode) else {
            throw SourceError.authentication(lt("OAuth2 token endpoint trả về lỗi HTTP \(resp.statusCode).", "OAuth2 token endpoint returned HTTP \(resp.statusCode)."))
        }
        guard let obj = try? JSONSerialization.jsonObject(with: resp.data) as? [String: Any],
              let access = obj["access_token"] as? String, !access.isEmpty else {
            throw SourceError.authentication(lt("Phản hồi OAuth2 thiếu access_token hợp lệ.", "OAuth2 response is missing a valid access_token."))
        }
        let refresh = obj["refresh_token"] as? String
        let tokenType = (obj["token_type"] as? String) ?? "Bearer"
        let expiresAt: Date? = (obj["expires_in"] as? NSNumber).map { Date().addingTimeInterval($0.doubleValue) }
        return OAuth2TokenBundle(accessToken: access, refreshToken: refresh, tokenType: tokenType, expiresAt: expiresAt)
    }
}
