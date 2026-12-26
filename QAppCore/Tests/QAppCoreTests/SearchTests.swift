import XCTest
import QAppCore

final class SearchTests: XCTestCase {
    func testSearchPagesCoverSharedQuestionsOnceAndTreatSyntaxAsText() throws {
        let library = try Library(path: ":memory:")
        defer { library.close() }
        XCTAssertNil(try library.initialize())

        let options = [Option(text: "a\"b", correct: true), Option(text: "x_y")]
        let questions = (0..<145).map {
            Question(type: singleChoice, stem: "中文测试第 \($0) 项", options: options, analysis: "第一段，第二段")
        }
        let source = try library.importBank(source: QuestionFile.write(questions))
        let ids = source.items.map(\.id)
        _ = try library.createList(name: "题单", ids: Array(ids.reversed()))

        for term in ["单选题", "中文测试", "中文", "a\"b", "x_y", "第一段，第二段"] {
            var hits: [SearchHit] = []
            var after: Int64 = 0
            var pageSizes: [Int] = []
            while true {
                let page = try library.search(query: term, after: after)
                if page.isEmpty { break }
                pageSizes.append(page.count)
                hits.append(contentsOf: page)
                after = try XCTUnwrap(page.last?.cursor)
            }
            XCTAssertEqual(hits.map(\.id), ids, "term=\(term)")
            XCTAssertEqual(Set(hits.map(\.id)).count, 145, "term=\(term)")
            XCTAssertEqual(pageSizes, [64, 64, 17], "term=\(term)")
        }
        XCTAssertTrue(try library.search(query: "中文测试无此项").isEmpty)
        XCTAssertTrue(try library.search(query: "   ").isEmpty)
        XCTAssertTrue(try library.search(query: "").isEmpty)
    }

    func testSourceTakesPrecedenceEvenIfTheListWasCreatedFirst() throws {
        let library = try Library(path: ":memory:")
        defer { library.close() }
        _ = try library.initialize()

        let list = try library.createList(name: "旧题单", ids: [])
        let question = Question(
            stem: "新题目",
            options: [Option(text: "甲", correct: true), Option(text: "乙")]
        )
        let source = try library.importBank(source: QuestionFile.write([question]))
        let study = try library.toggleList(id: list.id, item: source.current)
        XCTAssertEqual(study?.current.listIds, [list.id])
        XCTAssertEqual(try library.search(query: "新题目").map(\.bankId), [source.bank.id])

        _ = try library.remove(id: source.bank.id)
        XCTAssertEqual(try library.search(query: "新题目").map(\.bankId), [list.id])
        XCTAssertEqual(try library.search(query: "新题目").count, 1)
    }

    func testFindsEachUUIDOnceAndFollowsRemainingReferences() throws {
        let library = try Library(path: ":memory:")
        defer { library.close() }
        _ = try library.initialize()

        let question = Question(
            type: singleChoice,
            stem: "如何记录执行结果？",
            options: [Option(text: "Cache_Line", correct: true), Option(text: "Cache%")],
            analysis: String(repeating: "进行比较。", count: 24) + "此处可以使用写回法。",
            topic: "存储层次"
        )
        let bankStudy = try library.importBank(source: QuestionFile.write([question]), name: "体系结构")
        let id = bankStudy.current.id
        let list = try library.createList(name: "重点", ids: [id])
        let other = Question(
            stem: "圆的面积",
            options: [Option(text: "甲"), Option(text: "乙", correct: true)],
            analysis: "",
            topic: "几何"
        )
        let second = try library.importBank(source: QuestionFile.write([other]), name: "数学")

        for query in ["执行结果", "cache", "LINE", "_", "%", "写回法", "存储层次"] {
            let hits = try library.search(query: query)
            XCTAssertEqual(hits.count, 1, "query=\(query)")
            XCTAssertEqual(hits.first?.id, id, "query=\(query)")
            XCTAssertEqual(hits.first?.bankId, bankStudy.bank.id, "query=\(query)")
            XCTAssertEqual(hits.first?.heading, "存储层次", "query=\(query)")
        }
        XCTAssertTrue(try library.search(query: "写回法").first?.detail.contains("写回法") == true)
        XCTAssertTrue(try library.search(query: "cache").first?.detail.contains("Cache_Line") == true)
        XCTAssertEqual(try library.search(query: "单选").map(\.id), [id, second.current.id])
        for query in [id.description, "1", "2", " ", "无关"] {
            XCTAssertTrue(try library.search(query: query).isEmpty, "query=\(query)")
        }

        XCTAssertEqual(try library.remove(id: bankStudy.bank.id)?.bank, second.bank)
        XCTAssertEqual(try library.search(query: "写回法").map(\.bankId), [list.id])
        _ = try library.remove(id: list.id)
        XCTAssertTrue(try library.search(query: "写回法").isEmpty)
        XCTAssertEqual(try library.banks(), [second.bank])
    }

    func testSearchDetailMatchesTypeTopicOptionAndAnalysisRules() throws {
        let library = try Library(path: ":memory:")
        defer { library.close() }
        _ = try library.initialize()

        let blankTopic = Question(
            stem: "无主题题目",
            options: [Option(text: "电子的电荷量是多少", correct: true), Option(text: "其他")],
            analysis: "这里解释元电荷",
            topic: ""
        )
        let topicQuestion = Question(
            stem: "有主题题目",
            options: [Option(text: "甲", correct: true), Option(text: "乙")],
            analysis: "解释内容",
            topic: "原子结构"
        )
        _ = try library.importBank(source: QuestionFile.write([blankTopic, topicQuestion]), name: "物理")

        let typeHits = try library.search(query: "单选")
        XCTAssertEqual(typeHits.count, 2)
        XCTAssertEqual(typeHits.map(\.heading), ["单选题", "原子结构"])
        XCTAssertEqual(typeHits.map(\.detail), ["", "单选题"])

        let optionHits = try library.search(query: "电荷量")
        XCTAssertEqual(optionHits.count, 1)
        XCTAssertEqual(optionHits.first?.detail, "选项 · 电子的电荷量是多少")

        let analysisHits = try library.search(query: "元电荷")
        XCTAssertEqual(analysisHits.count, 1)
        XCTAssertEqual(analysisHits.first?.detail, "解析 · 这里解释元电荷")

        XCTAssertEqual(try library.search(query: "有主题").first?.detail, "")
        XCTAssertEqual(try library.search(query: "原子结构").first?.detail, "")
        XCTAssertEqual(try library.search(query: "无主题").first?.detail, "")
    }

    func testSearchDetailExcerptsLongOptionAndAnalysis() throws {
        let library = try Library(path: ":memory:")
        defer { library.close() }
        _ = try library.initialize()

        let longOptionText = String(repeating: "前", count: 80) + "关键词" + String(repeating: "后", count: 80)
        let optionQuestion = Question(
            stem: "长选项题目",
            options: [Option(text: longOptionText, correct: true), Option(text: "乙")]
        )
        let analysisQuestion = Question(
            stem: "长解析题目",
            options: [Option(text: "甲", correct: true), Option(text: "乙")],
            analysis: "第一行\n" + String(repeating: "析", count: 80) + "关键词" + String(repeating: "尾", count: 80)
        )
        let simpleTopic = Question(
            stem: "关键词在题干",
            options: [Option(text: "甲", correct: true), Option(text: "乙")],
            analysis: "",
            topic: ""
        )
        _ = try library.importBank(
            source: QuestionFile.write([optionQuestion, analysisQuestion, simpleTopic]),
            name: "长文本"
        )

        let all = try library.search(query: "关键词")
        XCTAssertEqual(all.map(\.heading), ["单选题", "单选题", "单选题"])
        XCTAssertEqual(all.count, 3)

        let optionHit = try XCTUnwrap(all.first { $0.stem == "长选项题目" })
        XCTAssertTrue(optionHit.detail.hasPrefix("选项 · …"))
        XCTAssertTrue(optionHit.detail.hasSuffix("…"))
        XCTAssertTrue(optionHit.detail.contains("关键词"))
        XCTAssertFalse(optionHit.detail.contains("\n"))
        XCTAssertEqual(optionHit.detail.count, "选项 · ".count + 66)

        let analysisHit = try XCTUnwrap(all.first { $0.stem == "长解析题目" })
        XCTAssertTrue(analysisHit.detail.hasPrefix("解析 · "))
        XCTAssertTrue(analysisHit.detail.hasSuffix("…"))
        XCTAssertFalse(analysisHit.detail.contains("\n"))
        XCTAssertTrue(analysisHit.detail.contains("关键词"))

        let stemHit = try XCTUnwrap(all.first { $0.stem == "关键词在题干" })
        XCTAssertEqual(stemHit.detail, "")
    }
}
