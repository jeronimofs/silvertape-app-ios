// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import AuthenticationServices
import ContentKit
import FediverseKit
import SummarizationKit
import SwiftData
import SwiftUI

@main
struct SilverTapeApp: App {
    @State private var accountStore = AccountStore()
    private let modelContainer: ModelContainer

    init() {
        self.modelContainer = try! SilverTapeModelContainer.create()
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(accountStore: accountStore, modelContainer: modelContainer)
                .modelContainer(modelContainer)
        }
    }
}

private struct RootTabView: View {
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \DigestItemRecord.newestPostEpochMs, order: .reverse) private var allDigests: [DigestItemRecord]

    let accountStore: AccountStore
    let modelContainer: ModelContainer
    private let backend = MastodonAPIBackend()

    @State private var selectedTab = 0
    @State private var showAddAccount = false
    @State private var instanceInput = ""
    @State private var errorMessage: String?

    @State private var isRunningDigest = false
    @State private var digestProgress: DigestProgress?
    @State private var digestTask: Task<Void, Never>?

    @State private var evaluatedFollowing: [EvaluatedAccount] = []
    @State private var isLoadingFollowing = false

    @State private var openThreadStatusID: String?
    @State private var openProfileAccount: Account?
    @State private var showCompose = false
    @State private var showSettings = false
    @State private var settingsStore = AppSettingsStore()
    @State private var modelStore = ModelStore()

    private var activeDigests: [DigestItemRecord] {
        guard let current = accountStore.activeAccount else { return [] }
        return allDigests.filter { $0.serverHost == current.serverHost && $0.accountID == current.accountID }
    }

    var body: some View {
        NavigationStack {
            Group {
                if let current = accountStore.activeAccount {
                    if current.needsRelogin {
                        ContentUnavailableView {
                            Label("accounts_needs_relogin", systemImage: "exclamationmark.triangle")
                        } actions: {
                            Button("accounts_relogin") {
                                Task { await startSignIn(host: current.serverHost) }
                            }
                        }
                    } else {
                        TabView(selection: $selectedTab) {
                            DigestView(
                                items: activeDigests,
                                isRunning: isRunningDigest,
                                progress: digestProgress,
                                onCatchMeUp: { runCatchMeUp() },
                                onCancel: { digestTask?.cancel() },
                                onOpenDigestItem: { item in
                                    openThreadStatusID = item.statusIDsJoined.split(separator: ",").first.map(String.init)
                                }
                            )
                            .tabItem {
                                Label("digest_title", systemImage: "house")
                            }
                            .tag(0)

                            FollowingView(
                                accounts: evaluatedFollowing,
                                isLoading: isLoadingFollowing,
                                onToggleManualExclusion: { followedID, exclude in
                                    toggleManualExclusion(account: current, followedID: followedID, exclude: exclude)
                                }
                            )
                            .tabItem {
                                Label("following_title", systemImage: "person.2")
                            }
                            .tag(1)

                            NotificationsView(
                                context: current,
                                backend: backend,
                                onOpenThread: { openThreadStatusID = $0 },
                                onOpenProfile: { openProfileAccount = $0 }
                            )
                            .tabItem {
                                Label("notifications_title", systemImage: "bell")
                            }
                            .tag(2)

                            SearchView(
                                context: current,
                                backend: backend,
                                onOpenThread: { openThreadStatusID = $0 },
                                onOpenProfile: { openProfileAccount = $0 }
                            )
                            .tabItem {
                                Label("search_title", systemImage: "magnifyingglass")
                            }
                            .tag(3)
                        }
                        .onChange(of: selectedTab) { _, newTab in
                            if newTab == 1 { Task { await refreshFollowing() } }
                        }
                    }
                } else {
                    ContentUnavailableView {
                        Label("accounts_none", systemImage: "person.crop.circle.badge.plus")
                    } actions: {
                        Button("accounts_add") { showAddAccount = true }
                    }
                }
            }
            .navigationTitle(
                selectedTab == 0 ? String(localized: "digest_title")
                    : selectedTab == 1 ? String(localized: "following_title")
                    : selectedTab == 2 ? String(localized: "notifications_title")
                    : String(localized: "search_title")
            )
            .navigationDestination(isPresented: Binding(
                get: { openThreadStatusID != nil },
                set: { if !$0 { openThreadStatusID = nil } }
            )) {
                if let current = accountStore.activeAccount, let sid = openThreadStatusID {
                    ThreadView(
                        context: current,
                        backend: backend,
                        statusID: sid,
                        onOpenProfile: { openProfileAccount = $0 }
                    )
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { openProfileAccount != nil },
                set: { if !$0 { openProfileAccount = nil } }
            )) {
                if let current = accountStore.activeAccount, let acct = openProfileAccount {
                    ProfileView(context: current, backend: backend, account: acct)
                }
            }
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if accountStore.activeAccount != nil {
                        Button {
                            showCompose = true
                        } label: {
                            Label("compose_title", systemImage: "square.and.pencil")
                        }
                    }

                    if accountStore.activeAccount != nil && selectedTab == 0 {
                        Button {
                            runCatchMeUp()
                        } label: {
                            Label("digest_catch_up", systemImage: "arrow.clockwise")
                        }
                        .disabled(isRunningDigest)
                    }

                    Button {
                        showSettings = true
                    } label: {
                        Label("settings_title", systemImage: "gearshape")
                    }

                    Menu {
                        ForEach(accountStore.accounts) { account in
                            Button {
                                accountStore.switchActive(to: account.key)
                            } label: {
                                Label("@\(account.handle)", systemImage: account.key == accountStore.activeAccount?.key ? "checkmark" : "person.circle")
                            }
                        }
                        if !accountStore.accounts.isEmpty { Divider() }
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
            .sheet(isPresented: $showSettings) {
                SettingsView(
                    settings: settingsStore,
                    modelStore: modelStore,
                    onClearDigestHistory: {
                        guard let current = accountStore.activeAccount else { return }
                        let host = current.serverHost
                        let acctID = current.accountID
                        let desc = FetchDescriptor<DigestItemRecord>(
                            predicate: #Predicate { $0.serverHost == host && $0.accountID == acctID }
                        )
                        if let rows = try? modelContext.fetch(desc) {
                            rows.forEach { modelContext.delete($0) }
                            try? modelContext.save()
                        }
                    }
                )
            }
            .sheet(isPresented: $showCompose) {
                if let current = accountStore.activeAccount {
                    ComposeView(context: current, backend: backend)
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
                            Button("accounts_cancel") { showAddAccount = false }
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
            .alert("Error", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func loadMatcher() throws -> OptOutMatcher {
        guard let url = Bundle.main.url(forResource: "OptOutPatterns", withExtension: "json") else {
            return try OptOutMatcher(patterns: [])
        }
        let json = try String(contentsOf: url, encoding: .utf8)
        return try OptOutMatcher.fromJSON(json)
    }

    private func refreshFollowing() async {
        guard let current = accountStore.activeAccount else { return }
        isLoadingFollowing = true
        defer { isLoadingFollowing = false }
        do {
            let ds = BackendDigestDataSource(accountContext: current, backend: backend, modelContainer: modelContainer)
            let pipeline = DigestPipeline(optOutMatcher: try loadMatcher(), engine: MockSummarizationEngine())
            evaluatedFollowing = try await pipeline.evaluateFollowing(dataSource: ds)
        } catch FediverseAPIError.unauthorized {
            accountStore.markNeedsRelogin(key: current.key)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func runCatchMeUp() {
        guard let current = accountStore.activeAccount, !isRunningDigest else { return }
        digestTask = Task {
            isRunningDigest = true
            digestProgress = nil
            defer {
                isRunningDigest = false
                digestProgress = nil
            }
            do {
                let ds = BackendDigestDataSource(accountContext: current, backend: backend, modelContainer: modelContainer)
                let pipeline = DigestPipeline(optOutMatcher: try loadMatcher(), engine: MockSummarizationEngine())
                let lang = Locale.current.identifier
                _ = try await pipeline.run(
                    dataSource: ds,
                    config: DigestPipelineConfig(
                        languageTag: lang,
                        lookbackHours: settingsStore.lookbackHours,
                        includeBoosts: settingsStore.includeBoosts,
                        includeCwBody: settingsStore.includeCwBody
                    ),
                    onProgress: { prog in
                        await MainActor.run { digestProgress = prog }
                    },
                    onItemProduced: { item in
                        await MainActor.run {
                            let now = Int64(Date().timeIntervalSince1970 * 1000)
                            let record = DigestItemRecord(
                                serverHost: current.serverHost,
                                accountID: current.accountID,
                                clusterID: item.clusterID,
                                summaryText: item.summaryText,
                                engineID: item.engineID.rawValue,
                                languageTag: item.languageTag,
                                authorNamesJoined: item.authorNames.joined(separator: ", "),
                                statusIDsJoined: item.statusIDs.joined(separator: ","),
                                newestPostEpochMs: item.newestPostEpochMs,
                                createdAtEpochMs: now
                            )
                            modelContext.insert(record)
                            for (authorID, maxStatusID) in item.maxStatusIDByAuthor {
                                let marker = AccountMarkerRecord(
                                    serverHost: current.serverHost,
                                    accountID: current.accountID,
                                    followedAccountID: authorID,
                                    lastSeenStatusID: maxStatusID,
                                    lastCheckedAtEpochMs: now
                                )
                                modelContext.insert(marker)
                            }
                            try? modelContext.save()
                        }
                    }
                )
            } catch FediverseAPIError.unauthorized {
                accountStore.markNeedsRelogin(key: current.key)
            } catch is CancellationError {
                // Cancelled by user
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func toggleManualExclusion(account: AccountContext, followedID: String, exclude: Bool) {
        let composite = "\(account.serverHost)::\(account.accountID)::\(followedID)"
        if exclude {
            modelContext.insert(ManualExclusionRecord(serverHost: account.serverHost, accountID: account.accountID, followedAccountID: followedID))
        } else {
            let desc = FetchDescriptor<ManualExclusionRecord>(predicate: #Predicate { $0.compositeKey == composite })
            if let existing = try? modelContext.fetch(desc) {
                existing.forEach { modelContext.delete($0) }
            }
        }
        try? modelContext.save()
        Task { await refreshFollowing() }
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
