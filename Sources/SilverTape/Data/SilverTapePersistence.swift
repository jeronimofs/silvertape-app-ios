// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation
import SwiftData

@Model
final class DigestItemRecord {
    var compositeKey: String
    var serverHost: String
    var accountID: String
    var clusterID: String
    var summaryText: String
    var engineID: String
    var languageTag: String
    var authorNamesJoined: String
    var statusIDsJoined: String
    var newestPostEpochMs: Int64
    var createdAtEpochMs: Int64

    init(
        serverHost: String,
        accountID: String,
        clusterID: String,
        summaryText: String,
        engineID: String,
        languageTag: String,
        authorNamesJoined: String,
        statusIDsJoined: String,
        newestPostEpochMs: Int64,
        createdAtEpochMs: Int64
    ) {
        self.compositeKey = "\(serverHost)::\(accountID)::\(clusterID)"
        self.serverHost = serverHost
        self.accountID = accountID
        self.clusterID = clusterID
        self.summaryText = summaryText
        self.engineID = engineID
        self.languageTag = languageTag
        self.authorNamesJoined = authorNamesJoined
        self.statusIDsJoined = statusIDsJoined
        self.newestPostEpochMs = newestPostEpochMs
        self.createdAtEpochMs = createdAtEpochMs
    }
}

@Model
final class AccountMarkerRecord {
    var compositeKey: String
    var serverHost: String
    var accountID: String
    var followedAccountID: String
    var lastSeenStatusID: String
    var lastCheckedAtEpochMs: Int64

    init(
        serverHost: String,
        accountID: String,
        followedAccountID: String,
        lastSeenStatusID: String,
        lastCheckedAtEpochMs: Int64
    ) {
        self.compositeKey = "\(serverHost)::\(accountID)::\(followedAccountID)"
        self.serverHost = serverHost
        self.accountID = accountID
        self.followedAccountID = followedAccountID
        self.lastSeenStatusID = lastSeenStatusID
        self.lastCheckedAtEpochMs = lastCheckedAtEpochMs
    }
}

@Model
final class ManualExclusionRecord {
    var compositeKey: String
    var serverHost: String
    var accountID: String
    var followedAccountID: String

    init(serverHost: String, accountID: String, followedAccountID: String) {
        self.compositeKey = "\(serverHost)::\(accountID)::\(followedAccountID)"
        self.serverHost = serverHost
        self.accountID = accountID
        self.followedAccountID = followedAccountID
    }
}

@Model
final class ThreadDraftPartRecord {
    var compositeKey: String
    var draftID: String
    var partIndex: Int
    var serverHost: String
    var accountID: String
    var text: String
    var idempotencyKey: String
    var visibility: String
    var spoilerText: String
    var language: String
    var mediaIDsJoined: String
    var postedStatusID: String?

    init(
        draftID: String,
        partIndex: Int,
        serverHost: String,
        accountID: String,
        text: String,
        idempotencyKey: String,
        visibility: String,
        spoilerText: String,
        language: String,
        mediaIDsJoined: String,
        postedStatusID: String? = nil
    ) {
        self.compositeKey = "\(draftID)::\(partIndex)"
        self.draftID = draftID
        self.partIndex = partIndex
        self.serverHost = serverHost
        self.accountID = accountID
        self.text = text
        self.idempotencyKey = idempotencyKey
        self.visibility = visibility
        self.spoilerText = spoilerText
        self.language = language
        self.mediaIDsJoined = mediaIDsJoined
        self.postedStatusID = postedStatusID
    }
}

enum SilverTapeModelContainer {
    @MainActor
    static func create() throws -> ModelContainer {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        try? FileManager.default.createDirectory(at: appSupport, withIntermediateDirectories: true)
        var storeURL = appSupport.appendingPathComponent("silvertape.store")
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? storeURL.setResourceValues(values)

        let config = ModelConfiguration(url: storeURL)
        return try ModelContainer(
            for: DigestItemRecord.self, AccountMarkerRecord.self, ManualExclusionRecord.self, ThreadDraftPartRecord.self,
            configurations: config
        )
    }
}
