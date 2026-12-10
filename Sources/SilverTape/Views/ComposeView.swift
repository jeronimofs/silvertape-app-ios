// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import ContentKit
import FediverseKit
import PhotosUI
import SwiftData
import SwiftUI

private struct PendingAttachment: Identifiable {
    let id = UUID()
    let data: Data
    var altText: String = ""
}

struct ComposeView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let context: AccountContext
    let backend: any FediverseBackend

    @State private var rawText = ""
    @State private var spoilerText = ""
    @State private var showCW = false
    @State private var sensitive = false
    @State private var visibility = "public"
    @State private var includeNumbering = true
    @State private var unlistedFollowUps = false
    @State private var languageTag = Locale.current.language.languageCode?.identifier ?? "en"

    @State private var selectedPickerItems: [PhotosPickerItem] = []
    @State private var attachments: [PendingAttachment] = []

    @State private var previewParts: [String] = []
    @State private var showPreview = false
    @State private var activeDraftID: String?

    @State private var isSending = false
    @State private var sendProgress = 0
    @State private var sendTotal = 0
    @State private var sendError: String?

    private var maxChars: Int { context.instanceConfig.maxCharacters }
    private var urlReserved: Int { context.instanceConfig.charactersReservedPerURL }
    private var maxMedia: Int { context.instanceConfig.maxMediaAttachments }

    var body: some View {
        NavigationStack {
            Form {
                if isSending && sendTotal > 0 {
                    Section {
                        ProgressView(value: Double(sendProgress), total: Double(sendTotal))
                        Text("\(sendProgress) / \(sendTotal)")
                            .font(.caption)
                    }
                }

                if let sendError {
                    Section {
                        Text(sendError)
                            .foregroundStyle(.red)
                        Button("compose_retry") {
                            Task { await sendOrResumeThread(previewParts) }
                        }
                    }
                }

                if !showPreview {
                    Section {
                        TextEditor(text: $rawText)
                            .frame(minHeight: 140)
                        let count = ThreadSplitter.countCharacters(rawText, urlReservedChars: urlReserved)
                        Text("\(count) / \(maxChars)")
                            .font(.caption)
                            .foregroundStyle(count > maxChars ? Color.accentColor : .secondary)
                    }

                    Section {
                        Toggle("compose_cw_toggle", isOn: $showCW)
                        if showCW {
                            TextField("compose_cw_hint", text: $spoilerText)
                        }
                        Picker("compose_visibility", selection: $visibility) {
                            Text("public").tag("public")
                            Text("unlisted").tag("unlisted")
                            Text("private").tag("private")
                            Text("direct").tag("direct")
                        }
                        Toggle("compose_numbering", isOn: $includeNumbering)
                        Toggle("compose_unlisted_followups", isOn: $unlistedFollowUps)
                        Toggle("compose_sensitive", isOn: $sensitive)
                    }

                    Section {
                        PhotosPicker(
                            selection: $selectedPickerItems,
                            maxSelectionCount: maxMedia,
                            matching: .any(of: [.images, .videos])
                        ) {
                            Label("compose_add_media", systemImage: "photo.on.rectangle.angled")
                        }
                        .onChange(of: selectedPickerItems) { _, items in
                            Task { await loadPickedItems(items) }
                        }

                        ForEach(attachments.indices, id: \.self) { idx in
                            TextField("Alt text \(idx + 1)", text: $attachments[idx].altText)
                        }
                    }
                } else {
                    Section("compose_preview_title") {
                        ForEach(previewParts.indices, id: \.self) { idx in
                            VStack(alignment: .leading) {
                                TextEditor(text: $previewParts[idx])
                                    .frame(minHeight: 70)
                                let len = ThreadSplitter.countCharacters(previewParts[idx], urlReservedChars: urlReserved)
                                Text("Part \(idx + 1)/\(previewParts.count) · \(len)/\(maxChars)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("compose_title")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("accounts_cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(showPreview ? "compose_post_thread" : "compose_post") {
                        if !showPreview {
                            let split = ThreadSplitter.split(
                                rawText,
                                maxCharacters: maxChars,
                                urlReservedChars: urlReserved,
                                includeNumbering: includeNumbering
                            )
                            if split.count <= 1 {
                                let trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
                                Task { await sendOrResumeThread([trimmed]) }
                            } else {
                                previewParts = split.map(\.text)
                                showPreview = true
                            }
                        } else {
                            Task { await sendOrResumeThread(previewParts) }
                        }
                    }
                    .disabled(isSending || (rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && previewParts.isEmpty))
                }
            }
            .task {
                loadPendingDraftIfAny()
            }
        }
    }

    private func loadPickedItems(_ items: [PhotosPickerItem]) async {
        var loaded: [PendingAttachment] = []
        for item in items.prefix(maxMedia) {
            if let data = try? await item.loadTransferable(type: Data.self) {
                loaded.append(PendingAttachment(data: data))
            }
        }
        attachments = loaded
    }

    private func loadPendingDraftIfAny() {
        let host = context.serverHost
        let acctID = context.accountID
        let desc = FetchDescriptor<ThreadDraftPartRecord>(
            predicate: #Predicate { $0.serverHost == host && $0.accountID == acctID },
            sortBy: [SortDescriptor(\.partIndex)]
        )
        if let rows = try? modelContext.fetch(desc), !rows.isEmpty, rows.contains(where: { $0.postedStatusID == nil }) {
            activeDraftID = rows.first?.draftID
            previewParts = rows.map(\.text)
            visibility = rows.first?.visibility ?? "public"
            spoilerText = rows.first?.spoilerText ?? ""
            showPreview = true
        }
    }

    private func sendOrResumeThread(_ partsToSend: [String]) async {
        isSending = true
        sendError = nil
        sendTotal = partsToSend.count
        sendProgress = 0
        defer { isSending = false }

        do {
            let draftID = activeDraftID ?? UUID().uuidString
            activeDraftID = draftID

            let desc = FetchDescriptor<ThreadDraftPartRecord>(
                predicate: #Predicate { $0.draftID == draftID }
            )
            let existingRows = (try? modelContext.fetch(desc)) ?? []
            let existingByIndex = Dictionary(uniqueKeysWithValues: existingRows.map { ($0.partIndex, $0) })

            var uploadedMediaIDs: [String] = []
            if existingByIndex[0]?.postedStatusID == nil && !attachments.isEmpty {
                for (idx, item) in attachments.enumerated() {
                    let media = try await backend.uploadMedia(
                        context: context,
                        data: item.data,
                        mimeType: "image/jpeg",
                        fileName: "upload_\(idx).jpg",
                        description: item.altText.isEmpty ? nil : item.altText
                    )
                    uploadedMediaIDs.append(media.id)
                }
            }

            var previousID: String?
            for (idx, partText) in partsToSend.enumerated() {
                if let saved = existingByIndex[idx], let posted = saved.postedStatusID {
                    previousID = posted
                    sendProgress = idx + 1
                    continue
                }

                let idemKey = existingByIndex[idx]?.idempotencyKey ?? "\(draftID)-\(idx)"
                let partVis = (idx > 0 && unlistedFollowUps && visibility == "public") ? "unlisted" : visibility
                let partMedia = idx == 0 ? uploadedMediaIDs : []

                let record = existingByIndex[idx] ?? ThreadDraftPartRecord(
                    draftID: draftID,
                    partIndex: idx,
                    serverHost: context.serverHost,
                    accountID: context.accountID,
                    text: partText,
                    idempotencyKey: idemKey,
                    visibility: partVis,
                    spoilerText: spoilerText,
                    language: languageTag,
                    mediaIDsJoined: partMedia.joined(separator: ",")
                )
                if existingByIndex[idx] == nil {
                    modelContext.insert(record)
                    try? modelContext.save()
                }

                let created = try await backend.createStatus(
                    context: context,
                    request: CreateStatusRequest(
                        status: partText,
                        idempotencyKey: idemKey,
                        inReplyToID: previousID,
                        mediaIDs: partMedia,
                        sensitive: sensitive,
                        spoilerText: (showCW && !spoilerText.isEmpty) ? spoilerText : nil,
                        visibility: partVis,
                        language: languageTag
                    )
                )
                previousID = created.id
                record.postedStatusID = created.id
                try? modelContext.save()
                sendProgress = idx + 1
            }

            let cleanup = (try? modelContext.fetch(desc)) ?? []
            cleanup.forEach { modelContext.delete($0) }
            try? modelContext.save()
            activeDraftID = nil
            dismiss()
        } catch {
            sendError = error.localizedDescription
        }
    }
}
