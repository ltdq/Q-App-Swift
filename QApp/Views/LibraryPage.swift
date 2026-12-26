import SwiftUI
import QAppCore

/// 手机题库页（Edge-to-Edge）：表面铺满整屏，搜索/分段/列表按状态栏与 home indicator 安全区留白；
/// 底部留白与底栏高度对应，列表可在底栏下方滚动。
@MainActor
struct LibraryPage: View {
    @Environment(StudyStore.self) private var store
    @Bindable var workspace: WorkspaceState
    let banks: [Bank]
    let topInset: CGFloat
    let bottomInset: CGFloat
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    let onSelect: (QID) -> Void
    let onOpenQuestion: (QID, QID) -> Void
    let onImport: () -> Void
    let onCreateList: () -> Void
    let onManage: (Bank, CGRect) -> Void

    var body: some View {
        let query = workspace.query.qnaTrimmed
        let names = Dictionary(banks.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let filtered = query.isEmpty ? banks : banks.filter { $0.name.qnaContainsIgnoringCase(query) }
        let imported = filtered.filter { !$0.isList }
        let lists = filtered.filter { $0.isList }
        let activeID = store.study?.bank.id
        let currentQuestionID = store.study?.current.id
        let hits = workspace.searchTerm == query ? workspace.hits : []
        let searchSettled = workspace.searchTerm == query && workspace.searchDone

        VStack(spacing: 0) {
            MiuixSearchField(text: $workspace.query, identifier: "librarySearch")
                .padding(.leading, MiuixSpacing.pageHorizontal + leadingInset)
                .padding(.trailing, MiuixSpacing.pageHorizontal + trailingInset)
                .padding(.top, topInset + MiuixSpacing.pageTop)
            MiuixSegmentedTabs(tabs: ["题库", "收藏"], selectedIndex: $workspace.libraryTab)
                .padding(.leading, MiuixSpacing.pageHorizontal + leadingInset)
                .padding(.trailing, MiuixSpacing.pageHorizontal + trailingInset)
                .padding(.top, MiuixSpacing.cardGap)
                .padding(.bottom, MiuixSpacing.listRowGap)
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: MiuixSpacing.listRowGap) {
                    if workspace.inFavorites {
                        MiuixText("\(lists.count) 个题单", style: MiuixTypography.body2, color: MiuixTheme.muted)
                            .padding(.leading, 12)
                            .padding(.top, 4)
                        ForEach(lists) { bank in
                            BankRow(
                                bank: bank,
                                active: bank.id == activeID,
                                onSelect: { onSelect(bank.id) },
                                onManage: { frame in onManage(bank, frame) }
                            )
                        }
                        if !query.isEmpty && lists.isEmpty {
                            LibraryHint(text: "没找到相关收藏")
                        }
                    } else {
                        ForEach(imported) { bank in
                            BankRow(
                                bank: bank,
                                active: bank.id == activeID,
                                onSelect: { onSelect(bank.id) },
                                onManage: { frame in onManage(bank, frame) }
                            )
                        }
                        if !query.isEmpty && searchSettled && hits.isEmpty && imported.isEmpty {
                            LibraryHint(text: "没找到相关题库或题目")
                        }
                        ForEach(hits) { hit in
                            SearchResultRow(
                                hit: hit,
                                source: names[hit.bankId] ?? "",
                                current: currentQuestionID == hit.id,
                                onOpen: { onOpenQuestion(hit.bankId, hit.id) }
                            )
                        }
                        if !query.isEmpty && !searchSettled {
                            Color.clear
                                .frame(height: 1)
                                .onAppear {
                                    Task { await workspace.loadMoreSearch(store: store) }
                                }
                        }
                    }
                }
                .padding(.leading, MiuixSpacing.pageHorizontal + leadingInset)
                .padding(.trailing, MiuixSpacing.pageHorizontal + trailingInset)
                .padding(.top, 2)
                .padding(.bottom, bottomInset + MiuixTheme.phoneBarClearance)
            }
            .id("\(workspace.libraryTab)|\(workspace.query)")
            .scrollDismissesKeyboard(.interactively)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            MiuixTheme.surface.ignoresSafeArea()
        }
        .task(id: SearchTrigger(query: workspace.query, banks: banks)) {
            await workspace.reloadSearch(store: store)
        }
    }
}
