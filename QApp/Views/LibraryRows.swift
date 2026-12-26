import SwiftUI
import QAppCore

/// 题库/题单列表行：名称 + 题数 + 当前勾选；点击选择（空项无效），长按打开管理菜单。
@MainActor
struct BankRow: View {
    let bank: Bank
    let active: Bool
    let onSelect: () -> Void
    let onManage: (CGRect) -> Void
    @State private var rowFrame: CGRect = .zero

    private var titleColor: Color {
        active ? MiuixTheme.accent : MiuixTheme.ink
    }

    var body: some View {
        MiuixCard(
            padding: EdgeInsets(
                top: MiuixSpacing.listRowPaddingVertical,
                leading: MiuixSpacing.listRowPaddingHorizontal,
                bottom: MiuixSpacing.listRowPaddingVertical,
                trailing: MiuixSpacing.listRowPaddingHorizontal
            )
        ) {
            HStack(spacing: MiuixSpacing.panelInset) {
                if bank.isList {
                    MiuixIcon(systemName: "bookmark", size: 18, color: titleColor)
                        .frame(width: MiuixSpacing.optionLabelWidth, height: MiuixSpacing.optionLabelWidth)
                        .accessibilityHidden(true)
                }
                MiuixText(bank.name, style: MiuixTypography.body1, color: titleColor, lineLimit: 1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MiuixText(
                    "\(bank.size) 题",
                    style: MiuixTypography.footnote1,
                    color: active ? MiuixTheme.accent : MiuixTheme.muted,
                    lineLimit: 1
                )
                if active {
                    MiuixIcon(systemName: "checkmark", size: MiuixIconSizes.small, weight: .semibold, color: MiuixTheme.accent)
                        .frame(width: MiuixIconSizes.action, height: MiuixIconSizes.action)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 24)
        }
        .contentShape(RoundedRectangle(cornerRadius: MiuixShape.card, style: .continuous))
        .onTapGesture {
            if bank.size > 0 { onSelect() }
        }
        .onLongPressGesture(minimumDuration: 0.45) {
            onManage(rowFrame)
        }
        .background {
            MiuixFrameReporter(space: WorkspaceState.spaceName) { frame in
                rowFrame = frame
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(active ? [.isButton, .isSelected] : [.isButton])
        .accessibilityAction {
            if bank.size > 0 { onSelect() }
        }
        .accessibilityAction(named: Text(bank.isList ? "管理题单" : "管理题库")) {
            onManage(rowFrame)
        }
    }
}

/// 题目搜索结果行：题型/主题 + 来源、题干预览（最多 2 行）与匹配详情；当前题带浅色高亮。
@MainActor
struct SearchResultRow: View {
    let hit: SearchHit
    let source: String
    let current: Bool
    let onOpen: () -> Void

    private var headingLine: String {
        source.isEmpty ? hit.heading : "\(hit.heading) · \(source)"
    }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 4) {
                MiuixText(
                    headingLine,
                    style: MiuixTypography.footnote1,
                    color: current ? MiuixTheme.accent : MiuixTheme.muted,
                    lineLimit: 1
                )
                RichText(source: hit.stem, fontSize: MiuixTypography.body1.size, lineLimit: 2)
                if !hit.detail.isEmpty {
                    MiuixText(hit.detail, style: MiuixTypography.body2, color: MiuixTheme.muted, lineLimit: 2)
                }
            }
            .padding(.horizontal, MiuixSpacing.listRowPaddingHorizontal)
            .padding(.vertical, MiuixSpacing.panelInset)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if current {
                    RoundedRectangle(cornerRadius: MiuixShape.plainCard, style: .continuous)
                        .fill(MiuixColors.navigationIndicatorFill)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: MiuixShape.plainCard, style: .continuous))
        }
        .buttonStyle(MiuixPressableStyle(scale: 0.99, pressedOpacity: 0.78))
    }
}

/// 列表内无结果提示（不是空库占位）。
@MainActor
struct LibraryHint: View {
    let text: String

    var body: some View {
        MiuixText(text, style: MiuixTypography.body2, color: MiuixTheme.muted)
            .padding(.horizontal, MiuixSpacing.listRowPaddingHorizontal)
            .padding(.vertical, MiuixSpacing.cardGap)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 题目目录行：heading + 当前标签、题干 2 行、可选匹配详情。
@MainActor
struct DirectoryRow: View {
    let item: Item
    let isCurrent: Bool
    let detail: String
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: MiuixSpacing.listRowGap) {
                    MiuixText(item.question.heading, style: MiuixTypography.footnote1, color: MiuixTheme.accent, lineLimit: 1)
                    Spacer(minLength: MiuixSpacing.listRowGap)
                    if isCurrent {
                        MiuixText("当前", style: MiuixTypography.footnote1, color: MiuixTheme.muted)
                    }
                }
                RichText(source: item.question.stem, fontSize: MiuixTypography.body1.size, lineLimit: 2)
                if !detail.isEmpty {
                    MiuixText(detail, style: MiuixTypography.body2, color: MiuixTheme.muted, lineLimit: 2)
                }
            }
            .padding(.horizontal, MiuixSpacing.listRowPaddingHorizontal)
            .padding(.vertical, MiuixSpacing.cardGap)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                MiuixGlassBackground(
                    radius: MiuixShape.card,
                    fill: MiuixColors.cardFill,
                    material: .ultraThin,
                    elevation: MiuixGlass.low
                )
            }
            .contentShape(RoundedRectangle(cornerRadius: MiuixShape.card, style: .continuous))
        }
        .buttonStyle(MiuixPressableStyle(scale: 0.992, pressedOpacity: 0.82))
    }
}

/// 创建题单弹层中的题目行：heading · 来源、题干预览（2 行）、匹配详情与右侧复选圆点。
@MainActor
struct PickerRow: View {
    let item: Item
    let source: String
    let query: String
    let checked: Bool
    let onToggle: () -> Void

    private var detail: String {
        query.isEmpty ? "" : item.question.matchDetail(query)
    }

    var body: some View {
        Button(action: onToggle) {
            HStack(alignment: .center, spacing: MiuixSpacing.cardGap) {
                VStack(alignment: .leading, spacing: 4) {
                    MiuixText(
                        "\(item.question.heading) · \(source)",
                        style: MiuixTypography.footnote1,
                        color: MiuixTheme.muted,
                        lineLimit: 1
                    )
                    RichText(source: item.question.stem, fontSize: MiuixTypography.body1.size, lineLimit: 2)
                    if !detail.isEmpty {
                        MiuixText(detail, style: MiuixTypography.body2, color: MiuixTheme.muted, lineLimit: 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                MiuixCheckbox(isOn: checked)
            }
            .padding(.horizontal, MiuixSpacing.cardGap)
            .padding(.vertical, MiuixSpacing.listRowGap)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MiuixPressableStyle(scale: 0.995, pressedOpacity: 0.8))
        .accessibilityIdentifier("pick:\(item.id.description)")
        .accessibilityAddTraits(checked ? [.isSelected] : [])
    }
}
