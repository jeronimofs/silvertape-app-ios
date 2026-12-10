// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation
import Testing
@testable import ContentKit

private struct CorpusEntry: Decodable {
    let lang: String
    let text: String
}

private struct CorpusFile: Decodable {
    let positives: [CorpusEntry]
    let negatives: [CorpusEntry]
}

private func loadSharedFile(_ name: String) throws -> String {
    let url = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent() // ContentKitTests
        .deletingLastPathComponent() // Tests
        .deletingLastPathComponent() // repo root
        .appendingPathComponent("shared")
        .appendingPathComponent(name)
    return try String(contentsOf: url, encoding: .utf8)
}

@Test func htmlConverterStripsInvisibleSpansAndExtractsLinks() {
    let html = #"""
    <p>Hello <strong>world</strong> &amp; <a href="https://example.social/tags/ai">#<span>ai</span></a></p>
    <p><a href="https://example.org/very/long/path"><span class="invisible">https://</span><span class="ellipsis">example.org/very/lo</span><span class="invisible">ng/path</span></a></p>
    <ul><li>One</li><li>Two</li></ul>
    """#
    let converted = HtmlContentConverter.convert(html)
    #expect(converted.plainText.contains("Hello world & #ai"))
    #expect(converted.plainText.contains("example.org/very/lo"))
    #expect(!converted.plainText.contains("https://"))
    #expect(converted.plainText.contains("• One"))
    #expect(converted.spans.contains { $0.kind == .bold })
    #expect(converted.spans.contains { $0.kind == .link && $0.url == "https://example.org/very/long/path" })
}

@Test func optOutMatcherPassesFullMultilingualCorpusAndFailClosed() throws {
    let patternsJSON = try loadSharedFile("OptOutPatterns.json")
    let corpusJSON = try loadSharedFile("OptOutCorpus.json")
    let corpus = try JSONDecoder().decode(CorpusFile.self, from: Data(corpusJSON.utf8))
    let matcher = try OptOutMatcher.fromJSON(patternsJSON, includeConfigurableBotRules: true)

    #expect(corpus.positives.count >= 150)
    #expect(corpus.negatives.count >= 150)
    #expect(Set(corpus.positives.map(\.lang)).count >= 6)

    for entry in corpus.positives {
        let res = matcher.evaluate(OptOutProfileInput(noteHTML: "<p>\(entry.text)</p>"))
        #expect(!res.eligible, "Positive should be excluded (\(entry.lang)): \(entry.text)")
        #expect(res.ruleID != nil)
    }
    for entry in corpus.negatives {
        let res = matcher.evaluate(OptOutProfileInput(noteHTML: "<p>\(entry.text)</p>"))
        #expect(res.eligible, "Negative should be eligible (\(entry.lang)): \(entry.text) -> \(res.ruleID ?? "")")
    }

    #expect(!matcher.evaluate(nil).eligible)
    #expect(!matcher.evaluate(OptOutProfileInput(displayName: "Alice", noteHTML: nil)).eligible)

    let fieldMatch = matcher.evaluate(
        OptOutProfileInput(
            displayName: "Alice",
            noteHTML: "<p>Photographer</p>",
            fieldPairs: [("AI Policy", "No-AI please")]
        )
    )
    #expect(!fieldMatch.eligible)
}

@Test func clusterBuilderGroupsThreadsAndSplitsAuthorBundlesNewestFirst() {
    let posts = [
        DigestSourcePost(id: "1", authorID: "a1", authorDisplay: "Alice", createdAtEpochMs: 100, plainText: "Thread root"),
        DigestSourcePost(id: "2", authorID: "a1", authorDisplay: "Alice", createdAtEpochMs: 200, plainText: "Thread reply", inReplyToID: "1"),
        DigestSourcePost(id: "3", authorID: "b1", authorDisplay: "Bob", createdAtEpochMs: 150, plainText: "Bob standalone 1"),
        DigestSourcePost(id: "4", authorID: "b1", authorDisplay: "Bob", createdAtEpochMs: 300, plainText: "Bob standalone 2"),
    ]
    let clusters = ClusterBuilder.build(posts: posts, maxTokensPerBundle: 500)
    #expect(clusters.count == 2)
    #expect(clusters[0].kind == .authorBundle)
    #expect(clusters[0].statusIDs == ["3", "4"])
    #expect(clusters[1].kind == .thread)
    #expect(clusters[1].statusIDs == ["1", "2"])
}

@Test func threadSplitterRespectsMastodonCountingAndPropertyInvariants() {
    let url = "https://example.social/users/alice/statuses/123456789012345678901234567890"
    let mention = "@alice@mastodon.example.social"
    let counted = ThreadSplitter.countCharacters("Hi \(mention) check \(url) :blobcat:")
    #expect(counted == 49)

    let tokens = [
        "Hello",
        "world.",
        "Olá!",
        "👨‍👩‍👧‍👦",
        "café\u{0301}",
        "日本語テスト",
        "مرحبا",
        "https://example.org/a/very/long/url/that/counts/as/23/chars",
        "@bob@remote.social",
        "#fediverse",
        ":rainbow_flag:",
    ]

    var seed: UInt64 = 42
    func nextInt(_ upper: Int) -> Int {
        seed = seed &* 6364136223846793005 &+ 1
        return Int((seed >> 33) % UInt64(upper))
    }

    for _ in 0..<40 {
        var raw = ""
        for idx in 0..<45 {
            raw += tokens[nextInt(tokens.count)]
            raw += (idx % 9 == 8) ? "\n\n" : " "
        }
        raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        let parts = ThreadSplitter.split(raw, maxCharacters: 140, urlReservedChars: 23, includeNumbering: true)
        #expect(!parts.isEmpty)
        for part in parts {
            #expect(part.countedLength <= 140)
        }
        let rejoined = parts.map { p -> String in
            if parts.count > 1 {
                return p.text.replacingOccurrences(of: #" \(\d+/\d+\)$"#, with: "", options: .regularExpression)
            }
            return p.text
        }.joined(separator: " ")
        let normOriginal = raw.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let normRejoined = rejoined.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        #expect(normOriginal == normRejoined)
    }
}
