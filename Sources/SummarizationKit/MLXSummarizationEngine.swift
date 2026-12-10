// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public protocol MLXRuntimeAdapter: Sendable {
    func loadModel(at directory: URL, contextLimit: Int) async throws
    func generate(systemPrompt: String, userMessage: String, maxTokens: Int, temperature: Double, seed: Int) async throws -> String
    func clearCacheBetweenClusters() async
    func unload() async
}

/// Self-hosted MLX summarization engine (§6.3, primary path for iPhone 15).
public actor MLXSummarizationEngine: SummarizationEngine {
    public let id: EngineID = .mlx
    public let contextTokenBudget: Int = 4096

    private let modelDirectory: URL
    private let adapter: (any MLXRuntimeAdapter)?
    private let temperature: Double
    private let maxTokens: Int
    private let seed: Int
    private var isLoaded = false

    public init(
        modelDirectory: URL,
        adapter: (any MLXRuntimeAdapter)? = nil,
        temperature: Double = 0.3,
        maxTokens: Int = 160,
        seed: Int = 42
    ) {
        self.modelDirectory = modelDirectory
        self.adapter = adapter
        self.temperature = temperature
        self.maxTokens = maxTokens
        self.seed = seed
    }

    public func prepare() async throws {
        guard !isLoaded else { return }
        guard FileManager.default.fileExists(atPath: modelDirectory.path) else {
            throw NSError(domain: "SilverTape.MLX", code: 1, userInfo: [NSLocalizedDescriptionKey: "Model files not downloaded."])
        }
        guard let adapter else {
            throw NSError(domain: "SilverTape.MLX", code: 2, userInfo: [NSLocalizedDescriptionKey: "MLX runtime adapter is not linked in this build."])
        }
        try await adapter.loadModel(at: modelDirectory, contextLimit: contextTokenBudget)
        isLoaded = true
    }

    public func summarize(_ request: ClusterRequest) async throws -> ClusterSummary {
        guard isLoaded, let adapter else {
            throw NSError(domain: "SilverTape.MLX", code: 3, userInfo: [NSLocalizedDescriptionKey: "MLXSummarizationEngine.prepare() must be called first."])
        }
        let sys = PromptBuilder.systemPrompt(languageTag: request.languageTag, maxSentences: request.maxSentences)
        let usr = PromptBuilder.userMessage(posts: request.posts, disableThinking: true)
        let raw = try await adapter.generate(
            systemPrompt: sys,
            userMessage: usr,
            maxTokens: maxTokens,
            temperature: temperature,
            seed: seed
        )
        await adapter.clearCacheBetweenClusters()
        return ClusterSummary(
            clusterID: request.clusterID,
            text: PromptBuilder.stripThinkingBlocks(raw),
            statusIDs: request.posts.map(\.id)
        )
    }

    public func unload() async {
        guard isLoaded else { return }
        isLoaded = false
        await adapter?.unload()
    }
}
