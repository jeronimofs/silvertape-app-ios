// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Testing
@testable import SummarizationKit

@Test func mockEnginePreservesStatusIDsDeterministically() async throws {
    let engine = MockSummarizationEngine()
    try await engine.prepare()
    let summary = try await engine.summarize(
        ClusterRequest(
            clusterID: "c1",
            languageTag: "en",
            maxSentences: 2,
            posts: [
                ClusterPost(id: "101", authorDisplay: "Alice", timestampISO: "2026-12-10T10:00:00Z", plainText: "Hello world")
            ]
        )
    )
    #expect(summary.statusIDs == ["101"])
    await engine.unload()
}
