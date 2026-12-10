// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation
import Observation

@Observable
@MainActor
final class AppSettingsStore {
    var forceSelfHostedEngine: Bool {
        didSet { defaults.set(forceSelfHostedEngine, forKey: "force_self_hosted") }
    }
    var lookbackHours: Int {
        didSet { defaults.set(lookbackHours, forKey: "lookback_hours") }
    }
    var includeBoosts: Bool {
        didSet { defaults.set(includeBoosts, forKey: "include_boosts") }
    }
    var includeCwBody: Bool {
        didSet { defaults.set(includeCwBody, forKey: "include_cw_body") }
    }
    var retentionDays: Int {
        didSet { defaults.set(retentionDays, forKey: "retention_days") }
    }

    private let defaults = UserDefaults.standard

    init() {
        self.forceSelfHostedEngine = defaults.bool(forKey: "force_self_hosted")
        let savedHours = defaults.integer(forKey: "lookback_hours")
        self.lookbackHours = savedHours > 0 ? savedHours : 24
        self.includeBoosts = defaults.bool(forKey: "include_boosts")
        self.includeCwBody = defaults.bool(forKey: "include_cw_body")
        let savedDays = defaults.integer(forKey: "retention_days")
        self.retentionDays = savedDays > 0 ? savedDays : 14
    }
}
