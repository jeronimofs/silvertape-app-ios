// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import ContentKit
import FediverseKit
import SwiftUI

struct ProfileView: View {
    let context: AccountContext
    let backend: any FediverseBackend
    let account: Account

    private var domain: String {
        let acct = account.acct ?? ""
        return acct.contains("@") ? String(acct.split(separator: "@").last ?? "") : ""
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    AsyncImage(url: account.avatar.flatMap(URL.init(string:))) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Image(systemName: "person.circle.fill")
                    }
                    .frame(width: 60, height: 60)
                    .clipShape(Circle())

                    VStack(alignment: .leading) {
                        Text((account.displayName?.isEmpty == false ? account.displayName : nil) ?? account.username ?? "")
                            .font(.headline)
                        Text("@\(account.acct ?? "")")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Text(HtmlContentConverter.toPlainText(account.note ?? ""))
            }

            if let fields = account.fields, !fields.isEmpty {
                Section {
                    ForEach(Array(fields.enumerated()), id: \.offset) { _, field in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(HtmlContentConverter.toPlainText(field.name ?? ""))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(HtmlContentConverter.toPlainText(field.value ?? ""))
                        }
                    }
                }
            }

            Section {
                Button("action_follow") {
                    Task { try? await backend.followAccount(context: context, accountID: account.id, follow: true) }
                }
                Button("action_mute") {
                    Task { try? await backend.muteAccount(context: context, accountID: account.id, mute: true) }
                }
                Button("action_block", role: .destructive) {
                    Task { try? await backend.blockAccount(context: context, accountID: account.id, block: true) }
                }
                if !domain.isEmpty {
                    Button(role: .destructive) {
                        Task { try? await backend.blockDomain(context: context, domain: domain, block: true) }
                    } label: {
                        Text("Block \(domain)")
                    }
                }
            }
        }
        .navigationTitle((account.displayName?.isEmpty == false ? account.displayName : nil) ?? account.username ?? "")
    }
}
