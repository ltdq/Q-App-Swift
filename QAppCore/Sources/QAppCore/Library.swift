import Foundation
#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

public struct LibraryError: Error, LocalizedError, Equatable, Sendable {
    public let message: String

    public init(_ message: String) {
        self.message = message
    }

    public var errorDescription: String? { message }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

private final class SQLiteStatement {
    private let db: OpaquePointer
    private let handle: OpaquePointer

    init(_ db: OpaquePointer, _ sql: String) throws {
        self.db = db
        var stmt: OpaquePointer?
        let code = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
        guard code == SQLITE_OK, let stmt else {
            throw LibraryError(String(cString: sqlite3_errmsg(db)))
        }
        handle = stmt
    }

    deinit {
        sqlite3_finalize(handle)
    }

    @discardableResult
    func step() throws -> Bool {
        let code = sqlite3_step(handle)
        switch code {
        case SQLITE_ROW: return true
        case SQLITE_DONE: return false
        default: throw LibraryError(String(cString: sqlite3_errmsg(db)))
        }
    }

    func reset() {
        sqlite3_reset(handle)
        sqlite3_clear_bindings(handle)
    }

    func bind(_ index: Int32, _ value: QID) throws {
        let bytes = value.bytes
        let code = bytes.withUnsafeBytes { buffer in
            sqlite3_bind_blob(handle, index, buffer.baseAddress, Int32(buffer.count), sqliteTransient)
        }
        try check(code)
    }

    func bind(_ index: Int32, _ value: String) throws {
        let count = Int32(value.utf8.count)
        let code = value.withCString { sqlite3_bind_text(handle, index, $0, count, sqliteTransient) }
        try check(code)
    }

    func bind(_ index: Int32, _ value: Int) throws {
        try check(sqlite3_bind_int64(handle, index, Int64(value)))
    }

    func bind(_ index: Int32, _ value: Int64) throws {
        try check(sqlite3_bind_int64(handle, index, value))
    }

    func bind(_ index: Int32, _ value: Bool) throws {
        try check(sqlite3_bind_int(handle, index, value ? 1 : 0))
    }

    func bindNull(_ index: Int32) throws {
        try check(sqlite3_bind_null(handle, index))
    }

    private func check(_ code: Int32) throws {
        if code != SQLITE_OK { throw LibraryError(String(cString: sqlite3_errmsg(db))) }
    }

    func text(_ column: Int32) -> String {
        guard let raw = sqlite3_column_text(handle, column) else { return "" }
        let count = Int(sqlite3_column_bytes(handle, column))
        return String(decoding: UnsafeBufferPointer(start: raw, count: count), as: UTF8.self)
    }

    func isNull(_ column: Int32) -> Bool {
        sqlite3_column_type(handle, column) == SQLITE_NULL
    }

    func int(_ column: Int32) -> Int {
        Int(sqlite3_column_int64(handle, column))
    }

    func int64(_ column: Int32) -> Int64 {
        sqlite3_column_int64(handle, column)
    }

    func bool(_ column: Int32) -> Bool {
        sqlite3_column_int64(handle, column) != 0
    }

    func qid(_ column: Int32) -> QID {
        guard let raw = sqlite3_column_blob(handle, column) else { return QID(hi: 0, lo: 0) }
        let count = Int(sqlite3_column_bytes(handle, column))
        let bytes = Array(UnsafeBufferPointer(start: raw.assumingMemoryBound(to: UInt8.self), count: count))
        return QID(bytes: bytes) ?? QID(hi: 0, lo: 0)
    }
}

/// SQLite 持久层，库文件为 `library.db`（或测试用路径）。与 Kotlin `Library` 语义一致：
/// banks/questions/options/bank_questions 四表、事务、外键级联、无引用题目清理与 active fallback。
/// 搜索用 SQL 扫描（不使用 FTS5 trigram），命中字段、来源优先级、详情与分页语义与参考实现一致。
public final class Library {
    // 来源题库：非题单优先，同类按 bank id 升序；题目去重后由最早保留它的题库接替。
    private static let sourceBank = """
        (SELECT m.bank FROM bank_questions m JOIN banks b ON b.id = m.bank
         WHERE m.question = q.id ORDER BY b.is_list, m.bank LIMIT 1)
        """

    private var db: OpaquePointer?

    public init(path: String) throws {
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
        let code = sqlite3_open_v2(path, &handle, flags, nil)
        guard code == SQLITE_OK, let handle else {
            let message = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "无法打开数据库：\(path)"
            if let handle { sqlite3_close(handle) }
            throw LibraryError(message)
        }
        db = handle
        try exec("PRAGMA foreign_keys = ON")
    }

    deinit {
        close()
    }

    public func close() {
        guard let handle = db else { return }
        sqlite3_close_v2(handle)
        db = nil
    }

    // MARK: - Schema

    public func initialize() throws -> Study? {
        try exec("PRAGMA foreign_keys = ON")
        try transaction {
            try exec("""
                CREATE TABLE IF NOT EXISTS banks(
                    id BLOB NOT NULL PRIMARY KEY, name TEXT NOT NULL, is_list INTEGER NOT NULL,
                    active INTEGER NOT NULL, size INTEGER NOT NULL, current_question BLOB, answer INTEGER,
                    FOREIGN KEY(id, current_question) REFERENCES bank_questions(bank, question) DEFERRABLE INITIALLY DEFERRED
                )
                """)
            try exec("""
                CREATE TABLE IF NOT EXISTS questions(
                    id BLOB NOT NULL PRIMARY KEY,
                    type INTEGER NOT NULL, stem TEXT NOT NULL, analysis TEXT NOT NULL, topic TEXT NOT NULL
                )
                """)
            try exec("""
                CREATE TABLE IF NOT EXISTS options(
                    question BLOB NOT NULL REFERENCES questions(id) ON DELETE CASCADE,
                    choice INTEGER NOT NULL, text TEXT NOT NULL, correct INTEGER NOT NULL,
                    PRIMARY KEY(question, choice)
                ) WITHOUT ROWID
                """)
            try exec("""
                CREATE TABLE IF NOT EXISTS bank_questions(
                    bank BLOB NOT NULL REFERENCES banks ON DELETE CASCADE,
                    question BLOB NOT NULL REFERENCES questions(id),
                    PRIMARY KEY(bank, question)
                ) WITHOUT ROWID
                """)
            try exec("CREATE INDEX IF NOT EXISTS question_banks ON bank_questions(question)")
            try exec("""
                CREATE TRIGGER IF NOT EXISTS remove_unreferenced_question AFTER DELETE ON bank_questions
                WHEN NOT EXISTS (SELECT 1 FROM bank_questions WHERE question = OLD.question)
                BEGIN DELETE FROM questions WHERE id = OLD.question; END
                """)
        }
        return try load()
    }

    // MARK: - Import

    public func importBank(source: String, name: String? = nil) throws -> Study {
        let questions = try QuestionFile.read(source)
        let items = questions.map { Item(question: $0) }
        let existing = try banks()
        let title = name ?? nextName(existing)
        let bank = Bank(id: .v7(), name: title, size: items.count)
        try transaction {
            try insertQuestions(items)
            try exec("UPDATE banks SET active = 0 WHERE active = 1")
            try insertBank(bank, ids: items.map(\.id), active: true)
        }
        guard let study = try load() else { throw LibraryError("导入后没有可用的活动题库。") }
        return study
    }

    private func nextName(_ existing: [Bank]) -> String {
        let names = Set(existing.map(\.name))
        var index = 1
        while true {
            let candidate = index == 1 ? "未命名题库" : "未命名题库 \(index)"
            if !names.contains(candidate) { return candidate }
            index += 1
        }
    }

    private func insertQuestions(_ items: [Item]) throws {
        let handle = try connection()
        let questionStmt = try SQLiteStatement(handle, "INSERT INTO questions(id, type, stem, analysis, topic) VALUES (?, ?, ?, ?, ?)")
        let optionStmt = try SQLiteStatement(handle, "INSERT INTO options(question, choice, text, correct) VALUES (?, ?, ?, ?)")
        for item in items {
            let question = item.question
            try questionStmt.bind(1, item.id)
            try questionStmt.bind(2, question.type)
            try questionStmt.bind(3, question.stem)
            try questionStmt.bind(4, question.analysis)
            try questionStmt.bind(5, question.topic)
            try questionStmt.step()
            questionStmt.reset()
            for (choice, option) in question.options.enumerated() {
                try optionStmt.bind(1, item.id)
                try optionStmt.bind(2, choice)
                try optionStmt.bind(3, option.text)
                try optionStmt.bind(4, option.correct)
                try optionStmt.step()
                optionStmt.reset()
            }
        }
    }

    private func insertBank(_ bank: Bank, ids: [QID], active: Bool) throws {
        let handle = try connection()
        let bankStmt = try SQLiteStatement(
            handle,
            "INSERT INTO banks(id, name, is_list, active, size, current_question) VALUES (?, ?, ?, ?, ?, ?)"
        )
        try bankStmt.bind(1, bank.id)
        try bankStmt.bind(2, bank.name)
        try bankStmt.bind(3, bank.isList)
        try bankStmt.bind(4, active)
        try bankStmt.bind(5, bank.size)
        if let first = ids.min() {
            try bankStmt.bind(6, first)
        } else {
            try bankStmt.bindNull(6)
        }
        try bankStmt.step()

        let linkStmt = try SQLiteStatement(handle, "INSERT INTO bank_questions(bank, question) VALUES (?, ?)")
        for id in ids {
            try linkStmt.bind(1, bank.id)
            try linkStmt.bind(2, id)
            try linkStmt.step()
            linkStmt.reset()
        }
    }

    // MARK: - Lists

    public func createList(name: String, ids: [QID]) throws -> Bank {
        let bank = Bank(id: .v7(), name: name, size: ids.count, isList: true)
        try transaction { try insertBank(bank, ids: ids, active: false) }
        return bank
    }

    public func toggleList(id: QID, item: Item) throws -> Study? {
        let removing = item.listIds.contains(id)
        try transaction {
            if removing {
                try removeFromList(id, question: item.id)
            } else {
                let handle = try connection()
                let linkStmt = try SQLiteStatement(handle, "INSERT INTO bank_questions(bank, question) VALUES (?, ?)")
                try linkStmt.bind(1, id)
                try linkStmt.bind(2, item.id)
                try linkStmt.step()
                let updateStmt = try SQLiteStatement(
                    handle,
                    "UPDATE banks SET size = size + 1, current_question = coalesce(current_question, ?) WHERE id = ?"
                )
                try updateStmt.bind(1, item.id)
                try updateStmt.bind(2, id)
                try updateStmt.step()
            }
        }
        return try load()
    }

    private func removeFromList(_ id: QID, question: QID) throws {
        let handle = try connection()
        let removeStmt = try SQLiteStatement(handle, "DELETE FROM bank_questions WHERE bank = ? AND question = ?")
        try removeStmt.bind(1, id)
        try removeStmt.bind(2, question)
        try removeStmt.step()

        // 移除正在作答的题目时优先顺延到更大的最近 UUID，否则回到最大 UUID，答案清空。
        let updateStmt = try SQLiteStatement(handle, """
            UPDATE banks SET size = size - 1,
                current_question = CASE WHEN current_question = ?1 THEN coalesce(
                    (SELECT min(question) FROM bank_questions WHERE bank = ?2 AND question > ?1),
                    (SELECT max(question) FROM bank_questions WHERE bank = ?2)
                ) ELSE current_question END,
                answer = CASE WHEN current_question = ?1 THEN NULL ELSE answer END,
                active = CASE WHEN size = 1 THEN 0 ELSE active END
            WHERE id = ?2
            """)
        try updateStmt.bind(1, question)
        try updateStmt.bind(2, id)
        try updateStmt.step()
        try activateFallback()
    }

    private func activateFallback() throws {
        try exec("""
            UPDATE banks SET active = 1
            WHERE id = (SELECT min(id) FROM banks WHERE size > 0)
            AND NOT EXISTS (SELECT 1 FROM banks WHERE active = 1)
            """)
    }

    // MARK: - Catalogue

    public func banks() throws -> [Bank] {
        let handle = try connection()
        let stmt = try SQLiteStatement(handle, "SELECT id, name, size, is_list FROM banks ORDER BY id")
        var result: [Bank] = []
        while try stmt.step() {
            result.append(Bank(id: stmt.qid(0), name: stmt.text(1), size: stmt.int(2), isList: stmt.bool(3)))
        }
        return result
    }

    public func select(id: QID) throws -> Study {
        let handle = try connection()
        // 空题库/空题单不可选；先校验再切换 active，避免把 active 指向空项后 load 失败。
        let sizeStmt = try SQLiteStatement(handle, "SELECT size FROM banks WHERE id = ?")
        try sizeStmt.bind(1, id)
        guard try sizeStmt.step(), sizeStmt.int(0) > 0 else {
            throw LibraryError("无法打开这个题库。")
        }
        let stmt = try SQLiteStatement(handle, "UPDATE banks SET active = (id = ?1) WHERE active = 1 OR id = ?1")
        try stmt.bind(1, id)
        try stmt.step()
        guard let study = try load() else { throw LibraryError("无法打开这个题库。") }
        return study
    }

    public func remove(id: QID) throws -> Study? {
        try transaction {
            let handle = try connection()
            let stmt = try SQLiteStatement(handle, "DELETE FROM banks WHERE id = ?")
            try stmt.bind(1, id)
            try stmt.step()
            try activateFallback()
        }
        return try load()
    }

    public func rename(id: QID, name: String) throws {
        let handle = try connection()
        let stmt = try SQLiteStatement(handle, "UPDATE banks SET name = ? WHERE id = ?")
        try stmt.bind(1, name)
        try stmt.bind(2, id)
        try stmt.step()
    }

    // MARK: - Study

    public func load() throws -> Study? {
        let handle = try connection()
        let activeStmt = try SQLiteStatement(handle, "SELECT id, current_question, answer FROM banks WHERE active = 1")
        guard try activeStmt.step() else { return nil }
        let activeId = activeStmt.qid(0)
        let currentId = activeStmt.qid(1)
        let answer: Int? = activeStmt.isNull(2) ? nil : activeStmt.int(2)

        let catalogue = try banks()
        guard let bank = catalogue.first(where: { $0.id == activeId }) else {
            throw LibraryError("活动题库不存在。")
        }
        let bankItems = try items(bank.id)
        guard let position = bankItems.firstIndex(where: { $0.id == currentId }) else {
            throw LibraryError("当前题目不存在。")
        }
        return Study(banks: catalogue, bank: bank, items: bankItems, position: position, answer: answer)
    }

    private func items(_ bankId: QID) throws -> [Item] {
        let handle = try connection()

        // 单独读取题单关系，避免同一道题的所有选项随题单数量重复展开。
        var memberships: [QID: Set<QID>] = [:]
        let listsStmt = try SQLiteStatement(handle, """
            SELECT m.question, m.bank FROM bank_questions b
            JOIN bank_questions m ON m.question = b.question JOIN banks l ON l.id = m.bank
            WHERE b.bank = ? AND l.is_list = 1
            """)
        try listsStmt.bind(1, bankId)
        while try listsStmt.step() {
            memberships[listsStmt.qid(0), default: []].insert(listsStmt.qid(1))
        }

        // 每批导入的 UUID v7 单调递增，按主键读取保留浏览顺序，题单复用同一组键。
        let rowStmt = try SQLiteStatement(handle, """
            SELECT q.id, q.type, q.stem, q.analysis, q.topic, o.text, o.correct, o.choice
            FROM bank_questions b JOIN questions q ON q.id = b.question JOIN options o ON o.question = b.question
            WHERE b.bank = ? ORDER BY b.question, o.choice
            """)
        try rowStmt.bind(1, bankId)

        var result: [Item] = []
        var pendingId: QID?
        var pendingType = 0
        var pendingStem = ""
        var pendingAnalysis = ""
        var pendingTopic = ""
        var pendingOptions: [Option] = []

        func flushPending() {
            guard let id = pendingId else { return }
            let question = Question(
                type: pendingType,
                stem: pendingStem,
                options: pendingOptions,
                analysis: pendingAnalysis,
                topic: pendingTopic
            )
            result.append(Item(question: question, id: id, listIds: memberships[id] ?? []))
        }

        while try rowStmt.step() {
            let choice = rowStmt.int(7)
            if choice == 0 {
                flushPending()
                pendingId = rowStmt.qid(0)
                pendingType = rowStmt.int(1)
                pendingStem = rowStmt.text(2)
                pendingAnalysis = rowStmt.text(3)
                pendingTopic = rowStmt.text(4)
                pendingOptions = []
            }
            pendingOptions.append(Option(text: rowStmt.text(5), correct: rowStmt.bool(6)))
        }
        flushPending()
        return result
    }

    public func exportBank(id: QID) throws -> String {
        QuestionFile.write(try items(id).map(\.question))
    }

    public func saveProgress(_ study: Study) throws {
        let handle = try connection()
        let stmt = try SQLiteStatement(handle, "UPDATE banks SET current_question = ?, answer = ? WHERE id = ?")
        try stmt.bind(1, study.current.id)
        if let answer = study.answer {
            try stmt.bind(2, answer)
        } else {
            try stmt.bindNull(2)
        }
        try stmt.bind(3, study.bank.id)
        try stmt.step()
    }

    // MARK: - Search

    public func search(query: String, after: Int64 = 0) throws -> [SearchHit] {
        if query.isBlank { return [] }
        let handle = try connection()
        let typeMatch = singleChoiceLabel.contains(query)
        let stmt = try SQLiteStatement(handle, """
            SELECT source, id, topic, stem, detail, cursor FROM (
                SELECT
                    \(Self.sourceBank) AS source,
                    q.id AS id,
                    q.topic AS topic,
                    q.stem AS stem,
                    CASE
                        WHEN q.type = ?2 THEN ''
                        WHEN instr(lower(q.stem), ?1) > 0 OR instr(lower(q.topic), ?1) > 0 THEN ''
                        ELSE coalesce(
                            (SELECT '选项 · ' || o.text FROM options o
                             WHERE o.question = q.id AND instr(lower(o.text), ?1) > 0
                             ORDER BY o.choice LIMIT 1),
                            CASE WHEN instr(lower(q.analysis), ?1) > 0 THEN '解析 · ' || q.analysis END
                        )
                    END AS detail,
                    q.rowid AS cursor
                FROM questions q
                WHERE q.rowid > ?3
            ) WHERE detail IS NOT NULL ORDER BY cursor LIMIT \(searchPageSize)
            """)
        try stmt.bind(1, query.lowercased())
        if typeMatch {
            try stmt.bind(2, 1)
        } else {
            try stmt.bindNull(2)
        }
        try stmt.bind(3, after)

        var hits: [SearchHit] = []
        while try stmt.step() {
            let topic = stmt.text(2)
            let rawDetail = stmt.text(4)
            let detail: String
            if typeMatch {
                detail = topic.isBlank ? "" : singleChoiceLabel
            } else if rawDetail.isEmpty {
                detail = ""
            } else if let separator = rawDetail.range(of: " · ") {
                let prefix = String(rawDetail[..<separator.lowerBound])
                let tail = String(rawDetail[separator.upperBound...])
                detail = prefix + " · " + tail.excerpt(query)
            } else {
                detail = rawDetail
            }
            hits.append(
                SearchHit(
                    bankId: stmt.qid(0),
                    id: stmt.qid(1),
                    heading: topic.isBlank ? singleChoiceLabel : topic,
                    stem: stmt.text(3),
                    detail: detail,
                    cursor: stmt.int64(5)
                )
            )
        }
        return hits
    }

    // MARK: - Helpers

    private func connection() throws -> OpaquePointer {
        guard let db else { throw LibraryError("数据库已关闭。") }
        return db
    }

    private func exec(_ sql: String) throws {
        let handle = try connection()
        var error: UnsafeMutablePointer<CChar>?
        let code = sqlite3_exec(handle, sql, nil, nil, &error)
        if code != SQLITE_OK {
            let message = error.map { String(cString: $0) } ?? String(cString: sqlite3_errmsg(handle))
            sqlite3_free(error)
            throw LibraryError(message)
        }
    }

    private func transaction<T>(_ body: () throws -> T) throws -> T {
        try exec("BEGIN IMMEDIATE")
        do {
            let value = try body()
            try exec("COMMIT")
            return value
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }
}
