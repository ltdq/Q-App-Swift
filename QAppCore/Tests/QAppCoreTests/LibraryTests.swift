import XCTest
import QAppCore

final class LibraryTests: XCTestCase {
    func testNewLibraryStaysEmptyAcrossReopens() throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        for _ in 0..<2 {
            let library = try Library(path: url.path)
            defer { library.close() }
            XCTAssertNil(try library.initialize())
            XCTAssertTrue(try library.banks().isEmpty)
        }
        try assertRowCounts(url.path, banks: 0, questions: 0, options: 0, links: 0)
    }

    func testImportAutoNamingSelectAndPersistenceAcrossReopen() throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let questions = makeQuestions(4)
        let firstSource = QuestionFile.write(Array(questions[0..<2]))
        let secondSource = QuestionFile.write([questions[1], questions[2], questions[3]])
        var expectedProgress: Study!
        var expectedCatalogue: [Bank] = []

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            XCTAssertNil(try library.initialize())

            let first = try library.importBank(source: firstSource)
            XCTAssertEqual(first.bank.name, "未命名题库")
            XCTAssertEqual(first.items.map(\.question), Array(questions[0..<2]))
            let second = try library.importBank(source: secondSource)
            XCTAssertEqual(second.bank.name, "未命名题库 2")
            let third = try library.importBank(source: secondSource)
            XCTAssertEqual(third.bank.name, "未命名题库 3")
            XCTAssertEqual(third.banks.map(\.name), ["未命名题库", "未命名题库 2", "未命名题库 3"])
            XCTAssertEqual(third.banks.map(\.size), [2, 3, 3])

            try library.rename(id: second.bank.id, name: "Q&A · 复习")
            var progress = try library.select(id: first.bank.id)
            progress = progress.focus(1)
            progress.answer = 0
            try library.saveProgress(progress)
            expectedProgress = try XCTUnwrap(try library.load())
            expectedCatalogue = try library.banks()
            XCTAssertEqual(expectedProgress.bank, progress.bank)
            XCTAssertEqual(expectedProgress.bank, first.bank)
            XCTAssertEqual(expectedProgress.answer, 0)
            XCTAssertEqual(expectedProgress.position, 1)
            XCTAssertEqual(expectedCatalogue.map(\.name), ["未命名题库", "Q&A · 复习", "未命名题库 3"])
            XCTAssertEqual(
                try QuestionFile.read(try library.exportBank(id: second.bank.id)),
                [questions[1], questions[2], questions[3]]
            )

            let allIDs = third.banks.map(\.id)
                + first.items.map(\.id)
                + second.items.map(\.id)
                + third.items.map(\.id)
            XCTAssertEqual(Set(allIDs).count, 11)
            XCTAssertTrue(allIDs.allSatisfy { $0.bytes[6] >> 4 == 7 })
        }

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            let restored = try XCTUnwrap(try library.initialize())
            XCTAssertEqual(restored, expectedProgress)
            XCTAssertEqual(restored.banks, expectedCatalogue)
            XCTAssertEqual(restored.bank.name, "未命名题库")
            XCTAssertEqual(restored.items.map(\.question), Array(questions[0..<2]))
            XCTAssertEqual(restored.position, 1)
            XCTAssertEqual(restored.answer, 0)

            let renamed = try library.select(id: expectedCatalogue[1].id)
            XCTAssertEqual(renamed.bank.name, "Q&A · 复习")
            XCTAssertEqual(renamed.items.map(\.question), [questions[1], questions[2], questions[3]])
            XCTAssertEqual(try QuestionFile.read(try library.exportBank(id: renamed.bank.id)), [questions[1], questions[2], questions[3]])
        }
    }

    func testDuplicateQuestionsAndBanksHaveIndependentV7IDsExcludedFromJSON() throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let question = makeQuestion(
            "重复题干",
            options: [Option(text: "甲", correct: true), Option(text: "乙")],
            analysis: "解析",
            topic: "主题"
        )
        let source = QuestionFile.write([question, question])
        var original: Study!
        var created: Study!

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            _ = try library.initialize()

            let firstStudy = try library.importBank(source: source)
            var second = firstStudy.focus(1)
            second.answer = 1
            try library.saveProgress(second)

            let list = try library.createList(name: "重复", ids: [second.current.id])
            let updated = try XCTUnwrap(try library.load())
            XCTAssertEqual(updated.bank, second.bank)
            XCTAssertEqual(updated.current.id, second.current.id)
            XCTAssertEqual(updated.current.listIds, [list.id])

            let createdStudy = try library.importBank(source: source, name: "重复题")
            let ids = (second.items + createdStudy.items).map(\.id) + createdStudy.banks.map(\.id)
            XCTAssertEqual(Set(ids).count, 7)
            XCTAssertTrue(ids.allSatisfy { $0.bytes[6] >> 4 == 7 })

            let exported = try library.exportBank(id: second.bank.id)
            XCTAssertFalse(exported.contains("\"id\""))
            XCTAssertEqual(exported, source)

            var copy = updated
            copy.banks = createdStudy.banks
            original = copy
            created = createdStudy
            try assertRowCounts(url.path, banks: 3, questions: 4, options: 8, links: 5)
        }

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            let active = try library.initialize()
            XCTAssertEqual(active, created)
            let restored = try library.select(id: original.bank.id)
            XCTAssertEqual(restored, original)
            XCTAssertEqual(restored.items.map(\.saved), [false, true])
            let exported = try library.exportBank(id: original.bank.id)
            XCTAssertFalse(exported.contains("\"id\""))
            XCTAssertEqual(exported, source)
        }
    }

    func testListSharesQuestionIDsButKeepsIndependentProgress() throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let questions = makeQuestions(3)
        let source = QuestionFile.write(questions)
        let expected = [questions[0], questions[2]]
        var original: Study?
        var created: Study?

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            _ = try library.initialize()

            let initial = try library.importBank(source: source, name: "原题库")
            var savedProgress = initial
            savedProgress.position = 2
            savedProgress.answer = 1
            try library.saveProgress(savedProgress)

            let bank = try library.createList(
                name: "重点回顾",
                ids: [initial.items[2].id, initial.current.id]
            )
            let saved = try XCTUnwrap(try library.load())
            XCTAssertEqual(saved.bank, initial.bank)
            XCTAssertFalse(saved.bank.isList)
            XCTAssertEqual(saved.answer, 1)
            XCTAssertEqual(saved.position, 2)

            let list = try library.select(id: bank.id)
            XCTAssertEqual(list.bank.name, "重点回顾")
            XCTAssertTrue(list.bank.isList)
            XCTAssertEqual(list.bank.size, 2)
            XCTAssertEqual(saved.items.filter(\.saved), list.items)
            XCTAssertEqual(list.position, 0)
            XCTAssertNil(list.answer)

            var reading = list
            reading.position = 1
            reading.answer = 2
            try library.saveProgress(reading)
            XCTAssertEqual(try QuestionFile.read(try library.exportBank(id: saved.bank.id)), questions)
            XCTAssertEqual(list.items.map(\.question), [questions[0], questions[2]])
            XCTAssertEqual(try QuestionFile.read(try library.exportBank(id: bank.id)), expected)

            original = saved
            created = reading
        }
        try assertRowCounts(url.path, banks: 2, questions: 3, options: 6, links: 5)

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            let active = try XCTUnwrap(try library.initialize())
            let expectedCreated = try XCTUnwrap(created)
            XCTAssertEqual(active, expectedCreated)
            let originalBankID = try XCTUnwrap(original).bank.id

            let selected = try library.select(id: originalBankID)
            XCTAssertEqual(selected, original)

            let retained = try XCTUnwrap(try library.remove(id: originalBankID))
            var expectedRetained = expectedCreated
            expectedRetained.banks = [expectedCreated.bank]
            XCTAssertEqual(retained, expectedRetained)
            XCTAssertEqual(try QuestionFile.read(try library.exportBank(id: expectedCreated.bank.id)), expected)
        }
        try assertRowCounts(url.path, banks: 1, questions: 2, options: 4, links: 2)

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            _ = try library.initialize()
            let createdBankID = try XCTUnwrap(created).bank.id
            XCTAssertNil(try library.remove(id: createdBankID))
            XCTAssertTrue(try library.banks().isEmpty)
        }
        try assertRowCounts(url.path, banks: 0, questions: 0, options: 0, links: 0)
    }

    func testIdenticalQuestionsInSeparateImportsCanBelongToOneMixedList() throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let first = makeQuestions(2)
        let second = Array(first.reversed())
        var createdList: Bank!
        var bankA: Study!
        var bankB: Study!

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            _ = try library.initialize()
            let a = try library.importBank(source: QuestionFile.write(first), name: "原题库")
            let b = try library.importBank(source: QuestionFile.write(Array(second)))
            let ids = [a.items[1].id, b.items[0].id, b.items[1].id]
            createdList = try library.createList(name: "混合题单", ids: ids)
            bankA = a
            bankB = b
        }

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            let active = try XCTUnwrap(try library.initialize())
            XCTAssertTrue(active.items.allSatisfy { $0.listIds.contains(createdList.id) })
            XCTAssertEqual(active.bank.id, bankB.bank.id)

            let exported = try library.exportBank(id: createdList.id)
            let copy = [first[1], second[0], second[1]]
            XCTAssertEqual(try QuestionFile.read(exported), copy)
            let imported = try library.importBank(source: exported)
            XCTAssertEqual(imported.items.map(\.question), copy)
            XCTAssertTrue(imported.items.allSatisfy { !$0.saved })
            XCTAssertEqual(try QuestionFile.read(try library.exportBank(id: active.bank.id)), Array(second))

            _ = try library.remove(id: active.bank.id)
            XCTAssertEqual(try QuestionFile.read(try library.exportBank(id: createdList.id)), copy)
            _ = try library.remove(id: createdList.id)
            let remaining = try library.select(id: bankA.bank.id)
            XCTAssertTrue(remaining.items.allSatisfy { !$0.saved })
        }
    }

    func testRemovingCurrentQuestionAdvancesOrFallsBackAndEmptyListCanBeReused() throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let questions = makeQuestions(3)
        let source = QuestionFile.write(questions)
        var emptySummary: Bank!

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            _ = try library.initialize()

            let study = try library.importBank(source: source)
            let list = try library.createList(name: "易错", ids: study.items.map(\.id))
            var middle = try library.select(id: list.id)
            middle.position = 1
            middle.answer = 1
            try library.saveProgress(middle)

            let last = try XCTUnwrap(try library.toggleList(id: list.id, item: middle.current))
            XCTAssertEqual(last.current.id, study.items[2].id)
            XCTAssertNil(last.answer)

            let first = try XCTUnwrap(try library.toggleList(id: list.id, item: last.current))
            XCTAssertEqual(first.current.id, study.items[0].id)
            XCTAssertNil(first.answer)

            let back = try XCTUnwrap(try library.toggleList(id: list.id, item: first.current))
            XCTAssertEqual(back.bank, study.bank)
            XCTAssertEqual(back.items, study.items)
            XCTAssertNil(try library.remove(id: study.bank.id))
            var summary = list
            summary.size = 0
            emptySummary = summary
        }
        try assertRowCounts(url.path, banks: 1, questions: 0, options: 0, links: 0)

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            XCTAssertNil(try library.initialize())
            XCTAssertEqual(try library.banks(), [emptySummary])

            let imported = try library.importBank(source: source)
            let renewed = try XCTUnwrap(try library.toggleList(id: emptySummary.id, item: imported.current))
            let selected = try library.select(id: emptySummary.id)
            XCTAssertEqual(renewed.current, selected.current)
            XCTAssertEqual(selected.bank.size, 1)
            XCTAssertEqual(selected.current.listIds, [emptySummary.id])

            let alone = try XCTUnwrap(try library.remove(id: imported.bank.id))
            XCTAssertEqual(alone.bank.id, emptySummary.id)
            XCTAssertNil(try library.toggleList(id: emptySummary.id, item: alone.current))
            XCTAssertTrue(try library.search(query: "单选").isEmpty)
            XCTAssertEqual(try library.banks(), [emptySummary])
        }
        try assertRowCounts(url.path, banks: 1, questions: 0, options: 0, links: 0)
    }

    func testSelectingEmptyOrMissingBankIsRejectedWithoutChangingActive() throws {
        let library = try Library(path: ":memory:")
        defer { library.close() }
        _ = try library.initialize()
        _ = try library.importBank(source: QuestionFile.write(makeQuestions(2)))
        let empty = try library.createList(name: "空题单", ids: [])
        let expected = try XCTUnwrap(try library.load())

        XCTAssertThrowsError(try library.select(id: empty.id)) { error in
            XCTAssertEqual((error as? LibraryError)?.message, "无法打开这个题库。")
        }
        XCTAssertEqual(try library.load(), expected)
        XCTAssertThrowsError(try library.select(id: QID.v7()))
        XCTAssertEqual(try library.load(), expected)
        XCTAssertEqual(try library.banks().map(\.name), ["未命名题库", "空题单"])
    }

    func testEditingOtherListRetainsItsCurrentQuestionAndAnswer() throws {
        let library = try Library(path: ":memory:")
        defer { library.close() }
        _ = try library.initialize()

        let study = try library.importBank(source: QuestionFile.write(makeQuestions(3)))
        let list = try library.createList(name: "复习", ids: study.items.dropFirst().map(\.id))
        var answered = try library.select(id: list.id)
        answered.answer = 1
        try library.saveProgress(answered)
        let answeredQuestion = answered.current

        let original = try library.select(id: study.bank.id)
        _ = try library.toggleList(id: list.id, item: original.current)
        let inserted = try library.select(id: list.id)
        XCTAssertEqual(inserted.position, 1)
        XCTAssertEqual(inserted.answer, 1)
        XCTAssertEqual(inserted.current, answeredQuestion)

        let originalAgain = try library.select(id: study.bank.id)
        _ = try library.toggleList(id: list.id, item: originalAgain.current)
        XCTAssertEqual(try library.select(id: list.id), answered)
    }

    func testRemovingBanksCascadesAndKeepsAnEmptyLibraryUntilImport() throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let questions = makeQuestions(3)
        let source = QuestionFile.write(questions)
        var original: Study!

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            _ = try library.initialize()

            original = try library.importBank(source: source)
            let inactive = try library.importBank(source: QuestionFile.write([questions[0]]))
            let active = try library.importBank(source: QuestionFile.write(Array(questions.suffix(2))))
            XCTAssertEqual(active.banks.map(\.name), ["未命名题库", "未命名题库 2", "未命名题库 3"])

            let retained = try XCTUnwrap(try library.remove(id: inactive.bank.id))
            XCTAssertEqual(retained.banks, [original.bank, active.bank])
            XCTAssertEqual(retained.bank, active.bank)
            XCTAssertEqual(retained.items, active.items)
            try assertRowCounts(url.path, banks: 2, questions: 5, options: 10, links: 5)

            XCTAssertEqual(try library.remove(id: active.bank.id), original)
            XCTAssertNil(try library.remove(id: original.bank.id))
        }
        try assertRowCounts(url.path, banks: 0, questions: 0, options: 0, links: 0)

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            XCTAssertNil(try library.initialize())
            let imported = try library.importBank(source: source)
            XCTAssertEqual(imported.bank, imported.banks.single)
            XCTAssertEqual(imported.bank.name, "未命名题库")
            XCTAssertEqual(imported.items.map(\.question), questions)
            XCTAssertEqual(try library.exportBank(id: imported.bank.id), source)
        }
    }

    func testReferenceSampleSurvivesSQLiteRoundTripWhenAvailable() throws {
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
        let library = try Library(path: ":memory:")
        defer { library.close() }
        _ = try library.initialize()
        let study = try library.importBank(source: source)
        XCTAssertEqual(study.bank.name, "未命名题库")
        XCTAssertEqual(study.bank.size, 173)
        XCTAssertEqual(study.items.map(\.question), questions)
        XCTAssertEqual(try QuestionFile.read(try library.exportBank(id: study.bank.id)), questions)

        var page = try library.search(query: "单选")
        var total = page.count
        XCTAssertEqual(page.count, 64)
        while let last = page.last {
            page = try library.search(query: "单选", after: last.cursor)
            total += page.count
            if page.isEmpty { break }
        }
        XCTAssertEqual(total, 173)
    }

    func testInvalidImportKeepsExistingDataAndSelection() throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let questions = makeQuestions(2)
        let source = QuestionFile.write(questions)
        let unknownType = QuestionFile.write([makeQuestion("错误题型", type: 99)])
        var original: Study!

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            _ = try library.initialize()
            original = try library.importBank(source: source, name: "保留")
            let cases: [(String, String)] = [
                ("[", QuestionFile.formatMessage),
                ("[]", QuestionFile.emptyMessage),
                (unknownType, "数组第 1 项的题型不支持，目前仅支持单选题。"),
            ]
            for (bad, message) in cases {
                XCTAssertThrowsError(try library.importBank(source: bad)) { error in
                    XCTAssertEqual((error as? QuestionFileError)?.message, message)
                }
            }
            XCTAssertEqual(try library.load(), original)
            XCTAssertEqual(try library.banks().map(\.name), ["保留"])
        }

        do {
            let library = try Library(path: url.path)
            defer { library.close() }
            let restored = try XCTUnwrap(try library.initialize())
            XCTAssertEqual(restored, original)
            XCTAssertEqual(restored.items.map(\.question), questions)
            XCTAssertEqual(try QuestionFile.read(try library.exportBank(id: restored.bank.id)), questions)
        }
    }
}

private extension Array {
    var single: Element? { count == 1 ? first : nil }
}
