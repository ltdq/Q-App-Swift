import SwiftUI
import QAppCore

/// 长按题库/题单行后的管理浮层：重命名 / 导出（空项禁用）/ 移除（危险色）。
@MainActor
struct BankManagementMenu: View {
    @Bindable var workspace: WorkspaceState
    let presentation: BankMenuPresentation
    let containerSize: CGSize
    let topInset: CGFloat
    let bottomInset: CGFloat
    let onExport: (Bank) -> Void

    var body: some View {
        let bank = presentation.bank
        let kind = bank.kindLabel
        let height = MiuixPopupMetrics.contentPadding * 2 + MiuixPopupMetrics.itemHeight * 3
        MiuixPopup(
            anchor: adjustedAnchor,
            containerSize: containerSize,
            width: MiuixPopupMetrics.bankMenuWidth,
            height: height,
            horizontalAlignment: .leading,
            topInset: topInset,
            bottomInset: bottomInset,
            onDismiss: { workspace.bankMenu = nil }
        ) {
            VStack(spacing: 0) {
                MiuixMenuItem(title: "重命名", systemImage: "square.and.pencil") {
                    workspace.bankMenu = nil
                    workspace.renameTarget = bank
                }
                MiuixMenuItem(title: "导出\(kind)", systemImage: "square.and.arrow.down", enabled: bank.size > 0) {
                    workspace.bankMenu = nil
                    onExport(bank)
                }
                MiuixMenuItem(title: "移除\(kind)", systemImage: "trash", tint: MiuixTheme.error) {
                    workspace.bankMenu = nil
                    workspace.removeTarget = bank
                }
            }
        }
    }

    /// 菜单出现在按压行下方 16pt，左边缘对齐行内约 20% 处（长按位置近似）。
    private var adjustedAnchor: CGRect {
        let base = presentation.anchor
        guard base.width > 0 else { return CGRect(x: 32, y: 140, width: 0, height: 0) }
        return CGRect(x: base.minX + base.width * 0.2 + 7, y: base.minY, width: 0, height: base.height)
    }
}

/// 通用命名对话框：重命名题库/题单、新建题单、导入题库（名称预填）。
@MainActor
struct NameDialog: View {
    let title: String
    let fieldLabel: String
    let fieldIdentifier: String
    let confirmTitle: String
    let requiresNonBlank: Bool
    let confirmRole: MiuixButtonRole
    let bottomInset: CGFloat
    let onCancel: () -> Void
    let onConfirm: (String) -> Void
    @State private var name: String

    init(
        title: String,
        fieldLabel: String,
        fieldIdentifier: String,
        confirmTitle: String,
        requiresNonBlank: Bool = true,
        confirmRole: MiuixButtonRole = .primary,
        initialName: String = "",
        bottomInset: CGFloat = 0,
        onCancel: @escaping () -> Void,
        onConfirm: @escaping (String) -> Void
    ) {
        self.title = title
        self.fieldLabel = fieldLabel
        self.fieldIdentifier = fieldIdentifier
        self.confirmTitle = confirmTitle
        self.requiresNonBlank = requiresNonBlank
        self.confirmRole = confirmRole
        self.bottomInset = bottomInset
        self.onCancel = onCancel
        self.onConfirm = onConfirm
        _name = State(initialValue: initialName)
    }

    private var canConfirm: Bool {
        !requiresNonBlank || !name.qnaTrimmed.isEmpty
    }

    var body: some View {
        MiuixDialog(title: title, bottomInset: bottomInset, onDismiss: onCancel) {
            MiuixTextField(label: fieldLabel, text: $name, identifier: fieldIdentifier, onSubmit: { confirm() })
            MiuixDialogButtons {
                MiuixPillButton(title: "取消", role: .secondary, expands: true, action: onCancel)
                MiuixPillButton(title: confirmTitle, role: confirmRole, enabled: canConfirm, expands: true, action: confirm)
            }
        }
    }

    private func confirm() {
        guard canConfirm else { return }
        onConfirm(name)
    }
}

/// 移除题库/题单确认对话框。
@MainActor
struct RemoveConfirmDialog: View {
    let bank: Bank
    let bottomInset: CGFloat
    let onCancel: () -> Void
    let onConfirm: () -> Void

    var body: some View {
        MiuixDialog(
            title: "移除「\(bank.name)」？",
            summary: "将移除此\(bank.kindLabel)和它的学习记录。其他题库或题单中的相同题目会保留。",
            bottomInset: bottomInset,
            onDismiss: onCancel
        ) {
            MiuixDialogButtons {
                MiuixPillButton(title: "取消", role: .secondary, expands: true, action: onCancel)
                MiuixPillButton(title: "移除", role: .destructive, expands: true, action: onConfirm)
            }
        }
    }
}
