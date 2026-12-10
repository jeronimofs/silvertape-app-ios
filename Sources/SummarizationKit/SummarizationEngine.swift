// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import ContentKit

public enum EngineID: String, Sendable {
    case foundationModels
    case mlx
    case mock
}

public struct ClusterPost: Sendable {
    public let id: String
    public let authorDisplay: String
    public let timestampISO: String
    public let plainText: String

    public init(id: String, authorDisplay: String, timestampISO: String, plainText: String) {
        self.id = id
        self.authorDisplay = authorDisplay
        self.timestampISO = timestampISO
        self.plainText = plainText
    }
}

public struct ClusterRequest: Sendable {
    public let clusterID: String
    public let languageTag: String
    public let maxSentences: Int
    public let posts: [ClusterPost]

    public init(clusterID: String, languageTag: String, maxSentences: Int, posts: [ClusterPost]) {
        self.clusterID = clusterID
        self.languageTag = languageTag
        self.maxSentences = maxSentences
        self.posts = posts
    }
}

public struct ClusterSummary: Sendable {
    public let clusterID: String
    public let text: String
    public let statusIDs: [String]

    public init(clusterID: String, text: String, statusIDs: [String]) {
        self.clusterID = clusterID
        self.text = text
        self.statusIDs = statusIDs
    }
}

public protocol SummarizationEngine: Sendable {
    var id: EngineID { get }
    var contextTokenBudget: Int { get }
    func prepare() async throws
    func summarize(_ request: ClusterRequest) async throws -> ClusterSummary
    func unload() async
}

public actor MockSummarizationEngine: SummarizationEngine {
    public let id: EngineID = .mock
    public let contextTokenBudget: Int = 4096

    public init() {}

    public func prepare() async throws {}

    public func summarize(_ request: ClusterRequest) async throws -> ClusterSummary {
        var seen = Set<String>()
        let authors = request.posts.compactMap { post -> String? in
            guard seen.insert(post.authorDisplay).inserted else { return nil }
            return post.authorDisplay
        }.joined(separator: ", ")

        return ClusterSummary(
            clusterID: request.clusterID,
            text: "Mock summary for \(request.posts.count) post(s) by \(authors).",
            statusIDs: request.posts.map(\.id)
        )
    }

    public func unload() async {}
}
