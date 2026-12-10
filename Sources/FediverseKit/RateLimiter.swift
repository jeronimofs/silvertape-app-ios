// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

/// Per-host rate limiter honoring RFC 6585 (429 + Retry-After) and Mastodon's
/// `X-RateLimit-Remaining` / `X-RateLimit-Reset` headers.
public actor RateLimiter {
    private static let defaultBackoffSeconds: TimeInterval = 5.0

    private var blockedUntilByHost: [String: Date] = [:]
    private let now: @Sendable () -> Date
    private let sleeper: @Sendable (TimeInterval) async throws -> Void

    public init(
        now: @escaping @Sendable () -> Date = { Date() },
        sleeper: @escaping @Sendable (TimeInterval) async throws -> Void = { seconds in
            try await Task.sleep(for: .seconds(seconds))
        }
    ) {
        self.now = now
        self.sleeper = sleeper
    }

    public func awaitPermit(for host: String) async throws {
        if let until = blockedUntilByHost[host] {
            let wait = until.timeIntervalSince(now())
            if wait > 0 {
                try await sleeper(wait)
            }
        }
    }

    public func recordHeaders(
        host: String,
        statusCode: Int,
        retryAfterHeader: String?,
        remainingHeader: String?,
        resetHeader: String?
    ) {
        let current = now()
        let retryUntil = parseRetryAfter(retryAfterHeader, now: current)
        let resetUntil = parseReset(resetHeader)
        let remaining = remainingHeader.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }

        let blockUntil: Date?
        if statusCode == 429 || statusCode == 503 {
            blockUntil = retryUntil ?? resetUntil ?? current.addingTimeInterval(Self.defaultBackoffSeconds)
        } else if let remaining, remaining <= 1, let resetUntil, resetUntil > current {
            blockUntil = resetUntil
        } else {
            blockUntil = nil
        }

        if let blockUntil, blockUntil > current {
            if let existing = blockedUntilByHost[host], existing >= blockUntil {
                return
            }
            blockedUntilByHost[host] = blockUntil
        }
    }

    private func parseRetryAfter(_ header: String?, now: Date) -> Date? {
        guard let trimmed = header?.trimmingCharacters(in: .whitespaces), !trimmed.isEmpty else { return nil }
        if let seconds = TimeInterval(trimmed) {
            return now.addingTimeInterval(max(0, seconds))
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return formatter.date(from: trimmed)
    }

    private func parseReset(_ header: String?) -> Date? {
        guard let trimmed = header?.trimmingCharacters(in: .whitespaces), !trimmed.isEmpty else { return nil }
        if let epoch = TimeInterval(trimmed) {
            return Date(timeIntervalSince1970: epoch)
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return iso.date(from: trimmed) ?? ISO8601DateFormatter().date(from: trimmed)
    }
}
