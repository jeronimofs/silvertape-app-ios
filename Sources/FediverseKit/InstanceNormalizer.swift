// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public enum InstanceNormalizerError: Error, Equatable {
    case emptyInput
    case unsupportedScheme(String)
    case invalidHost(String)
}

/// Normalizes user-entered instance hosts or handles (`@user@domain`, `https://domain/`,
/// IDN domains) into canonical ASCII punycode hostnames (RFC 3986 / IDNA).
public enum InstanceNormalizer {
    public static func normalizeHost(_ rawInput: String) throws -> String {
        let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw InstanceNormalizerError.emptyInput }

        let extracted: String
        if trimmed.contains("://") {
            guard let components = URLComponents(string: trimmed) else {
                throw InstanceNormalizerError.invalidHost(rawInput)
            }
            let scheme = (components.scheme ?? "").lowercased()
            guard scheme == "https" || scheme == "http" else {
                throw InstanceNormalizerError.unsupportedScheme(scheme)
            }
            guard let host = components.host, !host.isEmpty else {
                throw InstanceNormalizerError.invalidHost(rawInput)
            }
            extracted = host
        } else {
            let beforePath = trimmed
                .split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? trimmed
            let beforeQuery = beforePath
                .split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? beforePath
            if beforeQuery.contains("@") {
                let afterAt = beforeQuery.split(separator: "@").last.map(String.init) ?? ""
                guard !afterAt.isEmpty else { throw InstanceNormalizerError.invalidHost(rawInput) }
                extracted = afterAt
            } else {
                extracted = beforeQuery
            }
        }

        let hostWithoutPort = extracted.split(separator: ":", maxSplits: 1).first.map(String.init) ?? extracted
        var components = URLComponents()
        components.host = hostWithoutPort.lowercased()
        let asciiHost = (components.percentEncodedHost ?? hostWithoutPort.lowercased())
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))

        guard !asciiHost.isEmpty, asciiHost.contains(".") else {
            throw InstanceNormalizerError.invalidHost(rawInput)
        }
        return asciiHost
    }

    public static func normalizeBaseURL(_ rawInput: String) throws -> String {
        "https://\(try normalizeHost(rawInput))"
    }
}
