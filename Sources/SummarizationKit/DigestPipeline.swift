// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import ContentKit
import Foundation

public struct PipelineAccount: Sendable {
    public let id: String
    public let acct: String
    public let displayName: String
    public let avatarURL: String?
    public let noteHTML: String?
    public let fieldPairs: [(String, String)]
    public let moved: Bool
    public let suspended: Bool

    public init(
        id: String,
        acct: String,
        displayName: String,
        avatarURL: String? = nil,
        noteHTML: String? = nil,
        fieldPairs: [(String, String)] = [],
        moved: Bool = false,
        suspended: Bool = false
    ) {
        self.id = id
        self.acct = acct
        self.displayName = displayName
        self.avatarURL = avatarURL
        self.noteHTML = noteHTML
        self.fieldPairs = fieldPairs
        self.moved = moved
        self.suspended = suspended
    }

    public func toOptOutInput() -> OptOutProfileInput {
        OptOutProfileInput(
            displayName: displayName,
            noteHTML: noteHTML,
            acct: acct,
            fieldPairs: fieldPairs
        )
    }
}

public struct PipelineMedia: Sendable {
    public let type: String
    public let description: String?

    public init(type: String, description: String? = nil) {
        self.type = type
        self.description = description
    }
}

public struct PipelinePoll: Sendable {
    public let options: [String]

    public init(options: [String]) {
        self.options = options
    }
}

public final class PipelineStatus: Sendable {
    public let id: String
    public let uri: String
    public let createdAtISO: String
    public let contentHTML: String
    public let spoilerText: String
    public let visibility: String
    public let inReplyToID: String?
    public let author: PipelineAccount?
    public let reblogAuthor: PipelineAccount?
    public let reblogStatus: PipelineStatus?
    public let media: [PipelineMedia]
    public let poll: PipelinePoll?
    public let isServerFiltered: Bool

    public init(
        id: String,
        uri: String,
        createdAtISO: String,
        contentHTML: String,
        spoilerText: String = "",
        visibility: String = "public",
        inReplyToID: String? = nil,
        author: PipelineAccount?,
        reblogAuthor: PipelineAccount? = nil,
        reblogStatus: PipelineStatus? = nil,
        media: [PipelineMedia] = [],
        poll: PipelinePoll? = nil,
        isServerFiltered: Bool = false
    ) {
        self.id = id
        self.uri = uri
        self.createdAtISO = createdAtISO
        self.contentHTML = contentHTML
        self.spoilerText = spoilerText
        self.visibility = visibility
        self.inReplyToID = inReplyToID
        self.author = author
        self.reblogAuthor = reblogAuthor
        self.reblogStatus = reblogStatus
        self.media = media
        self.poll = poll
        self.isServerFiltered = isServerFiltered
    }
}

public struct EvaluatedAccount: Sendable, Identifiable {
    public let account: PipelineAccount
    public let optOut: OptOutResult
    public let isMutedOrBlocked: Bool
    public let isManuallyExcluded: Bool

    public var id: String { account.id }

    public var isEligible: Bool {
        optOut.eligible && !isMutedOrBlocked && !isManuallyExcluded && !account.moved && !account.suspended
    }

    public var exclusionReason: String? {
        if !optOut.eligible { return optOut.reason ?? "Not summarized: AI opt-out" }
        if account.suspended { return "Not summarized: account suspended" }
        if account.moved { return "Not summarized: account moved" }
        if isMutedOrBlocked { return "Not summarized: muted or blocked" }
        if isManuallyExcluded { return "Not summarized: manually excluded" }
        return nil
    }
}

public struct DigestPipelineConfig: Sendable {
    public let languageTag: String
    public let maxSentencesPerCluster: Int
    public let lookbackHours: Int
    public let includeBoosts: Bool
    public let includeCwBody: Bool
    public let maxPostsPerAccount: Int
    public let maxPostsPerRun: Int
    public let fetchConcurrency: Int

    public init(
        languageTag: String = "en",
        maxSentencesPerCluster: Int = 3,
        lookbackHours: Int = 24,
        includeBoosts: Bool = false,
        includeCwBody: Bool = false,
        maxPostsPerAccount: Int = 100,
        maxPostsPerRun: Int = 1000,
        fetchConcurrency: Int = 4
    ) {
        self.languageTag = languageTag
        self.maxSentencesPerCluster = maxSentencesPerCluster
        self.lookbackHours = lookbackHours
        self.includeBoosts = includeBoosts
        self.includeCwBody = includeCwBody
        self.maxPostsPerAccount = maxPostsPerAccount
        self.maxPostsPerRun = maxPostsPerRun
        self.fetchConcurrency = fetchConcurrency
    }
}

public struct ProducedDigestItem: Sendable {
    public let clusterID: String
    public let summaryText: String
    public let engineID: EngineID
    public let languageTag: String
    public let authorNames: [String]
    public let statusIDs: [String]
    public let newestPostEpochMs: Int64
    public let maxStatusIDByAuthor: [String: String]
}

public struct DigestProgress: Sendable {
    public let phase: String
    public let completed: Int
    public let total: Int
}

public protocol DigestDataSource: Sendable {
    func fetchAllFollowing() async throws -> [PipelineAccount]
    func fetchMutedAndBlockedIDs() async throws -> Set<String>
    func getManualExclusions() async throws -> Set<String>
    func getLastSeenStatusID(followedAccountID: String) async throws -> String?
    func fetchNewStatuses(
        followedAccountID: String,
        minID: String?,
        includeBoosts: Bool,
        cutoffEpochMs: Int64,
        maxPosts: Int
    ) async throws -> [PipelineStatus]
}

public final class DigestPipeline: Sendable {
    private let optOutMatcher: OptOutMatcher
    private let engine: any SummarizationEngine

    public init(optOutMatcher: OptOutMatcher, engine: any SummarizationEngine) {
        self.optOutMatcher = optOutMatcher
        self.engine = engine
    }

    public func evaluateFollowing(dataSource: any DigestDataSource) async throws -> [EvaluatedAccount] {
        let following = try await dataSource.fetchAllFollowing()
        let mutedOrBlocked = try await dataSource.fetchMutedAndBlockedIDs()
        let manualExclusions = try await dataSource.getManualExclusions()

        return following.map { account in
            EvaluatedAccount(
                account: account,
                optOut: optOutMatcher.evaluate(account.toOptOutInput()),
                isMutedOrBlocked: mutedOrBlocked.contains(account.id),
                isManuallyExcluded: manualExclusions.contains(account.id)
            )
        }
    }

    public func run(
        dataSource: any DigestDataSource,
        config: DigestPipelineConfig = DigestPipelineConfig(),
        nowEpochMs: Int64 = Int64(Date().timeIntervalSince1970 * 1000),
        onProgress: @Sendable (DigestProgress) async -> Void = { _ in },
        onItemProduced: @Sendable (ProducedDigestItem) async -> Void = { _ in }
    ) async throws -> [ProducedDigestItem] {
        // Steps 1-3: load followed accounts, evaluate opt-out, drop ineligible
        let evaluated = try await evaluateFollowing(dataSource: dataSource)
        let eligible = evaluated.filter(\.isEligible)
        let cutoffEpochMs = nowEpochMs - Int64(config.lookbackHours) * 3_600_000

        // Step 4: fetch NEW posts ONLY for eligible accounts (bounded concurrency)
        var fetchedStatuses: [PipelineStatus] = []
        let totalAccounts = eligible.count
        var completedAccounts = 0

        let maxConcurrent = min(4, max(1, config.fetchConcurrency))
        for start in stride(from: 0, to: eligible.count, by: maxConcurrent) {
            let chunk = Array(eligible[start..<min(start + maxConcurrent, eligible.count)])
            let chunkResults = try await withThrowingTaskGroup(of: [PipelineStatus].self) { group in
                for item in chunk {
                    group.addTask {
                        try Task.checkCancellation()
                        let minID = try await dataSource.getLastSeenStatusID(followedAccountID: item.account.id)
                        return try await dataSource.fetchNewStatuses(
                            followedAccountID: item.account.id,
                            minID: minID,
                            includeBoosts: config.includeBoosts,
                            cutoffEpochMs: cutoffEpochMs,
                            maxPosts: config.maxPostsPerAccount
                        )
                    }
                }
                var batch: [PipelineStatus] = []
                for try await statuses in group {
                    batch.append(contentsOf: statuses)
                    completedAccounts += 1
                    await onProgress(DigestProgress(
                        phase: "Checking \(completedAccounts) of \(totalAccounts) accounts…",
                        completed: completedAccounts,
                        total: totalAccounts
                    ))
                }
                return batch
            }
            fetchedStatuses.append(contentsOf: chunkResults)
            if fetchedStatuses.count >= config.maxPostsPerRun { break }
        }

        // Step 5: post filtering and defense in depth
        var seenKeys = Set<String>()
        var sourcePosts: [DigestSourcePost] = []

        for rawStatus in fetchedStatuses.prefix(config.maxPostsPerRun) {
            let effective = rawStatus.reblogStatus ?? rawStatus
            if rawStatus.reblogStatus != nil && !config.includeBoosts { continue }
            if effective.visibility.caseInsensitiveCompare("direct") == .orderedSame { continue }
            if effective.isServerFiltered || rawStatus.isServerFiltered { continue }

            let dedupeKey = "\(effective.uri)|\(effective.id)"
            if !seenKeys.insert(dedupeKey).inserted { continue }

            // Re-run opt-out matcher on embedded status author (and boost author)
            guard optOutMatcher.evaluate(effective.author?.toOptOutInput()).eligible else { continue }
            if rawStatus.reblogStatus != nil, let booster = rawStatus.author {
                guard optOutMatcher.evaluate(booster.toOptOutInput()).eligible else { continue }
            }

            let createdMs = parseEpochMs(effective.createdAtISO) ?? nowEpochMs
            if createdMs < cutoffEpochMs { continue }
            guard let author = effective.author else { continue }

            let plainText = formatPostForLLM(effective, includeCwBody: config.includeCwBody)
            guard !plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }

            sourcePosts.append(
                DigestSourcePost(
                    id: effective.id,
                    authorID: author.id,
                    authorDisplay: author.displayName.isEmpty ? author.acct : author.displayName,
                    createdAtEpochMs: createdMs,
                    plainText: plainText,
                    inReplyToID: effective.inReplyToID
                )
            )
        }

        guard !sourcePosts.isEmpty else { return [] }

        // Step 6: deterministic clustering
        let clusters = ClusterBuilder.build(
            posts: sourcePosts,
            maxTokensPerBundle: max(256, engine.contextTokenBudget - 700)
        )

        // Steps 7-8: summarize each cluster and emit completed items
        var produced: [ProducedDigestItem] = []
        let summarizer = MapReduceSummarizer(engine: engine)
        try await engine.prepare()
        do {
            for (idx, cluster) in clusters.enumerated() {
                try Task.checkCancellation()
                await onProgress(DigestProgress(
                    phase: "Summarizing \(idx + 1) of \(clusters.count)…",
                    completed: idx + 1,
                    total: clusters.count
                ))

                let request = ClusterRequest(
                    clusterID: cluster.clusterID,
                    languageTag: config.languageTag,
                    maxSentences: config.maxSentencesPerCluster,
                    posts: cluster.posts.map { post in
                        let iso = ISO8601DateFormatter().string(
                            from: Date(timeIntervalSince1970: TimeInterval(post.createdAtEpochMs) / 1000.0)
                        )
                        return ClusterPost(
                            id: post.id,
                            authorDisplay: post.authorDisplay,
                            timestampISO: iso,
                            plainText: post.plainText
                        )
                    }
                )
                let summary = try await summarizer.summarizeCluster(request)

                var maxByAuthor: [String: String] = [:]
                for post in cluster.posts {
                    if let existing = maxByAuthor[post.authorID] {
                        if post.id > existing { maxByAuthor[post.authorID] = post.id }
                    } else {
                        maxByAuthor[post.authorID] = post.id
                    }
                }

                var seenAuthors = Set<String>()
                let authorNames = cluster.posts.compactMap { post -> String? in
                    guard seenAuthors.insert(post.authorDisplay).inserted else { return nil }
                    return post.authorDisplay
                }

                let item = ProducedDigestItem(
                    clusterID: cluster.clusterID,
                    summaryText: summary.text,
                    engineID: engine.id,
                    languageTag: config.languageTag,
                    authorNames: authorNames,
                    statusIDs: cluster.statusIDs,
                    newestPostEpochMs: cluster.newestPostEpochMs,
                    maxStatusIDByAuthor: maxByAuthor
                )
                produced.append(item)
                await onItemProduced(item)
            }
            await engine.unload()
        } catch {
            await engine.unload()
            throw error
        }
        return produced
    }

    private func formatPostForLLM(_ status: PipelineStatus, includeCwBody: Bool) -> String {
        var parts: [String] = []
        if !status.spoilerText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append("CW: \(status.spoilerText)")
            if includeCwBody {
                let body = HtmlContentConverter.toPlainText(status.contentHTML)
                if !body.isEmpty { parts.append(body) }
            }
            return parts.joined(separator: "\n")
        }

        let body = HtmlContentConverter.toPlainText(status.contentHTML)
        if !body.isEmpty { parts.append(body) }

        if let poll = status.poll, !poll.options.isEmpty {
            parts.append("Poll: \(poll.options.joined(separator: " | "))")
        }

        if !status.media.isEmpty {
            let labels = status.media.map { m -> String in
                let desc = m.description?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                return desc.isEmpty ? "[\(m.type)]" : "[\(m.type): \(desc)]"
            }
            parts.append(labels.joined(separator: " "))
        }
        return parts.joined(separator: "\n")
    }

    private func parseEpochMs(_ iso: String) -> Int64? {
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f1.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) {
            return Int64(date.timeIntervalSince1970 * 1000)
        }
        return nil
    }
}
