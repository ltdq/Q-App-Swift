import SwiftUI

/// Miuix 对话框：遮罩 + 32 圆角玻璃面板 + 标题/说明/内容（通常是输入框与按钮行）。
struct MiuixDialog<Content: View>: View {
    let title: String
    var summary: String?
    /// 底部安全区/键盘占位；面板在可用区域内居中，不压住 home indicator 或键盘。
    var bottomInset: CGFloat = 0
    let onDismiss: () -> Void
    private let content: Content

    init(
        title: String,
        summary: String? = nil,
        bottomInset: CGFloat = 0,
        onDismiss: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.summary = summary
        self.bottomInset = bottomInset
        self.onDismiss = onDismiss
        self.content = content()
    }

    var body: some View {
        ZStack {
            MiuixColors.scrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { onDismiss() }
            VStack(alignment: .leading, spacing: 0) {
                MiuixText(title, style: MiuixTypography.title3, weight: .medium)
                    .fixedSize(horizontal: false, vertical: true)
                if let summary {
                    MiuixText(summary, style: MiuixTypography.body2, color: MiuixTheme.muted)
                        .padding(.top, 8)
                        .fixedSize(horizontal: false, vertical: true)
                }
                content
            }
            .padding(MiuixSpacing.dialogHorizontal)
            .frame(maxWidth: MiuixSizes.dialogMaxWidth)
            .background {
                MiuixGlassBackground(
                    radius: MiuixShape.dialog,
                    fill: MiuixColors.dialogFill,
                    material: .regular,
                    elevation: MiuixGlass.regular
                )
            }
            .padding(.horizontal, MiuixSpacing.dialogHorizontal)
            .padding(.bottom, bottomInset)
            .transition(.opacity.combined(with: .scale(scale: 0.94)))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Miuix 底部弹层：遮罩、拖拽条、标题 + 关闭按钮、顶部大圆角玻璃面板。
/// 手机铺满宽度，宽屏居中约 70% 宽（不超过 `directoryMaxWidth`）；高度按比例 token。
struct MiuixSheet<Content: View>: View {
    let title: String
    let closeLabel: String
    let phoneHeightRatio: CGFloat
    let wideHeightRatio: CGFloat
    /// 屏幕底部安全区（home indicator）；弹层背景仍铺到屏幕底边，内容与按钮在其上方。
    let bottomInset: CGFloat
    let onClose: () -> Void
    private let content: Content

    init(
        title: String,
        closeLabel: String,
        phoneHeightRatio: CGFloat,
        wideHeightRatio: CGFloat,
        bottomInset: CGFloat = 0,
        onClose: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.closeLabel = closeLabel
        self.phoneHeightRatio = phoneHeightRatio
        self.wideHeightRatio = wideHeightRatio
        self.bottomInset = bottomInset
        self.onClose = onClose
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            let wide = proxy.size.width >= MiuixAppTokens.wideBreakpoint
            let ratio = wide ? wideHeightRatio : phoneHeightRatio
            let sheetWidth = wide
                ? min(proxy.size.width * 0.7, MiuixAppTokens.directoryMaxWidth)
                : proxy.size.width
            let sheetHeight = proxy.size.height * ratio
            let shape = UnevenRoundedRectangle(
                topLeadingRadius: MiuixShape.bottomSheet,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: MiuixShape.bottomSheet,
                style: .continuous
            )
            ZStack(alignment: .bottom) {
                MiuixColors.scrim
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { onClose() }
                VStack(spacing: 0) {
                    Capsule(style: .continuous)
                        .fill(MiuixColors.onSurfaceVariantActions)
                        .frame(width: 40, height: 5)
                        .padding(.top, 8)
                    HStack(spacing: MiuixSpacing.listRowGap) {
                        MiuixText(title, style: MiuixTypography.title3, weight: .medium, lineLimit: 1)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: MiuixSpacing.listRowGap)
                        MiuixIconButton(
                            systemName: "xmark",
                            label: closeLabel,
                            size: MiuixAppTokens.sheetHeaderButtonSize,
                            iconSize: MiuixIconSizes.toolbar,
                            glass: true,
                            action: onClose
                        )
                    }
                    .padding(.leading, 24)
                    .padding(.trailing, 12)
                    .padding(.top, 2)
                    .padding(.bottom, 6)
                    content
                }
                .padding(.bottom, bottomInset)
                .frame(width: sheetWidth, height: sheetHeight, alignment: .top)
                .background {
                    MiuixGlassSurface(
                        shape: shape,
                        fill: MiuixColors.sheetFill,
                        material: .regular,
                        elevation: MiuixGlass.sheet
                    )
                }
                .background {
                    // 弹层背景延伸到 home indicator 区域（仅背景，不遮挡可点内容）。
                    MiuixColors.sheetFill.ignoresSafeArea(edges: .bottom)
                }
                .frame(maxWidth: .infinity, alignment: .bottom)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
    }
}

enum MiuixPopupHorizontalAlignment {
    case leading
    case trailing
}

/// Miuix 弹出菜单：锚定在 `anchor`（工作区坐标系）；优先向下 16pt 展开，空间不足自动向上翻转。
struct MiuixPopup<Content: View>: View {
    let anchor: CGRect
    let containerSize: CGSize
    let width: CGFloat
    let height: CGFloat
    var horizontalAlignment: MiuixPopupHorizontalAlignment = .leading
    var gap: CGFloat = 16
    /// 容器顶部/底部安全区（状态栏/home indicator），浮层不进入这些区域。
    var topInset: CGFloat = 0
    var bottomInset: CGFloat = 0
    let onDismiss: () -> Void
    private let content: Content

    init(
        anchor: CGRect,
        containerSize: CGSize,
        width: CGFloat,
        height: CGFloat,
        horizontalAlignment: MiuixPopupHorizontalAlignment = .leading,
        gap: CGFloat = 16,
        topInset: CGFloat = 0,
        bottomInset: CGFloat = 0,
        onDismiss: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.anchor = anchor
        self.containerSize = containerSize
        self.width = width
        self.height = height
        self.horizontalAlignment = horizontalAlignment
        self.gap = gap
        self.topInset = topInset
        self.bottomInset = bottomInset
        self.onDismiss = onDismiss
        self.content = content()
    }

    var body: some View {
        let margin = MiuixSizes.popupSafeMargin
        let rawX: CGFloat = horizontalAlignment == .leading ? anchor.minX : anchor.maxX - width
        let maxX = max(margin, containerSize.width - width - margin)
        let x = min(max(rawX, margin), maxX)
        let minY = topInset + margin
        let maxY = containerSize.height - bottomInset - margin
        let below = anchor.maxY + gap
        let above = anchor.minY - gap - height
        let fitsBelow = below + height <= maxY
        let y = fitsBelow ? below : max(topInset, min(above, maxY - height))
        ZStack(alignment: .topLeading) {
            Color.clear
                .contentShape(Rectangle())
                .frame(width: containerSize.width, height: containerSize.height)
                .onTapGesture { onDismiss() }
            content
                .frame(width: width, alignment: .leading)
                .background {
                    MiuixGlassSurface(
                        shape: RoundedRectangle(cornerRadius: MiuixShape.popup, style: .continuous),
                        fill: MiuixColors.dialogFill,
                        material: .regular,
                        elevation: MiuixGlass.regular
                    )
                }
                .offset(x: x, y: y)
        }
        .frame(width: containerSize.width, height: containerSize.height, alignment: .topLeading)
    }
}

/// 弹出菜单度量：与 token 对齐，供菜单视图推导自身高度（翻转判定用）。
enum MiuixPopupMetrics {
    static let itemHeight: CGFloat = 48
    static let dividerHeight: CGFloat = MiuixSizes.popupDividerThickness + MiuixSizes.popupDividerPaddingVertical * 2
    static let contentPadding: CGFloat = MiuixSizes.popupContentPaddingVertical
    static let bankMenuWidth: CGFloat = 224
    static let bookmarkMenuWidth: CGFloat = 228
}

/// 弹出菜单项：可选前置图标、右侧 chevron/勾选、禁用与危险色。
struct MiuixMenuItem: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = MiuixTheme.ink
    var enabled: Bool = true
    var chevron: String? = nil
    var showsCheckmark: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: MiuixSizes.popupItemIconGap) {
                if let systemImage {
                    MiuixIcon(
                        systemName: systemImage,
                        size: MiuixIconSizes.medium,
                        color: enabled ? tint : MiuixTheme.disabledInk
                    )
                    .frame(width: MiuixSizes.popupItemIconSize, height: MiuixSizes.popupItemIconSize)
                }
                MiuixText(title, style: MiuixTypography.body1, color: enabled ? tint : MiuixTheme.disabledInk, lineLimit: 1)
                Spacer(minLength: 0)
                if let chevron {
                    MiuixIcon(
                        systemName: chevron,
                        size: MiuixIconSizes.tiny,
                        weight: .semibold,
                        color: enabled ? MiuixTheme.muted : MiuixTheme.disabledInk
                    )
                    .frame(width: MiuixSizes.popupItemArrowSize, height: MiuixSizes.popupItemArrowSize)
                }
                if showsCheckmark {
                    MiuixIcon(systemName: "checkmark", size: MiuixIconSizes.small, weight: .semibold, color: MiuixTheme.accent)
                }
            }
            .padding(.horizontal, MiuixSizes.popupItemPaddingHorizontal)
            .frame(height: MiuixPopupMetrics.itemHeight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(MiuixPressableStyle(scale: 0.985, pressedOpacity: 0.65))
        .disabled(!enabled)
    }
}

/// 弹出菜单分组分割线。
struct MiuixPopupDivider: View {
    var body: some View {
        MiuixDivider()
            .padding(.horizontal, MiuixSizes.popupDividerPaddingHorizontal)
            .padding(.vertical, MiuixSizes.popupDividerPaddingVertical)
            .frame(height: MiuixPopupMetrics.dividerHeight)
    }
}

/// Miuix toast：底部悬浮玻璃提示。
struct MiuixToast: View {
    let text: String

    var body: some View {
        MiuixText(text, style: MiuixTypography.body2, weight: .medium, lineLimit: 2)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background {
                MiuixGlassBackground(
                    radius: MiuixShape.plainCard,
                    fill: MiuixColors.dialogFill,
                    material: .regular,
                    elevation: MiuixGlass.float
                )
            }
            .accessibilityIdentifier("toast")
    }
}

/// Miuix 侧栏面板：展开为 28 圆角玻璃竖栏，收起为左上角 44 圆形按钮；内容在收放时裁剪淡出。
struct MiuixSidePanel<Content: View>: View {
    let expanded: Bool
    let width: CGFloat
    let height: CGFloat
    let onToggle: () -> Void
    private let content: Content

    init(
        expanded: Bool,
        width: CGFloat,
        height: CGFloat,
        onToggle: @escaping () -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.expanded = expanded
        self.width = width
        self.height = height
        self.onToggle = onToggle
        self.content = content()
    }

    var body: some View {
        let size = MiuixAppTokens.sidePanelCollapsedSize
        let panelWidth = expanded ? width : size
        let panelHeight = expanded ? height : size
        let corner = expanded ? MiuixAppTokens.sidePanelCorner : MiuixShape.navigationRailCollapsed
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack(alignment: .topLeading) {
            MiuixGlassSurface(
                shape: shape,
                fill: MiuixColors.barFill,
                material: .regular,
                elevation: MiuixGlass.regular
            )
            .frame(width: panelWidth, height: panelHeight)
            ZStack(alignment: .topLeading) {
                content
                    .padding(.horizontal, MiuixSpacing.panelInset)
                    .frame(width: width, height: max(height - MiuixAppTokens.sidePanelContentTop, 0), alignment: .topLeading)
                    .padding(.top, MiuixAppTokens.sidePanelContentTop)
                    .opacity(expanded ? 1 : 0)
                    .allowsHitTesting(expanded)
                    .accessibilityHidden(!expanded)
            }
            .frame(width: panelWidth, height: panelHeight, alignment: .topLeading)
            .clipShape(shape)
            MiuixIconButton(
                systemName: "sidebar.left",
                label: expanded ? "收起侧栏" : "打开题库",
                size: size,
                iconSize: MiuixIconSizes.large,
                action: onToggle
            )
            .padding(.leading, expanded ? 8 : 0)
            .padding(.top, expanded ? 4 : 0)
        }
        .frame(width: panelWidth, height: panelHeight, alignment: .topLeading)
        .animation(MiuixTheme.spring(MiuixSprings.sidePanel), value: expanded)
    }
}
