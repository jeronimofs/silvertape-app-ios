// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import CryptoKit
import Foundation
import Observation

@Observable
@MainActor
final class ModelStore {
    static let expectedSizeBytes: Int64 = 1_050_000_000

    private(set) var isDownloading = false
    private(set) var progressFraction: Double = 0
    private(set) var isReady = false

    let modelDirectory: URL
    private let weightsFile: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        self.modelDirectory = appSupport.appendingPathComponent("models/qwen3-1.7b-4bit", isDirectory: true)
        self.weightsFile = modelDirectory.appendingPathComponent("model.safetensors")
        try? FileManager.default.createDirectory(at: modelDirectory, withIntermediateDirectories: true)
        excludeFromBackup(modelDirectory)
        self.isReady = FileManager.default.fileExists(atPath: weightsFile.path)
    }

    func downloadModel(from url: URL, expectedSHA256: String?) async throws {
        isDownloading = true
        progressFraction = 0
        defer {
            isDownloading = false
            isReady = FileManager.default.fileExists(atPath: weightsFile.path)
        }

        let (tempURL, response) = try await URLSession.shared.download(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        if let expectedSHA256, !expectedSHA256.isEmpty, expectedSHA256 != "PENDING_FASE_4" {
            let actual = try sha256(fileURL: tempURL)
            guard actual.caseInsensitiveCompare(expectedSHA256) == .orderedSame else {
                try? FileManager.default.removeItem(at: tempURL)
                throw NSError(domain: "SilverTape.ModelStore", code: 1, userInfo: [NSLocalizedDescriptionKey: "SHA-256 mismatch."])
            }
        }

        try? FileManager.default.removeItem(at: weightsFile)
        try FileManager.default.moveItem(at: tempURL, to: weightsFile)
        excludeFromBackup(weightsFile)
        progressFraction = 1.0
    }

    func deleteModel() {
        try? FileManager.default.removeItem(at: modelDirectory)
        try? FileManager.default.createDirectory(at: modelDirectory, withIntermediateDirectories: true)
        excludeFromBackup(modelDirectory)
        isReady = false
    }

    private func excludeFromBackup(_ url: URL) {
        var mutable = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? mutable.setResourceValues(values)
    }

    private func sha256(fileURL: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: fileURL)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = handle.readData(ofLength: 64 * 1024)
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
