import SwiftUI

/// Miuix 卡片：连续圆角、玻璃填充、细描边、低阴影；可选的 `action` 会启用按下态。
struct MiuixCard<Content: View>: View {
    private let padding: EdgeInsets
    private let radius: CGFloat
    private let action: (() -> Void)?
    private let content: Content

    init(
        padding: EdgeInsets = EdgeInsets(
            top: MiuixSpacing.cardPaddingTop,
            leading: MiuixSpacing.cardPaddingHorizontal,
            bottom: MiuixSpacing.cardPaddingBottom,
            trailing: MiuixSpacing.cardPaddingHorizontal
        ),
        radius: CGFloat = MiuixShape.card,
        action: (() -> Void)? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.padding = padding
        self.radius = radius
        self.action = action
        self.content = content()
    }

    var body: some View {
        Group {
            if let action {
                Button(action: action) {
                    cardBody
                }
                .buttonStyle(
                    MiuixPressableStyle(scale: 0.985, pressedOpacity: 0.92, pressedFill: true, radius: radius)
                )
            } else {
                cardBody
            }
        }
    }

    private var cardBody: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                MiuixGlassBackground(
                    radius: radius,
                    fill: MiuixColors.cardFill,
                    material: .ultraThin,
                    elevation: MiuixGlass.low
                )
            }
    }
}
