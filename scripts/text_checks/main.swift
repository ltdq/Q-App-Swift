import Foundation

var failures: [String] = []

func expectEqual(_ actual: String, _ expected: String, _ label: String) {
    if actual != expected {
        failures.append("\(label): expected \(expected.debugDescription), got \(actual.debugDescription)")
    }
}

func expectNoRawSyntax(_ source: String, _ label: String) {
    let rendered = LatexText.render(source)
    for forbidden in ["\\", "^", "_", "{", "}"] where rendered.contains(forbidden) {
        failures.append("\(label): output still contains \(forbidden.debugDescription): \(rendered.debugDescription)")
    }
}

expectEqual(LatexText.render("2^{10}"), "2¹⁰", "2^{10}")
expectEqual(LatexText.render("2^{-23}"), "2⁻²³", "2^{-23}")
expectEqual(LatexText.render("0.1111_2"), "0.1111₂", "0.1111_2")
expectEqual(LatexText.render("M_4M_3M_2M_1M_0"), "M₄M₃M₂M₁M₀", "M_4M_3M_2M_1M_0")
expectEqual(LatexText.render("L_i"), "Lᵢ", "L_i")
expectEqual(LatexText.render("r_1"), "r₁", "r_1")
// LaTeX 数学模式里的空白按普通空格保留（可读性优先；不要求 KaTeX 级间距）。
expectEqual(LatexText.render("\\frac{2 \\times 1.2}{1 \\times 1.5}"), "(2 × 1.2)⁄(1 × 1.5)", "frac products")
expectEqual(LatexText.render("\\frac{15}{2}"), "15⁄2", "frac simple")
expectEqual(LatexText.render("\\frac12"), "1⁄2", "frac without braces")
expectEqual(LatexText.render("\\frac{2^{10}}{1}"), "2¹⁰⁄1", "frac with superscript")
expectEqual(LatexText.render("\\pm \\le \\ge \\neq \\approx \\cdot"), "± ≤ ≥ ≠ ≈ ·", "symbols")
expectEqual(LatexText.render("\\alpha + \\beta"), "α + β", "greek")
expectEqual(LatexText.render("\\left( x \\right)"), "( x )", "left/right")
expectEqual(LatexText.render("\\{a\\}"), "{a}", "escaped braces")
expectEqual(LatexText.render("\\sqrt{x+1}"), "√(x+1)", "sqrt")
expectEqual(LatexText.render("a^2 + b_3"), "a² + b₃", "mixed scripts")
expectEqual(LatexText.render("\\foo{x}"), "foox", "unknown command drops backslash and group braces")
expectEqual(LatexText.render("\\text{速度} = \\frac{s}{t}"), "速度 = s⁄t", "text command")

for source in [
    "2^{10}", "2^{-23}", "0.1111_2", "M_4M_3M_2M_1M_0", "L_i", "r_1",
    "\\frac{2 \\times 1.2}{1 \\times 1.5}", "\\frac{15}{2}", "\\pm", "\\le", "\\ge",
    "\\neq", "\\approx", "\\cdot", "\\left( x \\right)", "\\sqrt{x+1}", "a^2 + b_3",
    "\\foo{x}", "\\text{速度}",
] {
    expectNoRawSyntax(source, "raw syntax \(source)")
}

let paragraphs = LatexText.paragraphs(from: "\n第一段\n\n第二段\n换行\n\n\n")
if paragraphs != ["第一段", "第二段\n换行"] { failures.append("paragraphs: \(paragraphs)") }
let crlf = LatexText.paragraphs(from: "甲\r\n\r\n乙\r\n丙")
if crlf != ["甲", "乙\n丙"] { failures.append("crlf paragraphs: \(crlf)") }
if !LatexText.paragraphs(from: " \n\t\n").isEmpty { failures.append("blank paragraphs should be empty") }

expectEqual(qnaLetter(0), "A", "letter 0")
expectEqual(qnaLetter(3), "D", "letter 3")
expectEqual(qnaLetter(25), "Z", "letter 25")
expectEqual(qnaLetter(26), "", "letter 26")
expectEqual(qnaLetter(-1), "", "letter -1")

expectEqual(" 搜索 ".qnaTrimmed, "搜索", "qnaTrimmed")
if !"Cache".qnaContainsIgnoringCase("cache") { failures.append("qnaContainsIgnoringCase") }
if !"任意".qnaContainsIgnoringCase("") { failures.append("empty query should match") }
if "Cache".qnaContainsIgnoringCase("line") { failures.append("non-matching query") }

if failures.isEmpty {
    print("TextUtilities checks passed: 19 LaTeX render cases, 19 raw-syntax guards, 3 paragraph cases, letter/trim helpers.")
} else {
    for failure in failures { print("FAIL \(failure)") }
    exit(1)
}
