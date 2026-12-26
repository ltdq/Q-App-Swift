import Foundation

public struct QuestionFileError: Error, LocalizedError, Equatable, Sendable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var errorDescription: String? { message }
}

/// 题库 JSON 的严格解析/校验与导出。结构与字段类型问题映射为统一的格式错误；
/// 语义校验顺序与文案对齐 Kotlin 参考实现（先全部解码，再逐题校验 type/stem/options/correct）。
public enum QuestionFile {
    public static let formatMessage = "JSON 格式或字段有误。请按题库示例检查文件。"
    public static let emptyMessage = "题库中没有题目。"

    public static func read(_ source: String) throws -> [Question] {
        let value: JSONValue
        do {
            var parser = JSONParser(Array(source.utf8))
            value = try parser.parse()
        } catch {
            throw QuestionFileError(formatMessage)
        }
        guard case .array(let rows) = value else { throw QuestionFileError(formatMessage) }
        if rows.isEmpty { throw QuestionFileError(emptyMessage) }

        var questions: [Question] = []
        questions.reserveCapacity(rows.count)
        for row in rows {
            guard case .object(let fields) = row else { throw QuestionFileError(formatMessage) }
            guard fields.keys.allSatisfy({ ["type", "stem", "options", "analysis", "topic"].contains($0) }) else {
                throw QuestionFileError(formatMessage)
            }
            guard
                let typeValue = fields["type"],
                let stemValue = fields["stem"],
                let optionsValue = fields["options"]
            else {
                throw QuestionFileError(formatMessage)
            }
            guard case .string(let stem) = stemValue else { throw QuestionFileError(formatMessage) }
            guard case .array(let optionRows) = optionsValue else { throw QuestionFileError(formatMessage) }

            var options: [Option] = []
            options.reserveCapacity(optionRows.count)
            for optionRow in optionRows {
                guard case .object(let optionFields) = optionRow else { throw QuestionFileError(formatMessage) }
                guard optionFields.keys.allSatisfy({ $0 == "text" || $0 == "correct" }) else {
                    throw QuestionFileError(formatMessage)
                }
                guard let textValue = optionFields["text"], case .string(let text) = textValue else {
                    throw QuestionFileError(formatMessage)
                }
                var correct = false
                if let correctValue = optionFields["correct"] {
                    guard case .bool(let flag) = correctValue else { throw QuestionFileError(formatMessage) }
                    correct = flag
                }
                options.append(Option(text: text, correct: correct))
            }

            var analysis = ""
            if let analysisValue = fields["analysis"] {
                guard case .string(let text) = analysisValue else { throw QuestionFileError(formatMessage) }
                analysis = text
            }
            var topic = ""
            if let topicValue = fields["topic"] {
                guard case .string(let text) = topicValue else { throw QuestionFileError(formatMessage) }
                topic = text
            }

            // Kotlin Int 为 32 位：超出 Int32 的数字视为字段类型错误，而不是“题型不支持”。
            guard case .number(let rawType) = typeValue, let type = Int32(rawType) else {
                throw QuestionFileError(formatMessage)
            }
            questions.append(Question(type: Int(type), stem: stem, options: options, analysis: analysis, topic: topic))
        }

        for (index, question) in questions.enumerated() {
            let label = "数组第 \(index + 1) 项"
            guard question.type == singleChoice else {
                throw QuestionFileError("\(label)的题型不支持，目前仅支持单选题。")
            }
            guard !question.stem.isBlank else {
                throw QuestionFileError("\(label)缺少题干。")
            }
            guard (2...26).contains(question.options.count), question.options.allSatisfy({ !$0.text.isBlank }) else {
                throw QuestionFileError("\(label)需要 2 至 26 个非空选项。")
            }
            guard question.options.filter({ $0.correct }).count == 1 else {
                throw QuestionFileError("\(label)必须有且只有一个正确选项。")
            }
        }
        return questions
    }

    public static func write(_ questions: [Question]) -> String {
        if questions.isEmpty { return "[]" }
        var out = "[\n"
        for (index, question) in questions.enumerated() {
            out += "    {\n"
            out += "        \"type\": \(question.type),\n"
            out += "        \"stem\": \(quoted(question.stem)),\n"
            out += "        \"options\": [\n"
            for (optionIndex, option) in question.options.enumerated() {
                out += "            {\n"
                out += "                \"text\": \(quoted(option.text))"
                if option.correct {
                    out += ",\n                \"correct\": true"
                }
                out += "\n            }"
                out += optionIndex < question.options.count - 1 ? ",\n" : "\n"
            }
            out += "        ]"
            if !question.analysis.isEmpty {
                out += ",\n        \"analysis\": \(quoted(question.analysis))"
            }
            if !question.topic.isEmpty {
                out += ",\n        \"topic\": \(quoted(question.topic))"
            }
            out += "\n    }"
            out += index < questions.count - 1 ? ",\n" : "\n"
        }
        out += "]"
        return out
    }

    private static func quoted(_ value: String) -> String {
        var out = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": out += "\\\""
            case "\\": out += "\\\\"
            case "\n": out += "\\n"
            case "\r": out += "\\r"
            case "\t": out += "\\t"
            case "\u{08}": out += "\\b"
            case "\u{0C}": out += "\\f"
            default:
                if scalar.value < 0x20 {
                    out += String(format: "\\u%04x", scalar.value)
                } else {
                    out.unicodeScalars.append(scalar)
                }
            }
        }
        return out + "\""
    }
}

private enum JSONValue {
    case object([String: JSONValue])
    case array([JSONValue])
    case string(String)
    case number(String)
    case bool(Bool)
    case null
}

private enum JSONParseError: Error {
    case invalid
}

private struct JSONParser {
    private static let maxDepth = 512

    private let bytes: [UInt8]
    private var index = 0
    private var depth = 0

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    mutating func parse() throws -> JSONValue {
        skipWhitespace()
        let value = try parseValue()
        skipWhitespace()
        guard index == bytes.count else { throw JSONParseError.invalid }
        return value
    }

    private var current: UInt8? { index < bytes.count ? bytes[index] : nil }

    private mutating func skipWhitespace() {
        while let byte = current, byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D {
            index += 1
        }
    }

    private mutating func parseValue() throws -> JSONValue {
        guard let byte = current else { throw JSONParseError.invalid }
        switch byte {
        case UInt8(ascii: "{"): return try parseObject()
        case UInt8(ascii: "["): return try parseArray()
        case UInt8(ascii: "\""): return .string(try parseString())
        case UInt8(ascii: "t"): try expect("true"); return .bool(true)
        case UInt8(ascii: "f"): try expect("false"); return .bool(false)
        case UInt8(ascii: "n"): try expect("null"); return .null
        case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"): return .number(try parseNumber())
        default: throw JSONParseError.invalid
        }
    }

    private mutating func parseObject() throws -> JSONValue {
        try enter()
        defer { depth -= 1 }
        index += 1
        skipWhitespace()
        var fields: [String: JSONValue] = [:]
        if current == UInt8(ascii: "}") {
            index += 1
            return .object(fields)
        }
        while true {
            skipWhitespace()
            guard current == UInt8(ascii: "\"") else { throw JSONParseError.invalid }
            let key = try parseString()
            skipWhitespace()
            guard current == UInt8(ascii: ":") else { throw JSONParseError.invalid }
            index += 1
            skipWhitespace()
            fields[key] = try parseValue()
            skipWhitespace()
            guard let byte = current else { throw JSONParseError.invalid }
            if byte == UInt8(ascii: ",") {
                index += 1
            } else if byte == UInt8(ascii: "}") {
                index += 1
                return .object(fields)
            } else {
                throw JSONParseError.invalid
            }
        }
    }

    private mutating func parseArray() throws -> JSONValue {
        try enter()
        defer { depth -= 1 }
        index += 1
        skipWhitespace()
        var rows: [JSONValue] = []
        if current == UInt8(ascii: "]") {
            index += 1
            return .array(rows)
        }
        while true {
            skipWhitespace()
            rows.append(try parseValue())
            skipWhitespace()
            guard let byte = current else { throw JSONParseError.invalid }
            if byte == UInt8(ascii: ",") {
                index += 1
            } else if byte == UInt8(ascii: "]") {
                index += 1
                return .array(rows)
            } else {
                throw JSONParseError.invalid
            }
        }
    }

    private mutating func enter() throws {
        depth += 1
        guard depth <= Self.maxDepth else { throw JSONParseError.invalid }
    }

    private mutating func parseString() throws -> String {
        index += 1
        var output: [UInt8] = []
        while true {
            guard let byte = current else { throw JSONParseError.invalid }
            if byte == UInt8(ascii: "\"") {
                index += 1
                guard let string = String(bytes: output, encoding: .utf8) else { throw JSONParseError.invalid }
                return string
            }
            if byte == UInt8(ascii: "\\") {
                index += 1
                guard let escape = current else { throw JSONParseError.invalid }
                index += 1
                switch escape {
                case UInt8(ascii: "\""): output.append(UInt8(ascii: "\""))
                case UInt8(ascii: "\\"): output.append(UInt8(ascii: "\\"))
                case UInt8(ascii: "/"): output.append(UInt8(ascii: "/"))
                case UInt8(ascii: "b"): output.append(0x08)
                case UInt8(ascii: "f"): output.append(0x0C)
                case UInt8(ascii: "n"): output.append(0x0A)
                case UInt8(ascii: "r"): output.append(0x0D)
                case UInt8(ascii: "t"): output.append(0x09)
                case UInt8(ascii: "u"):
                    let unit = try parseHexUnit()
                    let scalarValue: UInt32
                    if (0xD800...0xDBFF).contains(unit) {
                        guard current == UInt8(ascii: "\\") else { throw JSONParseError.invalid }
                        index += 1
                        guard current == UInt8(ascii: "u") else { throw JSONParseError.invalid }
                        index += 1
                        let low = try parseHexUnit()
                        guard (0xDC00...0xDFFF).contains(low) else { throw JSONParseError.invalid }
                        scalarValue = 0x10000 + (UInt32(unit - 0xD800) << 10) + UInt32(low - 0xDC00)
                    } else if (0xDC00...0xDFFF).contains(unit) {
                        throw JSONParseError.invalid
                    } else {
                        scalarValue = UInt32(unit)
                    }
                    guard let scalar = UnicodeScalar(scalarValue) else { throw JSONParseError.invalid }
                    output.append(contentsOf: String(scalar).utf8)
                default:
                    throw JSONParseError.invalid
                }
            } else if byte < 0x20 {
                throw JSONParseError.invalid
            } else {
                output.append(byte)
                index += 1
            }
        }
    }

    private mutating func parseHexUnit() throws -> UInt16 {
        var value: UInt16 = 0
        for _ in 0..<4 {
            guard let byte = current else { throw JSONParseError.invalid }
            index += 1
            let digit: UInt16
            switch byte {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = UInt16(byte - UInt8(ascii: "0"))
            case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = UInt16(byte - UInt8(ascii: "a") + 10)
            case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = UInt16(byte - UInt8(ascii: "A") + 10)
            default: throw JSONParseError.invalid
            }
            value = (value << 4) | digit
        }
        return value
    }

    private mutating func parseNumber() throws -> String {
        let start = index
        if current == UInt8(ascii: "-") { index += 1 }
        guard let first = current else { throw JSONParseError.invalid }
        if first == UInt8(ascii: "0") {
            index += 1
            if let next = current, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(next) {
                throw JSONParseError.invalid
            }
        } else if (UInt8(ascii: "1")...UInt8(ascii: "9")).contains(first) {
            index += 1
            while let next = current, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(next) { index += 1 }
        } else {
            throw JSONParseError.invalid
        }
        if current == UInt8(ascii: ".") {
            index += 1
            guard let digit = current, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(digit) else {
                throw JSONParseError.invalid
            }
            while let next = current, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(next) { index += 1 }
        }
        if current == UInt8(ascii: "e") || current == UInt8(ascii: "E") {
            index += 1
            if current == UInt8(ascii: "+") || current == UInt8(ascii: "-") { index += 1 }
            guard let digit = current, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(digit) else {
                throw JSONParseError.invalid
            }
            while let next = current, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(next) { index += 1 }
        }
        return String(decoding: bytes[start..<index], as: UTF8.self)
    }

    private mutating func expect(_ literal: String) throws {
        let expected = Array(literal.utf8)
        guard index + expected.count <= bytes.count else { throw JSONParseError.invalid }
        for offset in 0..<expected.count where bytes[index + offset] != expected[offset] {
            throw JSONParseError.invalid
        }
        index += expected.count
    }
}
