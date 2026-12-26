import SwiftUI

enum MiuixButtonRole {
    case primary
    case secondary
    case destructive
    case text
}

/// Miuix 图标按钮：44×44 命中区，可选玻璃圆形背景；禁用/按下态由 token 驱动。
struct MiuixIconButton: View {
    let systemName: String
    var label: String?
    var size: CGFloat = MiuixSizes.topAppBarButton
    var iconSize: CGFloat = MiuixIconSizes.large
    var tint: Color = MiuixTheme.ink
    var enabled: Bool = true
    var glass: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MiuixIcon(
                systemName: systemName,
                size: iconSize,
                color: enabled ? tint : MiuixTheme.disabledInk
            )
            .frame(width: size, height: size)
            .background {
                if glass {
                    MiuixGlassCircle(
                        fill: MiuixColors.barFill,
                        material: .ultraThin,
                        elevation: MiuixGlass.float
                    )
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(MiuixPressableStyle(scale: 0.9, pressedOpacity: 0.62))
        .disabled(!enabled)
        .miuixAccessibilityLabel(label)
    }
}

/// Miuix 胶囊/文字按钮：主操作、次操作、危险操作与纯文字操作。
struct MiuixPillButton: View {
    let title: String
    var role: MiuixButtonRole = .primary
    var enabled: Bool = true
    var expands: Bool = false
    var height: CGFloat = MiuixSizes.glassDialogButtonMinHeight
    var horizontalPadding: CGFloat = 20
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MiuixText(
                title,
                style: MiuixTypography.button,
                color: foreground,
                weight: .medium,
                lineLimit: 1
            )
            .padding(.horizontal, role == .text ? min(horizontalPadding, 12) : horizontalPadding)
            .frame(height: height)
            .frame(maxWidth: expands ? .infinity : nil)
            .background {
                Capsule(style: .continuous)
                    .fill(background)
            }
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(MiuixPressableStyle(scale: 0.97, pressedOpacity: 0.82))
        .disabled(!enabled)
    }

    private var background: Color {
        switch role {
        case .primary:
            return enabled ? MiuixColors.primary : MiuixColors.disabledPrimaryButton
        case .secondary:
            return enabled ? MiuixColors.secondaryContainerVariant : MiuixColors.disabledSecondaryVariant
        case .destructive:
            return enabled ? MiuixColors.error : MiuixColors.disabledPrimaryButton
        case .text:
            return .clear
        }
    }

    private var foreground: Color {
        switch role {
        case .primary:
            return enabled ? MiuixColors.onPrimary : MiuixColors.disabledOnPrimaryButton
        case .secondary:
            return enabled ? MiuixColors.onSurface : MiuixColors.disabledOnSecondaryVariant
        case .destructive:
            return enabled ? MiuixColors.onError : MiuixColors.disabledOnPrimaryButton
        case .text:
            return enabled ? MiuixColors.primary : MiuixColors.disabledOnSurface
        }
    }
}

/// 对话框按钮行：等宽两枚按钮，间距来自 token。
struct MiuixDialogButtons<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        HStack(spacing: 10) {
            content
        }
        .padding(.top, 18)
    }
}
