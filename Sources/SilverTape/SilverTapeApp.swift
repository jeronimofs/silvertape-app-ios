// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import SwiftUI

@main
struct SilverTapeApp: App {
    var body: some Scene {
        WindowGroup {
            NavigationStack {
                Text("ai_disclosure")
                    .font(.body)
                    .padding()
                    .navigationTitle("digest_title")
            }
        }
    }
}
