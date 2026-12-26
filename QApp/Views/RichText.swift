import Foundation
import SwiftUI

private final class RichTextEntry {
    let blocks: [AttributedString]
    let joined: AttributedString

    init(source: String, fontSize: CGFloat, weight: Font.Weight) {
        let renderer = AttributedMarkdownRenderer(fontSize: fontSize, weight: weight)
        let blocks = renderer.render(source)
        self.blocks = blocks
        var joined = AttributedString()
        for (index, block) in blocks.enumerated() {
            if index > 0 { joined.append(AttributedString("\n")) }
            joined.append(block)
        }
        self.joined = joined
    }
}

/// 按源文本 + 字号 + 字重缓存解析结果（颜色不参与缓存，由外层 `foregroundStyle` 统一着色）。
private enum RichTextCache {
    private static let cache = NSCache<NSString, RichTextEntry>()

    static func entry(for source: String, fontSize: CGFloat, weight: Font.Weight) -> RichTextEntry {
        let key = "\(fontSize)|\(weight == .bold ? "bold" : "regular")|\(source)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        let entry = RichTextEntry(source: source, fontSize: fontSize, weight: weight)
        cache.setObject(entry, forKey: key)
        return entry
    }
}

/// 轻量 Markdown 行内解析：`**加粗**`、`` `行内代码` ``、`$...$`/`$$...$$` 行内 LaTeX；单换行保留、空行分段。
/// 未闭合的标记会被丢弃而不是裸露在文本里；代码使用 Miuix 反色 token 形成小胶囊。
private struct AttributedMarkdownRenderer {
    let fontSize: CGFloat
    let weight: Font.Weight

    func render(_ source: String) -> [AttributedString] {
        LatexText.paragraphs(from: source).map { inline($0, weight: weight) }
    }

    private func inline(_ text: String, weight: Font.Weight) -> AttributedString {
        let chars = Array(text)
        var out = AttributedString()
        var plain = ""
        var index = 0

        func baseFont(_ weight: Font.Weight) -> Font {
            .system(size: fontSize, weight: weight)
        }

        func appendText(_ value: String, font: Font) {
            guard !value.isEmpty else { return }
            var piece = AttributedString(value)
            piece.font = font
            out.append(piece)
        }

        func flushPlain() {
            guard !plain.isEmpty else { return }
            appendText(plain, font: baseFont(weight))
            plain = ""
        }

        func appendCode(_ value: String) {
            var piece = AttributedString(value)
            piece.font = .system(size: fontSize * 0.92, weight: weight, design: .monospaced)
            piece.backgroundColor = MiuixColors.onSurface
            piece.foregroundColor = MiuixColors.background
            out.append(piece)
        }

        while index < chars.count {
            let char = chars[index]
            if char == "\\", index + 1 < chars.count {
                let next = chars[index + 1]
                if next == "$" || next == "*" || next == "`" || next == "\\" {
                    plain.append(next)
                    index += 2
                    continue
                }
            }
            if char == "*", index + 1 < chars.count, chars[index + 1] == "*" {
                if let close = findClosing("**", from: index + 2, in: chars) {
                    flushPlain()
                    let inner = String(chars[(index + 2)..<close])
                    out.append(inline(inner, weight: .bold))
                    index = close + 2
                } else {
                    index += 2
                }
                continue
            }
            if char == "`" {
                if let close = findClosing("`", from: index + 1, in: chars) {
                    flushPlain()
                    appendCode(String(chars[(index + 1)..<close]))
                    index = close + 1
                } else {
                    index += 1
                }
                continue
            }
            if char == "$" {
                if index + 1 < chars.count, chars[index + 1] == "$",
                   let close = findClosing("$$", from: index + 2, in: chars) {
                    flushPlain()
                    appendText(LatexText.render(String(chars[(index + 2)..<close])), font: baseFont(weight))
                    index = close + 2
                } else if let close = findClosing("$", from: index + 1, in: chars) {
                    flushPlain()
                    appendText(LatexText.render(String(chars[(index + 1)..<close])), font: baseFont(weight))
                    index = close + 1
                } else {
                    flushPlain()
                    appendText(LatexText.render(String(chars[(index + 1)...])), font: baseFont(weight))
                    index = chars.count
                }
                continue
            }
            plain.append(char)
            index += 1
        }
        flushPlain()
        return out
    }

    private func findClosing(_ marker: String, from start: Int, in chars: [Character]) -> Int? {
        let needle = Array(marker)
        guard !needle.isEmpty, start >= 0, start <= chars.count - needle.count else { return nil }
        var cursor = start
        let last = chars.count - needle.count
        while cursor <= last {
            var offset = 0
            var matched = true
            while offset < needle.count {
                if chars[cursor + offset] != needle[offset] {
                    matched = false
                    break
                }
                offset += 1
            }
            if matched { return cursor }
            cursor += 1
        }
        return nil
    }
}

/// 题干/选项/解析/预览共用的 Markdown + LaTeX 视图；`lineLimit` 用于列表中的两行预览。
@MainActor
struct RichText: View {
    let source: String
    var color: Color = MiuixTheme.ink
    var fontSize: CGFloat = MiuixTypography.main.size
    var weight: Font.Weight = .regular
    var selectable: Bool = false
    var lineLimit: Int? = nil

    init(
        source: String,
        color: Color = MiuixTheme.ink,
        fontSize: CGFloat = MiuixTypography.main.size,
        weight: Font.Weight = .regular,
        selectable: Bool = false,
        lineLimit: Int? = nil
    ) {
        self.source = source
        self.color = color
        self.fontSize = fontSize
        self.weight = weight
        self.selectable = selectable
        self.lineLimit = lineLimit
    }

    var body: some View {
        let entry = RichTextCache.entry(for: source, fontSize: fontSize, weight: weight)
        let lineSpacing = fontSize * (MiuixAppTokens.richTextLineHeightMultiplier - 1.2)
        Group {
            if let lineLimit {
                Text(entry.joined)
                    .lineLimit(lineLimit)
                    .truncationMode(.tail)
            } else {
                VStack(alignment: .leading, spacing: fontSize * 0.5) {
                    ForEach(Array(entry.blocks.indices), id: \.self) { index in
                        Text(entry.blocks[index])
                            .modifier(MiuixSelectableTextModifier(enabled: selectable))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .font(.system(size: fontSize, weight: weight))
        .foregroundStyle(color)
        .lineSpacing(lineSpacing)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
