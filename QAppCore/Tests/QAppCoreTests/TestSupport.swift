import XCTest
import QAppCore
#if canImport(SQLite3)
import SQLite3
#else
import CSQLite
#endif

func makeOptions(_ texts: [String], correct: Int = 0) -> [Option] {
    texts.enumerated().map { Option(text: $1, correct: $0 == correct) }
}

func makeQuestion(
    _ stem: String,
    options: [Option] = [Option(text: "甲"), Option(text: "乙", correct: true)],
    analysis: String = "",
    topic: String = "",
    type: Int = singleChoice
) -> Question {
    Question(type: type, stem: stem, options: options, analysis: analysis, topic: topic)
}

func makeQuestions(_ count: Int, prefix: String = "题干") -> [Question] {
    (0..<count).map { makeQuestion("\(prefix) \($0)") }
}

/// 每个测试独立的临时数据库文件；目录由调用方在结束时清理。
func temporaryDatabaseURL() -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("QAppCoreTests-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory.appendingPathComponent("library.db")
}

func removeTemporaryDatabase(_ url: URL) {
    try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
}

struct RowCounts: Equatable {
    let banks: Int
    let questions: Int
    let options: Int
    let links: Int
}

enum TestDatabaseError: Error {
    case open(String)
}

private func withReadOnlyDatabase<T>(at path: String, _ body: (OpaquePointer) throws -> T) throws -> T {
    var handle: OpaquePointer?
    let code = sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY, nil)
    guard code == SQLITE_OK, let handle else {
        if let handle { sqlite3_close(handle) }
        throw TestDatabaseError.open("无法打开数据库：\(path)")
    }
    defer { sqlite3_close(handle) }
    return try body(handle)
}

private func scalar(_ db: OpaquePointer, _ sql: String) -> Int {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else { return -1 }
    defer { sqlite3_finalize(stmt) }
    guard sqlite3_step(stmt) == SQLITE_ROW else { return -1 }
    return Int(sqlite3_column_int64(stmt, 0))
}

func rowCounts(at path: String) throws -> RowCounts {
    try withReadOnlyDatabase(at: path) { db in
        RowCounts(
            banks: scalar(db, "SELECT count(*) FROM banks"),
            questions: scalar(db, "SELECT count(*) FROM questions"),
            options: scalar(db, "SELECT count(*) FROM options"),
            links: scalar(db, "SELECT count(*) FROM bank_questions")
        )
    }
}

func foreignKeyViolations(at path: String) throws -> Int {
    try withReadOnlyDatabase(at: path) { db in
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA foreign_key_check", -1, &stmt, nil) == SQLITE_OK, let stmt else {
            return -1
        }
        defer { sqlite3_finalize(stmt) }
        var count = 0
        while sqlite3_step(stmt) == SQLITE_ROW { count += 1 }
        return count
    }
}

/// 空题/仅题的简化源文本，便于断言题库 JSON 的导出结果。
func assertRowCounts(
    _ path: String,
    banks: Int,
    questions: Int,
    options: Int,
    links: Int,
    file: StaticString = #filePath,
    line: UInt = #line
) throws {
    XCTAssertEqual(
        try rowCounts(at: path),
        RowCounts(banks: banks, questions: questions, options: options, links: links),
        file: file,
        line: line
    )
    XCTAssertEqual(try foreignKeyViolations(at: path), 0, file: file, line: line)
}

func assertQuestionFileError(
    _ source: String,
    _ expectedMessage: String,
    file: StaticString = #filePath,
    line: UInt = #line
) {
    XCTAssertThrowsError(try QuestionFile.read(source), file: file, line: line) { error in
        XCTAssertEqual(
            (error as? QuestionFileError)?.message,
            expectedMessage,
            file: file,
            line: line
        )
    }
}
