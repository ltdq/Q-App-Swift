import SwiftUI

/// Miuix 设计语言在业务层的语义入口：颜色、字阶、图标与动效全部来自生成的 canonical token。
enum MiuixTheme {
    static let ink = MiuixColors.onSurface
    static let muted = MiuixColors.onSurfaceVariantSummary
    static let accent = MiuixColors.primary
    static let error = MiuixColors.error
    static let surface = MiuixColors.surface
    static let disabledInk = MiuixColors.disabledOnSurface

    static let explanationTitle = MiuixTextStyle(
        size: MiuixAppTokens.explanationTitleFontSize,
        weight: .medium,
        lineHeight: 0
    )

    /// 手机页面底部留白：底栏高度 + 上下内边距 + 卡片间距，保证最后一行不被底栏遮住。
    static let phoneBarClearance: CGFloat =
        MiuixAppTokens.phoneActionHeight + MiuixAppTokens.phoneBarVertical * 2 + MiuixSpacing.cardGap * 2
    static let phoneToastLift: CGFloat =
        MiuixAppTokens.phoneActionHeight + MiuixAppTokens.phoneBarVertical + MiuixSpacing.cardGap
    static let tabletToastLift: CGFloat =
        MiuixAppTokens.phoneActionHeight + MiuixAppTokens.sidePanelMargin + MiuixSpacing.cardGap

    static func spring(_ spring: MiuixSpring) -> Animation {
        .spring(response: spring.response, dampingFraction: spring.damping)
    }

    static func font(_ style: MiuixTextStyle, weight: Font.Weight? = nil) -> Font {
        .system(size: style.size, weight: weight ?? style.weight)
    }

    /// `MiuixTypography.paragraph` 的 lineHeight 按 1.2 倍字号给出，换算成 SwiftUI 额外行距。
    static func lineSpacing(_ style: MiuixTextStyle) -> CGFloat {
        guard style.lineHeight > 0 else { return 0 }
        return max(0, style.lineHeight - style.size * 1.2)
    }
}

/// SF Symbols 的统一封装：业务视图不直接写字号/颜色。
struct MiuixIcon: View {
    let systemName: String
    var size: CGFloat = MiuixIconSizes.medium
    var weight: Font.Weight = .medium
    var color: Color = MiuixTheme.ink

    init(
        systemName: String,
        size: CGFloat = MiuixIconSizes.medium,
        weight: Font.Weight = .medium,
        color: Color = MiuixTheme.ink
    ) {
        self.systemName = systemName
        self.size = size
        self.weight = weight
        self.color = color
    }

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: size, weight: weight))
            .foregroundStyle(color)
    }
}

/// 图标尺寸档位（与 Miuix token 中的导航/弹层图标尺寸对齐，业务层只引用语义档位）。
enum MiuixIconSizes {
    static let tiny: CGFloat = 13
    static let small: CGFloat = 15
    static let medium: CGFloat = 19
    static let large: CGFloat = 21
    static let action: CGFloat = 20
    static let toolbar: CGFloat = 18
    static let add: CGFloat = 26
    static let tab: CGFloat = MiuixSizes.navigationBarIcon
    static let empty: CGFloat = 48
}

/// Miuix 文本：字阶、颜色、行距、行数与可选文本选择。所有业务文本都经由此组件或 RichText。
struct MiuixText: View {
    private let text: String
    private let style: MiuixTextStyle
    private let color: Color
    private let weight: Font.Weight?
    private let lineLimit: Int?
    private let selectable: Bool

    init(
        _ text: String,
        style: MiuixTextStyle = MiuixTypography.body1,
        color: Color = MiuixTheme.ink,
        weight: Font.Weight? = nil,
        lineLimit: Int? = nil,
        selectable: Bool = false
    ) {
        self.text = text
        self.style = style
        self.color = color
        self.weight = weight
        self.lineLimit = lineLimit
        self.selectable = selectable
    }

    var body: some View {
        Text(text)
            .font(.system(size: style.size, weight: weight ?? style.weight))
            .foregroundStyle(color)
            .lineSpacing(MiuixTheme.lineSpacing(style))
            .lineLimit(lineLimit)
            .truncationMode(.tail)
            .multilineTextAlignment(.leading)
            .modifier(MiuixSelectableTextModifier(enabled: selectable))
    }
}

/// 只在需要时开启系统文本选择（避免依赖 `.enabled`/`.disabled` 的具体类型推断）。
struct MiuixSelectableTextModifier: ViewModifier {
    let enabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.textSelection(.enabled)
        } else {
            content
        }
    }
}

extension View {
    /// 可选的无障碍标签/值/标识快捷方式；空值时保持默认行为。
    @ViewBuilder
    func miuixAccessibilityLabel(_ label: String?) -> some View {
        if let label, !label.isEmpty {
            accessibilityLabel(Text(label))
        } else {
            self
        }
    }

    @ViewBuilder
    func miuixAccessibilityValue(_ value: String?) -> some View {
        if let value, !value.isEmpty {
            accessibilityValue(Text(value))
        } else {
            self
        }
    }

    @ViewBuilder
    func miuixAccessibilityIdentifier(_ identifier: String?) -> some View {
        if let identifier, !identifier.isEmpty {
            accessibilityIdentifier(identifier)
        } else {
            self
        }
    }

    @ViewBuilder
    func miuixHidden(_ hidden: Bool) -> some View {
        if hidden {
            self.hidden()
        } else {
            self
        }
    }
}

/// 把子视图的坐标（相对命名空间 `space`）回报给调用方；用于浮层锚定。
struct MiuixFrameReporter: View {
    let space: String
    let report: (CGRect) -> Void

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .named(space))
            Color.clear
                .onAppear { report(frame) }
                .onChange(of: frame) { _, newFrame in report(newFrame) }
        }
    }
}
