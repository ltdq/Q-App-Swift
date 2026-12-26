import Foundation

public let singleChoice = 1
public let singleChoiceLabel = "单选题"
public let searchPageSize = 64

public struct Option: Hashable, Sendable {
    public var text: String
    public var correct: Bool

    public init(text: String, correct: Bool = false) {
        self.text = text
        self.correct = correct
    }
}

public struct Question: Hashable, Sendable {
    public var type: Int
    public var stem: String
    public var options: [Option]
    public var analysis: String
    public var topic: String

    public init(
        type: Int = singleChoice,
        stem: String,
        options: [Option],
        analysis: String = "",
        topic: String = ""
    ) {
        self.type = type
        self.stem = stem
        self.options = options
        self.analysis = analysis
        self.topic = topic
    }

    /// `topic` 为空白时显示题型标签；非空白时保留原始空格语义，不 trim。
    public var heading: String { topic.isBlank ? singleChoiceLabel : topic }

    public func matches(_ query: String) -> Bool {
        topic.containsIgnoringCase(query)
            || stem.containsIgnoringCase(query)
            || singleChoiceLabel.contains(query)
            || options.contains { $0.text.containsIgnoringCase(query) }
            || analysis.containsIgnoringCase(query)
    }

    public func matchDetail(_ query: String) -> String {
        if query.isEmpty || heading.containsIgnoringCase(query) || stem.containsIgnoringCase(query) {
            return ""
        }
        if singleChoiceLabel.contains(query) { return singleChoiceLabel }
        if let option = options.first(where: { $0.text.containsIgnoringCase(query) }) {
            return "选项 · \(option.text.excerpt(query))"
        }
        if analysis.containsIgnoringCase(query) {
            return "解析 · \(analysis.excerpt(query))"
        }
        return ""
    }
}

public struct Bank: Hashable, Sendable, Identifiable {
    public let id: QID
    public var name: String
    public var size: Int
    public var isList: Bool

    public init(id: QID = .v7(), name: String, size: Int, isList: Bool = false) {
        self.id = id
        self.name = name
        self.size = size
        self.isList = isList
    }
}

public struct Item: Hashable, Sendable, Identifiable {
    public var question: Question
    public var id: QID
    public var listIds: Set<QID>

    public init(question: Question, id: QID = .v7(), listIds: Set<QID> = []) {
        self.question = question
        self.id = id
        self.listIds = listIds
    }

    public var saved: Bool { !listIds.isEmpty }
}

public struct Study: Equatable, Sendable {
    public var banks: [Bank]
    public var bank: Bank
    public var items: [Item]
    public var position: Int
    public var answer: Int?

    public init(
        banks: [Bank],
        bank: Bank,
        items: [Item],
        position: Int,
        answer: Int? = nil
    ) {
        self.banks = banks
        self.bank = bank
        self.items = items
        self.position = position
        self.answer = answer
    }

    public var current: Item { items[position] }

    /// 切换题目总会清空作答；`focus(id:)` 对当前题返回自身并保留答案（搜索结果定位当前题）。
    public func focus(_ index: Int) -> Study {
        var copy = self
        copy.position = index
        copy.answer = nil
        return copy
    }

    /// 在题目顺序中定位并切换；找不到时返回 nil（用于处理已过期的搜索结果）。
    public func focus(id: QID) -> Study? {
        if current.id == id { return self }
        guard let index = items.firstIndex(where: { $0.id == id }) else { return nil }
        return focus(index)
    }
}

public struct SearchHit: Hashable, Sendable, Identifiable {
    public let bankId: QID
    public let id: QID
    public let heading: String
    public let stem: String
    public let detail: String
    public let cursor: Int64

    public init(bankId: QID, id: QID, heading: String, stem: String, detail: String, cursor: Int64) {
        self.bankId = bankId
        self.id = id
        self.heading = heading
        self.stem = stem
        self.detail = detail
        self.cursor = cursor
    }
}

public extension String {
    /// 对齐 Kotlin `isBlank()`：空串或只含 Unicode 空白/换行。
    var isBlank: Bool {
        unicodeScalars.allSatisfy { CharacterSet.whitespacesAndNewlines.contains($0) }
    }

    /// 从首次匹配位置前 12 个字符开始截取最多 64 个字符；换行替换为空格，截断两端加省略号。
    func excerpt(_ query: String) -> String {
        let chars = Array(self)
        let matchOffset: Int
        if query.isEmpty {
            matchOffset = 0
        } else if let found = range(of: query, options: .caseInsensitive) {
            matchOffset = distance(from: startIndex, to: found.lowerBound)
        } else {
            matchOffset = 0
        }
        let start = max(0, matchOffset - 12)
        let end = min(chars.count, start + 64)
        var body = String(chars[start..<end]).replacingOccurrences(of: "\n", with: " ")
        if start > 0 { body = "…" + body }
        if end < chars.count { body += "…" }
        return body
    }

    func containsIgnoringCase(_ query: String) -> Bool {
        query.isEmpty || range(of: query, options: .caseInsensitive) != nil
    }
}
