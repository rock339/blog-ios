import Foundation

struct LoginSessionResult {
    let cookie: String
    let csrf: String
    let username: String
}

private struct EmptyBody: Encodable {}
private struct BatchRequest: Encodable {
    let action: String
    let ids: [Int64]
}
private struct APIErrorEnvelope: Decodable {
    let ok: Bool?
    let error: String?
    let needTotp: Bool?

    enum CodingKeys: String, CodingKey {
        case ok, error
        case needTotp = "need_totp"
    }
}

enum ServerURL {
    /// 强制 HTTPS；仅在 DEBUG 构建下允许回环地址使用 http 方便本机联调。
    static func normalize(_ raw: String) throws -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            throw APIError.invalidConfiguration("请输入站点地址")
        }
        if !text.contains("://") {
            text = "https://" + text
        }
        guard var components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(),
              let host = components.host, !host.isEmpty else {
            throw APIError.invalidConfiguration("站点地址格式不正确")
        }
        components.query = nil
        components.fragment = nil
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        components.path = path
        if scheme != "https" {
            #if DEBUG
            let loopback = host == "localhost" || host == "127.0.0.1" || host == "::1"
            if scheme == "http" && loopback, let httpURL = components.string {
                return httpURL
            }
            #endif
            throw APIError.insecureConnection
        }
        guard let normalized = components.string else {
            throw APIError.invalidConfiguration("站点地址格式不正确")
        }
        return normalized
    }
}

final class APIClient {
    let siteURL: String
    let adminPath: String
    private let baseURL: URL
    private let cookie: String?
    private let csrf: String?
    var onUnauthorized: (() -> Void)?

    private static let urlSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.httpCookieAcceptPolicy = .never
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.urlCache = nil
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    init(siteURL: String, adminPath: String, cookie: String? = nil, csrf: String? = nil) throws {
        let normalizedSite = try ServerURL.normalize(siteURL)
        let normalizedPath = normalizeAdminPath(adminPath)
        guard !normalizedPath.contains(".."), !normalizedPath.contains(" ") else {
            throw APIError.invalidConfiguration("后台路径格式不正确")
        }
        guard let base = URL(string: normalizedSite + "/" + normalizedPath + "/api") else {
            throw APIError.invalidConfiguration("站点地址格式不正确")
        }
        self.siteURL = normalizedSite
        self.adminPath = normalizedPath
        self.baseURL = base
        self.cookie = cookie
        self.csrf = csrf
    }

    // MARK: - 核心请求

    private func makeRequest(
        path: String,
        method: String,
        query: [URLQueryItem],
        body: Data?,
        authenticated: Bool
    ) throws -> URLRequest {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidConfiguration("站点地址格式不正确")
        }
        components.path = baseURL.path + path
        if !query.isEmpty {
            components.queryItems = query
        }
        guard let url = components.url else {
            throw APIError.invalidConfiguration("请求地址无效")
        }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.httpBody = body
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if body != nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if authenticated {
            if let cookie {
                request.setValue("qv_session=\(cookie)", forHTTPHeaderField: "Cookie")
            }
            if method != "GET" && method != "HEAD", let csrf {
                request.setValue(csrf, forHTTPHeaderField: "X-CSRF-Token")
            }
        }
        return request
    }

    private func parseError(data: Data, response: HTTPURLResponse) -> APIError {
        let status = response.statusCode
        if let envelope = try? JSONDecoder().decode(APIErrorEnvelope.self, from: data) {
            let message = (envelope.error?.isEmpty == false)
                ? envelope.error!
                : "请求失败（HTTP \(status)）"
            return .server(status: status, message: message, needsTOTP: envelope.needTotp ?? false)
        }
        if status == 404 {
            return .server(status: status, message: "服务器不支持此接口，请检查后台路径或后端版本", needsTOTP: false)
        }
        return .server(status: status, message: "请求失败（HTTP \(status)）", needsTOTP: false)
    }

    private func send(_ request: URLRequest, authenticated: Bool) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await Self.urlSession.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw APIError.transport("响应格式异常")
            }
            if http.statusCode == 401 && authenticated {
                DispatchQueue.main.async { [weak self] in
                    self?.onUnauthorized?()
                }
                throw APIError.unauthorized
            }
            guard (200..<300).contains(http.statusCode) else {
                throw parseError(data: data, response: http)
            }
            return (data, http)
        } catch let error as APIError {
            throw error
        } catch let error as URLError where error.code == .cancelled {
            throw APIError.cancelled
        } catch {
            throw APIError.transport(error.localizedDescription)
        }
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        do {
            return try JSONEncoder().encode(value)
        } catch {
            throw APIError.invalidConfiguration("请求参数编码失败")
        }
    }

    private func request<T: Decodable>(
        _ path: String,
        method: String = "GET",
        query: [URLQueryItem] = [],
        body: Data? = nil,
        authenticated: Bool = true
    ) async throws -> T {
        let req = try makeRequest(path: path, method: method, query: query, body: body, authenticated: authenticated)
        let (data, _) = try await send(req, authenticated: authenticated)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding
        }
    }

    private func requestAck(
        _ path: String,
        method: String = "POST",
        body: Data? = nil,
        authenticated: Bool = true
    ) async throws -> AckResponse {
        let payload = body ?? (try encode(EmptyBody()))
        let result: AckResponse = try await request(path, method: method, body: payload, authenticated: authenticated)
        return result
    }

    // MARK: - 登录与会话

    func fetchCaptcha() async throws -> CaptchaResponse {
        try await request("/captcha", authenticated: false)
    }

    func login(
        username: String,
        password: String,
        code: String,
        captchaNonce: String,
        captchaAnswer: String
    ) async throws -> LoginSessionResult {
        let payload = LoginRequest(
            username: username,
            password: password,
            code: code,
            captchaNonce: captchaNonce,
            captchaAnswer: captchaAnswer
        )
        let body = try encode(payload)
        let req = try makeRequest(path: "/login", method: "POST", query: [], body: body, authenticated: false)
        let (data, http) = try await send(req, authenticated: false)
        guard let cookie = Self.extractSessionCookie(from: http) else {
            throw APIError.server(status: http.statusCode, message: "登录成功但未收到会话 Cookie", needsTOTP: false)
        }
        let decoded: LoginResponse
        do {
            decoded = try JSONDecoder().decode(LoginResponse.self, from: data)
        } catch {
            throw APIError.decoding
        }
        return LoginSessionResult(cookie: cookie, csrf: decoded.csrf, username: decoded.username)
    }

    func logout() async throws {
        _ = try await requestAck("/logout", method: "POST")
    }

    func fetchSession() async throws -> SessionInfo {
        try await request("/session")
    }

    func fetchDashboard() async throws -> DashboardResponse {
        try await request("/dashboard")
    }

    // MARK: - 文章

    func fetchPosts(
        page: Int,
        perPage: Int = 20,
        status: String,
        search: String
    ) async throws -> PostListResponse {
        var query = [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "per_page", value: String(perPage))]
        if !status.isEmpty && status != "all" {
            query.append(URLQueryItem(name: "status", value: status))
        }
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            query.append(URLQueryItem(name: "q", value: q))
        }
        return try await request("/posts", query: query)
    }

    func fetchPost(id: Int64) async throws -> BlogPost {
        try await request("/posts/\(id)")
    }

    func createPost(_ payload: PostSaveRequest) async throws -> PostSaveResponse {
        try await request("/posts", method: "POST", body: try encode(payload))
    }

    func updatePost(id: Int64, _ payload: PostSaveRequest) async throws -> PostSaveResponse {
        try await request("/posts/\(id)", method: "PUT", body: try encode(payload))
    }

    func deletePost(id: Int64) async throws {
        _ = try await requestAck("/posts/\(id)", method: "DELETE")
    }

    func batchPosts(ids: [Int64], action: String) async throws {
        let body = try encode(BatchRequest(action: action, ids: ids))
        _ = try await requestAck("/posts/batch", body: body)
    }

    func fetchCategories() async throws -> CategoryListResponse {
        try await request("/categories")
    }

    func previewMarkdown(_ content: String) async throws -> PreviewResponse {
        try await request("/preview", method: "POST", body: try encode(PreviewRequest(content: content)))
    }

    // MARK: - 评论

    func fetchComments(
        page: Int,
        perPage: Int = 20,
        status: String,
        search: String
    ) async throws -> CommentListResponse {
        var query = [URLQueryItem(name: "page", value: String(page)), URLQueryItem(name: "per_page", value: String(perPage))]
        if !status.isEmpty && status != "all" {
            query.append(URLQueryItem(name: "status", value: status))
        }
        let q = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            query.append(URLQueryItem(name: "q", value: q))
        }
        return try await request("/comments", query: query)
    }

    func setCommentStatus(id: Int64, status: String) async throws {
        let body = try encode(CommentStatusRequest(status: status))
        _ = try await requestAck("/comments/\(id)/status", body: body)
    }

    func replyComment(id: Int64, content: String) async throws -> CommentReplyResponse {
        let body = try encode(CommentReplyRequest(content: content))
        return try await request("/comments/\(id)/reply", method: "POST", body: body)
    }

    func setCommentFlags(id: Int64, picked: Bool, privateFlag: Bool) async throws {
        let body = try encode(CommentFlagsRequest(picked: picked, privateFlag: privateFlag))
        _ = try await requestAck("/comments/\(id)/flags", body: body)
    }

    func deleteComment(id: Int64) async throws {
        _ = try await requestAck("/comments/\(id)", method: "DELETE")
    }

    // MARK: - 设置

    func fetchSettings() async throws -> SettingsResponse {
        try await request("/settings")
    }

    func fetchSchema() async throws -> SchemaResponse {
        try await request("/schema")
    }

    func saveSettings(_ values: [String: String]) async throws -> SettingsSaveResponse {
        try await request("/settings", method: "PUT", body: try encode(values))
    }

    // MARK: - 通行密钥（后端增量补丁提供）

    func fetchWebAuthnStatus() async throws -> WebAuthnStatusResponse {
        try await request("/webauthn/status", authenticated: false)
    }

    func webAuthnLoginOptions() async throws -> WebAuthnOptionsResponse {
        try await request("/webauthn/login/options", method: "POST", body: try encode(EmptyBody()), authenticated: false)
    }

    func webAuthnLoginVerify(flowID: String, credential: WebAuthnCredentialPayload) async throws -> LoginSessionResult {
        let payload = WebAuthnVerifyRequest(flowID: flowID, name: nil, credential: credential)
        let body = try encode(payload)
        let req = try makeRequest(path: "/webauthn/login/verify", method: "POST", query: [], body: body, authenticated: false)
        let (data, http) = try await send(req, authenticated: false)
        guard let cookie = Self.extractSessionCookie(from: http) else {
            throw APIError.server(status: http.statusCode, message: "登录成功但未收到会话 Cookie", needsTOTP: false)
        }
        let decoded: LoginResponse
        do {
            decoded = try JSONDecoder().decode(LoginResponse.self, from: data)
        } catch {
            throw APIError.decoding
        }
        return LoginSessionResult(cookie: cookie, csrf: decoded.csrf, username: decoded.username)
    }

    func webAuthnRegisterOptions() async throws -> WebAuthnOptionsResponse {
        try await request("/webauthn/register/options", method: "POST", body: try encode(EmptyBody()))
    }

    func webAuthnRegisterVerify(
        flowID: String,
        name: String,
        credential: WebAuthnCredentialPayload
    ) async throws -> WebAuthnRegisterVerifyResponse {
        let payload = WebAuthnVerifyRequest(flowID: flowID, name: name, credential: credential)
        return try await request("/webauthn/register/verify", method: "POST", body: try encode(payload))
    }

    func fetchWebAuthnCredentials() async throws -> WebAuthnCredentialListResponse {
        try await request("/webauthn/credentials")
    }

    func deleteWebAuthnCredential(id: String) async throws {
        _ = try await requestAck("/webauthn/credentials/\(id)", method: "DELETE")
    }

    // MARK: - Cookie 提取

    private static func extractSessionCookie(from response: HTTPURLResponse) -> String? {
        var headers: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            if let keyString = key as? String {
                headers[keyString] = "\(value)"
            }
        }
        if let url = response.url,
           let cookie = HTTPCookie.cookies(withResponseHeaderFields: headers, for: url)
               .first(where: { $0.name == "qv_session" }),
           !cookie.value.isEmpty {
            return cookie.value
        }
        var raw = response.value(forHTTPHeaderField: "Set-Cookie") ?? ""
        if raw.isEmpty {
            raw = headers.first(where: { $0.key.lowercased() == "set-cookie" })?.value ?? ""
        }
        guard let range = raw.range(of: "qv_session=") else { return nil }
        let rest = raw[range.upperBound...]
        let value = rest.prefix { $0 != ";" && !$0.isWhitespace && $0 != "," }
        return value.isEmpty ? nil : String(value)
    }
}
