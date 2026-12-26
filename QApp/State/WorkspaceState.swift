import CoreGraphics
import Foundation
import Observation
import QAppCore

enum PhonePage: Int {
    case study = 0
    case library = 1
}

enum NewListOrigin: Equatable {
    case bookmark
    case library
}

/// 新建题单的两种形态：命名弹窗（空库或收藏菜单）与带选题的底部弹层。
enum NewListDialog: Equatable {
    case name(NewListOrigin)
    case picker
}

struct BankMenuPresentation: Identifiable, Equatable {
    let id = UUID()
    let bank: Bank
    let anchor: CGRect
}

/// 搜索触发条件：查询词或题库列表（增删/改名/题数）变化时重新加载第一页。
struct SearchTrigger: Hashable {
    let query: String
    let banks: [Bank]
}

extension Bank {
    var kindLabel: String {
        isList ? "题单" : "题库"
    }
}

/// SwiftUI 工作区状态（仅界面层；不持久化）。搜索/弹层/页面/侧栏状态在此集中，便于 Root 与子视图共享。
/// 方法在视图动作/`.task` 中调用；`@Observable` 驱动视图刷新。
@Observable
final class WorkspaceState {
    static let spaceName = "qna.workspace"

    var phonePage: PhonePage = .study
    var sidebarExpanded = true
    var libraryTab = 0
    var banksExpanded = true
    var favoritesExpanded = true

    var query = ""
    /// 当前 `hits` / `searchDone` 对应的已 trim 查询词；避免输入变化的那一帧展示旧结果或误报无结果。
    var searchTerm = ""
    var hits: [SearchHit] = []
    var searchDone = true

    var directoryOpen = false
    var directoryQuery = ""
    var questionDirection: CGFloat = 1
    /// 手机从题库页选择题库/打开搜索结果时，视觉转场由外层页面平行滑动负责，学习页内部不再叠加整宽切题滑动。
    var suppressQuestionSlide = false

    var bookmarksOpen = false
    var bookmarksAnchor: CGRect = .zero
    var bookmarksExpanded = false

    var bankMenu: BankMenuPresentation?
    var renameTarget: Bank?
    var removeTarget: Bank?
    var newListDialog: NewListDialog?

    @ObservationIgnored private var didInitialize = false
    @ObservationIgnored private var searchGeneration = 0
    @ObservationIgnored private var searchCursor: Int64 = 0
    @ObservationIgnored private var searchLoading = false

    var inFavorites: Bool {
        libraryTab == 1
    }

    /// 有弹层/菜单/对话框打开时禁止手机左右滑动切页。
    var swipeEnabled: Bool {
        !directoryOpen && !bookmarksOpen && bankMenu == nil && newListDialog == nil && renameTarget == nil && removeTarget == nil
    }

    func initialize(hasStudy: Bool) {
        guard !didInitialize else { return }
        didInitialize = true
        phonePage = hasStudy ? .study : .library
    }

    /// study 由 nil 变为非 nil（导入/选择等）时手机回到学习页。
    func studyBecameAvailable() {
        phonePage = .study
    }

    func openDirectory() {
        directoryQuery = ""
        directoryOpen = true
    }

    func closeDirectory() {
        directoryOpen = false
        directoryQuery = ""
    }

    func prepareImport() {
        query = ""
        banksExpanded = true
    }

    func prepareCreateList() {
        query = ""
        favoritesExpanded = true
    }

    func openBookmarkMenu(anchor: CGRect) {
        bookmarksExpanded = false
        bookmarksAnchor = anchor
        bookmarksOpen = true
    }

    func dismissBankOverlays() {
        bookmarksOpen = false
        bankMenu = nil
    }

    func toggleSidebar() {
        sidebarExpanded.toggle()
    }

    // MARK: - Library search (64 per page, load more at the end of the list)

    @MainActor
    func reloadSearch(store: StudyStore) async {
        searchGeneration += 1
        let generation = searchGeneration
        let term = query.qnaTrimmed
        searchTerm = term
        hits = []
        searchCursor = 0
        searchDone = term.isEmpty
        searchLoading = false
        guard !term.isEmpty else { return }
        await loadNextSearchPage(store: store, term: term, generation: generation)
    }

    @MainActor
    func loadMoreSearch(store: StudyStore) async {
        let term = query.qnaTrimmed
        guard !term.isEmpty, term == searchTerm, !searchDone, !searchLoading else { return }
        await loadNextSearchPage(store: store, term: term, generation: searchGeneration)
    }

    @MainActor
    private func loadNextSearchPage(store: StudyStore, term: String, generation: Int) async {
        guard generation == searchGeneration, !searchLoading else { return }
        searchLoading = true
        let page = await store.search(query: term, after: searchCursor)
        guard generation == searchGeneration else { return }
        searchLoading = false
        var seen = Set(hits.map { $0.id })
        for hit in page where seen.insert(hit.id).inserted {
            hits.append(hit)
        }
        if let last = page.last { searchCursor = last.cursor }
        searchDone = page.count < searchPageSize
    }
}
