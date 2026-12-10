// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import ContentKit
import Foundation

/// Handles §6.6 map-reduce chunking inside a cluster and §6.7 validation + single retry.
public final class MapReduceSummarizer: Sendable {
    private let engine: any SummarizationEngine

    public init(engine: any SummarizationEngine) {
        self.engine = engine
    }

    public func summarizeCluster(_ request: ClusterRequest) async throws -> ClusterSummary {
        let usableBudget = max(256, engine.contextTokenBudget - TokenBudget.defaultReservedTokens)
        let totalTokens = request.posts.reduce(0) { $0 + TokenBudget.estimateTokens($1.plainText) + 20 }

        if totalTokens <= usableBudget {
            return try await summarizeWithRetry(request)
        }

        var chunks: [[ClusterPost]] = []
        var current: [ClusterPost] = []
        var currentTokens = 0

        for post in request.posts {
            let normalized = truncateIfOversized(post, usableBudget: usableBudget)
            let cost = TokenBudget.estimateTokens(normalized.plainText) + 20
            if !current.isEmpty && currentTokens + cost > usableBudget {
                chunks.append(current)
                current = []
                currentTokens = 0
            }
            current.append(normalized)
            currentTokens += cost
        }
        if !current.isEmpty { chunks.append(current) }

        if chunks.count == 1 {
            return try await summarizeWithRetry(
                ClusterRequest(clusterID: request.clusterID, languageTag: request.languageTag, maxSentences: request.maxSentences, posts: chunks[0])
            )
        }

        var intermediatePosts: [ClusterPost] = []
        for (idx, chunk) in chunks.enumerated() {
            let subRequest = ClusterRequest(
                clusterID: "\(request.clusterID)-chunk-\(idx)",
                languageTag: request.languageTag,
                maxSentences: request.maxSentences,
                posts: chunk
            )
            let subSummary = try await summarizeWithRetry(subRequest)
            var seen = Set<String>()
            let authors = chunk.compactMap { seen.insert($0.authorDisplay).inserted ? $0.authorDisplay : nil }.joined(separator: ", ")
            intermediatePosts.append(
                ClusterPost(
                    id: chunk.last?.id ?? "",
                    authorDisplay: authors,
                    timestampISO: chunk.last?.timestampISO ?? "",
                    plainText: subSummary.text
                )
            )
        }

        let finalSummary = try await summarizeWithRetry(
            ClusterRequest(clusterID: request.clusterID, languageTag: request.languageTag, maxSentences: request.maxSentences, posts: intermediatePosts)
        )
        return ClusterSummary(clusterID: finalSummary.clusterID, text: finalSummary.text, statusIDs: request.posts.map(\.id))
    }

    private func summarizeWithRetry(_ request: ClusterRequest) async throws -> ClusterSummary {
        let first = try await engine.summarize(request)
        switch OutputValidator.validate(first.text, sourcePosts: request.posts) {
        case .valid(let cleaned):
            return ClusterSummary(clusterID: first.clusterID, text: cleaned, statusIDs: first.statusIDs)
        case .invalid:
            let second = try await engine.summarize(request)
            switch OutputValidator.validate(second.text, sourcePosts: request.posts) {
            case .valid(let cleaned):
                return ClusterSummary(clusterID: second.clusterID, text: cleaned, statusIDs: second.statusIDs)
            case .invalid:
                return ClusterSummary(clusterID: second.clusterID, text: OutputValidator.fallbackUnsummarizable, statusIDs: second.statusIDs)
            }
        }
    }

    private func truncateIfOversized(_ post: ClusterPost, usableBudget: Int) -> ClusterPost {
        guard TokenBudget.estimateTokens(post.plainText) + 20 > usableBudget else { return post }
        let approxMaxChars = max(100, Int(Double(usableBudget - 40) * 3.0))
        let truncated = post.plainText.count > approxMaxChars
            ? String(post.plainText.prefix(approxMaxChars)).trimmingCharacters(in: .whitespacesAndNewlines) + " [truncated]"
            : post.plainText
        return ClusterPost(id: post.id, authorDisplay: post.authorDisplay, timestampISO: post.timestampISO, plainText: truncated)
    }
}
