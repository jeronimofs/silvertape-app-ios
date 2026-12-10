// SilverTape — https://github.com/jeronimofs/silvertape-app-ios
// Copyright 2026 Jerônimo Fagundes da Silva
// Licensed under the PolyForm Noncommercial License 1.0.0
// (see LICENSE). Required Notice: Copyright 2026 Jerônimo Fagundes da Silva.

import Foundation

public enum SpanKind: Sendable, Equatable {
    case link
    case bold
    case italic
    case code
    case strike
}

public struct TextSpan: Sendable, Equatable {
    public let start: Int
    public let end: Int
    public let kind: SpanKind
    public let url: String?

    public init(start: Int, end: Int, kind: SpanKind, url: String? = nil) {
        self.start = start
        self.end = end
        self.kind = kind
        self.url = url
    }
}

public struct ConvertedHTML: Sendable, Equatable {
    public let plainText: String
    public let spans: [TextSpan]

    public init(plainText: String, spans: [TextSpan]) {
        self.plainText = plainText
        self.spans = spans
    }
}

/// Tolerant HTML-subset converter for fediverse post bodies and profile notes (§2.2).
/// Does not use NSAttributedString(html:) or WKWebView.
public enum HtmlContentConverter {
    private static let tagOrText = try! NSRegularExpression(pattern: #"<([^>]+)>|([^<]+)"#)
    private static let hrefRegex = try! NSRegularExpression(pattern: #"href\s*=\s*(?:"([^"]*)"|'([^']*)')"#, options: [.caseInsensitive])
    private static let classRegex = try! NSRegularExpression(pattern: #"class\s*=\s*(?:"([^"]*)"|'([^']*)')"#, options: [.caseInsensitive])
    private static let numericEntity = try! NSRegularExpression(pattern: #"&#(x?[0-9a-fA-F]+);"#)

    public static func convert(_ html: String) -> ConvertedHTML {
        let trimmedInput = html.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedInput.isEmpty else { return ConvertedHTML(plainText: "", spans: []) }

        var out = ""
        var spans: [TextSpan] = []
        var activeStarts: [(tag: String, start: Int, url: String?)] = []
        var invisibleDepth = 0

        let nsRange = NSRange(html.startIndex..<html.endIndex, in: html)
        for match in tagOrText.matches(in: html, range: nsRange) {
            if let textRange = Range(match.range(at: 2), in: html) {
                if invisibleDepth == 0 {
                    out.append(decodeEntities(String(html[textRange])))
                }
                continue
            }

            guard let tagRange = Range(match.range(at: 1), in: html) else { continue }
            let rawTag = String(html[tagRange]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTag.isEmpty else { continue }

            let isClosing = rawTag.hasPrefix("/")
            let afterSlash = isClosing ? String(rawTag.dropFirst()).trimmingCharacters(in: .whitespaces) : rawTag
            let tagName = afterSlash
                .split(whereSeparator: { $0 == " " || $0 == "/" })
                .first
                .map { String($0).lowercased() } ?? ""

            if !isClosing {
                switch tagName {
                case "br":
                    if invisibleDepth == 0 { out.append("\n") }
                case "p", "div", "blockquote":
                    if !out.isEmpty, !out.hasSuffix("\n\n") {
                        if !out.hasSuffix("\n") { out.append("\n") }
                        out.append("\n")
                    }
                case "li":
                    if !out.isEmpty, !out.hasSuffix("\n") { out.append("\n") }
                    out.append("• ")
                case "span":
                    let cls = extractAttr(rawTag, regex: classRegex) ?? ""
                    if cls.split(whereSeparator: \.isWhitespace).contains("invisible") {
                        invisibleDepth += 1
                    } else {
                        activeStarts.append(("span_visible", out.utf16.count, nil))
                    }
                case "a":
                    let href = extractAttr(rawTag, regex: hrefRegex).map(decodeEntities)
                    activeStarts.append(("a", out.utf16.count, href))
                case "strong", "b", "em", "i", "code", "pre", "del", "s":
                    activeStarts.append((tagName, out.utf16.count, nil))
                default:
                    break
                }
            } else {
                switch tagName {
                case "p", "div", "blockquote", "ul", "ol":
                    if !out.isEmpty, !out.hasSuffix("\n") { out.append("\n") }
                case "span":
                    if activeStarts.last?.tag == "span_visible" {
                        activeStarts.removeLast()
                    } else if invisibleDepth > 0 {
                        invisibleDepth -= 1
                    }
                case "a", "strong", "b", "em", "i", "code", "pre", "del", "s":
                    if let idx = activeStarts.lastIndex(where: { $0.tag == tagName }) {
                        let (_, start, url) = activeStarts.remove(at: idx)
                        let end = out.utf16.count
                        if end > start {
                            let kind: SpanKind = switch tagName {
                            case "a": .link
                            case "strong", "b": .bold
                            case "em", "i": .italic
                            case "code", "pre": .code
                            default: .strike
                            }
                            spans.append(TextSpan(start: start, end: end, kind: kind, url: url))
                        }
                    }
                default:
                    break
                }
            }
        }

        let normalized = out
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return ConvertedHTML(plainText: normalized, spans: spans)
    }

    public static func toPlainText(_ html: String) -> String {
        convert(html).plainText
    }

    private static func extractAttr(_ rawTag: String, regex: NSRegularExpression) -> String? {
        let range = NSRange(rawTag.startIndex..<rawTag.endIndex, in: rawTag)
        guard let match = regex.firstMatch(in: rawTag, range: range) else { return nil }
        if let r1 = Range(match.range(at: 1), in: rawTag) { return String(rawTag[r1]) }
        if let r2 = Range(match.range(at: 2), in: rawTag) { return String(rawTag[r2]) }
        return nil
    }

    private static func decodeEntities(_ input: String) -> String {
        var result = input
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&nbsp;", with: " ")

        let range = NSRange(result.startIndex..<result.endIndex, in: result)
        let matches = numericEntity.matches(in: result, range: range).reversed()
        for match in matches {
            guard let fullRange = Range(match.range, in: result),
                  let codeRange = Range(match.range(at: 1), in: result) else { continue }
            let code = String(result[codeRange])
            let value: UInt32? = code.lowercased().hasPrefix("x")
                ? UInt32(code.dropFirst(), radix: 16)
                : UInt32(code, radix: 10)
            if let value, let scalar = UnicodeScalar(value) {
                result.replaceSubrange(fullRange, with: String(scalar))
            }
        }
        return result
    }
}
