// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public final class MastodonAPIBackend: FediverseBackend, @unchecked Sendable {
    public let backendID = "mastodon-rest"

    private let session: URLSession
    private let rateLimiter: RateLimiter
    private let baseURLForHost: @Sendable (String) -> String
    private let decoder = JSONDecoder()

    public init(
        session: URLSession = .shared,
        rateLimiter: RateLimiter = RateLimiter(),
        baseURLForHost: @escaping @Sendable (String) -> String = { host in "https://\(host)" }
    ) {
        self.session = session
        self.rateLimiter = rateLimiter
        self.baseURLForHost = baseURLForHost
    }

    public func fetchNodeInfo(host: String) async throws -> NodeInfo? {
        let normalized = try InstanceNormalizer.normalizeHost(host)
        let base = baseURLForHost(normalized)
        guard let index: NodeInfoIndex = try? await getJSON(host: normalized, urlString: "\(base)/.well-known/nodeinfo", token: nil) else {
            return nil
        }
        let targetHref = index.links.first { $0.rel.contains("nodeinfo.diaspora.software/ns/schema/2.1") }?.href
            ?? index.links.first { $0.rel.contains("nodeinfo.diaspora.software/ns/schema/2.0") }?.href
        guard let targetHref else { return nil }
        return try? await getJSON(host: normalized, urlString: targetHref, token: nil)
    }

    public func fetchInstanceInfo(host: String) async throws -> InstanceInfo {
        let normalized = try InstanceNormalizer.normalizeHost(host)
        let base = baseURLForHost(normalized)
        do {
            return try await getJSON(host: normalized, urlString: "\(base)/api/v2/instance", token: nil)
        } catch FediverseAPIError.httpError(statusCode: 404, _, _) {
            return try await getJSON(host: normalized, urlString: "\(base)/api/v1/instance", token: nil)
        }
    }

    public func discoverOAuthMetadata(host: String) async throws -> OAuthServerMetadata {
        let normalized = try InstanceNormalizer.normalizeHost(host)
        let base = baseURLForHost(normalized)
        let discovered: OAuthServerMetadata? = try? await getJSON(
            host: normalized,
            urlString: "\(base)/.well-known/oauth-authorization-server",
            token: nil
        )
        return OAuthServerMetadata(
            issuer: discovered?.issuer ?? base,
            authorizationEndpoint: discovered?.authorizationEndpoint ?? "\(base)/oauth/authorize",
            tokenEndpoint: discovered?.tokenEndpoint ?? "\(base)/oauth/token",
            revocationEndpoint: discovered?.revocationEndpoint ?? "\(base)/oauth/revoke",
            codeChallengeMethodsSupported: discovered?.codeChallengeMethodsSupported ?? []
        )
    }

    public func registerApp(
        host: String,
        clientName: String,
        redirectURI: String,
        scopes: String = "read write follow",
        website: String? = nil
    ) async throws -> OAuthApp {
        let normalized = try InstanceNormalizer.normalizeHost(host)
        var params = [
            ("client_name", clientName),
            ("redirect_uris", redirectURI),
            ("scopes", scopes),
        ]
        if let website, !website.isEmpty {
            params.append(("website", website))
        }
        return try await postFormJSON(
            host: normalized,
            urlString: "\(baseURLForHost(normalized))/api/v1/apps",
            params: params
        )
    }

    public func buildAuthorizeURL(
        host: String,
        metadata: OAuthServerMetadata,
        clientID: String,
        redirectURI: String,
        scopes: String,
        pkce: PkceChallenge
    ) throws -> URL {
        let normalized = try InstanceNormalizer.normalizeHost(host)
        let endpoint = metadata.authorizationEndpoint ?? "\(baseURLForHost(normalized))/oauth/authorize"
        guard var components = URLComponents(string: endpoint) else {
            throw FediverseAPIError.invalidURL(endpoint)
        }
        var items = [
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "state", value: pkce.state),
        ]
        if metadata.supportsPkceS256() || (metadata.codeChallengeMethodsSupported ?? []).isEmpty {
            items.append(URLQueryItem(name: "code_challenge", value: pkce.codeChallenge))
            items.append(URLQueryItem(name: "code_challenge_method", value: pkce.method))
        }
        components.queryItems = items
        guard let url = components.url else {
            throw FediverseAPIError.invalidURL(endpoint)
        }
        return url
    }

    public func exchangeCodeForToken(
        host: String,
        metadata: OAuthServerMetadata,
        clientID: String,
        clientSecret: String,
        redirectURI: String,
        code: String,
        codeVerifier: String?
    ) async throws -> OAuthToken {
        let normalized = try InstanceNormalizer.normalizeHost(host)
        let endpoint = metadata.tokenEndpoint ?? "\(baseURLForHost(normalized))/oauth/token"
        var params = [
            ("grant_type", "authorization_code"),
            ("code", code),
            ("client_id", clientID),
            ("client_secret", clientSecret),
            ("redirect_uri", redirectURI),
        ]
        if let codeVerifier, !codeVerifier.isEmpty {
            params.append(("code_verifier", codeVerifier))
        }
        return try await postFormJSON(host: normalized, urlString: endpoint, params: params)
    }

    public func revokeToken(
        host: String,
        metadata: OAuthServerMetadata,
        clientID: String,
        clientSecret: String,
        token: String
    ) async throws {
        let normalized = try InstanceNormalizer.normalizeHost(host)
        let endpoint = metadata.revocationEndpoint ?? "\(baseURLForHost(normalized))/oauth/revoke"
        guard let url = URL(string: endpoint) else {
            throw FediverseAPIError.invalidURL(endpoint)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncode([
            ("client_id", clientID),
            ("client_secret", clientSecret),
            ("token", token),
        ])
        let (data, http) = try await executeWithRateLimit(host: normalized, request: request)
        if !(200..<300).contains(http.statusCode), http.statusCode != 404 {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
    }

    public func verifyCredentials(context: AccountContext) async throws -> Account {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        let urlString = "\(baseURLForHost(normalized))/api/v1/accounts/verify_credentials"
        return try await getJSON(host: normalized, urlString: urlString, token: context.accessToken)
    }

    public func fetchFollowing(
        context: AccountContext,
        accountID: String,
        pageURL: String? = nil
    ) async throws -> PagedResult<Account> {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        let target = pageURL ?? "\(baseURLForHost(normalized))/api/v1/accounts/\(accountID)/following?limit=80"
        return try await fetchPaged(host: normalized, urlString: target, token: context.accessToken)
    }

    public func fetchMutes(
        context: AccountContext,
        pageURL: String? = nil
    ) async throws -> PagedResult<Account> {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        let target = pageURL ?? "\(baseURLForHost(normalized))/api/v1/mutes?limit=80"
        return try await fetchPaged(host: normalized, urlString: target, token: context.accessToken)
    }

    public func fetchBlocks(
        context: AccountContext,
        pageURL: String? = nil
    ) async throws -> PagedResult<Account> {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        let target = pageURL ?? "\(baseURLForHost(normalized))/api/v1/blocks?limit=80"
        return try await fetchPaged(host: normalized, urlString: target, token: context.accessToken)
    }

    public func fetchAccountStatuses(
        context: AccountContext,
        accountID: String,
        minID: String? = nil,
        excludeReplies: Bool = true,
        excludeReblogs: Bool = true,
        pageURL: String? = nil
    ) async throws -> PagedResult<Status> {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        let target: String
        if let pageURL {
            target = pageURL
        } else {
            guard var components = URLComponents(string: "\(baseURLForHost(normalized))/api/v1/accounts/\(accountID)/statuses") else {
                throw FediverseAPIError.invalidURL(normalized)
            }
            var items = [
                URLQueryItem(name: "limit", value: "40"),
                URLQueryItem(name: "exclude_replies", value: excludeReplies ? "true" : "false"),
                URLQueryItem(name: "exclude_reblogs", value: excludeReblogs ? "true" : "false"),
            ]
            if let minID, !minID.isEmpty {
                items.append(URLQueryItem(name: "min_id", value: minID))
            }
            components.queryItems = items
            guard let built = components.url?.absoluteString else {
                throw FediverseAPIError.invalidURL(normalized)
            }
            target = built
        }
        return try await fetchPaged(host: normalized, urlString: target, token: context.accessToken)
    }

    public func fetchStatus(context: AccountContext, statusID: String) async throws -> Status {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        return try await getJSON(host: normalized, urlString: "\(baseURLForHost(normalized))/api/v1/statuses/\(statusID)", token: context.accessToken)
    }

    public func fetchStatusContext(context: AccountContext, statusID: String) async throws -> StatusContext {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        return try await getJSON(host: normalized, urlString: "\(baseURLForHost(normalized))/api/v1/statuses/\(statusID)/context", token: context.accessToken)
    }

    public func favouriteStatus(context: AccountContext, statusID: String, active: Bool) async throws -> Status {
        let action = active ? "favourite" : "unfavourite"
        return try await postAuthedJSON(context: context, path: "/api/v1/statuses/\(statusID)/\(action)", params: [])
    }

    public func reblogStatus(context: AccountContext, statusID: String, active: Bool, visibility: String = "public") async throws -> Status {
        let action = active ? "reblog" : "unreblog"
        let params = active ? [("visibility", visibility)] : []
        return try await postAuthedJSON(context: context, path: "/api/v1/statuses/\(statusID)/\(action)", params: params)
    }

    public func bookmarkStatus(context: AccountContext, statusID: String, active: Bool) async throws -> Status {
        let action = active ? "bookmark" : "unbookmark"
        return try await postAuthedJSON(context: context, path: "/api/v1/statuses/\(statusID)/\(action)", params: [])
    }

    public func fetchAccount(context: AccountContext, accountID: String) async throws -> Account {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        return try await getJSON(host: normalized, urlString: "\(baseURLForHost(normalized))/api/v1/accounts/\(accountID)", token: context.accessToken)
    }

    public func followAccount(context: AccountContext, accountID: String, follow: Bool) async throws {
        let action = follow ? "follow" : "unfollow"
        try await postAuthedEmpty(context: context, path: "/api/v1/accounts/\(accountID)/\(action)", params: [])
    }

    public func muteAccount(context: AccountContext, accountID: String, mute: Bool) async throws {
        let action = mute ? "mute" : "unmute"
        try await postAuthedEmpty(context: context, path: "/api/v1/accounts/\(accountID)/\(action)", params: [])
    }

    public func blockAccount(context: AccountContext, accountID: String, block: Bool) async throws {
        let action = block ? "block" : "unblock"
        try await postAuthedEmpty(context: context, path: "/api/v1/accounts/\(accountID)/\(action)", params: [])
    }

    public func blockDomain(context: AccountContext, domain: String, block: Bool) async throws {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        guard let url = URL(string: "\(baseURLForHost(normalized))/api/v1/domain_blocks") else {
            throw FediverseAPIError.invalidURL(normalized)
        }
        var request = URLRequest(url: url)
        request.httpMethod = block ? "POST" : "DELETE"
        request.setValue("Bearer \(context.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncode([("domain", domain)])
        let (data, http) = try await executeWithRateLimit(host: normalized, request: request)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
    }

    public func reportAccount(context: AccountContext, accountID: String, statusIDs: [String], comment: String) async throws {
        var params = [("account_id", accountID), ("comment", comment)]
        statusIDs.forEach { params.append(("status_ids[]", $0)) }
        try await postAuthedEmpty(context: context, path: "/api/v1/reports", params: params)
    }

    public func fetchNotifications(context: AccountContext, pageURL: String? = nil) async throws -> PagedResult<NotificationItem> {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        let target = pageURL ?? "\(baseURLForHost(normalized))/api/v1/notifications?limit=40"
        return try await fetchPaged(host: normalized, urlString: target, token: context.accessToken)
    }

    public func search(context: AccountContext, query: String, resolve: Bool = true) async throws -> SearchResults {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        guard var components = URLComponents(string: "\(baseURLForHost(normalized))/api/v2/search") else {
            throw FediverseAPIError.invalidURL(normalized)
        }
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "resolve", value: resolve ? "true" : "false"),
        ]
        guard let url = components.url?.absoluteString else {
            throw FediverseAPIError.invalidURL(normalized)
        }
        return try await getJSON(host: normalized, urlString: url, token: context.accessToken)
    }

    public func createStatus(context: AccountContext, request: CreateStatusRequest) async throws -> Status {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        guard let url = URL(string: "\(baseURLForHost(normalized))/api/v1/statuses") else {
            throw FediverseAPIError.invalidURL(normalized)
        }
        var params: [(String, String)] = [
            ("status", request.status),
            ("visibility", request.visibility),
        ]
        if request.sensitive { params.append(("sensitive", "true")) }
        if let cw = request.spoilerText, !cw.isEmpty { params.append(("spoiler_text", cw)) }
        if let reply = request.inReplyToID, !reply.isEmpty { params.append(("in_reply_to_id", reply)) }
        if let lang = request.language, !lang.isEmpty { params.append(("language", lang)) }
        if let sched = request.scheduledAt, !sched.isEmpty { params.append(("scheduled_at", sched)) }
        request.mediaIDs.forEach { params.append(("media_ids[]", $0)) }
        if request.pollOptions.count >= 2 {
            request.pollOptions.forEach { params.append(("poll[options][]", $0)) }
            params.append(("poll[expires_in]", "\(request.pollExpiresInSeconds)"))
        }

        var urlReq = URLRequest(url: url)
        urlReq.httpMethod = "POST"
        urlReq.setValue("Bearer \(context.accessToken)", forHTTPHeaderField: "Authorization")
        urlReq.setValue(request.idempotencyKey, forHTTPHeaderField: "Idempotency-Key")
        urlReq.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        urlReq.httpBody = formEncode(params)

        let (data, http) = try await executeWithRateLimit(host: normalized, request: urlReq)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
        return try decoder.decode(Status.self, from: data)
    }

    public func editStatus(context: AccountContext, statusID: String, status: String, spoilerText: String? = nil) async throws -> Status {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        guard let url = URL(string: "\(baseURLForHost(normalized))/api/v1/statuses/\(statusID)") else {
            throw FediverseAPIError.invalidURL(normalized)
        }
        var params = [("status", status)]
        if let cw = spoilerText, !cw.isEmpty { params.append(("spoiler_text", cw)) }

        var urlReq = URLRequest(url: url)
        urlReq.httpMethod = "PUT"
        urlReq.setValue("Bearer \(context.accessToken)", forHTTPHeaderField: "Authorization")
        urlReq.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        urlReq.httpBody = formEncode(params)
        let (data, http) = try await executeWithRateLimit(host: normalized, request: urlReq)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
        return try decoder.decode(Status.self, from: data)
    }

    public func deleteStatus(context: AccountContext, statusID: String) async throws {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        guard let url = URL(string: "\(baseURLForHost(normalized))/api/v1/statuses/\(statusID)") else {
            throw FediverseAPIError.invalidURL(normalized)
        }
        var urlReq = URLRequest(url: url)
        urlReq.httpMethod = "DELETE"
        urlReq.setValue("Bearer \(context.accessToken)", forHTTPHeaderField: "Authorization")
        let (data, http) = try await executeWithRateLimit(host: normalized, request: urlReq)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
    }

    public func uploadMedia(
        context: AccountContext,
        data: Data,
        mimeType: String,
        fileName: String,
        description: String? = nil
    ) async throws -> UploadedMedia {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        guard let url = URL(string: "\(baseURLForHost(normalized))/api/v2/media") else {
            throw FediverseAPIError.invalidURL(normalized)
        }
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"file\"; filename=\"\(fileName)\"\r\n".utf8))
        body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(data)
        body.append(Data("\r\n".utf8))
        if let description, !description.isEmpty {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"description\"\r\n\r\n".utf8))
            body.append(Data("\(description)\r\n".utf8))
        }
        body.append(Data("--\(boundary)--\r\n".utf8))

        var urlReq = URLRequest(url: url)
        urlReq.httpMethod = "POST"
        urlReq.setValue("Bearer \(context.accessToken)", forHTTPHeaderField: "Authorization")
        urlReq.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        urlReq.httpBody = body

        let (respData, http) = try await executeWithRateLimit(host: normalized, request: urlReq)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: respData)
        }
        var media = try decoder.decode(UploadedMedia.self, from: respData)
        if http.statusCode == 202 || media.url == nil {
            for _ in 0..<15 {
                try await Task.sleep(for: .seconds(1))
                let polled: UploadedMedia = try await getJSON(
                    host: normalized,
                    urlString: "\(baseURLForHost(normalized))/api/v1/media/\(media.id)",
                    token: context.accessToken
                )
                media = polled
                if polled.url != nil { return media }
            }
        }
        return media
    }

    private func postAuthedJSON<T: Decodable>(context: AccountContext, path: String, params: [(String, String)]) async throws -> T {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        guard let url = URL(string: "\(baseURLForHost(normalized))\(path)") else {
            throw FediverseAPIError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(context.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncode(params)
        let (data, http) = try await executeWithRateLimit(host: normalized, request: request)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
        return try decoder.decode(T.self, from: data)
    }

    private func postAuthedEmpty(context: AccountContext, path: String, params: [(String, String)]) async throws {
        let normalized = try InstanceNormalizer.normalizeHost(context.serverHost)
        guard let url = URL(string: "\(baseURLForHost(normalized))\(path)") else {
            throw FediverseAPIError.invalidURL(path)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(context.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncode(params)
        let (data, http) = try await executeWithRateLimit(host: normalized, request: request)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
    }

    private func fetchPaged<T: Decodable & Sendable>(
        host: String,
        urlString: String,
        token: String
    ) async throws -> PagedResult<T> {
        guard let url = URL(string: urlString) else {
            throw FediverseAPIError.invalidURL(urlString)
        }
        var request = URLRequest(url: url)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, http) = try await executeWithRateLimit(host: host, request: request)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
        let items = try decoder.decode([T].self, from: data)
        let links = LinkHeader.parse(http.value(forHTTPHeaderField: "Link"))
        return PagedResult(items: items, links: links)
    }

    public func resolveWebFinger(handle: String) async throws -> WebFingerResponse {
        let clean = handle.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@"))
        let host = try InstanceNormalizer.normalizeHost(clean)
        guard var components = URLComponents(string: "\(baseURLForHost(host))/.well-known/webfinger") else {
            throw FediverseAPIError.invalidURL(host)
        }
        components.queryItems = [URLQueryItem(name: "resource", value: "acct:\(clean)")]
        guard let url = components.url else {
            throw FediverseAPIError.invalidURL(host)
        }
        return try await getJSON(host: host, urlString: url.absoluteString, token: nil)
    }

    private func getJSON<T: Decodable>(host: String, urlString: String, token: String?) async throws -> T {
        guard let url = URL(string: urlString) else {
            throw FediverseAPIError.invalidURL(urlString)
        }
        var request = URLRequest(url: url)
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, http) = try await executeWithRateLimit(host: host, request: request)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
        return try decoder.decode(T.self, from: data)
    }

    private func postFormJSON<T: Decodable>(host: String, urlString: String, params: [(String, String)]) async throws -> T {
        guard let url = URL(string: urlString) else {
            throw FediverseAPIError.invalidURL(urlString)
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = formEncode(params)
        let (data, http) = try await executeWithRateLimit(host: host, request: request)
        guard (200..<300).contains(http.statusCode) else {
            throw toAPIError(statusCode: http.statusCode, data: data)
        }
        return try decoder.decode(T.self, from: data)
    }

    private func executeWithRateLimit(
        host: String,
        request: URLRequest,
        maxRetries: Int = 2
    ) async throws -> (Data, HTTPURLResponse) {
        var attempt = 0
        while true {
            try await rateLimiter.awaitPermit(for: host)
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw FediverseAPIError.invalidResponse
            }
            await rateLimiter.recordHeaders(
                host: host,
                statusCode: http.statusCode,
                retryAfterHeader: http.value(forHTTPHeaderField: "Retry-After"),
                remainingHeader: http.value(forHTTPHeaderField: "X-RateLimit-Remaining"),
                resetHeader: http.value(forHTTPHeaderField: "X-RateLimit-Reset")
            )
            if http.statusCode == 429, attempt < maxRetries {
                attempt += 1
                continue
            }
            return (data, http)
        }
    }

    private func formEncode(_ params: [(String, String)]) -> Data? {
        var components = URLComponents()
        components.queryItems = params.map { URLQueryItem(name: $0.0, value: $0.1) }
        return components.percentEncodedQuery?.data(using: .utf8)
    }

    private func toAPIError(statusCode: Int, data: Data) -> FediverseAPIError {
        let parsed = try? decoder.decode(MastodonErrorBody.self, from: data)
        let message = parsed?.errorDescription ?? parsed?.error ?? parsed?.detail ?? "HTTP \(statusCode)"
        if statusCode == 401 {
            return .unauthorized(message)
        }
        return .httpError(statusCode: statusCode, message: message, errorCode: parsed?.error)
    }
}
