import XCTest
import QAppCore

final class QuestionFileTests: XCTestCase {
    private let defaultOptions = "[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]"

    private func jsonRow(
        type: String? = "1",
        stem: String? = "\"题干\"",
        options: String? = nil,
        analysis: String? = nil,
        topic: String? = nil,
        extra: String? = nil
    ) -> String {
        var fields: [String] = []
        if let type { fields.append("\"type\":\(type)") }
        if let stem { fields.append("\"stem\":\(stem)") }
        fields.append("\"options\":\(options ?? defaultOptions)")
        if let analysis { fields.append("\"analysis\":\(analysis)") }
        if let topic { fields.append("\"topic\":\(topic)") }
        if let extra { fields.append(extra) }
        return "{" + fields.joined(separator: ",") + "}"
    }

    private func bank(_ rows: String...) -> String {
        "[" + rows.joined(separator: ",") + "]"
    }

    // MARK: - Parsing

    func testParsesMinimalQuestionsWithDefaults() throws {
        let questions = try QuestionFile.read(bank(jsonRow(options: defaultOptions)))
        XCTAssertEqual(questions.count, 1)
        let question = questions[0]
        XCTAssertEqual(question.type, 1)
        XCTAssertEqual(question.stem, "题干")
        XCTAssertEqual(question.options, [Option(text: "甲"), Option(text: "乙", correct: true)])
        XCTAssertEqual(question.analysis, "")
        XCTAssertEqual(question.topic, "")
    }

    func testParsesOptionalFieldsAndExplicitFalse() throws {
        let source = bank(
            jsonRow(
                stem: "\"题干\"",
                options: "[{\"text\":\"甲\",\"correct\":true},{\"text\":\"乙\",\"correct\":false}]",
                analysis: "\"解析\"",
                topic: "\"知识点\""
            ),
            jsonRow(stem: "\"第二题\"", options: "[{\"text\":\"A\"},{\"text\":\"B\",\"correct\":true}]")
        )
        let questions = try QuestionFile.read(source)
        XCTAssertEqual(questions.count, 2)
        XCTAssertEqual(questions[0].analysis, "解析")
        XCTAssertEqual(questions[0].topic, "知识点")
        XCTAssertEqual(questions[0].options, [Option(text: "甲", correct: true), Option(text: "乙", correct: false)])
        XCTAssertEqual(questions[1].analysis, "")
        XCTAssertEqual(questions[1].topic, "")
    }

    func testDecodesStringEscapesAndUnicodeSurrogates() throws {
        let source = bank(
            jsonRow(
                stem: "\"中文 \\\"引号\\\" \\\\ 斜杠 \\/ \\n \\t \\u4e2d\\u6587 \\uD83D\\uDE00\"",
                options: "[{\"text\":\"甲\\u0061\"},{\"text\":\"乙\",\"correct\":true}]"
            )
        )
        let question = try XCTUnwrap(try QuestionFile.read(source).first)
        XCTAssertEqual(question.stem, "中文 \"引号\" \\ 斜杠 / \n \t 中文 😀")
        XCTAssertEqual(question.options[0].text, "甲a")
    }

    func testRejectsMalformedJSONWithFormatMessage() {
        let format = QuestionFile.formatMessage
        for source in [
            "",
            "   ",
            "[",
            "]",
            "{}",
            "\"[]\"",
            "[1]",
            "[null]",
            "[{}]",
            bank(jsonRow(options: "[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]")) + " trailing",
            "[{\"type\":1,\"stem\":\"题干\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}],}]",
            "[{\"type\":1,\"stem\":\"题干\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]}",
            "{'type':1}",
            "\u{FEFF}" + bank(jsonRow()),
            "[{\"type\":1,\"stem\":\"题\n干\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]}]",
            "[{\"type\":1,\"stem\":\"\\x\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]}]",
            "[{\"type\":1,\"stem\":\"\\u12\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]}]",
            "[{\"type\":1,\"stem\":\"\\uD83D\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]}]",
            "[{\"type\":1,\"stem\":\"\\uDE00\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]}]",
            "[{\"type\":01,\"stem\":\"题干\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]}]",
            "[{\"type\":1,\"stem\":\"题干\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}],}]",
            "[{\"type\":1,\"stem\":\"题干\",\"options\":[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]}] // comment",
        ] {
            assertQuestionFileError(source, format)
        }
    }

    func testRejectsEmptyArray() {
        assertQuestionFileError("[]", QuestionFile.emptyMessage)
        assertQuestionFileError(" [ \n ] ", QuestionFile.emptyMessage)
    }

    func testRejectsWrongFieldTypesAndUnknownFields() {
        let format = QuestionFile.formatMessage
        let invalidRows = [
            jsonRow(type: "\"1\""),
            jsonRow(type: "\"单选题\""),
            jsonRow(type: "true"),
            jsonRow(type: "null"),
            jsonRow(type: "1.0"),
            jsonRow(type: "1e0"),
            jsonRow(type: "99999999999999999999"),
            jsonRow(type: "2147483648"),
            jsonRow(extra: "\"id\":1"),
            jsonRow(extra: "\"unknown\":\"x\""),
            jsonRow(type: nil),
            jsonRow(stem: "123"),
            jsonRow(stem: "null"),
            jsonRow(options: "null"),
            jsonRow(options: "{}"),
            jsonRow(options: "\"x\""),
            jsonRow(options: "[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true},1]"),
            jsonRow(options: "[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true},{\"text\":\"丙\",\"extra\":1}]"),
            jsonRow(options: "[{\"text\":\"甲\"},{\"correct\":true}]"),
            jsonRow(options: "[{\"text\":1},{\"text\":\"乙\",\"correct\":true}]"),
            jsonRow(options: "[{\"text\":\"甲\",\"correct\":\"true\"},{\"text\":\"乙\"}]"),
            jsonRow(options: "[{\"text\":\"甲\",\"correct\":1},{\"text\":\"乙\"}]"),
            jsonRow(options: "[{\"text\":\"甲\",\"correct\":null},{\"text\":\"乙\"}]"),
            jsonRow(analysis: "1"),
            jsonRow(analysis: "null"),
            jsonRow(topic: "[]"),
            jsonRow(topic: "null"),
        ]
        for row in invalidRows {
            assertQuestionFileError(bank(row), format)
        }
        // 缺 type / 缺 stem / 缺 options 都是结构错误。
        assertQuestionFileError("[{\"stem\":\"题干\",\"options\":\(defaultOptions)}]", format)
        assertQuestionFileError("[{\"type\":1,\"options\":\(defaultOptions)}]", format)
        assertQuestionFileError("[{\"type\":1,\"stem\":\"题干\"}]", format)
    }

    func testRejectsNonIntegerOrInvalidTypeValues() {
        assertQuestionFileError(bank(jsonRow(type: "2")), "数组第 1 项的题型不支持，目前仅支持单选题。")
        assertQuestionFileError(bank(jsonRow(type: "0")), "数组第 1 项的题型不支持，目前仅支持单选题。")
        assertQuestionFileError(bank(jsonRow(type: "-1")), "数组第 1 项的题型不支持，目前仅支持单选题。")
        assertQuestionFileError(bank(jsonRow(type: "-0")), "数组第 1 项的题型不支持，目前仅支持单选题。")
        assertQuestionFileError(bank(jsonRow(type: "2147483647")), "数组第 1 项的题型不支持，目前仅支持单选题。")
        assertQuestionFileError(bank(jsonRow(type: "-2147483648")), "数组第 1 项的题型不支持，目前仅支持单选题。")
        assertQuestionFileError(bank(jsonRow(type: "2147483648")), QuestionFile.formatMessage)
        assertQuestionFileError(bank(jsonRow(type: "1.5")), QuestionFile.formatMessage)
        assertQuestionFileError(bank(jsonRow(type: "\"1\"")), QuestionFile.formatMessage)
    }

    func testSemanticValidationMessagesAndIndices() {
        assertQuestionFileError(bank(jsonRow(type: "2")), "数组第 1 项的题型不支持，目前仅支持单选题。")
        assertQuestionFileError(
            bank(jsonRow(), jsonRow(type: "2")),
            "数组第 2 项的题型不支持，目前仅支持单选题。"
        )
        for stem in ["\"\"", "\"   \"", "\"\\t\\n\"", "\"\\u00a0\""] {
            assertQuestionFileError(bank(jsonRow(stem: stem)), "数组第 1 项缺少题干。")
        }
        assertQuestionFileError(
            bank(jsonRow(), jsonRow(stem: "\" \"")),
            "数组第 2 项缺少题干。"
        )
        let oneOption = "[{\"text\":\"甲\",\"correct\":true}]"
        assertQuestionFileError(bank(jsonRow(options: oneOption)), "数组第 1 项需要 2 至 26 个非空选项。")
        assertQuestionFileError(bank(jsonRow(options: "[]")), "数组第 1 项需要 2 至 26 个非空选项。")
        assertQuestionFileError(
            bank(jsonRow(options: "[{\"text\":\" \"},{\"text\":\"乙\",\"correct\":true}]")),
            "数组第 1 项需要 2 至 26 个非空选项。"
        )
        assertQuestionFileError(
            bank(jsonRow(options: "[{\"text\":\"甲\",\"correct\":true},{\"text\":\"\"}]")),
            "数组第 1 项需要 2 至 26 个非空选项。"
        )
        let options27 = "[" + (0..<27).map { "{\"text\":\"选项\($0)\"\($0 == 0 ? ",\"correct\":true" : "")}" }.joined(separator: ",") + "]"
        assertQuestionFileError(bank(jsonRow(options: options27)), "数组第 1 项需要 2 至 26 个非空选项。")
        assertQuestionFileError(
            bank(jsonRow(options: "[{\"text\":\"甲\"},{\"text\":\"乙\"}]")),
            "数组第 1 项必须有且只有一个正确选项。"
        )
        assertQuestionFileError(
            bank(jsonRow(options: "[{\"text\":\"甲\",\"correct\":true},{\"text\":\"乙\",\"correct\":true}]")),
            "数组第 1 项必须有且只有一个正确选项。"
        )
        assertQuestionFileError(
            bank(jsonRow(), jsonRow(options: "[{\"text\":\"甲\"},{\"text\":\"乙\"}]")),
            "数组第 2 项必须有且只有一个正确选项。"
        )
    }

    func testAcceptsOptionCountBoundaries() throws {
        let options26 = "[" + (0..<26).map { "{\"text\":\"选项\($0)\"\($0 == 25 ? ",\"correct\":true" : "")}" }.joined(separator: ",") + "]"
        let questions = try QuestionFile.read(bank(jsonRow(options: options26)))
        XCTAssertEqual(questions[0].options.count, 26)
        let questions2 = try QuestionFile.read(bank(jsonRow(options: "[{\"text\":\"甲\"},{\"text\":\"乙\",\"correct\":true}]")))
        XCTAssertEqual(questions2[0].options.count, 2)
    }

    func testValidationPrecedenceMatchesDecodeThenPerItemOrder() {
        // 结构/类型错误先于任何语义错误。
        assertQuestionFileError(
            bank(jsonRow(type: "2"), jsonRow(extra: "\"id\":1")),
            QuestionFile.formatMessage
        )
        // 第 1 项题型错误先于第 2 项题型错误；第 1 项题干错误先于第 2 项题干错误。
        assertQuestionFileError(
            bank(jsonRow(type: "2"), jsonRow(type: "3")),
            "数组第 1 项的题型不支持，目前仅支持单选题。"
        )
        assertQuestionFileError(
            bank(jsonRow(stem: "\" \""), jsonRow(stem: "\"\"")),
            "数组第 1 项缺少题干。"
        )
        // 同一项内 type → stem → options → correct。
        assertQuestionFileError(
            bank(jsonRow(type: "2", stem: "\" \"")),
            "数组第 1 项的题型不支持，目前仅支持单选题。"
        )
        assertQuestionFileError(
            bank(jsonRow(stem: "\" \"", options: "[]")),
            "数组第 1 项缺少题干。"
        )
        assertQuestionFileError(
            bank(jsonRow(options: "[{\"text\":\" \"},{\"text\":\"乙\"}]")),
            "数组第 1 项需要 2 至 26 个非空选项。"
        )
    }

    // MARK: - Export

    func testExportOmitsDefaultsAndInternalIDsAndRoundTrips() throws {
        let first = Question(
            stem: "题干 1",
            options: [Option(text: "甲"), Option(text: "乙", correct: true)],
            analysis: "**解析**",
            topic: "知识点"
        )
        let second = Question(
            stem: "题干 2",
            options: [Option(text: "A", correct: true), Option(text: "B")]
        )
        let json = QuestionFile.write([first, second])
        let expected = """
        [
            {
                "type": 1,
                "stem": "题干 1",
                "options": [
                    {
                        "text": "甲"
                    },
                    {
                        "text": "乙",
                        "correct": true
                    }
                ],
                "analysis": "**解析**",
                "topic": "知识点"
            },
            {
                "type": 1,
                "stem": "题干 2",
                "options": [
                    {
                        "text": "A",
                        "correct": true
                    },
                    {
                        "text": "B"
                    }
                ]
            }
        ]
        """
        XCTAssertEqual(json, expected)
        XCTAssertFalse(json.contains("\"id\""))
        XCTAssertTrue(json.contains("\"type\": 1"))
        XCTAssertFalse(json.contains("\"correct\": false"))
        XCTAssertEqual(try QuestionFile.read(json), [first, second])
    }

    func testExportEmptyList() throws {
        XCTAssertEqual(QuestionFile.write([]), "[]")
        XCTAssertThrowsError(try QuestionFile.read(QuestionFile.write([]))) { error in
            XCTAssertEqual((error as? QuestionFileError)?.message, QuestionFile.emptyMessage)
        }
    }

    func testExportEscapesSpecialCharactersAndRoundTrips() throws {
        let tricky = "引号\" 反斜杠\\ 换行\n 回车\r 制表\t 退格\u{08} 换页\u{0C} 控制\u{01} $x^2$ 😀 </script>"
        let question = Question(
            stem: tricky,
            options: [Option(text: tricky + "甲"), Option(text: "乙", correct: true)],
            analysis: tricky,
            topic: tricky
        )
        let json = QuestionFile.write([question, question])
        XCTAssertTrue(json.contains("引号\\\""))
        XCTAssertTrue(json.contains("\\n"))
        XCTAssertTrue(json.contains("\\u0001"))
        XCTAssertTrue(json.contains("😀"))
        XCTAssertEqual(try QuestionFile.read(json), [question, question])
    }

    // MARK: - Matching

    func testHeadingAndMatchingSemantics() {
        let blank = makeQuestion("IPv4 地址有 32 位吗？", options: [Option(text: "甲", correct: true), Option(text: "乙")], topic: "  ")
        XCTAssertEqual(blank.heading, "单选题")

        let question = Question(
            type: singleChoice,
            stem: "IPv4 地址有 32 位吗？",
            options: [Option(text: "甲", correct: true), Option(text: "乙"), Option(text: "Cache_Line")],
            analysis: String(repeating: "分析。", count: 20) + "CPU 时钟",
            topic: "知识点 IP 地址"
        )
        XCTAssertEqual(question.heading, "知识点 IP 地址")
        XCTAssertTrue(question.matches("32"))
        XCTAssertTrue(question.matches("ip 地址"))
        XCTAssertTrue(question.matches("知识"))
        XCTAssertTrue(question.matches("题干") == false)
        XCTAssertTrue(question.matches("乙"))
        XCTAssertTrue(question.matches("cpu"))
        XCTAssertTrue(question.matches("单选题"))
        XCTAssertTrue(question.matches("单选"))
        XCTAssertFalse(question.matches("1"))
        XCTAssertFalse(question.matches(QID.v7().description))
        XCTAssertTrue(question.matches(""))

        XCTAssertEqual(question.matchDetail("cpu"), "解析 · " + question.analysis.excerpt("cpu"))
        XCTAssertTrue(question.matchDetail("乙").hasPrefix("选项 · 乙"))
        XCTAssertEqual(question.matchDetail("题干"), "")
        XCTAssertEqual(question.matchDetail("知识"), "")
        XCTAssertEqual(question.matchDetail("ip 地址"), "")
        XCTAssertEqual(question.matchDetail("单选"), "单选题")
        XCTAssertEqual(question.matchDetail(""), "")

        // topic 为空白时 heading 是“单选题”，题型匹配的 detail 为空。
        XCTAssertEqual(blank.matchDetail("单选"), "")
        XCTAssertEqual(blank.matchDetail("单"), "")
        XCTAssertEqual(blank.matchDetail("32"), "")
        let blankTopicAnalysis = makeQuestion("无主题", analysis: "解析里有公式 $x$")
        XCTAssertEqual(blankTopicAnalysis.matchDetail("公式"), "解析 · 解析里有公式 $x$")
        XCTAssertEqual(blankTopicAnalysis.heading, "单选题")
    }

    func testExcerptWindowEllipsisAndNewlines() {
        let prefix = String(repeating: "前", count: 100)
        let suffix = String(repeating: "后", count: 100)
        let text = prefix + "TARGET" + suffix
        let excerpt = text.excerpt("target")
        XCTAssertTrue(excerpt.hasPrefix("…"))
        XCTAssertTrue(excerpt.hasSuffix("…"))
        XCTAssertEqual(excerpt.dropFirst().dropLast().count, 64)
        XCTAssertTrue(excerpt.contains("TARGET"))

        XCTAssertEqual("abc".excerpt("abc"), "abc")
        XCTAssertEqual("abc".excerpt("zzz"), "abc")
        XCTAssertEqual(String(repeating: "a", count: 100).excerpt("zzz"), String(repeating: "a", count: 64) + "…")
        XCTAssertEqual(("a\nb\nc").excerpt("b"), "a\nb\nc".replacingOccurrences(of: "\n", with: " "))
        XCTAssertEqual(String(repeating: "x", count: 80).excerpt(""), String(repeating: "x", count: 64) + "…")

        let atEnd = String(repeating: "a", count: 90) + "END"
        let endExcerpt = atEnd.excerpt("end")
        XCTAssertEqual(endExcerpt, "…" + String(repeating: "a", count: 12) + "END")
        XCTAssertFalse(endExcerpt.hasSuffix("…"))

        let atStart = "START" + String(repeating: "b", count: 100)
        let startExcerpt = atStart.excerpt("start")
        XCTAssertFalse(startExcerpt.hasPrefix("…"))
        XCTAssertEqual(startExcerpt, "START" + String(repeating: "b", count: 59) + "…")
        XCTAssertEqual(startExcerpt.count, 65)

        let multiline = "第一行\n第二行\n关键\n第三行" + String(repeating: "长", count: 100)
        let lineExcerpt = multiline.excerpt("关键")
        XCTAssertFalse(lineExcerpt.contains("\n"))
        XCTAssertTrue(lineExcerpt.contains("关键"))
    }

    // MARK: - Reference sample

    func testReferenceSampleParsesWhenAvailable() throws {
        let swiftRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let sampleURL = swiftRoot
            .appendingPathComponent("../Kotlin/content/计算机组成原理.json")
            .standardizedFileURL
        guard FileManager.default.fileExists(atPath: sampleURL.path),
              let source = try? String(contentsOf: sampleURL, encoding: .utf8) else {
            throw XCTSkip("参考样例不可用：\(sampleURL.path)")
        }
        let questions = try QuestionFile.read(source)
        XCTAssertEqual(questions.count, 173)
        XCTAssertTrue(questions.allSatisfy { $0.type == singleChoice && $0.options.count == 4 && !$0.analysis.isEmpty })
        XCTAssertTrue(questions.allSatisfy { !$0.topic.isEmpty && $0.heading == $0.topic })
        let exported = QuestionFile.write(questions)
        XCTAssertFalse(exported.contains("\"id\""))
        XCTAssertEqual(try QuestionFile.read(exported), questions)
    }
}
