import SwiftUI

enum MiuixGlassMaterial {
    /// 对应原厂 puredThinGlass（20dp 模糊）：浮动栏/导航栏/侧栏/图标按钮。
    case ultraThin
    /// 对应原厂 popupViewGlass / dialogGlass（60dp 模糊）：弹层/对话框/浮层。
    case regular
    /// 原厂 GlassCard/输入框不在表面内模糊背景：只保留半透明填充与描边。
    case none
}

/// Miuix 玻璃表面：系统材质 + 半透明派生填充 + 描边/高光 + 低对比阴影。
/// 形状由调用方给出，以便卡片(20)、弹层、胶囊与侧栏(28)共用同一套玻璃参数。
struct MiuixGlassSurface<S: InsettableShape>: View {
    let shape: S
    var fill: Color
    var material: MiuixGlassMaterial = .ultraThin
    var elevation: MiuixShadow?

    init(shape: S, fill: Color, material: MiuixGlassMaterial = .ultraThin, elevation: MiuixShadow? = nil) {
        self.shape = shape
        self.fill = fill
        self.material = material
        self.elevation = elevation
    }

    var body: some View {
        ZStack {
            materialLayer
            shape.fill(fill)
            shape.strokeBorder(MiuixColors.glassStroke, lineWidth: MiuixGlass.strokeWidth)
            shape.strokeBorder(MiuixColors.glassHighlight.opacity(0.35), lineWidth: MiuixGlass.strokeWidth)
        }
        .compositingGroup()
        .shadow(
            color: Color.black.opacity(elevation?.alpha ?? 0),
            radius: elevation?.radius ?? 0,
            x: elevation?.offsetX ?? 0,
            y: elevation?.offsetY ?? 0
        )
    }

    @ViewBuilder
    private var materialLayer: some View {
        switch material {
        case .ultraThin:
            shape.fill(.ultraThinMaterial)
        case .regular:
            shape.fill(.regularMaterial)
        case .none:
            EmptyView()
        }
    }
}

/// 固定圆角连续曲线的常用背景（卡片、输入框、搜素结果行）。
struct MiuixGlassBackground: View {
    var radius: CGFloat = MiuixShape.card
    var fill: Color = MiuixColors.cardFill
    var material: MiuixGlassMaterial = .ultraThin
    var elevation: MiuixShadow?

    init(
        radius: CGFloat = MiuixShape.card,
        fill: Color = MiuixColors.cardFill,
        material: MiuixGlassMaterial = .ultraThin,
        elevation: MiuixShadow? = nil
    ) {
        self.radius = radius
        self.fill = fill
        self.material = material
        self.elevation = elevation
    }

    var body: some View {
        MiuixGlassSurface(
            shape: RoundedRectangle(cornerRadius: radius, style: .continuous),
            fill: fill,
            material: material,
            elevation: elevation
        )
    }
}

/// 玻璃胶囊背景（底栏、浮动工具栏、圆形按钮）。
struct MiuixGlassCapsule: View {
    var fill: Color = MiuixColors.barFill
    var material: MiuixGlassMaterial = .ultraThin
    var elevation: MiuixShadow? = MiuixGlass.float

    init(fill: Color = MiuixColors.barFill, material: MiuixGlassMaterial = .ultraThin, elevation: MiuixShadow? = MiuixGlass.float) {
        self.fill = fill
        self.material = material
        self.elevation = elevation
    }

    var body: some View {
        MiuixGlassSurface(
            shape: Capsule(style: .continuous),
            fill: fill,
            material: material,
            elevation: elevation
        )
    }
}

/// 通用玻璃圆形背景。
struct MiuixGlassCircle: View {
    var fill: Color = MiuixColors.barFill
    var material: MiuixGlassMaterial = .ultraThin
    var elevation: MiuixShadow? = MiuixGlass.float

    init(fill: Color = MiuixColors.barFill, material: MiuixGlassMaterial = .ultraThin, elevation: MiuixShadow? = MiuixGlass.float) {
        self.fill = fill
        self.material = material
        self.elevation = elevation
    }

    var body: some View {
        MiuixGlassSurface(
            shape: Circle(),
            fill: fill,
            material: material,
            elevation: elevation
        )
    }
}

/// 与 Miuix 分割线 token 一致的发丝线。
struct MiuixDivider: View {
    var body: some View {
        Rectangle()
            .fill(MiuixColors.dividerLine)
            .frame(height: 0.5)
    }
}

/// 按下态：轻微缩放/透明度；`pressedFill` 为 true 时叠加 `MiuixColors.press` 覆盖层（卡片/列表行）。
struct MiuixPressableStyle: ButtonStyle {
    var scale: CGFloat = 0.98
    var pressedOpacity: Double = 0.9
    var pressedFill: Bool = false
    var radius: CGFloat = MiuixShape.card

    init(scale: CGFloat = 0.98, pressedOpacity: Double = 0.9, pressedFill: Bool = false, radius: CGFloat = MiuixShape.card) {
        self.scale = scale
        self.pressedOpacity = pressedOpacity
        self.pressedFill = pressedFill
        self.radius = radius
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .opacity(configuration.isPressed ? pressedOpacity : 1)
            .overlay {
                if pressedFill && configuration.isPressed {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(MiuixColors.press)
                        .allowsHitTesting(false)
                }
            }
            .animation(MiuixTheme.spring(MiuixSprings.standard), value: configuration.isPressed)
    }
}
