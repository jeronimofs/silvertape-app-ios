// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public enum EngineAvailability: Sendable {
    case ready(any SummarizationEngine)
    case needsModelDownload(estimatedBytes: Int64)
    case unsupportedHardware(totalRAMBytes: UInt64, minRAMBytes: UInt64)
}

/// Selects the summarization engine (§4, §6.1) after verifying the 6 GB RAM floor.
public enum EngineSelector {
    // 5.3 GiB reported floor for 6 GB devices (iPhone 15 / 12 Pro / 13 Pro / 14+)
    public static let minReportedRAMBytes: UInt64 = 5_690_000_000

    public static func select(
        totalRAMBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
        forceSelfHosted: Bool,
        isModelDownloaded: Bool,
        expectedModelBytes: Int64,
        createSelfHosted: () -> any SummarizationEngine,
        createFoundationModels: (() -> (any SummarizationEngine)?)? = nil
    ) -> EngineAvailability {
        guard totalRAMBytes >= minReportedRAMBytes else {
            return .unsupportedHardware(totalRAMBytes: totalRAMBytes, minRAMBytes: minReportedRAMBytes)
        }

        if !forceSelfHosted, let fmEngine = createFoundationModels?() {
            return .ready(fmEngine)
        }

        if isModelDownloaded {
            return .ready(createSelfHosted())
        }
        return .needsModelDownload(estimatedBytes: expectedModelBytes)
    }
}
