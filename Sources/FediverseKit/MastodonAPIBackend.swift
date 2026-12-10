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
