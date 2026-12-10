// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

/// Transport abstraction for fediverse servers (Mastodon REST API v1/v2 primary,
/// ActivityPub C2S optional stretch goal).
public protocol FediverseBackend: Sendable {
    var backendID: String { get }
}
