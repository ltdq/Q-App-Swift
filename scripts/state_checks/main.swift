import Foundation
import QAppCore

func check(_ condition: Bool, _ message: String) {
    if !condition {
        print("FAIL: \(message)")
        exit(1)
    }
}

let store = StudyStore(path: ":memory:", autoLoad: false)
let loaded = await store.load()
check(loaded, "store.load")
check(store.study == nil, "empty study")

let options = [Option(text: "甲", correct: true), Option(text: "乙")]
let questions = (0..<80).map { Question(stem: "匹配样本 \($0)", options: options, analysis: "解析 \($0)") }
let imported = await store.importBank(source: QuestionFile.write(questions), name: "分页题库")
check(imported, "import bank")
check(store.study?.bank.name == "分页题库", "active bank")
check(store.study?.items.count == 80, "80 items")

let ws = WorkspaceState()
check(ws.phonePage == .study, "default phone page")
ws.initialize(hasStudy: false)
check(ws.phonePage == .library, "empty-library phone page is library")
var ws2 = WorkspaceState()
ws2.initialize(hasStudy: true)
check(ws2.phonePage == .study, "study phone page")

ws.query = ""
await ws.reloadSearch(store: store)
check(ws.hits.isEmpty && ws.searchDone && ws.searchTerm == "", "empty query clears search")

ws.query = "  匹配样本  "
await ws.reloadSearch(store: store)
check(ws.searchTerm == "匹配样本", "query trimmed for searchTerm")
check(ws.hits.count == searchPageSize, "first page has 64 hits, got \(ws.hits.count)")
check(!ws.searchDone, "more pages remain")
check(ws.hits.first?.stem == "匹配样本 0", "first hit order")
await ws.loadMoreSearch(store: store)
check(ws.hits.count == 80, "second page completes 80 hits, got \(ws.hits.count)")
check(ws.searchDone, "all results loaded")
await ws.loadMoreSearch(store: store)
check(ws.hits.count == 80, "no duplicate next page")
var seen = Set<QID>()
check(ws.hits.allSatisfy { seen.insert($0.id).inserted }, "hits deduplicated")
check(ws.hits.allSatisfy { $0.bankId == store.study?.bank.id && $0.detail.isEmpty }, "source bank and stem match detail")

ws.query = "不存在的词"
await ws.reloadSearch(store: store)
check(ws.hits.isEmpty && ws.searchDone, "no-result query settles quickly")

ws.query = "解析 79"
await ws.reloadSearch(store: store)
check(ws.hits.count == 1, "analysis match, got \(ws.hits.count)")
check(ws.hits.first?.detail.contains("解析") == true, "analysis detail")

ws.query = "匹配样本"
await ws.reloadSearch(store: store)
check(!ws.searchDone, "paged again")
ws.query = ""
await ws.reloadSearch(store: store)
check(ws.hits.isEmpty && ws.searchDone && ws.searchTerm.isEmpty, "query cleared resets state")

ws.query = "a b"
ws.prepareImport()
check(ws.query.isEmpty && ws.banksExpanded, "prepareImport clears query and expands banks")
ws.openDirectory()
check(ws.directoryOpen && ws.directoryQuery.isEmpty, "openDirectory")
ws.directoryQuery = "x"
ws.closeDirectory()
check(!ws.directoryOpen && ws.directoryQuery.isEmpty, "closeDirectory clears query")
ws.query = "q"
ws.libraryTab = 1
ws.prepareCreateList()
check(ws.query.isEmpty && ws.favoritesExpanded && ws.inFavorites, "prepareCreateList clears query, expands favorites")

ws.newListDialog = .name(.bookmark)
check(ws.swipeEnabled == false, "dialog blocks swipe")
ws.newListDialog = nil
ws.bankMenu = BankMenuPresentation(bank: store.banks[0], anchor: CGRect(x: 10, y: 20, width: 100, height: 50))
check(ws.swipeEnabled == false, "bank menu blocks swipe")
ws.bankMenu = nil
check(ws.swipeEnabled, "no overlays leaves swipe enabled")

ws.phonePage = .library
ws.studyBecameAvailable()
check(ws.phonePage == .study, "studyBecameAvailable switches to study")

print("WorkspaceState checks passed: load/import/search paging(64)/dedupe/detail/filters/query reset/overlay guards/page init")
