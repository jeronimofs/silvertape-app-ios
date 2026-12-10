// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation
import Testing
@testable import SummarizationKit

private actor FlakyEngine: SummarizationEngine {
    let id: EngineID = .mlx
    let contextTokenBudget: Int = 4096
    private(set) var calls = 0

    func prepare() async throws {}
    func unload() async {}

    func summarize(_ request: ClusterRequest) async throws -> ClusterSummary {
        calls += 1
        let text = calls == 1 ? "" : "Alice shared photos from her hike."
        return ClusterSummary(clusterID: request.clusterID, text: text, statusIDs: request.posts.map(\.id))
    }
}

private actor AlwaysBadEngine: SummarizationEngine {
    let id: EngineID = .mlx
    let contextTokenBudget: Int = 1000
    private(set) var calls = 0

    func prepare() async throws {}
    func unload() async {}

    func summarize(_ request: ClusterRequest) async throws -> ClusterSummary {
        calls += 1
        let repeated = Array(repeating: "word", count: 10).joined(separator: " ")
        return ClusterSummary(clusterID: request.clusterID, text: repeated, statusIDs: request.posts.map(\.id))
    }
}

private final class FakeMLXAdapter: MLXRuntimeAdapter, @unchecked Sendable {
    var cleared = false
    var unloaded = false

    func loadModel(at directory: URL, contextLimit: Int) async throws {
        #expect(contextLimit == 4096)
    }

    func generate(systemPrompt: String, userMessage: String, maxTokens: Int, temperature: Double, seed: Int) async throws -> String {
        #expect(userMessage.contains("/no_think"))
        return "<think>hmm</think>Summary text."
    }

    func clearCacheBetweenClusters() async { cleared = true }
    func unload() async { unloaded = true }
}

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

@Test func promptBuilderStripsThinkingBlocksAndRetriesMalformedOutput() async throws {
    #expect(PromptBuilder.stripThinkingBlocks("<think>reasoning</think>\nAlice went hiking.") == "Alice went hiking.")

    let flaky = FlakyEngine()
    let summarizer = MapReduceSummarizer(engine: flaky)
    let res = try await summarizer.summarizeCluster(
        ClusterRequest(
            clusterID: "c2",
            languageTag: "en",
            maxSentences: 2,
            posts: [ClusterPost(id: "1", authorDisplay: "Alice", timestampISO: "2026-12-10T10:00:00Z", plainText: "Hiking photos!")]
        )
    )
    #expect(await flaky.calls == 2)
    #expect(res.text == "Alice shared photos from her hike.")
}

@Test func mapReduceSplitsOversizedClusterAndFallsBackOnPersistentFailure() async throws {
    let bad = AlwaysBadEngine()
    let longBody = String(repeating: "Sentence about hiking in the mountains. ", count: 35)
    let posts = (1...4).map { idx in
        ClusterPost(id: "\(idx)", authorDisplay: "Alice", timestampISO: "2026-12-10T10:0\(idx):00Z", plainText: longBody)
    }
    let result = try await MapReduceSummarizer(engine: bad).summarizeCluster(
        ClusterRequest(clusterID: "c3", languageTag: "en", maxSentences: 2, posts: posts)
    )
    #expect(await bad.calls > 2)
    #expect(result.text == OutputValidator.fallbackUnsummarizable)
    #expect(result.statusIDs == ["1", "2", "3", "4"])
}

@Test func mlxEngineLifecycleLoadsGeneratesClearsCacheAndUnloads() async throws {
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let adapter = FakeMLXAdapter()
    let engine = MLXSummarizationEngine(modelDirectory: tmpDir, adapter: adapter)
    try await engine.prepare()
    let out = try await engine.summarize(
        ClusterRequest(clusterID: "c4", languageTag: "en", maxSentences: 2, posts: [
            ClusterPost(id: "1", authorDisplay: "Alice", timestampISO: "2026-12-10T10:00:00Z", plainText: "Post")
        ])
    )
    #expect(out.text == "Summary text.")
    #expect(adapter.cleared)
    await engine.unload()
    #expect(adapter.unloaded)
}

private final class FakeFoundationModelsAdapter: FoundationModelsAdapter, @unchecked Sendable {
    var generateCalls = 0
    func isAvailable(for languageTag: String) -> Bool { languageTag.hasPrefix("en") }
    func generate(systemPrompt: String, userMessage: String, maxSentences: Int) async throws -> String {
        generateCalls += 1
        throw FoundationModelsError.guardrailViolation
    }
}

@Test func foundationModelsHandlesGuardrailWithoutRetryingAndFlagsUnsupportedLocale() async throws {
    let adapter = FakeFoundationModelsAdapter()
    let engine = FoundationModelsEngine(adapter: adapter)
    try await engine.prepare()

    let blocked = try await engine.summarize(
        ClusterRequest(clusterID: "c5", languageTag: "en", maxSentences: 2, posts: [
            ClusterPost(id: "1", authorDisplay: "Alice", timestampISO: "2026-12-10T10:00:00Z", plainText: "Post")
        ])
    )
    #expect(adapter.generateCalls == 1)
    #expect(blocked.text == OutputValidator.fallbackUnsummarizable)

    var threwUnsupported = false
    do {
        _ = try await engine.summarize(
            ClusterRequest(clusterID: "c6", languageTag: "pt-BR", maxSentences: 2, posts: [
                ClusterPost(id: "2", authorDisplay: "Bob", timestampISO: "2026-12-10T10:00:00Z", plainText: "Olá")
            ])
        )
    } catch FoundationModelsError.unsupportedLanguageOrLocale {
        threwUnsupported = true
    }
    #expect(threwUnsupported)
}
