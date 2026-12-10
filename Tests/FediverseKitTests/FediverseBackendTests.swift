// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation
import Testing
@testable import FediverseKit

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private func makeStubbedSession() -> URLSession {
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return URLSession(configuration: config)
}

@Test func normalizesHandlesAndURLs() throws {
    #expect(try InstanceNormalizer.normalizeHost("https://mastodon.social/") == "mastodon.social")
    #expect(try InstanceNormalizer.normalizeHost("@alice@Mastodon.Social") == "mastodon.social")
}

@Test func pkceProducesValidS256Challenge() {
    let pkce = PkceHelper.generate()
    #expect(pkce.codeVerifier.count >= 43)
    #expect(pkce.method == "S256")
    #expect(pkce.codeChallenge == PkceHelper.challengeFor(pkce.codeVerifier))
}

@Test func oauthDiscoveryPkceAndPagination() async throws {
    let session = makeStubbedSession()
    let backend = MastodonAPIBackend(session: session)

    StubURLProtocol.handler = { req in
        let url = req.url!
        let path = url.path
        if path == "/.well-known/oauth-authorization-server" {
            let data = Data(#"{"issuer":"https://example.social","code_challenge_methods_supported":["S256"]}"#.utf8)
            return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, data)
        }
        if path == "/api/v1/apps" {
            let data = Data(#"{"id":"1","client_id":"cid","client_secret":"csec"}"#.utf8)
            return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!, data)
        }
        if path == "/api/v1/accounts/1/following" {
            let headers = ["Link": #"<https://example.social/api/v1/accounts/1/following?max_id=50>; rel="next""#]
            let data = Data(#"[{"id":"10","acct":"alice","display_name":"Alice","unknown_key":true}]"#.utf8)
            return (HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: headers)!, data)
        }
        return (HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!, Data())
    }

    let meta = try await backend.discoverOAuthMetadata(host: "example.social")
    #expect(meta.supportsPkceS256())

    let app = try await backend.registerApp(
        host: "example.social",
        clientName: "SilverTape",
        redirectURI: "br.dev.jeronimo.silvertape://oauth/callback"
    )
    let pkce = PkceHelper.generate()
    let authURL = try backend.buildAuthorizeURL(
        host: "example.social",
        metadata: meta,
        clientID: app.clientID,
        redirectURI: "br.dev.jeronimo.silvertape://oauth/callback",
        scopes: "read write",
        pkce: pkce
    )
    #expect(authURL.absoluteString.contains("code_challenge=\(pkce.codeChallenge)"))

    let ctx = AccountContext(
        serverHost: "example.social",
        accountID: "1",
        accessToken: "tok",
        clientID: "cid",
        clientSecret: "csec",
        handle: "me@example.social",
        displayName: "Me"
    )
    let page = try await backend.fetchFollowing(context: ctx, accountID: "1")
    #expect(page.items.count == 1)
    #expect(page.links.nextURL == "https://example.social/api/v1/accounts/1/following?max_id=50")
}
