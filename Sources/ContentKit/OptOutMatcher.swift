// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public struct OptOutPatternFile: Codable, Sendable {
    public let version: Int
    public let patterns: [OptOutPatternEntry]
}

public struct OptOutPatternEntry: Codable, Sendable {
    public let id: String
    public let lang: String
    public let regex: String
    public let configurable: Bool
}

public struct OptOutProfileInput: Sendable {
    public let displayName: String?
    public let noteHTML: String?
    public let acct: String?
    public let fieldPairs: [(String, String)]

    public init(
        displayName: String? = nil,
        noteHTML: String? = nil,
        acct: String? = nil,
        fieldPairs: [(String, String)] = []
    ) {
        self.displayName = displayName
        self.noteHTML = noteHTML
        self.acct = acct
        self.fieldPairs = fieldPairs
    }
}

public struct OptOutResult: Sendable, Equatable {
    public let eligible: Bool
    public let ruleID: String?
    public let matchedText: String?
    public let reason: String?

    public init(eligible: Bool, ruleID: String? = nil, matchedText: String? = nil, reason: String? = nil) {
        self.eligible = eligible
        self.ruleID = ruleID
        self.matchedText = matchedText
        self.reason = reason
    }
}

/// Deterministic, fail-closed AI opt-out detector (§7.2).
public final class OptOutMatcher: Sendable {
    private let compiled: [(entry: OptOutPatternEntry, regex: NSRegularExpression)]

    public init(patterns: [OptOutPatternEntry], includeConfigurableBotRules: Bool = true) throws {
        self.compiled = try patterns
            .filter { includeConfigurableBotRules || !$0.configurable }
            .map { entry in
                let regex = try NSRegularExpression(pattern: entry.regex, options: [.dotMatchesLineSeparators])
                return (entry, regex)
            }
    }

    public static func fromJSON(_ jsonString: String, includeConfigurableBotRules: Bool = true) throws -> OptOutMatcher {
        let parsed = try JSONDecoder().decode(OptOutPatternFile.self, from: Data(jsonString.utf8))
        return try OptOutMatcher(patterns: parsed.patterns, includeConfigurableBotRules: includeConfigurableBotRules)
    }

    public func evaluate(_ profile: OptOutProfileInput?) -> OptOutResult {
        guard let profile, let noteHTML = profile.noteHTML else {
            return OptOutResult(
                eligible: false,
                ruleID: "fail-closed-missing-profile",
                reason: "Profile bio could not be evaluated"
            )
        }

        var segments: [String] = []
        if let displayName = profile.displayName { segments.append(displayName) }
        if let acct = profile.acct { segments.append(acct) }
        segments.append(HtmlContentConverter.toPlainText(noteHTML))
        for (k, v) in profile.fieldPairs {
            segments.append(HtmlContentConverter.toPlainText(k))
            segments.append(HtmlContentConverter.toPlainText(v))
        }

        for segment in segments {
            let normalized = Self.normalize(segment)
            guard !normalized.isEmpty else { continue }
            let range = NSRange(normalized.startIndex..<normalized.endIndex, in: normalized)
            for (entry, regex) in compiled {
                if let match = regex.firstMatch(in: normalized, range: range),
                   let matchedRange = Range(match.range, in: normalized) {
                    return OptOutResult(
                        eligible: false,
                        ruleID: entry.id,
                        matchedText: String(normalized[matchedRange]),
                        reason: "Profile mentions AI opt-out (\(entry.id))"
                    )
                }
            }
        }

        return OptOutResult(eligible: true)
    }

    public static func normalize(_ raw: String) -> String {
        let plain = HtmlContentConverter.toPlainText(raw)
        let nfkc = plain.precomposedStringWithCompatibilityMapping
        let nfd = nfkc.decomposedStringWithCanonicalMapping
        let noMarks = nfd.replacingOccurrences(of: #"\p{Mn}+"#, with: "", options: .regularExpression)
        let lowered = noMarks.lowercased()
        let noApostrophes = lowered.replacingOccurrences(of: #"['’`]"#, with: "", options: .regularExpression)
        let spaced = noApostrophes.replacingOccurrences(of: #"[^\p{L}\p{N}\s]"#, with: " ", options: .regularExpression)
        return spaced.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
