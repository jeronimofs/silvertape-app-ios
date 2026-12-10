// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import ContentKit
import Foundation
import Testing
@testable import SummarizationKit

private actor RecordingEngine: SummarizationEngine {
    let id: EngineID = .mock
    let contextTokenBudget: Int = 4096
    private(set) var receivedRequests: [ClusterRequest] = []

    func prepare() async throws {}

    func summarize(_ request: ClusterRequest) async throws -> ClusterSummary {
        receivedRequests.append(request)
        return ClusterSummary(
            clusterID: request.clusterID,
            text: "Summary of \(request.posts.count) post(s)",
            statusIDs: request.posts.map(\.id)
        )
    }

    func unload() async {}
}

private final class StubDataSource: DigestDataSource, @unchecked Sendable {
    let optedOutAuthor: PipelineAccount
    let eligibleAuthor: PipelineAccount
    var queriedAccountIDs: [String] = []

    init(optedOutAuthor: PipelineAccount, eligibleAuthor: PipelineAccount) {
        self.optedOutAuthor = optedOutAuthor
        self.eligibleAuthor = eligibleAuthor
    }

    func fetchAllFollowing() async throws -> [PipelineAccount] {
        [optedOutAuthor, eligibleAuthor]
    }

    func fetchMutedAndBlockedIDs() async throws -> Set<String> { [] }
    func getManualExclusions() async throws -> Set<String> { [] }
    func getLastSeenStatusID(followedAccountID: String) async throws -> String? { nil }

    func fetchNewStatuses(
        followedAccountID: String,
        minID: String?,
        includeBoosts: Bool,
        cutoffEpochMs: Int64,
        maxPosts: Int
    ) async throws -> [PipelineStatus] {
        queriedAccountIDs.append(followedAccountID)
        return [
            PipelineStatus(
                id: "s1",
                uri: "https://example.social/s1",
                createdAtISO: "2026-12-10T10:00:00Z",
                contentHTML: "<p>Normal eligible post</p>",
                author: eligibleAuthor
            ),
            PipelineStatus(
                id: "s2-boost",
                uri: "https://example.social/s2",
                createdAtISO: "2026-12-10T10:05:00Z",
                contentHTML: "",
                author: eligibleAuthor,
                reblogStatus: PipelineStatus(
                    id: "orig-99",
                    uri: "https://example.social/orig-99",
                    createdAtISO: "2026-12-10T09:50:00Z",
                    contentHTML: "<p>SECRET_OPTED_OUT_TEXT</p>",
                    author: optedOutAuthor
                )
            ),
        ]
    }
}

@Test func optedOutAccountIsNeverQueriedAndNeverReachesEngine() async throws {
    let patternsURL = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("shared")
        .appendingPathComponent("OptOutPatterns.json")
    let patternsJSON = try String(contentsOf: patternsURL, encoding: .utf8)
    let matcher = try OptOutMatcher.fromJSON(patternsJSON)

    let optedOutAuthor = PipelineAccount(
        id: "opted-out-1",
        acct: "artist@example.social",
        displayName: "Artist",
        noteHTML: "<p>Illustrator. No AI please!</p>"
    )
    let eligibleAuthor = PipelineAccount(
        id: "eligible-1",
        acct: "alice@example.social",
        displayName: "Alice",
        noteHTML: "<p>Hiking and coffee.</p>"
    )

    let ds = StubDataSource(optedOutAuthor: optedOutAuthor, eligibleAuthor: eligibleAuthor)
    let engine = RecordingEngine()
    let pipeline = DigestPipeline(optOutMatcher: matcher, engine: engine)

    let items = try await pipeline.run(
        dataSource: ds,
        config: DigestPipelineConfig(lookbackHours: 48, includeBoosts: true),
        nowEpochMs: 1_796_900_000_000
    )

    #expect(!ds.queriedAccountIDs.contains("opted-out-1"))
    #expect(ds.queriedAccountIDs == ["eligible-1"])
    #expect(items.count == 1)

    let requests = await engine.receivedRequests
    let allSentText = requests.flatMap(\.posts).map(\.plainText).joined(separator: "\n")
    #expect(allSentText.contains("Normal eligible post"))
    #expect(!allSentText.contains("SECRET_OPTED_OUT_TEXT"))
}
