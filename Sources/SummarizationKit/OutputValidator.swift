// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

/// Validates LLM output (§6.7): non-empty, length-bounded, not an echo of input,
/// and free of runaway token repetition.
public enum OutputValidator {
    public static let fallbackUnsummarizable = "Could not be summarized; tap to read the originals."
    private static let maxOutputChars = 1200

    public enum ValidationResult: Sendable, Equatable {
        case valid(String)
        case invalid(String)
    }

    public static func validate(_ rawOutput: String, sourcePosts: [ClusterPost]) -> ValidationResult {
        let cleaned = PromptBuilder.stripThinkingBlocks(rawOutput)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        if cleaned.isEmpty { return .invalid("Empty output") }
        if cleaned.count > maxOutputChars { return .invalid("Output too long") }
        if cleaned.localizedCaseInsensitiveContains("<posts>") || cleaned.localizedCaseInsensitiveContains("</posts>") {
            return .invalid("Echoed prompt delimiters")
        }

        let joinedSource = sourcePosts
            .map { $0.plainText.trimmingCharacters(in: .whitespacesAndNewlines) }
            .joined(separator: " ")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if joinedSource.count >= 24 && cleaned.caseInsensitiveCompare(joinedSource) == .orderedSame {
            return .invalid("Copied input verbatim")
        }

        if hasRunawayRepetition(cleaned) {
            return .invalid("Runaway repetition")
        }

        return .valid(cleaned)
    }

    private static func hasRunawayRepetition(_ text: String) -> Bool {
        let words = text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        guard words.count >= 8 else { return false }
        var consecutive = 1
        for i in 1..<words.count {
            if words[i] == words[i - 1] {
                consecutive += 1
                if consecutive >= 5 { return true }
            } else {
                consecutive = 1
            }
        }
        return false
    }
}
