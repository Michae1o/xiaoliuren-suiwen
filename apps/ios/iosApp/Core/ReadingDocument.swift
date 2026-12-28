import Foundation

/// 首段可能同时包含标题和结论。未收到换行前，不把末行的判断写回下一段。
enum ReadingBlock: Equatable {
    case h(String)
    case note(String)
    case p(String, Int)  // 0 正文，1 本机大字，2 模型结论
    case gap
}

private struct ReadingParser {
    private static let heading = try! NSRegularExpression(pattern: "^【(.+?)】\\s*(.*)$")
    var headSeen = false
    var bodySeen = false

    mutating func consume(_ line: String, bigFirst: Bool, append: (ReadingBlock) -> Void) {
        let s = line.trimmingCharacters(in: .whitespaces)
        if s.isEmpty { append(.gap); return }
        let ns = s as NSString
        if s.hasPrefix("【"), let match = Self.heading.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) {
            append(.h("【" + ns.substring(with: match.range(at: 1)) + "】"))
            headSeen = true
            let rest = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { paragraph(rest, bigFirst: bigFirst, append: append) }
        } else {
            paragraph(s, bigFirst: bigFirst, append: append)
        }
    }

    // 只重排展示块。模型有时把结论、括注和几百字说明连续写在同一行。
    private mutating func paragraph(_ text: String, bigFirst: Bool, append: (ReadingBlock) -> Void) {
        var kind = bodySeen ? 0 : (headSeen || !bigFirst ? 2 : 1)
        bodySeen = true
        guard !bigFirst else { append(.p(text, kind)); return }

        func emit(_ part: String) {
            if kind == 2, part.contains("（") {
                let clean = part.replacingOccurrences(of: "**", with: "")
                if clean.last == "）", let open = clean.firstIndex(of: "（"),
                   (17...72).contains(clean[..<open].count), (3...34).contains(clean[open...].count),
                   !clean[open...].dropFirst().dropLast().contains(where: { "（）".contains($0) }) {
                    append(.p(String(clean[..<open]), 2))
                    append(.note(String(clean[open...])))
                    return
                }
            }
            append(.p(part, kind))
        }

        // 约两三行后才在句末换段，保留原文的空行、小标题和短尾句。
        let total = text.utf16.count
        guard total >= 52 else { emit(text); return }
        var start = text.startIndex
        var length = 0, previous = 0, depth = 0
        var emphasis = false, code = false
        var i = start
        while i < text.endIndex {
            let c = text[i]
            i = text.index(after: i)
            length += c.utf16.count
            if c == "`" { code.toggle(); continue }
            if code { continue }
            if c == "*", i < text.endIndex, text[i] == "*" {
                emphasis.toggle()
                i = text.index(after: i)
                length += 1
                continue
            }
            if "（(【「『“《[".contains(c) { depth += 1 }
            if "）)】」』”》]".contains(c) { depth = max(0, depth - 1) }
            guard depth == 0, !emphasis, "。！？；".contains(c),
                  kind == 2 || length >= (c == "；" ? 54 : 42),
                  total - previous - length >= 10, !"。！？；…".contains(text[i]) else { continue }
            emit(String(text[start..<i]))
            append(.gap)
            kind = 0
            start = i
            previous += length
            length = 0
        }
        emit(String(text[start...]))
    }
}

extension ReadingBlock {
    static func parse(_ text: String, bigFirst: Bool) -> [ReadingBlock] {
        var parser = ReadingParser()
        var blocks: [ReadingBlock] = []
        for line in text.components(separatedBy: "\n") {
            parser.consume(line, bigFirst: bigFirst) { blocks.append($0) }
        }
        return blocks
    }
}

/// 每个断辞视图只缓存当前文档。完整段落复用已有富文本，末行继续接收增量。
/// 输入回改、换肤或切换排版时失效。返回独立文档，避免改变 UITextView 正在选中的内容。
final class ReadingDocument<Style: Equatable> {
    private var style: Style?
    private var bigFirst = false
    private var text = Data()
    private var rendered: NSAttributedString?
    private var sealed = NSMutableAttributedString(string: "")
    private var offset = 0
    private var parser = ReadingParser()
    private var pendingGap: CGFloat = 0

    func render(_ raw: String, bigFirst: Bool, style: Style,
                draw: (ReadingBlock, NSMutableAttributedString, inout CGFloat) -> Void) -> NSAttributedString {
        let input = Data(raw.utf8)
        let sameStyle = self.bigFirst == bigFirst && self.style == style
        if sameStyle, input == text, let rendered { return rendered }
        if !sameStyle || input.prefix(offset) != text.prefix(offset) {
            parser = ReadingParser()
            sealed = NSMutableAttributedString(string: "")
            offset = 0
            pendingGap = 0
        }
        self.style = style
        self.bigFirst = bigFirst
        text = input

        let tail = offset == 0 ? raw : String(decoding: input.dropFirst(offset), as: UTF8.self)
        let lines = tail.components(separatedBy: "\n")
        for line in lines.dropLast() {
            parser.consume(line, bigFirst: bigFirst) { draw($0, sealed, &pendingGap) }
            offset += line.utf8.count + 1
        }
        let next = NSMutableAttributedString(attributedString: sealed)
        var provisional = parser
        var gap = pendingGap
        provisional.consume(lines.last ?? "", bigFirst: bigFirst) { draw($0, next, &gap) }
        rendered = next
        return next
    }
}
