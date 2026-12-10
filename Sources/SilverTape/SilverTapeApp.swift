// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import AuthenticationServices
import FediverseKit
import SwiftUI

@main
struct SilverTapeApp: App {
    @State private var accountStore = AccountStore()

    var body: some Scene {
        WindowGroup {
            DigestRootView(accountStore: accountStore)
        }
    }
}

private struct DigestRootView: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    let accountStore: AccountStore
    private let backend = MastodonAPIBackend()

    @State private var showAddAccount = false
    @State private var instanceInput = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let current = accountStore.activeAccount {
                    if current.needsRelogin {
                        ContentUnavailableView {
                            Label("accounts_needs_relogin", systemImage: "exclamationmark.triangle")
                        } actions: {
                            Button("accounts_relogin") {
                                Task { await startSignIn(host: current.serverHost) }
                            }
                        }
                    }
                } else {
                    ContentUnavailableView {
                        Label("accounts_none", systemImage: "person.crop.circle.badge.plus")
                    } actions: {
                        Button("accounts_add") {
                            showAddAccount = true
                        }
                    }
                }

                Spacer()

                Text("ai_disclosure")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding()
            .navigationTitle(accountStore.activeAccount.map { "@\($0.handle)" } ?? String(localized: "digest_title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        ForEach(accountStore.accounts) { account in
                            Button {
                                accountStore.switchActive(to: account.key)
                            } label: {
                                Label("@\(account.handle)", systemImage: account.key == accountStore.activeAccount?.key ? "checkmark" : "person.circle")
                            }
                        }
                        if !accountStore.accounts.isEmpty {
                            Divider()
                        }
                        Button {
                            showAddAccount = true
                        } label: {
                            Label("accounts_add", systemImage: "plus")
                        }
                    } label: {
                        Label("accounts_switch", systemImage: "person.crop.circle")
                    }
                }
            }
            .sheet(isPresented: $showAddAccount) {
                NavigationStack {
                    Form {
                        Section {
                            TextField("accounts_instance_hint", text: $instanceInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                        }
                    }
                    .navigationTitle("accounts_add")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("accounts_cancel") {
                                showAddAccount = false
                            }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("accounts_sign_in") {
                                let host = instanceInput
                                showAddAccount = false
                                instanceInput = ""
                                Task { await startSignIn(host: host) }
                            }
                            .disabled(instanceInput.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }
            }
            .alert("OAuth Error", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func startSignIn(host: String) async {
        let coordinator = OAuthCoordinator(backend: backend, accountStore: accountStore)
        do {
            _ = try await coordinator.signIn(rawHostInput: host, authenticate: webAuthenticationSession)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
