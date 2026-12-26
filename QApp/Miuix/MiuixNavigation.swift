import SwiftUI

struct MiuixNavigationItem: Identifiable {
    let id: Int
    let systemImage: String
    let selectedSystemImage: String
    let title: String
    let accessibilityLabel: String

    init(
        id: Int,
        systemImage: String,
        selectedSystemImage: String? = nil,
        title: String,
        accessibilityLabel: String
    ) {
        self.id = id
        self.systemImage = systemImage
        self.selectedSystemImage = selectedSystemImage ?? systemImage
        self.title = title
        self.accessibilityLabel = accessibilityLabel
    }
}

/// Miuix 底部导航胶囊：玻璃胶囊 + 选中指示胶囊（与选中项同宽），图标在上、标签在下。
struct MiuixNavigationBar: View {
    let items: [MiuixNavigationItem]
    let selectedIndex: Int
    let height: CGFloat
    let onSelect: (Int) -> Void
    @Namespace private var indicatorNamespace

    init(
        items: [MiuixNavigationItem],
        selectedIndex: Int,
        height: CGFloat = MiuixAppTokens.phoneNavigationHeight,
        onSelect: @escaping (Int) -> Void
    ) {
        self.items = items
        self.selectedIndex = selectedIndex
        self.height = height
        self.onSelect = onSelect
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items) { item in
                let selected = item.id == selectedIndex
                Button {
                    onSelect(item.id)
                } label: {
                    VStack(spacing: 1) {
                        MiuixIcon(
                            systemName: selected ? item.selectedSystemImage : item.systemImage,
                            size: MiuixIconSizes.tab,
                            color: MiuixTheme.ink
                        )
                        .frame(height: 26)
                        MiuixText(
                            item.title,
                            style: MiuixTextStyle(
                                size: MiuixSizes.navigationBarLabel,
                                weight: .medium,
                                lineHeight: 0
                            ),
                            color: MiuixTheme.ink
                        )
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: height - 10)
                    .background {
                        if selected {
                            Capsule(style: .continuous)
                                .fill(MiuixColors.navigationIndicatorFill)
                                .matchedGeometryEffect(id: "miuix-nav-indicator", in: indicatorNamespace)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(MiuixPressableStyle(scale: 0.97, pressedOpacity: 0.75))
                .accessibilityLabel(Text(item.accessibilityLabel))
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(5)
        .frame(height: height)
        .background {
            MiuixGlassCapsule(fill: MiuixColors.barFill, material: .ultraThin, elevation: MiuixGlass.float)
        }
        .animation(MiuixTheme.spring(MiuixSprings.navigationLeading), value: selectedIndex)
        .accessibilityElement(children: .contain)
    }
}

/// Miuix 浮动工具栏/操作胶囊的玻璃底：内容决定宽度，外框由调用方给出尺寸。
struct MiuixFloatingToolbar<Content: View>: View {
    private let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                MiuixGlassCapsule(fill: MiuixColors.barFill, material: .ultraThin, elevation: MiuixGlass.float)
            }
    }
}
