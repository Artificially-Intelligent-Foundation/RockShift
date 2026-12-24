// Markdown rendering for the output card: headings, paragraphs, lists, fenced code, blockquotes and
// inline emphasis/code/links. Raw text stays in HUDModel for speech, recall and copy.
import SwiftUI

enum MarkdownBlock {
    case heading(Int, String)
    case paragraph(String)
    case listItem(String, String, Int)
    case code(String)
    case quote(String)
    case rule
}

enum MarkdownParser {
    static func parse(_ text: String) -> [MarkdownBlock] {
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var blocks: [MarkdownBlock] = []
        var paragraph: [String] = []
        var i = 0

        func flush() {
            let s = paragraph.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !s.isEmpty { blocks.append(.paragraph(s)) }
            paragraph.removeAll()
        }

        while i < lines.count {
            let line = lines[i]
            let trim = line.trimmingCharacters(in: .whitespaces)
            if trim.hasPrefix("```") {
                flush()
                var code: [String] = []
                i += 1
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    code.append(lines[i])
                    i += 1
                }
                if i < lines.count { i += 1 }
                blocks.append(.code(code.joined(separator: "\n")))
                continue
            }
            if trim.isEmpty { flush(); i += 1; continue }
            if let (level, title) = heading(trim) {
                flush(); blocks.append(.heading(level, title)); i += 1; continue
            }
            let compact = trim.replacingOccurrences(of: " ", with: "")
            if compact == "---" || compact == "***" || compact == "___" {
                flush(); blocks.append(.rule); i += 1; continue
            }
            if let item = listItem(line) {
                flush(); blocks.append(item); i += 1; continue
            }
            if trim.hasPrefix(">") {
                flush()
                var quote: [String] = []
                while i < lines.count {
                    let t = lines[i].trimmingCharacters(in: .whitespaces)
                    guard t.hasPrefix(">") else { break }
                    quote.append(t.dropFirst().trimmingCharacters(in: .whitespaces))
                    i += 1
                }
                blocks.append(.quote(quote.joined(separator: " ")))
                continue
            }
            paragraph.append(trim)
            i += 1
        }
        flush()
        return blocks
    }

    private static func heading(_ trim: String) -> (Int, String)? {
        let hashes = trim.prefix { $0 == "#" }.count
        guard hashes >= 1, hashes <= 6 else { return nil }
        let rest = trim.dropFirst(hashes)
        guard rest.hasPrefix(" ") else { return nil }
        return (hashes, rest.trimmingCharacters(in: .whitespaces))
    }

    private static func listItem(_ line: String) -> MarkdownBlock? {
        let indent = line.prefix { $0 == " " || $0 == "\t" }.count
        let trim = line.trimmingCharacters(in: .whitespaces)
        for prefix in ["- ", "* ", "+ "] where trim.hasPrefix(prefix) {
            return .listItem("•", String(trim.dropFirst(prefix.count)), min(4, indent / 2))
        }
        var digits = 0
        for ch in trim {
            if ch.isNumber { digits += 1 } else { break }
        }
        if digits > 0 {
            let after = trim.dropFirst(digits)
            if after.hasPrefix(". ") {
                return .listItem(String(trim.prefix(digits)) + ".", String(after.dropFirst(2)), min(4, indent / 2))
            }
        }
        return nil
    }

    static func inline(_ text: String) -> AttributedString {
        var options = AttributedString.MarkdownParsingOptions()
        options.interpretedSyntax = .inlineOnlyPreservingWhitespace
        return (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
    }
}

struct MarkdownText: View {
    let text: String
    var size: CGFloat = 12
    var weight: Font.Weight = .regular
    var fill: Bool = false

    var body: some View {
        let blocks = MarkdownParser.parse(text)
        VStack(alignment: .leading, spacing: max(3, size * 0.35)) {
            if blocks.isEmpty {
                Text(verbatim: text).font(.system(size: size, weight: weight))
            } else {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    blockView(block)
                }
            }
        }
        .textSelection(.enabled)
        .frame(maxWidth: fill ? .infinity : nil, alignment: .leading)
    }

    @ViewBuilder private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let content):
            Text(MarkdownParser.inline(content))
                .font(.system(size: size + CGFloat(max(0, 4 - level)) * 2, weight: .semibold))
                .fixedSize(horizontal: false, vertical: true)
        case .paragraph(let content):
            Text(MarkdownParser.inline(content))
                .font(.system(size: size, weight: weight))
                .fixedSize(horizontal: false, vertical: true)
        case .listItem(let marker, let content, let depth):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(verbatim: marker).foregroundStyle(.secondary)
                Text(MarkdownParser.inline(content))
                    .font(.system(size: size, weight: weight))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(depth) * 14)
        case .code(let code):
            Text(verbatim: code)
                .font(.system(size: max(10, size - 1), design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.08)))
        case .quote(let content):
            HStack(alignment: .top, spacing: 6) {
                RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(0.25)).frame(width: 2)
                Text(MarkdownParser.inline(content))
                    .font(.system(size: size, weight: weight))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .rule:
            Rectangle().fill(Color.white.opacity(0.15)).frame(height: 1)
        }
    }
}
