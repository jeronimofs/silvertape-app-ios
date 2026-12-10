// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation
import SummarizationKit
import UIKit

enum ThermalStateLevel {
    case normal
    case seriousPause
    case criticalStop
}

/// Observes ProcessInfo.thermalState, memory warnings, and background transitions (§6.3).
@MainActor
final class ThermalAndMemoryMonitor {
    private let getActiveEngine: () -> (any SummarizationEngine)?
    private var observers: [NSObjectProtocol] = []

    init(getActiveEngine: @escaping () -> (any SummarizationEngine)?) {
        self.getActiveEngine = getActiveEngine
    }

    func currentThermalState() -> ThermalStateLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .critical: .criticalStop
        case .serious: .seriousPause
        default: .normal
        }
    }

    var isLowPowerModeEnabled: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled
    }

    func startObserving() {
        let center = NotificationCenter.default
        let memObs = center.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.getActiveEngine()?.unload()
            }
        }
        let bgObs = center.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.getActiveEngine()?.unload()
            }
        }
        observers = [memObs, bgObs]
    }

    func stopObserving() {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
    }
}
