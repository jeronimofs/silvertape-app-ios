// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import SummarizationKit
import SwiftUI

enum FollowingFilter: String, CaseIterable, Identifiable {
    case all
    case summarized
    case notSummarized

    var id: String { rawValue }
}

struct FollowingView: View {
    let accounts: [EvaluatedAccount]
    let isLoading: Bool
    let onToggleManualExclusion: (String, Bool) -> Void

    @State private var filter: FollowingFilter = .all
    @State private var selectedAccount: EvaluatedAccount?

    private var filtered: [EvaluatedAccount] {
        switch filter {
        case .all: accounts
        case .summarized: accounts.filter(\.isEligible)
        case .notSummarized: accounts.filter { !$0.isEligible }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("Filter", selection: $filter) {
                Text("following_filter_all").tag(FollowingFilter.all)
                Text("following_filter_summarized").tag(FollowingFilter.summarized)
                Text("following_filter_not_summarized").tag(FollowingFilter.notSummarized)
            }
            .pickerStyle(.segmented)
            .padding()

            if isLoading {
                Spacer()
                ProgressView()
                Spacer()
            } else if filtered.isEmpty {
                ContentUnavailableView(
                    "following_title",
                    systemImage: "person.2"
                )
            } else {
                List(filtered) { item in
                    let excluded = !item.isEligible
                    Button {
                        selectedAccount = item
                    } label: {
                        HStack(spacing: 12) {
                            AsyncImage(url: item.account.avatarURL.flatMap(URL.init(string:))) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                Image(systemName: "person.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .frame(width: 40, height: 40)
                            .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.account.displayName)
                                    .foregroundStyle(excluded ? .red : .primary)
                                Text("@\(item.account.acct)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                if excluded {
                                    Label(
                                        item.exclusionReason ?? String(localized: "following_not_summarized"),
                                        systemImage: "nosign"
                                    )
                                    .font(.caption)
                                    .foregroundStyle(.red)
                                }
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sheet(item: $selectedAccount) { item in
            NavigationStack {
                Form {
                    Section {
                        Text(item.account.displayName)
                            .foregroundStyle(item.isEligible ? .primary : .red)
                        Text("@\(item.account.acct)")
                            .foregroundStyle(.secondary)
                    }
                    if !item.optOut.eligible {
                        Section {
                            Label(
                                item.exclusionReason ?? String(localized: "following_not_summarized"),
                                systemImage: "nosign"
                            )
                            .foregroundStyle(.red)
                            if let excerpt = item.optOut.matchedText {
                                Text("Matched: \"\(excerpt)\"")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Section {
                            Toggle(
                                "following_manual_exclude",
                                isOn: Binding(
                                    get: { item.isManuallyExcluded },
                                    set: { newValue in
                                        onToggleManualExclusion(item.account.id, newValue)
                                        selectedAccount = nil
                                    }
                                )
                            )
                        }
                    }
                }
                .navigationTitle(item.account.displayName)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("accounts_cancel") { selectedAccount = nil }
                    }
                }
            }
        }
    }
}
