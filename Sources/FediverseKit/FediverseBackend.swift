// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public enum FediverseAPIError: Error, Equatable, Sendable {
    case unauthorized(String)
    case httpError(statusCode: Int, message: String, errorCode: String?)
    case invalidURL(String)
    case invalidResponse
}

/// Transport abstraction for fediverse servers (Mastodon REST API v1/v2 primary,
/// ActivityPub C2S optional stretch goal).
/// All authenticated methods take an explicit `AccountContext` (no global singleton).
public protocol FediverseBackend: Sendable {
    var backendID: String { get }

    func fetchNodeInfo(host: String) async throws -> NodeInfo?
    func fetchInstanceInfo(host: String) async throws -> InstanceInfo
    func discoverOAuthMetadata(host: String) async throws -> OAuthServerMetadata

    func registerApp(
        host: String,
        clientName: String,
        redirectURI: String,
        scopes: String,
        website: String?
    ) async throws -> OAuthApp

    func buildAuthorizeURL(
        host: String,
        metadata: OAuthServerMetadata,
        clientID: String,
        redirectURI: String,
        scopes: String,
        pkce: PkceChallenge
    ) throws -> URL

    func exchangeCodeForToken(
        host: String,
        metadata: OAuthServerMetadata,
        clientID: String,
        clientSecret: String,
        redirectURI: String,
        code: String,
        codeVerifier: String?
    ) async throws -> OAuthToken

    func revokeToken(
        host: String,
        metadata: OAuthServerMetadata,
        clientID: String,
        clientSecret: String,
        token: String
    ) async throws

    func verifyCredentials(context: AccountContext) async throws -> Account

    func fetchFollowing(
        context: AccountContext,
        accountID: String,
        pageURL: String?
    ) async throws -> PagedResult<Account>

    func fetchMutes(
        context: AccountContext,
        pageURL: String?
    ) async throws -> PagedResult<Account>

    func fetchBlocks(
        context: AccountContext,
        pageURL: String?
    ) async throws -> PagedResult<Account>

    func fetchAccountStatuses(
        context: AccountContext,
        accountID: String,
        minID: String?,
        excludeReplies: Bool,
        excludeReblogs: Bool,
        pageURL: String?
    ) async throws -> PagedResult<Status>

    func fetchStatus(context: AccountContext, statusID: String) async throws -> Status
    func fetchStatusContext(context: AccountContext, statusID: String) async throws -> StatusContext
    func favouriteStatus(context: AccountContext, statusID: String, active: Bool) async throws -> Status
    func reblogStatus(context: AccountContext, statusID: String, active: Bool, visibility: String) async throws -> Status
    func bookmarkStatus(context: AccountContext, statusID: String, active: Bool) async throws -> Status

    func fetchAccount(context: AccountContext, accountID: String) async throws -> Account
    func followAccount(context: AccountContext, accountID: String, follow: Bool) async throws
    func muteAccount(context: AccountContext, accountID: String, mute: Bool) async throws
    func blockAccount(context: AccountContext, accountID: String, block: Bool) async throws
    func blockDomain(context: AccountContext, domain: String, block: Bool) async throws
    func reportAccount(context: AccountContext, accountID: String, statusIDs: [String], comment: String) async throws

    func fetchNotifications(context: AccountContext, pageURL: String?) async throws -> PagedResult<NotificationItem>
    func search(context: AccountContext, query: String, resolve: Bool) async throws -> SearchResults

    func createStatus(context: AccountContext, request: CreateStatusRequest) async throws -> Status
    func editStatus(context: AccountContext, statusID: String, status: String, spoilerText: String?) async throws -> Status
    func deleteStatus(context: AccountContext, statusID: String) async throws
    func uploadMedia(
        context: AccountContext,
        data: Data,
        mimeType: String,
        fileName: String,
        description: String?
    ) async throws -> UploadedMedia

    func resolveWebFinger(handle: String) async throws -> WebFingerResponse
}
