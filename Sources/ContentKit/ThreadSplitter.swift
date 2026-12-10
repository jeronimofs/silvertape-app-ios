// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public struct ThreadPart: Sendable, Equatable {
    public let index: Int
    public let total: Int
    public let text: String
    public let countedLength: Int
}

/// Pure Swift thread splitter (§10) with Mastodon counting rules and Unicode-safe splitting.
public enum ThreadSplitter {
    private static let urlRegex = try! NSRegularExpression(pattern: #"https?://[^\s<>\]\)]+"#)
    private static let remoteMentionRegex = try! NSRegularExpression(pattern: #"(^|\s)@([A-Za-z0-9_.-]+)@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#)
    private static let protectedTokenRegex = try! NSRegularExpression(
        pattern: #"https?://[^\s<>\]\)]+|(?:^|\s)@[A-Za-z0-9_.-]+(?:@[A-Za-z0-9.-]+\.[A-Za-z]{2,})?|#[A-Za-z0-9_]+|:[A-Za-z0-9_]+:"#
    )

    public static func countCharacters(_ text: String, urlReservedChars: Int = 23) -> Int {
        let placeholder = String(repeating: "x", count: urlReservedChars)
        var normalized = urlRegex.stringByReplacingMatches(
            in: text,
            range: NSRange(text.startIndex..<text.endIndex, in: text),
            withTemplate: placeholder
        )
        normalized = remoteMentionRegex.stringByReplacingMatches(
            in: normalized,
            range: NSRange(normalized.startIndex..<normalized.endIndex, in: normalized),
            withTemplate: "$1@$2"
        )
        return normalized.count
    }

    public static func split(
        _ text: String,
        maxCharacters: Int = 500,
        urlReservedChars: Int = 23,
        includeNumbering: Bool = true
    ) -> [ThreadPart] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let initialCount = countCharacters(trimmed, urlReservedChars: urlReservedChars)
        if initialCount <= maxCharacters {
            return [ThreadPart(index: 1, total: 1, text: trimmed, countedLength: initialCount)]
        }

        var estimatedTotal = 2
        var parts: [String] = []
        while true {
            let suffixBudget = includeNumbering ? " (\(estimatedTotal)/\(estimatedTotal))".count : 0
            let partBudget = max(10, maxCharacters - suffixBudget)
            parts = splitWithBudget(trimmed, budget: partBudget, urlReservedChars: urlReservedChars)
            if !includeNumbering || parts.count <= estimatedTotal {
                let digitsChanged = String(parts.count).count != String(estimatedTotal).count
                if !digitsChanged || !includeNumbering { break }
            }
            if parts.count == estimatedTotal { break }
            estimatedTotal = parts.count
        }

        let total = parts.count
        return parts.enumerated().map { idx, body in
            let finalText = (includeNumbering && total > 1) ? "\(body) (\(idx + 1)/\(total))" : body
            return ThreadPart(
                index: idx + 1,
                total: total,
                text: finalText,
                countedLength: countCharacters(finalText, urlReservedChars: urlReservedChars)
            )
        }
    }

    private static func splitWithBudget(_ text: String, budget: Int, urlReservedChars: Int) -> [String] {
        var result: [String] = []
        var remaining = text.trimmingCharacters(in: .whitespacesAndNewlines)
        while !remaining.isEmpty {
            if countCharacters(remaining, urlReservedChars: urlReservedChars) <= budget {
                result.append(remaining)
                break
            }
            let cut = findBestCutIndex(remaining, budget: budget, urlReservedChars: urlReservedChars)
            let head = String(remaining[..<cut]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !head.isEmpty { result.append(head) }
            remaining = String(remaining[cut...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result
    }

    private static func findBestCutIndex(_ text: String, budget: Int, urlReservedChars: Int) -> String.Index {
        let indices = Array(text.indices) + [text.endIndex]
        var lo = 1
        var hi = indices.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            let prefix = String(text[..<indices[mid]])
            if countCharacters(prefix, urlReservedChars: urlReservedChars) <= budget {
                lo = mid
            } else {
                hi = mid - 1
            }
        }
        let maxIdx = snapOutOfProtectedToken(text, index: indices[lo])
        if maxIdx == text.startIndex {
            return indices[lo]
        }

        // 1. Paragraph boundary
        if let paraRange = text.range(of: "\n\n", options: .backwards, range: text.startIndex..<maxIdx) {
            return paraRange.upperBound
        }

        // 2. Sentence boundary
        var bestSentence: String.Index?
        text.enumerateSubstrings(in: text.startIndex..<maxIdx, options: [.bySentences, .substringNotRequired]) { _, range, _, _ in
            if range.upperBound < maxIdx {
                bestSentence = range.upperBound
            }
        }
        if let bestSentence, bestSentence > text.startIndex {
            return bestSentence
        }

        // 3. Word boundary
        var cursor = maxIdx
        while cursor > text.startIndex {
            let prev = text.index(before: cursor)
            if text[prev].isWhitespace {
                return cursor
            }
            cursor = prev
        }

        // 4. Grapheme cluster boundary (maxIdx is already a Character boundary)
        return maxIdx
    }

    private static func snapOutOfProtectedToken(_ text: String, index: String.Index) -> String.Index {
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        for match in protectedTokenRegex.matches(in: text, range: nsRange) {
            guard let range = Range(match.range, in: text) else { continue }
            var start = range.lowerBound
            if let first = text[start..<range.upperBound].first, first.isWhitespace {
                start = text.index(after: start)
            }
            if index > start && index < range.upperBound {
                return start
            }
        }
        return index
    }
}
