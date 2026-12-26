import SwiftUI
import QAppCore

/// 手机底部常驻栏（Edge-to-Edge 布局下浮在页面之上）：
/// 左侧导航胶囊（学习/题库）+ 右侧操作胶囊（学习工具栏或圆形 +），位于 home indicator 上方，
/// 页面表面色继续延伸到屏幕底边。
@MainActor
struct PhoneBar: View {
    @Bindable var workspace: WorkspaceState
    let study: Study?
    let screenWidth: CGFloat
    let bottomInset: CGFloat
    let leadingInset: CGFloat
    let trailingInset: CGFloat
    let onImport: () -> Void
    let onCreateList: () -> Void

    private var inLibrary: Bool {
        workspace.phonePage == .library
    }

    private var barHeight: CGFloat {
        MiuixAppTokens.phoneNavigationHeight
    }

    private var controlsWidth: CGFloat {
        let available = screenWidth - leadingInset - trailingInset
        let innerWidth = min(available, MiuixAppTokens.phoneBarMaxWidth) - MiuixAppTokens.phoneBarHorizontal * 2
        let width = innerWidth - MiuixAppTokens.phoneControlsWidthOffset
        return min(max(width, MiuixAppTokens.phoneControlsMinWidth), MiuixAppTokens.phoneControlsMaxWidth)
    }

    private var navigationItems: [MiuixNavigationItem] {
        [
            MiuixNavigationItem(
                id: 0,
                systemImage: "checkmark.bubble",
                selectedSystemImage: "checkmark.bubble",
                title: "学习",
                accessibilityLabel: "学习"
            ),
            MiuixNavigationItem(
                id: 1,
                systemImage: "book",
                selectedSystemImage: "book.fill",
                title: "题库",
                accessibilityLabel: "题库"
            ),
        ]
    }

    private var addLabel: String {
        workspace.inFavorites ? "创建题单" : "导入 JSON"
    }

    var body: some View {
        HStack(spacing: MiuixSizes.navigationBarActionSpacing) {
            MiuixNavigationBar(
                items: navigationItems,
                selectedIndex: inLibrary ? 1 : 0,
                height: barHeight
            ) { index in
                let target: PhonePage = index == 1 ? .library : .study
                guard target != workspace.phonePage else { return }
                withAnimation(MiuixTheme.spring(MiuixSprings.page)) {
                    workspace.phonePage = target
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier("phoneNavigation")

            Group {
                if inLibrary {
                    Button {
                        if workspace.inFavorites {
                            onCreateList()
                        } else {
                            onImport()
                        }
                    } label: {
                        MiuixIcon(
                            systemName: "plus",
                            size: MiuixIconSizes.add,
                            weight: .medium,
                            color: MiuixTheme.accent
                        )
                        .frame(width: barHeight, height: barHeight)
                        .background {
                            MiuixGlassCapsule()
                        }
                        .contentShape(Circle())
                    }
                    .buttonStyle(MiuixPressableStyle(scale: 0.94, pressedOpacity: 0.72))
                    .accessibilityLabel(Text(addLabel))
                    .transition(.opacity.combined(with: .scale(scale: 0.88)))
                } else {
                    MiuixFloatingToolbar {
                        LessonActions(study: study, workspace: workspace, compact: true)
                    }
                    .frame(width: controlsWidth, height: barHeight)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                }
            }
            .frame(width: inLibrary ? barHeight : controlsWidth, height: barHeight)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("phoneActions")
            .animation(MiuixTheme.spring(MiuixSprings.page), value: inLibrary)
        }
        .frame(maxWidth: MiuixAppTokens.phoneBarMaxWidth)
        .padding(.leading, MiuixAppTokens.phoneBarHorizontal + leadingInset)
        .padding(.trailing, MiuixAppTokens.phoneBarHorizontal + trailingInset)
        .padding(.bottom, MiuixAppTokens.phoneBarVertical + bottomInset)
        .frame(maxWidth: .infinity, alignment: .bottom)
    }
}
