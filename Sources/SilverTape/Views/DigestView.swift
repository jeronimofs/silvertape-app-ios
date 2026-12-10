// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import SummarizationKit
import SwiftUI

struct DigestView: View {
    let items: [DigestItemRecord]
    let isRunning: Bool
    let progress: DigestProgress?
    let onCatchMeUp: () -> Void
    let onCancel: () -> Void
    var onOpenDigestItem: (DigestItemRecord) -> Void = { _ in }

    var body: some View {
        VStack(spacing: 0) {
            if isRunning {
                VStack(alignment: .leading, spacing: 6) {
                    if let progress, progress.total > 0 {
                        ProgressView(value: Double(progress.completed), total: Double(progress.total))
                    } else {
                        ProgressView()
                    }
                    HStack {
                        Text(progress?.phase ?? String(localized: "digest_running"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("accounts_cancel", action: onCancel)
                            .font(.caption)
                    }
                }
                .padding()
            }

            if items.isEmpty && !isRunning {
                ContentUnavailableView {
                    Label("digest_title", systemImage: "text.bubble")
                } description: {
                    Text("digest_empty")
                } actions: {
                    Button("digest_catch_up", action: onCatchMeUp)
                        .buttonStyle(.borderedProminent)
                }
            } else {
                List(items, id: \.compositeKey) { item in
                    let postCount = item.statusIDsJoined.split(separator: ",").count
                    Button {
                        onOpenDigestItem(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(item.summaryText)
                                .font(.body)
                            Text("\(item.authorNamesJoined) · \(postCount) post(s)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
                .refreshable {
                    onCatchMeUp()
                }
            }

            Text("ai_disclosure")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal)
                .padding(.vertical, 8)
        }
    }
}
