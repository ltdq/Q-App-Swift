import SwiftUI
import QAppCore

/// 题目目录浮层：底部弹层（手机 86% 高、平板 97% 高）、搜索、当前题居中与 `当前` 标签；
/// 打开期间清空搜索，关闭/选择后清空搜索并保留当前答案直到切题。
@MainActor
struct DirectoryOverlay: View {
    @Environment(StudyStore.self) private var store
    @Bindable var workspace: WorkspaceState
    let bottomInset: CGFloat

    var body: some View {
        ZStack {
            if let study = store.study {
                MiuixSheet(
                    title: "题目目录",
                    closeLabel: "关闭目录",
                    phoneHeightRatio: MiuixAppTokens.directoryPhoneHeightRatio,
                    wideHeightRatio: MiuixAppTokens.directoryWideHeightRatio,
                    bottomInset: bottomInset,
                    onClose: { close() }
                ) {
                    DirectorySheetContent(study: study, workspace: workspace, bottomInset: bottomInset) { item in
                        select(item)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func close() {
        workspace.closeDirectory()
    }

    private func select(_ item: Item) {
        guard let current = store.study else {
            workspace.closeDirectory()
            return
        }
        let targetIndex = current.items.firstIndex(where: { $0.id == item.id })
        workspace.closeDirectory()
        guard item.id != current.current.id, let targetIndex else { return }
        workspace.questionDirection = targetIndex > current.position ? 1 : -1
        Task { await store.openQuestion(bankId: current.bank.id, id: item.id) }
    }
}

@MainActor
private struct DirectorySheetContent: View {
    let study: Study
    @Bindable var workspace: WorkspaceState
    let bottomInset: CGFloat
    let onSelect: (Item) -> Void

    var body: some View {
        let query = workspace.directoryQuery.qnaTrimmed
        let visible = query.isEmpty ? study.items : study.items.filter { $0.question.matches(query) }
        VStack(spacing: MiuixSpacing.cardGap) {
            MiuixSearchField(text: $workspace.directoryQuery, identifier: "directorySearch")
                .padding(.horizontal, MiuixSpacing.pageHorizontal)
            ScrollViewReader { proxy in
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: MiuixSpacing.panelInset) {
                        Color.clear
                            .frame(height: 0)
                            .id("directory-top")
                        if visible.isEmpty {
                            MiuixText("没找到相关题目", style: MiuixTypography.body2, color: MiuixTheme.muted)
                                .padding(MiuixSpacing.cardInsideCompactHorizontal)
                        }
                        ForEach(visible) { item in
                            DirectoryRow(
                                item: item,
                                isCurrent: item.id == study.current.id,
                                detail: query.isEmpty ? "" : item.question.matchDetail(query)
                            ) {
                                onSelect(item)
                            }
                            .id(item.id)
                        }
                    }
                    .padding(.horizontal, MiuixSpacing.pageHorizontal)
                    .padding(.bottom, MiuixSpacing.cardGap)
                }
                .scrollDismissesKeyboard(.interactively)
                .accessibilityIdentifier("directoryList")
                .task {
                    try? await Task.sleep(nanoseconds: 80_000_000)
                    if Task.isCancelled { return }
                    withAnimation(nil) {
                        proxy.scrollTo(study.current.id, anchor: .center)
                    }
                }
                .onChange(of: query) { _, _ in
                    withAnimation(nil) {
                        proxy.scrollTo("directory-top", anchor: .top)
                    }
                }
            }
        }
        .padding(.top, MiuixSpacing.panelInset)
    }
}
