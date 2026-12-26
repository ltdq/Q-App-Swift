import SwiftUI

/// Miuix 搜索框：浅灰圆角填充、放大镜、占位、有内容时的清空按钮、搜索键收起键盘。
struct MiuixSearchField: View {
    var placeholder: String = MiuixAppTokens.searchPlaceholder
    @Binding var text: String
    var identifier: String?
    var onSubmit: (() -> Void)?
    @FocusState private var focused: Bool

    init(
        placeholder: String = MiuixAppTokens.searchPlaceholder,
        text: Binding<String>,
        identifier: String? = nil,
        onSubmit: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.identifier = identifier
        self.onSubmit = onSubmit
    }

    var body: some View {
        HStack(spacing: 6) {
            MiuixIcon(systemName: "magnifyingglass", size: MiuixSizes.searchFieldIconSize, color: MiuixTheme.muted)
            ZStack(alignment: .leading) {
                if text.isEmpty {
                    MiuixText(placeholder, style: MiuixTypography.body1, color: MiuixTheme.muted)
                        .accessibilityHidden(true)
                        .allowsHitTesting(false)
                }
                TextField("", text: $text)
                    .font(.system(size: MiuixTypography.body1.size))
                    .foregroundStyle(MiuixTheme.ink)
                    .tint(MiuixTheme.accent)
                    .textFieldStyle(.plain)
                    .autocorrectionDisabled(true)
                    .textInputAutocapitalization(.never)
                    .submitLabel(.search)
                    .focused($focused)
                    .onSubmit {
                        focused = false
                        onSubmit?()
                    }
                    .accessibilityLabel(Text(placeholder))
                    .miuixAccessibilityIdentifier(identifier)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    MiuixIcon(systemName: "xmark.circle.fill", size: 17, color: MiuixTheme.muted)
                        .frame(width: MiuixSizes.searchFieldClearButtonSize, height: MiuixSizes.searchFieldClearButtonSize)
                        .contentShape(Circle())
                }
                .buttonStyle(MiuixPressableStyle(scale: 0.9, pressedOpacity: 0.6))
                .accessibilityLabel(Text("清空搜索"))
            }
        }
        .padding(.leading, MiuixSizes.searchFieldInsideHorizontal)
        .padding(.trailing, 6)
        .padding(.vertical, MiuixSizes.searchFieldInsideVertical)
        .background {
            MiuixGlassBackground(
                radius: MiuixShape.textField,
                fill: MiuixColors.searchFieldFill,
                material: .none
            )
        }
        .overlay {
            RoundedRectangle(cornerRadius: MiuixShape.textField, style: .continuous)
                .strokeBorder(MiuixTheme.accent, lineWidth: MiuixSizes.textFieldFocusBorderWidth)
                .opacity(focused ? 1 : 0)
                .animation(.easeInOut(duration: Double(MiuixDurations.fast) / 1000), value: focused)
        }
        .frame(minHeight: 42)
    }
}

/// Miuix 单行输入框（对话框/弹层内），标签以占位符形式显示。
struct MiuixTextField: View {
    let label: String
    @Binding var text: String
    var identifier: String?
    var onSubmit: (() -> Void)?
    @FocusState private var focused: Bool

    init(
        label: String,
        text: Binding<String>,
        identifier: String? = nil,
        onSubmit: (() -> Void)? = nil
    ) {
        self.label = label
        self._text = text
        self.identifier = identifier
        self.onSubmit = onSubmit
    }

    var body: some View {
        ZStack(alignment: .leading) {
            if text.isEmpty {
                MiuixText(label, style: MiuixTypography.body1, color: MiuixTheme.muted)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            TextField("", text: $text)
                .font(.system(size: MiuixTypography.body1.size))
                .foregroundStyle(MiuixTheme.ink)
                .tint(MiuixTheme.accent)
                .textFieldStyle(.plain)
                .autocorrectionDisabled(true)
                .textInputAutocapitalization(.never)
                .submitLabel(.done)
                .focused($focused)
                .onSubmit {
                    focused = false
                    onSubmit?()
                }
                .accessibilityLabel(Text(label))
                .miuixAccessibilityIdentifier(identifier)
        }
        .padding(.horizontal, 16)
        .frame(height: 52)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            MiuixGlassBackground(
                radius: MiuixShape.textField,
                fill: MiuixColors.searchFieldFill,
                material: .none
            )
        }
        .overlay {
            RoundedRectangle(cornerRadius: MiuixShape.textField, style: .continuous)
                .strokeBorder(MiuixTheme.accent, lineWidth: MiuixSizes.textFieldFocusBorderWidth)
                .opacity(focused ? 1 : 0)
                .animation(.easeInOut(duration: Double(MiuixDurations.fast) / 1000), value: focused)
        }
    }
}

/// Miuix 分段控件：胶囊轨道 + 选中指示胶囊 + 等分 tab。
struct MiuixSegmentedTabs: View {
    let tabs: [String]
    @Binding var selectedIndex: Int
    @Namespace private var indicatorNamespace

    init(tabs: [String], selectedIndex: Binding<Int>) {
        self.tabs = tabs
        self._selectedIndex = selectedIndex
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(tabs.indices), id: \.self) { index in
                Button {
                    guard index != selectedIndex else { return }
                    withAnimation(MiuixTheme.spring(MiuixSprings.navigationLeading)) {
                        selectedIndex = index
                    }
                } label: {
                    MiuixText(tabs[index], style: MiuixTypography.body1, weight: .medium)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background {
                            if selectedIndex == index {
                                Capsule(style: .continuous)
                                    .fill(MiuixColors.segmentedIndicatorFill)
                                    .matchedGeometryEffect(id: "miuix-segment", in: indicatorNamespace)
                            }
                        }
                        .contentShape(Capsule(style: .continuous))
                }
                .buttonStyle(MiuixPressableStyle(scale: 0.98, pressedOpacity: 0.7))
                .accessibilityAddTraits(selectedIndex == index ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background {
            Capsule(style: .continuous)
                .fill(MiuixColors.segmentedTrackFill)
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(MiuixColors.glassStroke, lineWidth: MiuixGlass.strokeWidth)
                )
                .shadow(
                    color: Color.black.opacity(MiuixGlass.regular.alpha),
                    radius: MiuixGlass.regular.radius * 0.12,
                    x: 0,
                    y: 1
                )
        }
        .accessibilityElement(children: .contain)
    }
}

/// 单选指示圈：空心圈 / 强调色选中点。
struct MiuixRadio: View {
    var isOn: Bool
    var tone: Color = MiuixColors.onSurfaceVariantActions

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(tone, lineWidth: isOn ? 1.8 : 1.5)
            if isOn {
                Circle()
                    .fill(tone)
                    .frame(width: 10, height: 10)
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}

/// 复选圆点：未选浅灰圆底，已选强调色 + 对勾。
struct MiuixCheckbox: View {
    var isOn: Bool
    var size: CGFloat = 34

    var body: some View {
        ZStack {
            Circle()
                .fill(isOn ? MiuixColors.primary : MiuixColors.secondaryContainer)
            if isOn {
                MiuixIcon(systemName: "checkmark", size: 15, weight: .semibold, color: MiuixColors.onPrimary)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
