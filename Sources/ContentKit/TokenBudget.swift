// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

/// Conservative token estimator and budget calculator (§6.6).
public enum TokenBudget {
    public static let defaultContextLimit = 4096
    public static let defaultReservedTokens = 700

    public static func usableInputBudget(
        contextLimit: Int = defaultContextLimit,
        reservedForPromptAndOutput: Int = defaultReservedTokens
    ) -> Int {
        max(256, contextLimit - reservedForPromptAndOutput)
    }

    public static func estimateTokens(_ text: String) -> Int {
        guard !text.isEmpty else { return 0 }
        var cjkCount = 0
        var otherCount = 0
        for scalar in text.unicodeScalars {
            if isCJK(scalar.value) {
                cjkCount += 1
            } else {
                otherCount += 1
            }
        }
        let otherTokens = Int(ceil(Double(otherCount) / 3.5))
        return max(1, cjkCount + otherTokens)
    }

    private static func isCJK(_ cp: UInt32) -> Bool {
        (0x4E00...0x9FFF).contains(cp) ||
            (0x3400...0x4DBF).contains(cp) ||
            (0x3040...0x30FF).contains(cp) ||
            (0xAC00...0xD7AF).contains(cp)
    }
}
