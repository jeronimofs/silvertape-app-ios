// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var settings: AppSettingsStore
    @Bindable var modelStore: ModelStore
    let onClearDigestHistory: () -> Void

    @State private var showAcknowledgements = false
    @State private var showPrivacy = false
    @State private var downloadError: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("settings_ai_section") {
                    Toggle("settings_force_self_hosted", isOn: $settings.forceSelfHostedEngine)
                    if modelStore.isDownloading {
                        ProgressView(value: modelStore.progressFraction)
                    }
                    if let downloadError {
                        Text(downloadError)
                            .foregroundStyle(.red)
                    }
                    if !modelStore.isReady {
                        Button("settings_download_model") {
                            Task {
                                do {
                                    let url = URL(string: "https://huggingface.co/mlx-community/Qwen3-1.7B-4bit")!
                                    try await modelStore.downloadModel(from: url, expectedSHA256: nil)
                                } catch {
                                    downloadError = error.localizedDescription
                                }
                            }
                        }
                        .disabled(modelStore.isDownloading)
                    } else {
                        Button("settings_delete_model", role: .destructive) {
                            modelStore.deleteModel()
                        }
                    }
                }

                Section("settings_digest_section") {
                    Picker("settings_lookback", selection: $settings.lookbackHours) {
                        Text("12h").tag(12)
                        Text("24h").tag(24)
                        Text("48h").tag(48)
                        Text("168h").tag(168)
                    }
                    Toggle("settings_include_boosts", isOn: $settings.includeBoosts)
                    Toggle("settings_include_cw_body", isOn: $settings.includeCwBody)
                    Button("settings_clear_history", role: .destructive, action: onClearDigestHistory)
                }

                Section("settings_about_section") {
                    Text("settings_about_summary")
                        .font(.footnote)
                    Text("settings_ugc_contact")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("settings_acknowledgements") { showAcknowledgements = true }
                    Button("settings_privacy") { showPrivacy = true }
                }
            }
            .navigationTitle("settings_title")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("accounts_cancel") { dismiss() }
                }
            }
            .alert("settings_acknowledgements", isPresented: $showAcknowledgements) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(
                    "• Apple SwiftUI, SwiftData, Security, AuthenticationServices, PhotosUI, FoundationModels\n" +
                        "• mlx-swift / mlx-swift-lm (MIT)\n" +
                        "• swift-transformers (Apache-2.0)\n" +
                        "• Qwen3-1.7B / Qwen2.5-1.5B-Instruct (Apache-2.0)"
                )
            }
            .alert("settings_privacy", isPresented: $showPrivacy) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("settings_privacy_body")
            }
        }
    }
}
