// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public struct AccountKey: Hashable, Codable, Sendable {
    public let serverHost: String
    public let accountID: String

    public init(serverHost: String, accountID: String) {
        self.serverHost = serverHost
        self.accountID = accountID
    }
}

public struct InstanceConfigSnapshot: Codable, Sendable, Equatable {
    public let maxCharacters: Int
    public let maxMediaAttachments: Int
    public let charactersReservedPerURL: Int
    public let supportsQuotePosts: Bool

    public init(
        maxCharacters: Int = 500,
        maxMediaAttachments: Int = 4,
        charactersReservedPerURL: Int = 23,
        supportsQuotePosts: Bool = false
    ) {
        self.maxCharacters = maxCharacters
        self.maxMediaAttachments = maxMediaAttachments
        self.charactersReservedPerURL = charactersReservedPerURL
        self.supportsQuotePosts = supportsQuotePosts
    }
}

public struct AccountContext: Sendable, Equatable, Identifiable {
    public let serverHost: String
    public let accountID: String
    public let accessToken: String
    public let clientID: String
    public let clientSecret: String
    public let handle: String
    public let displayName: String
    public let avatarURL: String?
    public let instanceConfig: InstanceConfigSnapshot
    public let lastVerifiedAtEpochMs: Int64
    public let needsRelogin: Bool

    public var key: AccountKey { AccountKey(serverHost: serverHost, accountID: accountID) }
    public var id: String { "\(serverHost)::\(accountID)" }

    public init(
        serverHost: String,
        accountID: String,
        accessToken: String,
        clientID: String,
        clientSecret: String,
        handle: String,
        displayName: String,
        avatarURL: String? = nil,
        instanceConfig: InstanceConfigSnapshot = InstanceConfigSnapshot(),
        lastVerifiedAtEpochMs: Int64 = 0,
        needsRelogin: Bool = false
    ) {
        self.serverHost = serverHost
        self.accountID = accountID
        self.accessToken = accessToken
        self.clientID = clientID
        self.clientSecret = clientSecret
        self.handle = handle
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.instanceConfig = instanceConfig
        self.lastVerifiedAtEpochMs = lastVerifiedAtEpochMs
        self.needsRelogin = needsRelogin
    }
}

public struct NodeInfoIndex: Codable, Sendable {
    public let links: [NodeInfoLink]

    public init(links: [NodeInfoLink] = []) {
        self.links = links
    }
}

public struct NodeInfoLink: Codable, Sendable {
    public let rel: String
    public let href: String
}

public struct NodeInfo: Codable, Sendable {
    public let version: String
    public let software: NodeInfoSoftware
}

public struct NodeInfoSoftware: Codable, Sendable {
    public let name: String
    public let version: String
}

public struct InstanceInfo: Codable, Sendable {
    public let domain: String?
    public let title: String?
    public let version: String?
    public let configuration: InstanceConfiguration?
    public let maxTootChars: Int?

    enum CodingKeys: String, CodingKey {
        case domain, title, version, configuration
        case maxTootChars = "max_toot_chars"
    }

    public func toSnapshot() -> InstanceConfigSnapshot {
        InstanceConfigSnapshot(
            maxCharacters: configuration?.statuses?.maxCharacters ?? maxTootChars ?? 500,
            maxMediaAttachments: configuration?.statuses?.maxMediaAttachments ?? 4,
            charactersReservedPerURL: configuration?.statuses?.charactersReservedPerURL ?? 23
        )
    }
}

public struct InstanceConfiguration: Codable, Sendable {
    public let statuses: StatusesConfiguration?
}

public struct StatusesConfiguration: Codable, Sendable {
    public let maxCharacters: Int?
    public let maxMediaAttachments: Int?
    public let charactersReservedPerURL: Int?

    enum CodingKeys: String, CodingKey {
        case maxCharacters = "max_characters"
        case maxMediaAttachments = "max_media_attachments"
        case charactersReservedPerURL = "characters_reserved_per_url"
    }
}

public struct OAuthServerMetadata: Codable, Sendable {
    public let issuer: String?
    public let authorizationEndpoint: String?
    public let tokenEndpoint: String?
    public let revocationEndpoint: String?
    public let codeChallengeMethodsSupported: [String]?

    enum CodingKeys: String, CodingKey {
        case issuer
        case authorizationEndpoint = "authorization_endpoint"
        case tokenEndpoint = "token_endpoint"
        case revocationEndpoint = "revocation_endpoint"
        case codeChallengeMethodsSupported = "code_challenge_methods_supported"
    }

    public init(
        issuer: String? = nil,
        authorizationEndpoint: String? = nil,
        tokenEndpoint: String? = nil,
        revocationEndpoint: String? = nil,
        codeChallengeMethodsSupported: [String]? = nil
    ) {
        self.issuer = issuer
        self.authorizationEndpoint = authorizationEndpoint
        self.tokenEndpoint = tokenEndpoint
        self.revocationEndpoint = revocationEndpoint
        self.codeChallengeMethodsSupported = codeChallengeMethodsSupported
    }

    public func supportsPkceS256() -> Bool {
        (codeChallengeMethodsSupported ?? []).contains { $0.caseInsensitiveCompare("S256") == .orderedSame }
    }
}

public struct OAuthApp: Codable, Sendable {
    public let id: String?
    public let clientID: String
    public let clientSecret: String?

    enum CodingKeys: String, CodingKey {
        case id
        case clientID = "client_id"
        case clientSecret = "client_secret"
    }
}

public struct OAuthToken: Codable, Sendable {
    public let accessToken: String
    public let tokenType: String?
    public let scope: String?
    public let createdAt: Int64?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case tokenType = "token_type"
        case scope
        case createdAt = "created_at"
    }
}

public struct AccountField: Codable, Sendable, Equatable {
    public let name: String?
    public let value: String?
}

public struct MediaAttachment: Codable, Sendable {
    public let id: String?
    public let type: String?
    public let url: String?
    public let previewURL: String?
    public let description: String?

    enum CodingKeys: String, CodingKey {
        case id, type, url, description
        case previewURL = "preview_url"
    }
}

public struct PollOption: Codable, Sendable {
    public let title: String?
    public let votesCount: Int?

    enum CodingKeys: String, CodingKey {
        case title
        case votesCount = "votes_count"
    }
}

public struct Poll: Codable, Sendable {
    public let id: String?
    public let expired: Bool?
    public let multiple: Bool?
    public let votesCount: Int?
    public let options: [PollOption]?

    enum CodingKeys: String, CodingKey {
        case id, expired, multiple, options
        case votesCount = "votes_count"
    }
}

public struct FilterSummary: Codable, Sendable {
    public let id: String?
    public let title: String?
    public let filterAction: String?

    enum CodingKeys: String, CodingKey {
        case id, title
        case filterAction = "filter_action"
    }
}

public struct FilterResult: Codable, Sendable {
    public let filter: FilterSummary?
}

public final class Status: Codable, Sendable {
    public let id: String
    public let uri: String?
    public let createdAt: String?
    public let content: String?
    public let spoilerText: String?
    public let sensitive: Bool?
    public let visibility: String?
    public let inReplyToID: String?
    public let account: Account?
    public let reblog: Status?
    public let mediaAttachments: [MediaAttachment]?
    public let poll: Poll?
    public let filtered: [FilterResult]?
    public let favourited: Bool?
    public let reblogged: Bool?
    public let bookmarked: Bool?
    public let favouritesCount: Int?
    public let reblogsCount: Int?
    public let repliesCount: Int?

    enum CodingKeys: String, CodingKey {
        case id, uri, content, sensitive, visibility, account, reblog, poll, filtered
        case favourited, reblogged, bookmarked
        case createdAt = "created_at"
        case spoilerText = "spoiler_text"
        case inReplyToID = "in_reply_to_id"
        case mediaAttachments = "media_attachments"
        case favouritesCount = "favourites_count"
        case reblogsCount = "reblogs_count"
        case repliesCount = "replies_count"
    }
}

public struct StatusContext: Codable, Sendable {
    public let ancestors: [Status]
    public let descendants: [Status]
}

public struct NotificationItem: Codable, Sendable, Identifiable {
    public let id: String
    public let type: String?
    public let createdAt: String?
    public let account: Account?
    public let status: Status?

    enum CodingKeys: String, CodingKey {
        case id, type, account, status
        case createdAt = "created_at"
    }
}

public struct TagItem: Codable, Sendable {
    public let name: String
    public let url: String?
}

public struct SearchResults: Codable, Sendable {
    public let accounts: [Account]
    public let statuses: [Status]
    public let hashtags: [TagItem]
}

public struct UploadedMedia: Codable, Sendable {
    public let id: String
    public let type: String?
    public let url: String?
    public let previewURL: String?
    public let description: String?

    enum CodingKeys: String, CodingKey {
        case id, type, url, description
        case previewURL = "preview_url"
    }
}

public struct CreateStatusRequest: Sendable {
    public let status: String
    public let idempotencyKey: String
    public let inReplyToID: String?
    public let mediaIDs: [String]
    public let pollOptions: [String]
    public let pollExpiresInSeconds: Int
    public let sensitive: Bool
    public let spoilerText: String?
    public let visibility: String
    public let language: String?
    public let scheduledAt: String?

    public init(
        status: String,
        idempotencyKey: String,
        inReplyToID: String? = nil,
        mediaIDs: [String] = [],
        pollOptions: [String] = [],
        pollExpiresInSeconds: Int = 86_400,
        sensitive: Bool = false,
        spoilerText: String? = nil,
        visibility: String = "public",
        language: String? = nil,
        scheduledAt: String? = nil
    ) {
        self.status = status
        self.idempotencyKey = idempotencyKey
        self.inReplyToID = inReplyToID
        self.mediaIDs = mediaIDs
        self.pollOptions = pollOptions
        self.pollExpiresInSeconds = pollExpiresInSeconds
        self.sensitive = sensitive
        self.spoilerText = spoilerText
        self.visibility = visibility
        self.language = language
        self.scheduledAt = scheduledAt
    }
}

public final class Account: Codable, Sendable {
    public let id: String
    public let username: String?
    public let acct: String?
    public let displayName: String?
    public let note: String?
    public let url: String?
    public let avatar: String?
    public let bot: Bool?
    public let locked: Bool?
    public let suspended: Bool?
    public let limited: Bool?
    public let moved: Account?
    public let fields: [AccountField]?

    enum CodingKeys: String, CodingKey {
        case id, username, acct, note, url, avatar, bot, locked, suspended, limited, moved, fields
        case displayName = "display_name"
    }
}

public struct WebFingerResponse: Codable, Sendable {
    public let subject: String?
    public let links: [WebFingerLink]?
}

public struct WebFingerLink: Codable, Sendable {
    public let rel: String?
    public let type: String?
    public let href: String?
}

public struct MastodonErrorBody: Codable, Sendable {
    public let error: String?
    public let errorDescription: String?
    public let detail: String?

    enum CodingKeys: String, CodingKey {
        case error, detail
        case errorDescription = "error_description"
    }
}

public struct LinkHeader: Sendable, Equatable {
    public let nextURL: String?
    public let prevURL: String?

    public init(nextURL: String? = nil, prevURL: String? = nil) {
        self.nextURL = nextURL
        self.prevURL = prevURL
    }

    public static func parse(_ headerValue: String?) -> LinkHeader {
        guard let headerValue, !headerValue.isEmpty else { return LinkHeader() }
        let pattern = #"<([^>]+)>\s*;\s*rel="([^"]+)""#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return LinkHeader() }
        let nsRange = NSRange(headerValue.startIndex..<headerValue.endIndex, in: headerValue)

        var next: String?
        var prev: String?
        for match in regex.matches(in: headerValue, range: nsRange) {
            guard let urlRange = Range(match.range(at: 1), in: headerValue),
                  let relRange = Range(match.range(at: 2), in: headerValue) else { continue }
            let url = String(headerValue[urlRange])
            let rels = headerValue[relRange].split(whereSeparator: \.isWhitespace).map(String.init)
            if rels.contains("next"), next == nil { next = url }
            if rels.contains("prev"), prev == nil { prev = url }
        }
        return LinkHeader(nextURL: next, prevURL: prev)
    }
}

public struct PagedResult<T: Sendable>: Sendable {
    public let items: [T]
    public let links: LinkHeader

    public init(items: [T], links: LinkHeader) {
        self.items = items
        self.links = links
    }
}
