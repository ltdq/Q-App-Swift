import SwiftUI
import QAppCore

/// 学习页（Edge-to-Edge）：页面表面与滚动区铺满整屏，顶栏作为半透明玻璃层覆盖在状态栏 + 导航栏高度上，
/// 内容通过 `topInset` + 顶栏高度下移，并留出底部安全区与操作栏空间；滚动时卡片从顶栏下方穿过。
/// 切题与 Kotlin `AnimatedContent` 对齐：新旧内容同时整宽反向平行滑动（无覆盖/淡出），弹簧 `MiuixSprings.question`。
@MainActor
struct StudyPage: View {
    @Environment(StudyStore.self) private var store
    let study: Study
    let workspace: WorkspaceState
    let titleLeading: CGFloat
    let contentLeading: CGFloat
    let contentTrailing: CGFloat
    let topInset: CGFloat
    let bottomInset: CGFloat
    let onBookmark: (CGRect) -> Void
    let onDirectory: () -> Void

    @State private var bookmarkFrame: CGRect = .zero

    var body: some View {
        ZStack(alignment: .top) {
            ZStack(alignment: .top) {
                ScrollView(.vertical) {
                    questionPage
                }
                .id(study.current.id)
                .transition(questionTransition)
            }
            .animation(MiuixTheme.spring(MiuixSprings.question), value: study.current.id)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            topBar
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background {
            MiuixTheme.surface.ignoresSafeArea()
        }
    }

    /// 平行整宽切题：前进（direction > 0）新页自右侧滑入、旧页向左滑出；后退反向。
    /// 手机从题库页选择/打开搜索结果时由外层页面滑动接管（`suppressQuestionSlide`），此处瞬切避免叠加两层滑动。
    private var questionTransition: AnyTransition {
        guard !workspace.suppressQuestionSlide else { return .identity }
        if workspace.questionDirection >= 0 {
            return .asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))
        }
        return .asymmetric(insertion: .move(edge: .leading), removal: .move(edge: .trailing))
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            Color.clear
                .frame(height: topInset)
            HStack(spacing: MiuixSpacing.listRowGap) {
                MiuixText(study.bank.name, style: MiuixTypography.title3, weight: .medium, lineLimit: 1)
                    .padding(.leading, titleLeading)
                    .accessibilityAddTraits(.isHeader)
                    .layoutPriority(1)
                Spacer(minLength: MiuixSpacing.listRowGap)
                Button {
                    onBookmark(bookmarkFrame)
                } label: {
                    MiuixIcon(
                        systemName: study.current.saved ? "bookmark.fill" : "bookmark",
                        size: MiuixIconSizes.large,
                        color: study.current.saved ? MiuixTheme.accent : MiuixTheme.ink
                    )
                    .frame(width: MiuixSizes.topAppBarButton, height: MiuixSizes.topAppBarButton)
                    .contentShape(Rectangle())
                }
                .buttonStyle(MiuixPressableStyle(scale: 0.9, pressedOpacity: 0.6))
                .accessibilityLabel(Text(study.current.saved ? "管理收藏" : "收藏本题"))
                .background {
                    MiuixFrameReporter(space: WorkspaceState.spaceName) { frame in
                        bookmarkFrame = frame
                    }
                }
                Button(action: onDirectory) {
                    MiuixIcon(systemName: "square.grid.2x2", size: MiuixIconSizes.large, color: MiuixTheme.ink)
                        .frame(width: MiuixSizes.topAppBarButton, height: MiuixSizes.topAppBarButton)
                        .contentShape(Rectangle())
                }
                .buttonStyle(MiuixPressableStyle(scale: 0.9, pressedOpacity: 0.6))
                .accessibilityLabel(Text("题目目录"))
            }
            .padding(.trailing, contentTrailing + MiuixSizes.topAppBarHorizontalPadding)
            .frame(height: MiuixAppTokens.phoneNavigationHeight)
        }
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                // 顶栏对齐原厂 actionBarMask（比 puredThin 更重）；SwiftUI 用 .thinMaterial 近似。
                Rectangle().fill(.thinMaterial)
                Rectangle().fill(MiuixColors.barFill)
            }
            // 只让顶栏背景延伸进状态栏区域；标题与按钮仍在安全区内。
            .ignoresSafeArea(edges: .top)
        }
        .overlay(alignment: .bottom) {
            MiuixDivider()
        }
    }

    private var questionPage: some View {
        VStack(alignment: .leading, spacing: MiuixSpacing.cardGap) {
            QuestionCard(question: study.current.question)
            OptionsCard(question: study.current.question, answer: study.answer) { index in
                guard study.answer == nil else { return }
                Task { await store.respond(index) }
            }
            if let answer = study.answer {
                ExplanationCard(question: study.current.question, answer: answer)
                    .transition(.opacity)
            }
        }
        .animation(MiuixTheme.spring(MiuixSprings.standard), value: study.answer)
        .frame(maxWidth: MiuixAppTokens.bodyMaxWidth, alignment: .leading)
        .padding(.horizontal, MiuixSpacing.pageHorizontal)
        .padding(.top, topInset + MiuixAppTokens.phoneNavigationHeight + MiuixSpacing.listRowGap)
        .padding(.bottom, bottomInset + MiuixTheme.phoneBarClearance)
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.leading, contentLeading)
        .padding(.trailing, contentTrailing)
    }
}

@MainActor
private struct QuestionCard: View {
    let question: Question

    var body: some View {
        MiuixCard(
            padding: EdgeInsets(
                top: MiuixSpacing.cardPaddingTop,
                leading: MiuixSpacing.cardPaddingHorizontal,
                bottom: MiuixSpacing.cardPaddingBottom,
                trailing: MiuixSpacing.cardPaddingHorizontal
            )
        ) {
            VStack(alignment: .leading, spacing: 10) {
                MiuixText(question.heading, style: MiuixTypography.body2, color: MiuixTheme.accent, weight: .medium)
                RichText(source: question.stem, fontSize: MiuixAppTokens.questionStemFontSize)
            }
        }
    }
}

@MainActor
private struct OptionsCard: View {
    let question: Question
    let answer: Int?
    let onSelect: (Int) -> Void

    var body: some View {
        MiuixCard(
            padding: EdgeInsets(
                top: 0,
                leading: MiuixSpacing.cardInsideCompactHorizontal,
                bottom: 0,
                trailing: MiuixSpacing.cardInsideCompactHorizontal
            )
        ) {
            VStack(spacing: 0) {
                ForEach(Array(question.options.indices), id: \.self) { index in
                    if index > 0 {
                        MiuixDivider()
                    }
                    OptionRow(
                        letter: qnaLetter(index),
                        option: question.options[index],
                        index: index,
                        answer: answer,
                        onSelect: onSelect
                    )
                }
            }
        }
    }
}

@MainActor
private struct OptionRow: View {
    let letter: String
    let option: Option
    let index: Int
    let answer: Int?
    let onSelect: (Int) -> Void

    private var isCorrect: Bool {
        option.correct && answer != nil
    }

    private var isWrongChoice: Bool {
        answer == index && !option.correct
    }

    private var tone: Color {
        if isCorrect { return MiuixTheme.accent }
        if isWrongChoice { return MiuixTheme.error }
        return MiuixTheme.ink
    }

    private var accessibilityValue: String? {
        if isCorrect { return "正确答案" }
        if isWrongChoice { return "你的选择" }
        return nil
    }

    var body: some View {
        Button {
            guard answer == nil else { return }
            onSelect(index)
        } label: {
            HStack(alignment: .center, spacing: 12) {
                MiuixText(
                    letter,
                    style: MiuixTypography.body1,
                    color: (isCorrect || isWrongChoice) ? tone : MiuixTheme.muted,
                    weight: .medium
                )
                .frame(width: MiuixSpacing.optionLabelWidth, alignment: .leading)
                RichText(source: option.text, color: tone, fontSize: MiuixAppTokens.optionFontSize)
                    .frame(maxWidth: .infinity, alignment: .leading)
                trailingIndicator
            }
            .padding(.vertical, 14)
            .frame(minHeight: MiuixSpacing.optionRowMinHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(MiuixPressableStyle(scale: 0.995, pressedOpacity: 0.72))
        .disabled(answer != nil)
        .miuixAccessibilityValue(accessibilityValue)
        .accessibilityAddTraits(isCorrect ? [.isSelected] : [])
    }

    @ViewBuilder
    private var trailingIndicator: some View {
        if isWrongChoice {
            MiuixIcon(systemName: "xmark", size: MiuixIconSizes.small, weight: .semibold, color: MiuixTheme.error)
                .frame(width: 22, height: 22)
        } else {
            MiuixRadio(
                isOn: isCorrect,
                tone: isCorrect ? MiuixTheme.accent : MiuixColors.onSurfaceVariantActions
            )
        }
    }
}

@MainActor
private struct ExplanationCard: View {
    let question: Question
    let answer: Int

    private var title: String {
        let correctIndex = question.options.firstIndex(where: { $0.correct }) ?? 0
        let correctLetter = qnaLetter(correctIndex)
        if answer == -1 { return "答案 \(correctLetter)" }
        if answer == correctIndex { return "答对了，答案是 \(correctLetter)" }
        return "你选了 \(qnaLetter(answer))，答案是 \(correctLetter)"
    }

    var body: some View {
        MiuixCard(
            padding: EdgeInsets(
                top: MiuixSpacing.explanationPadding,
                leading: MiuixSpacing.explanationPadding,
                bottom: MiuixSpacing.explanationPadding,
                trailing: MiuixSpacing.explanationPadding
            )
        ) {
            VStack(alignment: .leading, spacing: MiuixSpacing.explanationGap) {
                MiuixText(title, style: MiuixTheme.explanationTitle, color: MiuixTheme.accent)
                    .accessibilityAddTraits(.isHeader)
                if !question.analysis.isBlank {
                    RichText(source: question.analysis, fontSize: MiuixTypography.main.size, selectable: true)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("explanation")
    }
}
