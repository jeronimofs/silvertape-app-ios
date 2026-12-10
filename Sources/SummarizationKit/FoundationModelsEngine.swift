// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public enum FoundationModelsError: Error, Equatable, Sendable {
    case guardrailViolation
    case exceededContextWindowSize
    case rateLimited
    case assetsUnavailable
    case unsupportedLanguageOrLocale
}

public protocol FoundationModelsAdapter: Sendable {
    func isAvailable(for languageTag: String) -> Bool
    func generate(systemPrompt: String, userMessage: String, maxSentences: Int) async throws -> String
}

#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, macOS 26.0, *)
@Generable
private struct GenerableClusterSummary {
    @Guide(description: "A concise, neutral summary of the social media posts.")
    var summary: String
}

@available(iOS 26.0, macOS 26.0, *)
public final class SystemFoundationModelsAdapter: FoundationModelsAdapter, @unchecked Sendable {
    public init() {}

    public func isAvailable(for languageTag: String) -> Bool {
        guard case .available = SystemLanguageModel.default.availability else { return false }
        return SystemLanguageModel.default.supportsLocale(Locale(identifier: languageTag))
    }

    public func generate(systemPrompt: String, userMessage: String, maxSentences: Int) async throws -> String {
        do {
            let session = LanguageModelSession(instructions: systemPrompt)
            let response = try await session.respond(
                to: userMessage,
                generating: GenerableClusterSummary.self
            )
            return response.content.summary
        } catch let error as LanguageModelSession.GenerationError {
            switch error {
            case .guardrailViolation:
                throw FoundationModelsError.guardrailViolation
            case .exceededContextWindowSize:
                throw FoundationModelsError.exceededContextWindowSize
            case .rateLimited:
                throw FoundationModelsError.rateLimited
            case .assetsUnavailable:
                throw FoundationModelsError.assetsUnavailable
            case .unsupportedLanguageOrLocale:
                throw FoundationModelsError.unsupportedLanguageOrLocale
            @unknown default:
                throw FoundationModelsError.assetsUnavailable
            }
        }
    }
}
#endif

/// System LLM engine for iOS 26+ Apple Intelligence devices (§6.2).
/// Fresh session per cluster, no tool calling, and safe degradation on guardrail/locale errors.
public actor FoundationModelsEngine: SummarizationEngine {
    public let id: EngineID = .foundationModels
    public let contextTokenBudget: Int = 4096

    private let adapter: any FoundationModelsAdapter

    public init(adapter: any FoundationModelsAdapter) {
        self.adapter = adapter
    }

    public func prepare() async throws {}

    public func summarize(_ request: ClusterRequest) async throws -> ClusterSummary {
        guard adapter.isAvailable(for: request.languageTag) else {
            throw FoundationModelsError.unsupportedLanguageOrLocale
        }
        let sys = PromptBuilder.systemPrompt(languageTag: request.languageTag, maxSentences: request.maxSentences)
        let usr = PromptBuilder.userMessage(posts: request.posts, disableThinking: false)

        do {
            let raw = try await adapter.generate(
                systemPrompt: sys,
                userMessage: usr,
                maxSentences: request.maxSentences
            )
            return ClusterSummary(
                clusterID: request.clusterID,
                text: raw.trimmingCharacters(in: .whitespacesAndNewlines),
                statusIDs: request.posts.map(\.id)
            )
        } catch FoundationModelsError.guardrailViolation {
            // §6.2: never crash, never retry in a loop on guardrail refusal
            return ClusterSummary(
                clusterID: request.clusterID,
                text: OutputValidator.fallbackUnsummarizable,
                statusIDs: request.posts.map(\.id)
            )
        }
    }

    public func unload() async {}
}
