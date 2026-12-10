// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import AuthenticationServices
import FediverseKit
import Foundation

/// Coordinates RFC 8252 ASWebAuthenticationSession OAuth 2.0 + PKCE login and token revocation.
@MainActor
final class OAuthCoordinator {
    static let redirectScheme = "br.dev.jeronimo.silvertape"
    static let redirectURI = "\(redirectScheme)://oauth/callback"
    static let clientName = "SilverTape"
    static let defaultScopes = "read write follow"

    private let backend: any FediverseBackend
    private let accountStore: AccountStore

    init(backend: any FediverseBackend, accountStore: AccountStore) {
        self.backend = backend
        self.accountStore = accountStore
    }

    func signIn(
        rawHostInput: String,
        authenticate: WebAuthenticationSession
    ) async throws -> AccountContext {
        let host = try InstanceNormalizer.normalizeHost(rawHostInput)
        let metadata = try await backend.discoverOAuthMetadata(host: host)

        let (clientID, clientSecret): (String, String)
        if let cached = accountStore.getCachedServerApp(host: host) {
            (clientID, clientSecret) = cached
        } else {
            let app = try await backend.registerApp(
                host: host,
                clientName: Self.clientName,
                redirectURI: Self.redirectURI,
                scopes: Self.defaultScopes,
                website: nil
            )
            let secret = app.clientSecret ?? ""
            try accountStore.cacheServerApp(host: host, clientID: app.clientID, clientSecret: secret)
            (clientID, clientSecret) = (app.clientID, secret)
        }

        let pkce = PkceHelper.generate()
        let authURL = try backend.buildAuthorizeURL(
            host: host,
            metadata: metadata,
            clientID: clientID,
            redirectURI: Self.redirectURI,
            scopes: Self.defaultScopes,
            pkce: pkce
        )

        let callbackURL = try await authenticate.authenticate(
            using: authURL,
            callbackURLScheme: Self.redirectScheme
        )

        guard let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false) else {
            throw FediverseAPIError.invalidResponse
        }
        let items = components.queryItems ?? []
        if let err = items.first(where: { $0.name == "error" })?.value {
            let desc = items.first(where: { $0.name == "error_description" })?.value ?? err
            throw FediverseAPIError.httpError(statusCode: 400, message: desc, errorCode: err)
        }
        guard items.first(where: { $0.name == "state" })?.value == pkce.state,
              let code = items.first(where: { $0.name == "code" })?.value,
              !code.isEmpty else {
            throw FediverseAPIError.invalidResponse
        }

        let token = try await backend.exchangeCodeForToken(
            host: host,
            metadata: metadata,
            clientID: clientID,
            clientSecret: clientSecret,
            redirectURI: Self.redirectURI,
            code: code,
            codeVerifier: pkce.codeVerifier
        )

        let temp = AccountContext(
            serverHost: host,
            accountID: "",
            accessToken: token.accessToken,
            clientID: clientID,
            clientSecret: clientSecret,
            handle: "",
            displayName: ""
        )
        let account = try await backend.verifyCredentials(context: temp)
        let instanceInfo = try? await backend.fetchInstanceInfo(host: host)

        let acct = account.acct ?? account.username ?? account.id
        let fullHandle = acct.contains("@") ? acct : "\(acct)@\(host)"
        let display = (account.displayName?.isEmpty == false ? account.displayName : nil) ?? account.username ?? acct

        let finalContext = AccountContext(
            serverHost: host,
            accountID: account.id,
            accessToken: token.accessToken,
            clientID: clientID,
            clientSecret: clientSecret,
            handle: fullHandle,
            displayName: display,
            avatarURL: account.avatar,
            instanceConfig: instanceInfo?.toSnapshot() ?? temp.instanceConfig,
            lastVerifiedAtEpochMs: Int64(Date().timeIntervalSince1970 * 1000),
            needsRelogin: false
        )
        try accountStore.upsertAccount(finalContext, setActive: true)
        return finalContext
    }

    func removeAccount(key: AccountKey) async {
        guard let removed = accountStore.removeAccount(key: key) else { return }
        if let metadata = try? await backend.discoverOAuthMetadata(host: removed.serverHost) {
            try? await backend.revokeToken(
                host: removed.serverHost,
                metadata: metadata,
                clientID: removed.clientID,
                clientSecret: removed.clientSecret,
                token: removed.accessToken
            )
        }
    }
}
