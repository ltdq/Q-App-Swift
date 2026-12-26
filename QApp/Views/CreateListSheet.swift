import SwiftUI
import QAppCore

/// 创建题单（带选题）：名称、搜索、全选/取消全选（仅作用于匹配项）、已选 N 题、创建（名称非空才可用）。
/// 题目只来自当前 study；创建后不切换 active bank，也不自动选中新题单。
@MainActor
struct CreateListSheet: View {
    let study: Study
    @Bindable var workspace: WorkspaceState
    let bottomInset: CGFloat
    let onClose: () -> Void
    let onCreate: (String, [QID]) -> Void

    @State private var name = ""
    @State private var query = ""
    @State private var selected: Set<QID> = []

    private var trimmedQuery: String {
        query.qnaTrimmed
    }

    private var matches: [Item] {
        trimmedQuery.isEmpty ? study.items : study.items.filter { $0.question.matches(trimmedQuery) }
    }

    private var canCreate: Bool {
        !name.qnaTrimmed.isEmpty
    }

    var body: some View {
        let items = matches
        let allSelected = !items.isEmpty && items.allSatisfy { selected.contains($0.id) }
        MiuixSheet(
            title: "创建题单",
            closeLabel: "关闭创建题单",
            phoneHeightRatio: MiuixAppTokens.sheetPhoneHeightRatio,
            wideHeightRatio: MiuixAppTokens.sheetPhoneHeightRatio,
            bottomInset: bottomInset,
            onClose: onClose
        ) {
            VStack(spacing: MiuixSpacing.listRowGap) {
                MiuixTextField(label: "题单名称", text: $name, identifier: "listName")
                MiuixText("选择题目", style: MiuixTypography.body2, color: MiuixTheme.muted)
                    .padding(.leading, 12)
                    .padding(.top, 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MiuixSearchField(text: $query, identifier: "listSearch")
                HStack(spacing: MiuixSpacing.listRowGap) {
                    MiuixPillButton(
                        title: allSelected ? "取消全选" : "全选",
                        role: .text,
                        enabled: !items.isEmpty,
                        height: MiuixSizes.popupItemMinHeight,
                        horizontalPadding: 12
                    ) {
                        toggleAll(items: items, allSelected: allSelected)
                    }
                    MiuixText("已选 \(selected.count) 题", style: MiuixTypography.body2, color: MiuixTheme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    MiuixPillButton(
                        title: "创建",
                        role: .primary,
                        enabled: canCreate,
                        height: MiuixSizes.popupItemMinHeight,
                        horizontalPadding: 22,
                        action: create
                    )
                }
                ScrollView(.vertical) {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        if items.isEmpty {
                            MiuixText("没找到相关题目", style: MiuixTypography.body2, color: MiuixTheme.muted)
                                .padding(14)
                        }
                        ForEach(items) { item in
                            PickerRow(
                                item: item,
                                source: study.bank.name,
                                query: trimmedQuery,
                                checked: selected.contains(item.id)
                            ) {
                                toggle(item.id)
                            }
                        }
                    }
                    .padding(.bottom, 12)
                }
                .id(trimmedQuery)
                .scrollDismissesKeyboard(.interactively)
            }
            .padding(.horizontal, MiuixSpacing.pageHorizontal)
            .padding(.top, 4)
        }
    }

    private func toggle(_ id: QID) {
        if selected.contains(id) {
            selected.remove(id)
        } else {
            selected.insert(id)
        }
    }

    private func toggleAll(items: [Item], allSelected: Bool) {
        for item in items {
            if allSelected {
                selected.remove(item.id)
            } else {
                selected.insert(item.id)
            }
        }
    }

    private func create() {
        guard canCreate else { return }
        onCreate(name, Array(selected))
    }
}
