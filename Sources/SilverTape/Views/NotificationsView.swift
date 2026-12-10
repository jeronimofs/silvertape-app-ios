// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import ContentKit
import FediverseKit
import SwiftUI

struct NotificationsView: View {
    let context: AccountContext
    let backend: any FediverseBackend
    let onOpenThread: (String) -> Void
    let onOpenProfile: (Account) -> Void

    @State private var items: [NotificationItem] = []
    @State private var isLoading = true

    var body: some View {
        Group {
            if isLoading {
                ProgressView()
            } else if items.isEmpty {
                ContentUnavailableView("notifications_empty", systemImage: "bell")
            } else {
                List(items) { notif in
                    Button {
                        if let st = notif.status {
                            onOpenThread(st.id)
                        } else if let acct = notif.account {
                            onOpenProfile(acct)
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            let name = (notif.account?.displayName?.isEmpty == false ? notif.account?.displayName : nil) ?? notif.account?.acct ?? "Someone"
                            Text("\(name) · \(notif.type ?? "")")
                                .font(.headline)
                            if let content = notif.status?.content {
                                Text(HtmlContentConverter.toPlainText(content))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .task(id: context.id) {
            isLoading = true
            items = (try? await backend.fetchNotifications(context: context, pageURL: nil).items) ?? []
            isLoading = false
        }
    }
}
