import SwiftUI
import QAppCore

/// 平板侧栏内容：搜索框 + 可折叠的 `题库`（导入题库 + 题目搜索结果）与 `收藏`（全部题单）分组。
@MainActor
struct SidebarLibraryContent: View {
    @Environment(StudyStore.self) private var store
    @Bindable var workspace: WorkspaceState
    let banks: [Bank]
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

        VStack(spacing: MiuixSpacing.listRowGap) {
            MiuixSearchField(text: $workspace.query, identifier: "librarySearch")
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: MiuixSpacing.listRowGap) {
                    SidebarSectionHeader(
                        title: "题库",
                        expanded: workspace.banksExpanded,
                        toggleLabel: workspace.banksExpanded ? "收起题库" : "展开题库",
                        addLabel: "导入 JSON",
                        onToggle: {
                            withAnimation(.easeInOut(duration: MiuixDurations.sectionChevron / 1000)) {
                                workspace.banksExpanded.toggle()
                            }
                        },
                        onAdd: onImport
                    )
                    if workspace.banksExpanded {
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
                    SidebarSectionHeader(
                        title: "收藏",
                        expanded: workspace.favoritesExpanded,
                        toggleLabel: workspace.favoritesExpanded ? "收起收藏" : "展开收藏",
                        addLabel: "创建题单",
                        onToggle: {
                            withAnimation(.easeInOut(duration: MiuixDurations.sectionChevron / 1000)) {
                                workspace.favoritesExpanded.toggle()
                            }
                        },
                        onAdd: onCreateList
                    )
                    if workspace.favoritesExpanded {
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
                    }
                }
                .padding(.top, MiuixSpacing.listRowGap)
                .padding(.bottom, MiuixSpacing.pageTop)
            }
            .id(workspace.query)
            .scrollDismissesKeyboard(.interactively)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: SearchTrigger(query: workspace.query, banks: banks)) {
            await workspace.reloadSearch(store: store)
        }
    }
}

/// 侧栏分组标题行：整行点击折叠/展开（chevron 旋转），右侧 48×48 `+` 始终可用。
@MainActor
private struct SidebarSectionHeader: View {
    let title: String
    let expanded: Bool
    let toggleLabel: String
    let addLabel: String
    let onToggle: () -> Void
    let onAdd: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: 4) {
                    MiuixText(title, style: MiuixTypography.body2, color: MiuixTheme.muted, weight: .medium)
                    MiuixIcon(
                        systemName: "chevron.right",
                        size: MiuixIconSizes.tiny,
                        weight: .semibold,
                        color: MiuixTheme.muted
                    )
                    .rotationEffect(.degrees(expanded ? 90 : 0))
                    .animation(.easeInOut(duration: MiuixDurations.sectionChevron / 1000), value: expanded)
                }
                .padding(.leading, 14)
                .frame(maxWidth: .infinity, minHeight: MiuixSpacing.sectionTitleHeight, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(MiuixPressableStyle(scale: 0.99, pressedOpacity: 0.6))
            .accessibilityLabel(Text(toggleLabel))
            .accessibilityAddTraits(.isHeader)

            Button(action: onAdd) {
                MiuixIcon(systemName: "plus", size: MiuixIconSizes.action, color: MiuixTheme.accent)
                    .frame(width: MiuixSpacing.sectionTitleHeight, height: MiuixSpacing.sectionTitleHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(MiuixPressableStyle(scale: 0.9, pressedOpacity: 0.6))
            .accessibilityLabel(Text(addLabel))
        }
    }
}
