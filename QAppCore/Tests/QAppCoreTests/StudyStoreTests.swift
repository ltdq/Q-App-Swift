import XCTest
import QAppCore

@MainActor
final class StudyStoreTests: XCTestCase {
    private func waitUntil(timeout: TimeInterval = 3, _ condition: @MainActor () -> Bool) async -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 5_000_000)
        }
        return condition()
    }

    func testLoadEmptyLibraryAndAutoLoadOnCreation() async {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }

        let store = StudyStore(path: url.path, autoLoad: false)
        XCTAssertFalse(store.isLoaded)
        XCTAssertNil(store.loadError)
        let ok = await store.load()
        XCTAssertTrue(ok)
        XCTAssertTrue(store.isLoaded)
        XCTAssertNil(store.study)
        XCTAssertTrue(store.banks.isEmpty)
        XCTAssertNil(store.loadError)

        let auto = StudyStore(path: url.path)
        let loaded = await waitUntil { auto.isLoaded }
        XCTAssertTrue(loaded)
        XCTAssertNil(auto.study)
        XCTAssertNil(auto.loadError)
    }

    func testLoadFailurePublishesErrorAndCanBeRetried() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let missingDirectory = url.deletingLastPathComponent().appendingPathComponent("nested")
        let path = missingDirectory.appendingPathComponent("library.db").path

        let store = StudyStore(path: path, autoLoad: false)
        let failed = await store.load()
        XCTAssertFalse(failed)
        XCTAssertFalse(store.isLoaded)
        XCTAssertEqual(store.loadError, "无法打开题库，请检查设备存储空间。")
        XCTAssertNil(store.study)

        try FileManager.default.createDirectory(at: missingDirectory, withIntermediateDirectories: true)
        let retried = await store.load()
        XCTAssertTrue(retried)
        XCTAssertTrue(store.isLoaded)
        XCTAssertNil(store.loadError)
    }

    func testImportNamesTrimsToastQueueAndDoesNotChangeStateOnFailure() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)
        let source = QuestionFile.write(makeQuestions(2))

        let first = await store.importBank(source: source, name: "   ")
        XCTAssertTrue(first)
        XCTAssertEqual(store.study?.bank.name, "未命名题库")
        XCTAssertEqual(store.study?.bank.size, 2)
        XCTAssertEqual(store.study?.bank.isList, false)
        XCTAssertEqual(store.study?.position, 0)
        XCTAssertNil(store.study?.answer)
        XCTAssertEqual(store.banks.map(\.name), ["未命名题库"])
        XCTAssertEqual(store.toast?.text, "已将 2 道题导入「未命名题库」")

        let nilName = await store.importBank(source: source, name: nil)
        XCTAssertTrue(nilName)
        let second = await store.importBank(source: source, name: " 我的题库 ")
        XCTAssertTrue(second)
        XCTAssertEqual(store.study?.bank.name, "我的题库")
        XCTAssertEqual(store.banks.map(\.name), ["未命名题库", "未命名题库 2", "我的题库"])
        // 未 dismiss 前当前提示保持不变，dismiss 后补上下一条。
        XCTAssertEqual(store.toast?.text, "已将 2 道题导入「未命名题库」")
        store.dismissToast()
        XCTAssertEqual(store.toast?.text, "已将 2 道题导入「未命名题库 2」")
        store.dismissToast()
        XCTAssertEqual(store.toast?.text, "已将 2 道题导入「我的题库」")
        store.dismissToast()
        XCTAssertNil(store.toast)

        let explicitDuplicate = await store.importBank(source: source, name: "未命名题库")
        XCTAssertTrue(explicitDuplicate)
        XCTAssertEqual(store.study?.bank.name, "未命名题库")
        XCTAssertEqual(store.banks.count, 4)
        store.dismissToast()

        let autoAgain = await store.importBank(source: source)
        XCTAssertTrue(autoAgain)
        XCTAssertEqual(store.study?.bank.name, "未命名题库 3")
        XCTAssertEqual(store.banks.count, 5)
        XCTAssertFalse(store.banks.contains { $0.isList })
        store.dismissToast()

        let before = store.study
        let beforeBanks = store.banks
        let empty = await store.importBank(source: "[]")
        XCTAssertFalse(empty)
        XCTAssertEqual(store.toast?.text, QuestionFile.emptyMessage)
        XCTAssertEqual(store.study, before)
        XCTAssertEqual(store.banks, beforeBanks)
        store.dismissToast()

        let malformed = await store.importBank(source: "[")
        XCTAssertFalse(malformed)
        XCTAssertEqual(store.toast?.text, QuestionFile.formatMessage)
        XCTAssertEqual(store.study, before)
        XCTAssertEqual(store.banks, beforeBanks)
        store.dismissToast()
    }

    func testImportFromFileAndSuggestedName() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let directory = url.deletingLastPathComponent()
        let file = directory.appendingPathComponent("我的题库.JSON")
        try QuestionFile.write([makeQuestion("文件题")]).write(to: file, atomically: true, encoding: .utf8)

        XCTAssertEqual(StudyStore.suggestedImportName(for: file), "我的题库")
        XCTAssertEqual(StudyStore.suggestedImportName(for: directory.appendingPathComponent("notes.txt")), "notes.txt")
        XCTAssertEqual(StudyStore.suggestedImportName(for: directory.appendingPathComponent("archive.json.json")), "archive.json")
        XCTAssertEqual(StudyStore.suggestedImportName(for: directory.appendingPathComponent(".json")), "")

        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)

        let suggested = StudyStore.suggestedImportName(for: file)
        let imported = await store.importBank(fileURL: file, name: suggested)
        XCTAssertTrue(imported)
        XCTAssertEqual(store.study?.bank.name, "我的题库")
        XCTAssertEqual(store.study?.items.map(\.question), [makeQuestion("文件题")])
        XCTAssertEqual(store.toast?.text, "已将 1 道题导入「我的题库」")
        store.dismissToast()

        let missing = await store.importBank(fileURL: directory.appendingPathComponent("missing.json"), name: "x")
        XCTAssertFalse(missing)
        XCTAssertEqual(store.toast?.text, "导入失败，请检查文件是否可读。")
        XCTAssertEqual(store.study?.bank.name, "我的题库")
        store.dismissToast()

        let blankName = await store.importBank(fileURL: file, name: "   ")
        XCTAssertTrue(blankName)
        XCTAssertEqual(store.study?.bank.name, "未命名题库")
        XCTAssertEqual(store.banks.count, 2)
    }

    func testRespondFocusAndRevealPersistAcrossReopen() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let questions = makeQuestions(3)
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)
        let imported = await store.importBank(source: QuestionFile.write(questions), name: "学习")
        XCTAssertTrue(imported)
        store.dismissToast()

        let answered = await store.respond(1)
        XCTAssertTrue(answered)
        XCTAssertEqual(store.study?.answer, 1)
        let focused = await store.focus(1)
        XCTAssertTrue(focused)
        XCTAssertEqual(store.study?.position, 1)
        XCTAssertNil(store.study?.answer)
        let revealed = await store.respond(-1)
        XCTAssertTrue(revealed)
        XCTAssertEqual(store.study?.answer, -1)

        let firstReopen = StudyStore(path: url.path, autoLoad: false)
        let firstLoaded = await firstReopen.load()
        XCTAssertTrue(firstLoaded)
        XCTAssertEqual(firstReopen.study?.bank.name, "学习")
        XCTAssertEqual(firstReopen.study?.position, 1)
        XCTAssertEqual(firstReopen.study?.answer, -1)
        XCTAssertEqual(firstReopen.study?.current.question, questions[1])

        // 收起讲解：focus 当前位置清空 answer。
        let collapsed = await store.focus(1)
        XCTAssertTrue(collapsed)
        XCTAssertEqual(store.study?.position, 1)
        XCTAssertNil(store.study?.answer)
        let chosen = await store.respond(0)
        XCTAssertTrue(chosen)
        let next = await store.focus(2)
        XCTAssertTrue(next)
        let lastAnswered = await store.respond(1)
        XCTAssertTrue(lastAnswered)
        let wrapped = await store.focus(0)
        XCTAssertTrue(wrapped)
        XCTAssertEqual(store.study?.position, 0)
        XCTAssertNil(store.study?.answer)
        let answeredAgain = await store.respond(2)
        XCTAssertTrue(answeredAgain)
        let backToLast = await store.focus(2)
        XCTAssertTrue(backToLast)
        let persisted = await store.respond(0)
        XCTAssertTrue(persisted)

        let secondReopen = StudyStore(path: url.path, autoLoad: false)
        let secondLoaded = await secondReopen.load()
        XCTAssertTrue(secondLoaded)
        XCTAssertEqual(secondReopen.study?.position, 2)
        XCTAssertEqual(secondReopen.study?.answer, 0)
        XCTAssertEqual(secondReopen.study?.items.map(\.question), questions)
        XCTAssertNil(store.toast)
    }

    func testCreateListTrimsNameAndDoesNotSwitchActive() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)
        let imported = await store.importBank(source: QuestionFile.write(makeQuestions(3)), name: "原题库")
        XCTAssertTrue(imported)
        store.dismissToast()

        let ids = try XCTUnwrap(store.study?.items.map(\.id))
        let answered = await store.respond(2)
        XCTAssertTrue(answered)
        let created = await store.createList(name: " 重点 ", ids: [ids[1]])
        XCTAssertTrue(created)
        XCTAssertEqual(store.study?.bank.name, "原题库")
        XCTAssertEqual(store.study?.position, 0)
        XCTAssertEqual(store.study?.answer, 2)
        XCTAssertEqual(store.study?.current.id, ids[0])
        XCTAssertEqual(store.banks.map(\.name), ["原题库", "重点"])
        let listBank = try XCTUnwrap(store.banks.last)
        XCTAssertTrue(listBank.isList)
        XCTAssertEqual(listBank.size, 1)
        XCTAssertEqual(store.study?.items[1].listIds, Set([listBank.id]))
        XCTAssertEqual(store.study?.items[1].saved, true)
        XCTAssertEqual(store.study?.items[0].saved, false)

        let emptyCreated = await store.createList(name: " 空题单 ", ids: [])
        XCTAssertTrue(emptyCreated)
        XCTAssertEqual(store.banks.map(\.name), ["原题库", "重点", "空题单"])
        XCTAssertEqual(store.banks.last?.size, 0)
        XCTAssertEqual(store.banks.last?.isList, true)
        XCTAssertEqual(store.study?.bank.name, "原题库")
        XCTAssertEqual(store.study?.bank.isList, false)
        XCTAssertEqual(store.study?.current.saved, false)
        XCTAssertNil(store.toast)
    }

    func testCreateListWorksWhenNoActiveBank() async {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)

        let created = await store.createList(name: " 空题单 ", ids: [])
        XCTAssertTrue(created)
        XCTAssertNil(store.study)
        XCTAssertEqual(store.banks.map(\.name), ["空题单"])
        XCTAssertEqual(store.banks.first?.size, 0)
        XCTAssertEqual(store.banks.first?.isList, true)
        XCTAssertNil(store.toast)

        let imported = await store.importBank(source: QuestionFile.write([makeQuestion("题")]))
        XCTAssertTrue(imported)
        XCTAssertEqual(store.study?.bank.name, "未命名题库")
        XCTAssertEqual(store.banks.map(\.name), ["空题单", "未命名题库"])
        store.dismissToast()
    }

    func testEmptyListSelectIsRejectedAndOutOfRangeFocusKeepsState() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)
        let imported = await store.importBank(source: QuestionFile.write(makeQuestions(2)), name: "题库")
        XCTAssertTrue(imported)
        store.dismissToast()
        let created = await store.createList(name: "空题单", ids: [])
        XCTAssertTrue(created)
        let emptyBank = try XCTUnwrap(store.banks.first { $0.isList })
        let activeBefore = try XCTUnwrap(store.study)

        let rejected = await store.select(emptyBank.id)
        XCTAssertFalse(rejected)
        XCTAssertEqual(store.toast?.text, "无法打开这个题库。")
        XCTAssertEqual(store.study, activeBefore)
        store.dismissToast()

        let outOfRange = await store.focus(5)
        XCTAssertFalse(outOfRange)
        XCTAssertEqual(store.toast?.text, "未能保存学习进度。")
        XCTAssertEqual(store.study, activeBefore)
        store.dismissToast()

        let negative = await store.focus(-1)
        XCTAssertFalse(negative)
        XCTAssertEqual(store.toast?.text, "未能保存学习进度。")
        XCTAssertEqual(store.study, activeBefore)
        store.dismissToast()
    }

    func testToggleListMembershipFallbackAndReopen() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)
        let imported = await store.importBank(source: QuestionFile.write(makeQuestions(3)), name: "原题库")
        XCTAssertTrue(imported)
        store.dismissToast()

        let ids = try XCTUnwrap(store.study?.items.map(\.id))
        let originalBank = try XCTUnwrap(store.study?.bank)
        let madeFocus = await store.createList(name: "重点", ids: [ids[1]])
        XCTAssertTrue(madeFocus)
        let madeEmpty = await store.createList(name: "空题单", ids: [])
        XCTAssertTrue(madeEmpty)
        let focusBank = try XCTUnwrap(store.banks.first { $0.name == "重点" })
        let emptyBank = try XCTUnwrap(store.banks.first { $0.name == "空题单" })

        let addedFocus = await store.toggleList(focusBank.id)
        XCTAssertTrue(addedFocus)
        XCTAssertEqual(store.study?.bank.id, originalBank.id)
        XCTAssertEqual(store.study?.current.listIds, Set([focusBank.id]))
        XCTAssertEqual(store.banks.first { $0.id == focusBank.id }?.size, 2)
        let addedEmpty = await store.toggleList(emptyBank.id)
        XCTAssertTrue(addedEmpty)
        XCTAssertEqual(store.study?.current.listIds, Set([focusBank.id, emptyBank.id]))
        XCTAssertEqual(store.banks.first { $0.id == emptyBank.id }?.size, 1)
        XCTAssertEqual(store.study?.position, 0)

        let selectedEmpty = await store.select(emptyBank.id)
        XCTAssertTrue(selectedEmpty)
        XCTAssertEqual(store.study?.bank.id, emptyBank.id)
        XCTAssertEqual(store.study?.current.id, ids[0])
        XCTAssertEqual(store.study?.current.listIds, Set([focusBank.id, emptyBank.id]))
        XCTAssertNil(store.study?.answer)

        let answered = await store.respond(1)
        XCTAssertTrue(answered)
        let removedCurrent = await store.toggleList(emptyBank.id)
        XCTAssertTrue(removedCurrent)
        // 空题单变空后 active 回到 id 最小的非空题库。
        XCTAssertEqual(store.banks.first { $0.id == emptyBank.id }?.size, 0)
        XCTAssertEqual(store.study?.bank.id, originalBank.id)
        XCTAssertEqual(store.study?.current.id, ids[0])
        XCTAssertEqual(store.study?.current.listIds, Set([focusBank.id]))
        XCTAssertNil(store.study?.answer)

        let selectedFocus = await store.select(focusBank.id)
        XCTAssertTrue(selectedFocus)
        XCTAssertEqual(store.study?.current.id, ids[1])
        XCTAssertEqual(store.study?.position, 1)
        XCTAssertEqual(store.study?.items.map(\.id), [ids[0], ids[1]])
        XCTAssertEqual(store.study?.bank.size, 2)
        XCTAssertNil(store.study?.answer)

        let removedFocusCurrent = await store.toggleList(focusBank.id)
        XCTAssertTrue(removedFocusCurrent)
        XCTAssertEqual(store.study?.bank.id, focusBank.id)
        XCTAssertEqual(store.study?.current.id, ids[0])
        XCTAssertNil(store.study?.answer)
        XCTAssertEqual(store.study?.bank.size, 1)
        XCTAssertEqual(store.study?.items.map(\.id), [ids[0]])
        XCTAssertEqual(store.banks.first { $0.id == focusBank.id }?.size, 1)

        let reopened = StudyStore(path: url.path, autoLoad: false)
        let reopenedLoaded = await reopened.load()
        XCTAssertTrue(reopenedLoaded)
        XCTAssertEqual(reopened.study?.bank.id, focusBank.id)
        XCTAssertEqual(reopened.study?.current.id, ids[0])
        XCTAssertEqual(reopened.study?.items.map(\.id), [ids[0]])
        XCTAssertEqual(reopened.banks.map(\.name), ["原题库", "重点", "空题单"])
        XCTAssertEqual(reopened.banks.first { $0.id == emptyBank.id }?.size, 0)

        let selectedOriginal = await reopened.select(originalBank.id)
        XCTAssertTrue(selectedOriginal)
        XCTAssertEqual(reopened.study?.bank.size, 3)
        XCTAssertEqual(reopened.study?.items.map(\.id), [ids[0], ids[1], ids[2]])
        XCTAssertEqual(reopened.study?.items.first?.listIds, Set([focusBank.id]))
        XCTAssertEqual(reopened.study?.items[1].saved, false)
    }

    func testSwitchingBanksRestoresIndependentProgress() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)

        let firstImport = await store.importBank(source: QuestionFile.write(makeQuestions(3, prefix: "甲题")), name: "甲")
        XCTAssertTrue(firstImport)
        store.dismissToast()
        let firstBank = try XCTUnwrap(store.study?.bank)
        let firstAnswered = await store.respond(1)
        XCTAssertTrue(firstAnswered)
        let firstFocused = await store.focus(2)
        XCTAssertTrue(firstFocused)
        let firstRevealed = await store.respond(-1)
        XCTAssertTrue(firstRevealed)

        let secondImport = await store.importBank(
            source: QuestionFile.write([makeQuestion("乙题 0"), makeQuestion("乙题 1")]),
            name: "乙"
        )
        XCTAssertTrue(secondImport)
        store.dismissToast()
        XCTAssertEqual(store.study?.bank.name, "乙")
        XCTAssertEqual(store.study?.position, 0)
        XCTAssertNil(store.study?.answer)

        let backToFirst = await store.select(firstBank.id)
        XCTAssertTrue(backToFirst)
        XCTAssertEqual(store.study?.bank.name, "甲")
        XCTAssertEqual(store.study?.position, 2)
        XCTAssertEqual(store.study?.answer, -1)
        XCTAssertEqual(store.study?.items[2].question, makeQuestions(3, prefix: "甲题")[2])

        let secondBank = try XCTUnwrap(store.banks.first { $0.name == "乙" })
        let backToSecond = await store.select(secondBank.id)
        XCTAssertTrue(backToSecond)
        XCTAssertEqual(store.study?.position, 0)
        XCTAssertNil(store.study?.answer)

        let reopened = StudyStore(path: url.path, autoLoad: false)
        let reopenedLoaded = await reopened.load()
        XCTAssertTrue(reopenedLoaded)
        XCTAssertEqual(reopened.study?.bank.name, "乙")
    }

    func testOpenQuestionSwitchesBanksAndPreservesOnlySameCurrentAnswer() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)

        let aImport = await store.importBank(source: QuestionFile.write(makeQuestions(3, prefix: "甲题")), name: "甲")
        XCTAssertTrue(aImport)
        store.dismissToast()
        let bankA = try XCTUnwrap(store.study)

        let bImport = await store.importBank(
            source: QuestionFile.write([makeQuestion("乙题 0"), makeQuestion("乙题 1")]),
            name: "乙"
        )
        XCTAssertTrue(bImport)
        store.dismissToast()
        let bankB = try XCTUnwrap(store.study)

        let answeredB = await store.respond(0)
        XCTAssertTrue(answeredB)

        let openAThird = await store.openQuestion(bankId: bankA.bank.id, id: bankA.items[2].id)
        XCTAssertTrue(openAThird)
        XCTAssertEqual(store.study?.bank.id, bankA.bank.id)
        XCTAssertEqual(store.study?.current.id, bankA.items[2].id)
        XCTAssertEqual(store.study?.position, 2)
        XCTAssertNil(store.study?.answer)

        let answeredA = await store.respond(1)
        XCTAssertTrue(answeredA)
        // 当前已经在目标 bank 且点的是当前题：保留 answer。
        let reopenSame = await store.openQuestion(bankId: bankA.bank.id, id: bankA.items[2].id)
        XCTAssertTrue(reopenSame)
        XCTAssertEqual(store.study?.current.id, bankA.items[2].id)
        XCTAssertEqual(store.study?.answer, 1)
        XCTAssertEqual(store.study?.position, 2)

        let openAFirst = await store.openQuestion(bankId: bankA.bank.id, id: bankA.items[0].id)
        XCTAssertTrue(openAFirst)
        XCTAssertEqual(store.study?.position, 0)
        XCTAssertNil(store.study?.answer)

        // 切回乙的已保存当前题：focus 返回自身，保留其已持久化的 answer。
        let openBCurrent = await store.openQuestion(bankId: bankB.bank.id, id: bankB.items[0].id)
        XCTAssertTrue(openBCurrent)
        XCTAssertEqual(store.study?.bank.id, bankB.bank.id)
        XCTAssertEqual(store.study?.current.id, bankB.items[0].id)
        XCTAssertEqual(store.study?.answer, 0)

        let openBOther = await store.openQuestion(bankId: bankB.bank.id, id: bankB.items[1].id)
        XCTAssertTrue(openBOther)
        XCTAssertEqual(store.study?.current.id, bankB.items[1].id)
        XCTAssertNil(store.study?.answer)

        // 过期搜索结果：不崩溃，提示回退，并保持与数据库一致。
        let stale = await store.openQuestion(bankId: bankB.bank.id, id: QID.v7())
        XCTAssertFalse(stale)
        XCTAssertEqual(store.toast?.text, "无法打开这道题。")
        XCTAssertEqual(store.study?.bank.id, bankB.bank.id)
        XCTAssertEqual(store.study?.current.id, bankB.items[1].id)
        store.dismissToast()
    }

    func testSearchTrimsAndPagesThroughResults() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)
        let questions = makeQuestions(70, prefix: "翻页")
        let imported = await store.importBank(source: QuestionFile.write(questions), name: "搜索")
        XCTAssertTrue(imported)
        store.dismissToast()
        let bankID = try XCTUnwrap(store.study?.bank.id)
        let allIDs = try XCTUnwrap(store.study?.items.map(\.id))

        let blank = await store.search(query: "   ")
        XCTAssertTrue(blank.isEmpty)

        let page1 = await store.search(query: "  翻页  ")
        XCTAssertEqual(page1.count, searchPageSize)
        let cursor1 = try XCTUnwrap(page1.last?.cursor)
        let page2 = await store.search(query: "翻页", after: cursor1)
        XCTAssertEqual(page2.count, 6)
        let cursor2 = try XCTUnwrap(page2.last?.cursor)
        let page3 = await store.search(query: "翻页", after: cursor2)
        XCTAssertTrue(page3.isEmpty)
        XCTAssertEqual((page1 + page2).map(\.id), allIDs)
        XCTAssertTrue((page1 + page2).allSatisfy { $0.bankId == bankID })
        XCTAssertTrue((page1 + page2).allSatisfy { $0.detail.isEmpty })

        let none = await store.search(query: "没有这个")
        XCTAssertTrue(none.isEmpty)

        let typeHits = await store.search(query: "单选")
        XCTAssertEqual(typeHits.count, searchPageSize)
        XCTAssertEqual(typeHits.first?.heading, singleChoiceLabel)
        XCTAssertEqual(typeHits.first?.detail, "")
    }

    func testRenameRemoveAndFallbackAcrossReopen() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)

        let aImport = await store.importBank(source: QuestionFile.write(makeQuestions(2, prefix: "甲")), name: "甲")
        XCTAssertTrue(aImport)
        store.dismissToast()
        let bankA = try XCTUnwrap(store.study?.bank)
        let bImport = await store.importBank(source: QuestionFile.write([makeQuestion("乙题")]), name: "乙")
        XCTAssertTrue(bImport)
        store.dismissToast()
        let bankB = try XCTUnwrap(store.study?.bank)

        let renamed = await store.rename(bankA.id, name: "  甲改  ")
        XCTAssertTrue(renamed)
        XCTAssertEqual(store.study?.bank.id, bankB.id)
        XCTAssertEqual(store.banks.first { $0.id == bankA.id }?.name, "甲改")
        XCTAssertNil(store.toast)

        let removedB = await store.remove(bankB.id)
        XCTAssertTrue(removedB)
        XCTAssertEqual(store.study?.bank.id, bankA.id)
        XCTAssertEqual(store.study?.bank.name, "甲改")
        XCTAssertEqual(store.banks.map(\.name), ["甲改"])

        let removedLast = await store.remove(bankA.id)
        XCTAssertTrue(removedLast)
        XCTAssertNil(store.study)
        XCTAssertTrue(store.banks.isEmpty)
        XCTAssertNil(store.toast)

        let reopened = StudyStore(path: url.path, autoLoad: false)
        let reopenedLoaded = await reopened.load()
        XCTAssertTrue(reopenedLoaded)
        XCTAssertNil(reopened.study)
        XCTAssertTrue(reopened.banks.isEmpty)
    }

    func testExportPayloadAndDirectWrite() async throws {
        let url = temporaryDatabaseURL()
        defer { removeTemporaryDatabase(url) }
        let store = StudyStore(path: url.path, autoLoad: false)
        let loaded = await store.load()
        XCTAssertTrue(loaded)
        let question = makeQuestion(
            "导出题",
            options: [Option(text: "甲"), Option(text: "乙", correct: true)],
            analysis: "解析"
        )
        let source = QuestionFile.write([question, question])
        let imported = await store.importBank(source: source, name: "导出题库")
        XCTAssertTrue(imported)
        let bankID = try XCTUnwrap(store.study?.bank.id)
        store.dismissToast()

        let payload = await store.exportBank(id: bankID)
        XCTAssertEqual(payload?.name, "导出题库")
        XCTAssertEqual(payload?.text, source)
        XCTAssertNil(store.toast)
        XCTAssertFalse(source.contains("\"id\""))

        store.exportSucceeded()
        XCTAssertEqual(store.toast?.text, "题库已导出")
        store.dismissToast()
        store.exportFailed()
        XCTAssertEqual(store.toast?.text, "导出失败，请检查文件写入权限。")
        store.dismissToast()

        let output = url.deletingLastPathComponent().appendingPathComponent("out.json")
        let wrote = await store.exportBank(id: bankID, to: output)
        XCTAssertTrue(wrote)
        XCTAssertEqual(store.toast?.text, "题库已导出")
        XCTAssertEqual(try String(contentsOf: output, encoding: .utf8), source)
        store.dismissToast()

        let badOutput = url.deletingLastPathComponent().appendingPathComponent("missing/out.json")
        let failed = await store.exportBank(id: bankID, to: badOutput)
        XCTAssertFalse(failed)
        XCTAssertEqual(store.toast?.text, "导出失败，请检查文件写入权限。")
        XCTAssertEqual(store.study?.bank.name, "导出题库")
    }
}
