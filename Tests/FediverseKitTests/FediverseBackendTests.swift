// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Testing
@testable import FediverseKit

struct StubBackend: FediverseBackend {
    let backendID = "mastodon-rest"
}

@Test func backendProtocolCompiles() {
    let backend = StubBackend()
    #expect(backend.backendID == "mastodon-rest")
}
