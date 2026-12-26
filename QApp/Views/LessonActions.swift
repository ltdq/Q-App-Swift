import SwiftUI
import QAppCore

/// 学习页操作组：上一题 / 查看讲解↔收起讲解 / 下一题（手机操作胶囊与平板右下浮动工具栏共用）。
@MainActor
struct LessonActions: View {
    @Environment(StudyStore.self) private var store
    let study: Study?
    let workspace: WorkspaceState
    var compact: Bool = true

    private var canGoPrevious: Bool {
        guard let study else { return false }
        return study.position > 0
    }

    private var canGoNext: Bool {
        guard let study else { return false }
        return study.bank.size > 1 && study.items.count > 1
    }

    private var showsExplanation: Bool {
        study?.answer != nil
    }

    private var nextLabel: String {
        guard let study, canGoNext else { return "下一题" }
        return study.position == study.items.count - 1 ? "从头浏览" : "下一题"
    }

    private var centerTitle: String {
        showsExplanation ? "收起讲解" : "查看讲解"
    }

    var body: some View {
        HStack(spacing: 0) {
            Button(action: goPrevious) {
                MiuixIcon(
                    systemName: "chevron.left",
                    size: MiuixIconSizes.toolbar,
                    weight: .semibold,
                    color: canGoPrevious ? MiuixTheme.ink : MiuixTheme.disabledInk
                )
                .frame(width: MiuixSizes.topAppBarButton, height: MiuixSizes.topAppBarButton)
                .contentShape(Rectangle())
            }
            .buttonStyle(MiuixPressableStyle(scale: 0.88, pressedOpacity: 0.55))
            .disabled(!canGoPrevious)
            .accessibilityLabel(Text("上一题"))

            Button(action: toggleExplanation) {
                MiuixText(
                    centerTitle,
                    style: MiuixTextStyle(
                        size: compact ? 15 : MiuixTypography.button.size,
                        weight: .regular,
                        lineHeight: 0
                    ),
                    color: study != nil ? MiuixTheme.ink : MiuixTheme.disabledInk,
                    lineLimit: 1
                )
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .frame(height: MiuixSizes.topAppBarButton)
                .contentShape(Rectangle())
            }
            .buttonStyle(MiuixPressableStyle(scale: 0.97, pressedOpacity: 0.6))
            .disabled(study == nil)
            .accessibilityLabel(Text(centerTitle))

            Button(action: goNext) {
                MiuixIcon(
                    systemName: "chevron.right",
                    size: MiuixIconSizes.toolbar,
                    weight: .semibold,
                    color: canGoNext ? MiuixTheme.ink : MiuixTheme.disabledInk
                )
                .frame(width: MiuixSizes.topAppBarButton, height: MiuixSizes.topAppBarButton)
                .contentShape(Rectangle())
            }
            .buttonStyle(MiuixPressableStyle(scale: 0.88, pressedOpacity: 0.55))
            .disabled(!canGoNext)
            .accessibilityLabel(Text(nextLabel))
        }
        .padding(.horizontal, compact ? 6 : 10)
        .padding(.vertical, 4)
        .frame(height: MiuixAppTokens.phoneActionHeight)
    }

    private func goPrevious() {
        guard let study, study.position > 0 else { return }
        let target = study.position - 1
        workspace.questionDirection = -1
        Task { await store.focus(target) }
    }

    private func goNext() {
        guard let study, study.bank.size > 1, study.items.count > 1 else { return }
        let target = (study.position + 1) % study.items.count
        workspace.questionDirection = target > study.position ? 1 : -1
        Task { await store.focus(target) }
    }

    private func toggleExplanation() {
        guard let study else { return }
        if study.answer == nil {
            Task { await store.respond(-1) }
        } else {
            Task { await store.focus(study.position) }
        }
    }
}
