// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import FediverseKit
import Foundation
import Observation

private struct StoredAccountRecord: Codable {
    let serverHost: String
    let accountID: String
    let clientID: String
    let handle: String
    let displayName: String
    let avatarURL: String?
    let instanceConfig: InstanceConfigSnapshot
    let lastVerifiedAtEpochMs: Int64
    var needsRelogin: Bool

    var key: AccountKey { AccountKey(serverHost: serverHost, accountID: accountID) }
}

private struct StoredServerApp: Codable {
    let serverHost: String
    let clientID: String
}

private struct AccountStoreSnapshot: Codable {
    var activeKey: AccountKey?
    var accounts: [StoredAccountRecord] = []
    var serverApps: [StoredServerApp] = []
}

@Observable
@MainActor
final class AccountStore {
    private(set) var accounts: [AccountContext] = []
    private(set) var activeAccount: AccountContext?

    private let vault: KeychainTokenVault
    private let storeURL: URL
    private var snapshot: AccountStoreSnapshot

    init(vault: KeychainTokenVault = KeychainTokenVault()) {
        self.vault = vault
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        self.storeURL = appSupport.appendingPathComponent("accounts_v1.json")
        if let data = try? Data(contentsOf: storeURL),
           let decoded = try? JSONDecoder().decode(AccountStoreSnapshot.self, from: data) {
            self.snapshot = decoded
        } else {
            self.snapshot = AccountStoreSnapshot()
        }
        publishSnapshot()
    }

    func getCachedServerApp(host: String) -> (String, String)? {
        guard let app = snapshot.serverApps.first(where: { $0.serverHost == host }),
              let secret = vault.loadSecret(accountKey: "app::\(host)") else {
            return nil
        }
        return (app.clientID, secret)
    }

    func cacheServerApp(host: String, clientID: String, clientSecret: String) throws {
        try vault.saveSecret(clientSecret, accountKey: "app::\(host)")
        snapshot.serverApps.removeAll { $0.serverHost == host }
        snapshot.serverApps.append(StoredServerApp(serverHost: host, clientID: clientID))
        saveToDisk()
    }

    func upsertAccount(_ account: AccountContext, setActive: Bool = true) throws {
        try vault.saveSecret(account.accessToken, accountKey: "tok::\(account.id)")
        try vault.saveSecret(account.clientSecret, accountKey: "sec::\(account.id)")

        let record = StoredAccountRecord(
            serverHost: account.serverHost,
            accountID: account.accountID,
            clientID: account.clientID,
            handle: account.handle,
            displayName: account.displayName,
            avatarURL: account.avatarURL,
            instanceConfig: account.instanceConfig,
            lastVerifiedAtEpochMs: account.lastVerifiedAtEpochMs,
            needsRelogin: account.needsRelogin
        )
        snapshot.accounts.removeAll { $0.serverHost == account.serverHost && $0.accountID == account.accountID }
        snapshot.accounts.append(record)
        if setActive || snapshot.activeKey == nil {
            snapshot.activeKey = account.key
        }
        saveToDisk()
        publishSnapshot()
    }

    func switchActive(to key: AccountKey) {
        guard snapshot.accounts.contains(where: { $0.key == key }) else { return }
        snapshot.activeKey = key
        saveToDisk()
        publishSnapshot()
    }

    func markNeedsRelogin(key: AccountKey) {
        snapshot.accounts = snapshot.accounts.map { record in
            var copy = record
            if copy.key == key { copy.needsRelogin = true }
            return copy
        }
        saveToDisk()
        publishSnapshot()
    }

    func removeAccount(key: AccountKey) -> AccountContext? {
        guard let record = snapshot.accounts.first(where: { $0.key == key }) else { return nil }
        let context = toContext(record)
        snapshot.accounts.removeAll { $0.key == key }
        if snapshot.activeKey == key {
            snapshot.activeKey = snapshot.accounts.first?.key
        }
        if let id = context?.id {
            vault.deleteSecret(accountKey: "tok::\(id)")
            vault.deleteSecret(accountKey: "sec::\(id)")
        }
        saveToDisk()
        publishSnapshot()
        return context
    }

    private func saveToDisk() {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        try? data.write(to: storeURL, options: .atomic)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var mutableURL = storeURL
        try? mutableURL.setResourceValues(values)
    }

    private func publishSnapshot() {
        let decoded = snapshot.accounts.compactMap { toContext($0) }
        accounts = decoded
        activeAccount = decoded.first { $0.key == snapshot.activeKey } ?? decoded.first
    }

    private func toContext(_ record: StoredAccountRecord) -> AccountContext? {
        let id = "\(record.serverHost)::\(record.accountID)"
        guard let token = vault.loadSecret(accountKey: "tok::\(id)"),
              let secret = vault.loadSecret(accountKey: "sec::\(id)") else {
            return nil
        }
        return AccountContext(
            serverHost: record.serverHost,
            accountID: record.accountID,
            accessToken: token,
            clientID: record.clientID,
            clientSecret: secret,
            handle: record.handle,
            displayName: record.displayName,
            avatarURL: record.avatarURL,
            instanceConfig: record.instanceConfig,
            lastVerifiedAtEpochMs: record.lastVerifiedAtEpochMs,
            needsRelogin: record.needsRelogin
        )
    }
}
