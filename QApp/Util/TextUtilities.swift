import Foundation

/// LaTeX/Markdown 的纯文本工具（不依赖 SwiftUI，可在 Linux 工具链上直接类型检查与测试）。
enum LatexText {
    /// 把 `$...$` 中的 LaTeX 子集渲染为可读 Unicode：上下标用 Unicode 上下标字符，分数用 `⁄`，
    /// 常见符号映射为对应字符；未知命令去掉反斜杠后保留名字。结果不含原始 `\`、`^`、`_` 或分组花括号。
    static func render(_ source: String) -> String {
        var renderer = Renderer(source)
        return renderer.renderTopLevel()
    }

    /// 空行分段；段内单换行保留；忽略首尾及连续空行。
    static func paragraphs(from text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        var result: [String] = []
        var current: [String] = []
        for line in normalized.components(separatedBy: "\n") {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                if !current.isEmpty {
                    result.append(current.joined(separator: "\n"))
                    current = []
                }
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { result.append(current.joined(separator: "\n")) }
        return result
    }

    private struct Renderer {
        private let chars: [Character]
        private var index = 0

        init(_ source: String) {
            chars = Array(source)
        }

        mutating func renderTopLevel() -> String {
            renderSequence(untilBrace: false)
        }

        private mutating func renderSequence(untilBrace: Bool) -> String {
            var output = ""
            while index < chars.count {
                let char = chars[index]
                index += 1
                switch char {
                case "}":
                    if untilBrace { return output }
                case "{":
                    output += renderSequence(untilBrace: true)
                case "\\":
                    output += renderCommand()
                case "^":
                    output += renderScript(isSuper: true)
                case "_":
                    output += renderScript(isSuper: false)
                case "~":
                    output.append(" ")
                default:
                    output.append(char)
                }
            }
            return output
        }

        private mutating func renderArgument() -> String {
            skipSpaces()
            guard index < chars.count else { return "" }
            let char = chars[index]
            switch char {
            case "{":
                index += 1
                return renderSequence(untilBrace: true)
            case "\\":
                index += 1
                return renderCommand()
            case "^":
                index += 1
                return renderScript(isSuper: true)
            case "_":
                index += 1
                return renderScript(isSuper: false)
            default:
                index += 1
                return String(char)
            }
        }

        private mutating func skipSpaces() {
            while index < chars.count, chars[index] == " " { index += 1 }
        }

        private mutating func renderScript(isSuper: Bool) -> String {
            let argument = renderArgument()
            let table = isSuper ? Renderer.superscripts : Renderer.subscripts
            var output = ""
            for char in argument where char != " " {
                output.append(table[char] ?? char)
            }
            return output
        }

        private mutating func renderCommand() -> String {
            guard index < chars.count else { return "" }
            let marker = chars[index]
            if !marker.isLetter {
                index += 1
                switch marker {
                case "{": return "{"
                case "}": return "}"
                case "%": return "%"
                case "$": return "$"
                case "&": return "&"
                case "#": return "#"
                case "_": return "_"
                case "|": return "‖"
                case "!": return ""
                case ",", ";", ":", " ", "~", "\\": return " "
                default: return String(marker)
                }
            }
            var name = ""
            while index < chars.count, chars[index].isLetter {
                name.append(chars[index])
                index += 1
            }
            switch name {
            case "frac", "dfrac", "tfrac":
                let numerator = renderArgument()
                let denominator = renderArgument()
                return "\(fractionOperand(numerator))⁄\(fractionOperand(denominator))"
            case "sqrt":
                return "√(\(renderArgument()))"
            case "text", "mathrm", "mathbf", "mathit", "mathsf", "mathtt", "operatorname", "mathcal", "mathbb":
                return renderArgument()
            case "left", "right", "big", "Big", "bigg", "Bigg", "displaystyle", "textstyle", "limits", "nolimits":
                return ""
            default:
                return Renderer.symbols[name] ?? name
            }
        }

        private func fractionOperand(_ value: String) -> String {
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { return "" }
            let isSimple = trimmed.allSatisfy { $0.isLetter || $0.isNumber || $0 == "." }
            if isSimple { return trimmed }
            if trimmed.hasPrefix("(") && trimmed.hasSuffix(")") { return trimmed }
            return "(\(trimmed))"
        }

        private static let superscripts: [Character: Character] = [
            "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹",
            "+": "⁺", "-": "⁻", "=": "⁼", "(": "⁽", ")": "⁾",
            "a": "ᵃ", "b": "ᵇ", "c": "ᶜ", "d": "ᵈ", "e": "ᵉ", "f": "ᶠ", "g": "ᵍ", "h": "ʰ", "i": "ⁱ", "j": "ʲ",
            "k": "ᵏ", "l": "ˡ", "m": "ᵐ", "n": "ⁿ", "o": "ᵒ", "p": "ᵖ", "r": "ʳ", "s": "ˢ", "t": "ᵗ", "u": "ᵘ",
            "v": "ᵛ", "w": "ʷ", "x": "ˣ", "y": "ʸ", "z": "ᶻ",
            "A": "ᴬ", "B": "ᴮ", "D": "ᴰ", "E": "ᴱ", "G": "ᴳ", "H": "ᴴ", "I": "ᴵ", "J": "ᴶ", "K": "ᴷ", "L": "ᴸ",
            "M": "ᴹ", "N": "ᴺ", "O": "ᴼ", "P": "ᴾ", "R": "ᴿ", "T": "ᵀ", "U": "ᵁ", "V": "ⱽ", "W": "ᵂ",
            "α": "ᵅ", "β": "ᵝ", "γ": "ᵞ", "δ": "ᵟ", "θ": "ᶿ", "φ": "ᵠ",
        ]

        private static let subscripts: [Character: Character] = [
            "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉",
            "+": "₊", "-": "₋", "=": "₌", "(": "₍", ")": "₎",
            "a": "ₐ", "e": "ₑ", "h": "ₕ", "i": "ᵢ", "j": "ⱼ", "k": "ₖ", "l": "ₗ", "m": "ₘ", "n": "ₙ", "o": "ₒ",
            "p": "ₚ", "r": "ᵣ", "s": "ₛ", "t": "ₜ", "u": "ᵤ", "v": "ᵥ", "x": "ₓ",
        ]

        private static let symbols: [String: String] = [
            "times": "×", "div": "÷", "pm": "±", "mp": "∓", "cdot": "·", "cdots": "⋯", "ldots": "…", "dots": "…",
            "le": "≤", "leq": "≤", "ge": "≥", "geq": "≥", "neq": "≠", "ne": "≠", "approx": "≈", "equiv": "≡",
            "sim": "∼", "propto": "∝", "to": "→", "rightarrow": "→", "Rightarrow": "⇒", "leftarrow": "←",
            "Leftarrow": "⇐", "leftrightarrow": "↔", "Leftrightarrow": "⇔",
            "in": "∈", "notin": "∉", "ni": "∋", "subset": "⊆", "subseteq": "⊆", "supset": "⊇", "cup": "∪",
            "cap": "∩", "emptyset": "∅", "varnothing": "∅", "infty": "∞",
            "alpha": "α", "beta": "β", "gamma": "γ", "delta": "δ", "epsilon": "ε", "varepsilon": "ε",
            "zeta": "ζ", "eta": "η", "theta": "θ", "vartheta": "ϑ", "iota": "ι", "kappa": "κ", "lambda": "λ",
            "mu": "μ", "nu": "ν", "xi": "ξ", "pi": "π", "rho": "ρ", "sigma": "σ", "tau": "τ", "upsilon": "υ",
            "phi": "φ", "varphi": "φ", "chi": "χ", "psi": "ψ", "omega": "ω",
            "Gamma": "Γ", "Delta": "Δ", "Theta": "Θ", "Lambda": "Λ", "Xi": "Ξ", "Pi": "Π", "Sigma": "Σ",
            "Phi": "Φ", "Psi": "Ψ", "Omega": "Ω",
            "sum": "∑", "prod": "∏", "int": "∫", "oint": "∮", "partial": "∂", "nabla": "∇",
            "forall": "∀", "exists": "∃", "neg": "¬", "land": "∧", "lor": "∨", "oplus": "⊕", "otimes": "⊗",
            "perp": "⊥", "parallel": "∥", "angle": "∠", "triangle": "△", "degree": "°", "circ": "∘",
            "prime": "′", "quad": " ", "qquad": "  ",
            "sin": "sin", "cos": "cos", "tan": "tan", "log": "log", "ln": "ln", "lg": "lg", "exp": "exp",
            "max": "max", "min": "min", "lim": "lim", "det": "det", "gcd": "gcd", "lcm": "lcm", "mod": "mod",
        ]
    }
}

/// 选项字母：0 → A，…，25 → Z；越界返回空串。
func qnaLetter(_ index: Int) -> String {
    let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    guard index >= 0, index < letters.count else { return "" }
    return String(letters[index])
}

extension String {
    var qnaTrimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 与 Kotlin `contains(query, ignoreCase = true)` 等价；空查询视为匹配。
    func qnaContainsIgnoringCase(_ query: String) -> Bool {
        query.isEmpty || range(of: query, options: .caseInsensitive) != nil
    }
}
