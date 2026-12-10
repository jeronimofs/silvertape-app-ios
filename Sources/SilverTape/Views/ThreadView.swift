// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import ContentKit
import FediverseKit
import SwiftUI

struct ThreadView: View {
    let context: AccountContext
    let backend: any FediverseBackend
    let statusID: String
    let onOpenProfile: (Account) -> Void

    @State private var statuses: [Status] = []
    @State private var isLoading = true
    @State private var isUnavailable = false
    @State private var reportTarget: Status?
    @State private var reportComment = ""

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
            } else if isUnavailable {
                ContentUnavailableView("thread_unavailable", systemImage: "exclamationmark.bubble")
            } else {
                List(statuses, id: \.id) { status in
                    VStack(alignment: .leading, spacing: 8) {
                        if let author = status.account {
                            Button {
                                onOpenProfile(author)
                            } label: {
                                let name = (author.displayName?.isEmpty == false ? author.displayName : nil) ?? author.username ?? ""
                                Text("\(name) (@\(author.acct ?? ""))")
                                    .font(.caption.bold())
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.tint)
                        }

                        if let cw = status.spoilerText, !cw.isEmpty {
                            Text("CW: \(cw)")
                                .font(.caption.bold())
                                .foregroundStyle(.red)
                        }

                        Text(HtmlContentConverter.toPlainText(status.content ?? ""))
                            .font(.body)

                        HStack(spacing: 20) {
                            Button {
                                Task {
                                    if let updated = try? await backend.favouriteStatus(context: context, statusID: status.id, active: status.favourited != true) {
                                        replaceStatus(updated)
                                    }
                                }
                            } label: {
                                Image(systemName: status.favourited == true ? "heart.fill" : "heart")
                            }
                            .accessibilityLabel("action_favourite")

                            Button {
                                Task {
                                    if let updated = try? await backend.reblogStatus(context: context, statusID: status.id, active: status.reblogged != true, visibility: "public") {
                                        replaceStatus(updated)
                                    }
                                }
                            } label: {
                                Image(systemName: "arrow.2.squarepath")
                            }
                            .accessibilityLabel("action_boost")

                            Button {
                                Task {
                                    if let updated = try? await backend.bookmarkStatus(context: context, statusID: status.id, active: status.bookmarked != true) {
                                        replaceStatus(updated)
                                    }
                                }
                            } label: {
                                Image(systemName: status.bookmarked == true ? "bookmark.fill" : "bookmark")
                            }
                            .accessibilityLabel("action_bookmark")

                            Button {
                                reportTarget = status
                            } label: {
                                Image(systemName: "exclamationmark.triangle")
                            }
                            .accessibilityLabel("action_report")
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle("thread_title")
        .task(id: statusID) {
            isLoading = true
            isUnavailable = false
            do {
                let target = try await backend.fetchStatus(context: context, statusID: statusID)
                let ctx = try await backend.fetchStatusContext(context: context, statusID: statusID)
                statuses = ctx.ancestors + [target] + ctx.descendants
            } catch {
                isUnavailable = true
            }
            isLoading = false
        }
        .alert("action_report", isPresented: Binding(
            get: { reportTarget != nil },
            set: { if !$0 { reportTarget = nil } }
        )) {
            TextField("report_reason_hint", text: $reportComment)
            Button("action_report", role: .destructive) {
                let acctID = reportTarget?.account?.id
                let sid = reportTarget?.id
                let comment = reportComment
                reportTarget = nil
                reportComment = ""
                if let acctID, let sid {
                    Task {
                        try? await backend.reportAccount(context: context, accountID: acctID, statusIDs: [sid], comment: comment)
                    }
                }
            }
            Button("accounts_cancel", role: .cancel) { reportTarget = nil }
        }
    }

    private func replaceStatus(_ updated: Status) {
        statuses = statuses.map { $0.id == updated.id ? updated : $0 }
    }
}
