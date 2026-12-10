// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import ContentKit
import FediverseKit
import SwiftUI

struct SearchView: View {
    let context: AccountContext
    let backend: any FediverseBackend
    let onOpenThread: (String) -> Void
    let onOpenProfile: (Account) -> Void

    @State private var query = ""
    @State private var results: SearchResults?

    var body: some View {
        List {
            if let res = results {
                if !res.accounts.isEmpty {
                    Section("search_accounts") {
                        ForEach(res.accounts, id: \.id) { account in
                            Button {
                                onOpenProfile(account)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text((account.displayName?.isEmpty == false ? account.displayName : nil) ?? account.username ?? "")
                                    Text("@\(account.acct ?? "")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if !res.statuses.isEmpty {
                    Section("search_posts") {
                        ForEach(res.statuses, id: \.id) { status in
                            Button {
                                onOpenThread(status.id)
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(HtmlContentConverter.toPlainText(status.content ?? ""))
                                        .lineLimit(3)
                                    Text("@\(status.account?.acct ?? "")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if !res.hashtags.isEmpty {
                    Section("search_hashtags") {
                        ForEach(res.hashtags, id: \.name) { tag in
                            Text("#\(tag.name)")
                        }
                    }
                }
            }
        }
        .searchable(text: $query, prompt: "search_hint")
        .onSubmit(of: .search) {
            Task {
                results = try? await backend.search(context: context, query: query, resolve: true)
            }
        }
    }
}
