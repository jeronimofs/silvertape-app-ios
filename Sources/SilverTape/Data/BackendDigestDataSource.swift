// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import FediverseKit
import Foundation
import SummarizationKit
import SwiftData

final class BackendDigestDataSource: DigestDataSource, @unchecked Sendable {
    private let accountContext: AccountContext
    private let backend: any FediverseBackend
    private let modelContainer: ModelContainer

    init(
        accountContext: AccountContext,
        backend: any FediverseBackend,
        modelContainer: ModelContainer
    ) {
        self.accountContext = accountContext
        self.backend = backend
        self.modelContainer = modelContainer
    }

    func fetchAllFollowing() async throws -> [PipelineAccount] {
        var all: [PipelineAccount] = []
        var nextURL: String?
        repeat {
            let page = try await backend.fetchFollowing(
                context: accountContext,
                accountID: accountContext.accountID,
                pageURL: nextURL
            )
            all.append(contentsOf: page.items.map { $0.toPipelineAccount() })
            nextURL = page.links.nextURL
        } while nextURL != nil
        return all
    }

    func fetchMutedAndBlockedIDs() async throws -> Set<String> {
        var ids = Set<String>()
        var muteNext: String?
        repeat {
            let page = try await backend.fetchMutes(context: accountContext, pageURL: muteNext)
            for item in page.items { ids.insert(item.id) }
            muteNext = page.links.nextURL
        } while muteNext != nil

        var blockNext: String?
        repeat {
            let page = try await backend.fetchBlocks(context: accountContext, pageURL: blockNext)
            for item in page.items { ids.insert(item.id) }
            blockNext = page.links.nextURL
        } while blockNext != nil
        return ids
    }

    func getManualExclusions() async throws -> Set<String> {
        let host = accountContext.serverHost
        let acctID = accountContext.accountID
        return try await MainActor.run {
            let ctx = modelContainer.mainContext
            let desc = FetchDescriptor<ManualExclusionRecord>(
                predicate: #Predicate { $0.serverHost == host && $0.accountID == acctID }
            )
            let rows = try ctx.fetch(desc)
            return Set(rows.map(\.followedAccountID))
        }
    }

    func getLastSeenStatusID(followedAccountID: String) async throws -> String? {
        let composite = "\(accountContext.serverHost)::\(accountContext.accountID)::\(followedAccountID)"
        return try await MainActor.run {
            let ctx = modelContainer.mainContext
            let desc = FetchDescriptor<AccountMarkerRecord>(
                predicate: #Predicate { $0.compositeKey == composite }
            )
            return try ctx.fetch(desc).first?.lastSeenStatusID
        }
    }

    func fetchNewStatuses(
        followedAccountID: String,
        minID: String?,
        includeBoosts: Bool,
        cutoffEpochMs: Int64,
        maxPosts: Int
    ) async throws -> [PipelineStatus] {
        var collected: [PipelineStatus] = []
        var nextURL: String?
        while collected.count < maxPosts {
            let page = try await backend.fetchAccountStatuses(
                context: accountContext,
                accountID: followedAccountID,
                minID: minID,
                excludeReplies: true,
                excludeReblogs: !includeBoosts,
                pageURL: nextURL
            )
            if page.items.isEmpty { break }
            var hitCutoff = false
            for status in page.items {
                if minID == nil, let iso = status.createdAt, let epoch = parseEpochMs(iso), epoch < cutoffEpochMs {
                    hitCutoff = true
                    break
                }
                collected.append(status.toPipelineStatus())
                if collected.count >= maxPosts { break }
            }
            nextURL = hitCutoff ? nil : page.links.nextURL
            if nextURL == nil { break }
        }
        return collected
    }

    private func parseEpochMs(_ iso: String) -> Int64? {
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = f1.date(from: iso) ?? ISO8601DateFormatter().date(from: iso) {
            return Int64(date.timeIntervalSince1970 * 1000)
        }
        return nil
    }
}

private extension Account {
    func toPipelineAccount() -> PipelineAccount {
        let acctValue = (acct?.isEmpty == false ? acct : nil) ?? username ?? id
        let display = (displayName?.isEmpty == false ? displayName : nil) ?? username ?? acctValue
        return PipelineAccount(
            id: id,
            acct: acctValue,
            displayName: display,
            avatarURL: avatar,
            noteHTML: note,
            fieldPairs: (fields ?? []).map { ($0.name ?? "", $0.value ?? "") },
            moved: moved != nil,
            suspended: suspended ?? false
        )
    }
}

private extension Status {
    func toPipelineStatus() -> PipelineStatus {
        let isFiltered = (filtered ?? []).contains { res in
            let action = res.filter?.filterAction?.lowercased()
            return action == "hide" || action == "warn"
        }
        return PipelineStatus(
            id: id,
            uri: uri ?? "",
            createdAtISO: createdAt ?? "",
            contentHTML: content ?? "",
            spoilerText: spoilerText ?? "",
            visibility: visibility ?? "public",
            inReplyToID: inReplyToID,
            author: account?.toPipelineAccount(),
            reblogAuthor: reblog?.account?.toPipelineAccount(),
            reblogStatus: reblog?.toPipelineStatus(),
            media: (mediaAttachments ?? []).map { PipelineMedia(type: $0.type ?? "unknown", description: $0.description) },
            poll: poll.map { p in PipelinePoll(options: (p.options ?? []).compactMap(\.title)) },
            isServerFiltered: isFiltered
        )
    }
}
