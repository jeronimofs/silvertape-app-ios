// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public struct DigestSourcePost: Sendable, Equatable {
    public let id: String
    public let authorID: String
    public let authorDisplay: String
    public let createdAtEpochMs: Int64
    public let plainText: String
    public let inReplyToID: String?

    public init(
        id: String,
        authorID: String,
        authorDisplay: String,
        createdAtEpochMs: Int64,
        plainText: String,
        inReplyToID: String? = nil
    ) {
        self.id = id
        self.authorID = authorID
        self.authorDisplay = authorDisplay
        self.createdAtEpochMs = createdAtEpochMs
        self.plainText = plainText
        self.inReplyToID = inReplyToID
    }
}

public enum ClusterKind: Sendable, Equatable {
    case thread
    case authorBundle
}

public struct PostCluster: Sendable, Equatable {
    public let clusterID: String
    public let kind: ClusterKind
    public let posts: [DigestSourcePost]
    public let newestPostEpochMs: Int64

    public var statusIDs: [String] { posts.map(\.id) }
}

/// Deterministic clustering (§7.6): no LLM, no embeddings, no relevance ranking.
public enum ClusterBuilder {
    public static func build(
        posts: [DigestSourcePost],
        maxTokensPerBundle: Int = TokenBudget.usableInputBudget()
    ) -> [PostCluster] {
        guard !posts.isEmpty else { return [] }

        let byID = Dictionary(uniqueKeysWithValues: posts.map { ($0.id, $0) })
        var adj: [String: [String]] = [:]
        for post in posts {
            if let parent = post.inReplyToID, byID[parent] != nil {
                adj[post.id, default: []].append(parent)
                adj[parent, default: []].append(post.id)
            }
        }

        var visited = Set<String>()
        var clusters: [PostCluster] = []
        var standalone: [DigestSourcePost] = []

        for post in posts {
            if visited.contains(post.id) { continue }
            if adj[post.id] == nil {
                standalone.append(post)
                visited.insert(post.id)
                continue
            }

            var component: [DigestSourcePost] = []
            var queue: [String] = [post.id]
            visited.insert(post.id)
            while !queue.isEmpty {
                let curr = queue.removeFirst()
                if let p = byID[curr] { component.append(p) }
                for nbr in adj[curr] ?? [] where visited.insert(nbr).inserted {
                    queue.append(nbr)
                }
            }
            let sorted = component.sorted {
                ($0.createdAtEpochMs, $0.id) < ($1.createdAtEpochMs, $1.id)
            }
            clusters.append(
                PostCluster(
                    clusterID: "thread-\(sorted[0].id)",
                    kind: .thread,
                    posts: sorted,
                    newestPostEpochMs: sorted.map(\.createdAtEpochMs).max() ?? 0
                )
            )
        }

        let sortedStandalone = standalone.sorted {
            ($0.createdAtEpochMs, $0.id) < ($1.createdAtEpochMs, $1.id)
        }
        let byAuthor = Dictionary(grouping: sortedStandalone, by: \.authorID)

        for (authorID, authorPosts) in byAuthor {
            var currentBatch: [DigestSourcePost] = []
            var currentTokens = 0
            var batchIndex = 0

            for post in authorPosts {
                let cost = TokenBudget.estimateTokens(post.plainText) + 20
                if !currentBatch.isEmpty && currentTokens + cost > maxTokensPerBundle {
                    clusters.append(
                        PostCluster(
                            clusterID: "author-\(authorID)-\(batchIndex)",
                            kind: .authorBundle,
                            posts: currentBatch,
                            newestPostEpochMs: currentBatch.map(\.createdAtEpochMs).max() ?? 0
                        )
                    )
                    batchIndex += 1
                    currentBatch = []
                    currentTokens = 0
                }
                currentBatch.append(post)
                currentTokens += cost
            }
            if !currentBatch.isEmpty {
                clusters.append(
                    PostCluster(
                        clusterID: "author-\(authorID)-\(batchIndex)",
                        kind: .authorBundle,
                        posts: currentBatch,
                        newestPostEpochMs: currentBatch.map(\.createdAtEpochMs).max() ?? 0
                    )
                )
            }
        }

        return clusters.sorted {
            if $0.newestPostEpochMs != $1.newestPostEpochMs {
                return $0.newestPostEpochMs > $1.newestPostEpochMs
            }
            return $0.clusterID < $1.clusterID
        }
    }
}
