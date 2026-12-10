// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import CryptoKit
import Foundation
import Security

public struct PkceChallenge: Sendable {
    public let codeVerifier: String
    public let codeChallenge: String
    public let method: String
    public let state: String

    public init(codeVerifier: String, codeChallenge: String, method: String = "S256", state: String) {
        self.codeVerifier = codeVerifier
        self.codeChallenge = codeChallenge
        self.method = method
        self.state = state
    }
}

/// RFC 7636 PKCE generator using S256 and cryptographically random verifier/state.
public enum PkceHelper {
    public static func generate() -> PkceChallenge {
        let verifier = randomBase64URL(byteCount: 32)
        let state = randomBase64URL(byteCount: 24)
        return PkceChallenge(
            codeVerifier: verifier,
            codeChallenge: challengeFor(verifier),
            state: state
        )
    }

    public static func challengeFor(_ codeVerifier: String) -> String {
        let digest = SHA256.hash(data: Data(codeVerifier.utf8))
        return base64URL(Data(digest))
    }

    private static func randomBase64URL(byteCount: Int) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, byteCount, &bytes)
        return base64URL(Data(bytes))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
