import SwiftUI
import QAppCore

/// 学习页书签菜单：`已有题单`（可展开，列出全部题单并勾选当前题所属）与 `新建题单`。
@MainActor
struct BookmarkMenu: View {
    @Environment(StudyStore.self) private var store
    @Bindable var workspace: WorkspaceState
    let anchor: CGRect
    let containerSize: CGSize
    let topInset: CGFloat
    let bottomInset: CGFloat
    let onDismiss: () -> Void

    var body: some View {
        let lists = store.banks.filter { $0.isList }
        let selectedIds = store.study?.current.listIds ?? []
        let expanded = workspace.bookmarksExpanded && !lists.isEmpty
        let listCount = expanded ? lists.count : 0
        let height = MiuixPopupMetrics.contentPadding * 2
            + MiuixPopupMetrics.itemHeight * CGFloat(2 + listCount)
            + MiuixPopupMetrics.dividerHeight
        MiuixPopup(
            anchor: anchor,
            containerSize: containerSize,
            width: MiuixPopupMetrics.bookmarkMenuWidth,
            height: height,
            horizontalAlignment: .trailing,
            topInset: topInset,
            bottomInset: bottomInset,
            onDismiss: onDismiss
        ) {
            VStack(spacing: 0) {
                MiuixMenuItem(
                    title: "已有题单",
                    enabled: !lists.isEmpty,
                    chevron: expanded ? "chevron.up" : "chevron.right"
                ) {
                    guard !lists.isEmpty else { return }
                    withAnimation(MiuixTheme.spring(MiuixSprings.popup)) {
                        workspace.bookmarksExpanded.toggle()
                    }
                }
                if expanded {
                    ForEach(lists) { list in
                        BookmarkListRow(name: list.name, selected: selectedIds.contains(list.id)) {
                            Task { await store.toggleList(list.id) }
                        }
                    }
                }
                MiuixPopupDivider()
                MiuixMenuItem(title: "新建题单") {
                    onDismiss()
                    workspace.newListDialog = .name(.bookmark)
                }
            }
        }
    }
}

@MainActor
private struct BookmarkListRow: View {
    let name: String
    let selected: Bool
    let onToggle: () -> Void

    var body: some View {
        Button(action: onToggle) {
            HStack(spacing: MiuixSizes.popupItemIconGap) {
                MiuixText(
                    name,
                    style: MiuixTypography.body1,
                    color: selected ? MiuixTheme.accent : MiuixTheme.ink,
                    lineLimit: 1
                )
                Spacer(minLength: 0)
                if selected {
                    MiuixIcon(systemName: "checkmark", size: MiuixIconSizes.small, weight: .semibold, color: MiuixTheme.accent)
                }
            }
            .padding(.horizontal, MiuixSizes.popupItemPaddingHorizontal)
            .frame(height: MiuixPopupMetrics.itemHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MiuixPressableStyle(scale: 0.985, pressedOpacity: 0.65))
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}
