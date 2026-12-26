import SwiftUI
import QAppCore
import UniformTypeIdentifiers

/// 根视图（Edge-to-Edge）：根容器铺满整屏（忽略设备容器安全区、保留键盘避让），
/// 通过 `GeometryReader` 的 `safeAreaInsets` 手动为顶栏/底栏/侧栏/浮层留出状态栏与 home indicator 空间；
/// 页面表面色、滚动区域、弹层遮罩与弹层背景一直延伸到屏幕边缘，不出现白色条带。
@MainActor
struct RootView: View {
    @Environment(StudyStore.self) private var store
    @State private var workspace = WorkspaceState()
    @State private var dragOffset: CGFloat = 0
    @State private var showImporter = false
    @State private var pendingImport: PendingImport?
    @State private var exportDocument: JSONExportDocument?
    @State private var exportFilename = "题库.json"
    @State private var showExporter = false

    private var nameOnlyDialog: NewListOrigin? {
        if case .name(let origin) = workspace.newListDialog { return origin }
        return nil
    }

    private var showsPicker: Bool {
        workspace.newListDialog == .picker
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let insets = proxy.safeAreaInsets
            let loaded = store.isLoaded
            let study = store.study
            let banks = store.banks
            let hasStudy = study != nil
            let bankID = study?.bank.id
            let isWide = size.width >= MiuixAppTokens.wideBreakpoint
            let toast = store.toast

            ZStack {
                MiuixColors.surface
                    .ignoresSafeArea()
                if loaded {
                    workspaceContent(size: size, insets: insets, isWide: isWide, study: study, banks: banks)
                    overlayLayers(size: size, insets: insets, study: study)
                    toastLayer(toast: toast, isWide: isWide, insets: insets)
                } else {
                    loadingView
                }
            }
            .frame(width: size.width, height: size.height)
            .coordinateSpace(.named(WorkspaceState.spaceName))
            .task(id: loaded) {
                if loaded {
                    workspace.initialize(hasStudy: hasStudy)
                }
            }
            .onChange(of: hasStudy) { oldValue, newValue in
                if newValue {
                    workspace.studyBecameAvailable()
                } else if !isWide {
                    workspace.phonePage = .library
                }
            }
            .onChange(of: isWide) { _, newIsWide in
                if !newIsWide {
                    workspace.phonePage = hasStudy ? .study : .library
                }
            }
            .onChange(of: bankID) { _, _ in
                workspace.dismissBankOverlays()
                if workspace.directoryOpen {
                    workspace.closeDirectory()
                }
            }
        }
        .background {
            MiuixColors.surface.ignoresSafeArea()
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json, .plainText, .text, .data],
            allowsMultipleSelection: false
        ) { result in
            handleImportSelection(result)
        }
        .fileExporter(
            isPresented: $showExporter,
            document: exportDocument,
            contentType: .json,
            defaultFilename: exportFilename
        ) { result in
            handleExportCompletion(result)
        }
    }

    // MARK: - Loading

    private var loadingView: some View {
        VStack(spacing: MiuixSpacing.cardGap) {
            if let error = store.loadError {
                MiuixText(error, style: MiuixTypography.body1, color: MiuixTheme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                MiuixPillButton(title: "重试", role: .text) {
                    Task { await store.load() }
                }
            } else {
                ProgressView()
                    .controlSize(.large)
                    .tint(MiuixTheme.accent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Workspace

    @ViewBuilder
    private func workspaceContent(size: CGSize, insets: EdgeInsets, isWide: Bool, study: Study?, banks: [Bank]) -> some View {
        if isWide {
            tabletLayout(size: size, insets: insets, study: study, banks: banks)
        } else {
            phoneLayout(size: size, insets: insets, study: study, banks: banks)
        }
    }

    private func phoneLayout(size: CGSize, insets: EdgeInsets, study: Study?, banks: [Bank]) -> some View {
        let pageOffset = -CGFloat(workspace.phonePage.rawValue) * size.width + dragOffset
        let titleLeading = insets.leading + MiuixSpacing.cardGap * 2
        return ZStack(alignment: .bottom) {
            HStack(spacing: 0) {
                Group {
                    if let study {
                        StudyPage(
                            study: study,
                            workspace: workspace,
                            titleLeading: titleLeading,
                            contentLeading: insets.leading,
                            contentTrailing: insets.trailing,
                            topInset: insets.top,
                            bottomInset: insets.bottom,
                            onBookmark: { frame in openBookmarkMenu(anchor: frame, size: size, topInset: insets.top) },
                            onDirectory: { openDirectory() }
                        )
                    } else {
                        Color.clear
                    }
                }
                .frame(width: size.width, height: size.height)
                .accessibilityHidden(workspace.phonePage != .study)
                .allowsHitTesting(workspace.phonePage == .study)

                LibraryPage(
                    workspace: workspace,
                    banks: banks,
                    topInset: insets.top,
                    bottomInset: insets.bottom,
                    leadingInset: insets.leading,
                    trailingInset: insets.trailing,
                    onSelect: { id in selectBank(id, switchToStudy: true) },
                    onOpenQuestion: { bankId, id in openQuestion(bankId: bankId, id: id, switchToStudy: true) },
                    onImport: { beginImport() },
                    onCreateList: { beginCreateList() },
                    onManage: { bank, frame in manageBank(bank, anchor: frame) }
                )
                .frame(width: size.width, height: size.height)
                .accessibilityHidden(workspace.phonePage != .library)
                .allowsHitTesting(workspace.phonePage == .library)
            }
            .frame(width: size.width * 2, height: size.height, alignment: .leading)
            .offset(x: pageOffset)
            .simultaneousGesture(phoneSwipe(width: size.width))
            .frame(width: size.width, height: size.height, alignment: .leading)
            .clipped()

            PhoneBar(
                workspace: workspace,
                study: study,
                screenWidth: size.width,
                bottomInset: insets.bottom,
                leadingInset: insets.leading,
                trailingInset: insets.trailing,
                onImport: { beginImport() },
                onCreateList: { beginCreateList() }
            )
        }
        .frame(width: size.width, height: size.height)
    }

    private func phoneSwipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { value in
                guard workspace.swipeEnabled else {
                    dragOffset = 0
                    return
                }
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                let raw = value.translation.width
                if workspace.phonePage == .study {
                    dragOffset = raw < 0 ? max(raw, -width) : raw * 0.15
                } else {
                    dragOffset = raw > 0 ? min(raw, width) : raw * 0.15
                }
            }
            .onEnded { value in
                guard workspace.swipeEnabled else {
                    withAnimation(MiuixTheme.spring(MiuixSprings.page)) { dragOffset = 0 }
                    return
                }
                let page = workspace.phonePage
                let predicted = abs(value.predictedEndTranslation.width) > abs(value.predictedEndTranslation.height)
                    ? value.predictedEndTranslation.width
                    : 0
                withAnimation(MiuixTheme.spring(MiuixSprings.page)) {
                    if page == .study && predicted < -width * 0.25 {
                        workspace.phonePage = .library
                    } else if page == .library && predicted > width * 0.25 {
                        workspace.phonePage = .study
                    }
                    dragOffset = 0
                }
            }
    }

    private func tabletLayout(size: CGSize, insets: EdgeInsets, study: Study?, banks: [Bank]) -> some View {
        let sidebarWidth = min(
            max(size.width * MiuixAppTokens.sidePanelWidthRatio, MiuixAppTokens.sidePanelMinWidth),
            MiuixAppTokens.sidePanelMaxWidth
        )
        let panelHeight = max(
            size.height - insets.top - insets.bottom - MiuixAppTokens.sidePanelTop - MiuixAppTokens.sidePanelMargin,
            0
        )
        let sidebarOpen = workspace.sidebarExpanded
        let sidebarOffset: CGFloat = sidebarOpen ? sidebarWidth + MiuixAppTokens.sidePanelMargin : 0
        let contentLeading: CGFloat = insets.leading + sidebarOffset
        let titleLeading: CGFloat = insets.leading
            + MiuixAppTokens.sidePanelMargin
            + (sidebarOpen ? sidebarWidth : MiuixAppTokens.sidePanelCollapsedSize)
            + MiuixSpacing.listRowPaddingHorizontal

        return ZStack(alignment: .topLeading) {
            Group {
                if let study {
                    StudyPage(
                        study: study,
                        workspace: workspace,
                        titleLeading: titleLeading,
                        contentLeading: contentLeading,
                        contentTrailing: insets.trailing,
                        topInset: insets.top,
                        bottomInset: insets.bottom,
                        onBookmark: { frame in openBookmarkMenu(anchor: frame, size: size, topInset: insets.top) },
                        onDirectory: { openDirectory() }
                    )
                } else {
                    Color.clear
                }
            }
            .frame(width: size.width, height: size.height)

            MiuixFloatingToolbar {
                LessonActions(study: study, workspace: workspace, compact: false)
            }
            .frame(width: MiuixAppTokens.phoneControlsMaxWidth, height: MiuixAppTokens.phoneActionHeight)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("tabletActions")
            .padding(.trailing, insets.trailing + MiuixAppTokens.sidePanelMargin)
            .padding(.bottom, insets.bottom + MiuixAppTokens.sidePanelMargin)
            .frame(width: size.width, height: size.height, alignment: .bottomTrailing)

            MiuixSidePanel(
                expanded: sidebarOpen,
                width: sidebarWidth,
                height: panelHeight,
                onToggle: { toggleSidebar() }
            ) {
                SidebarLibraryContent(
                    workspace: workspace,
                    banks: banks,
                    onSelect: { id in selectBank(id, switchToStudy: false) },
                    onOpenQuestion: { bankId, id in openQuestion(bankId: bankId, id: id, switchToStudy: false) },
                    onImport: { beginImport() },
                    onCreateList: { beginCreateList() },
                    onManage: { bank, frame in manageBank(bank, anchor: frame) }
                )
            }
            .padding(.leading, insets.leading + MiuixAppTokens.sidePanelMargin)
            .padding(.top, insets.top + MiuixAppTokens.sidePanelTop)
        }
        .frame(width: size.width, height: size.height)
    }

    // MARK: - Overlays

    @ViewBuilder
    private func overlayLayers(size: CGSize, insets: EdgeInsets, study: Study?) -> some View {
        ZStack {
            ZStack {
                if workspace.directoryOpen, study != nil {
                    DirectoryOverlay(workspace: workspace, bottomInset: insets.bottom)
                        .transition(.opacity)
                }
            }
            .animation(MiuixTheme.spring(MiuixSprings.directoryOpen), value: workspace.directoryOpen)

            ZStack(alignment: .topLeading) {
                if workspace.bookmarksOpen, study != nil {
                    BookmarkMenu(
                        workspace: workspace,
                        anchor: resolvedBookmarkAnchor(size: size, topInset: insets.top),
                        containerSize: size,
                        topInset: insets.top,
                        bottomInset: insets.bottom,
                        onDismiss: { workspace.bookmarksOpen = false }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
                }
            }
            .animation(MiuixTheme.spring(MiuixSprings.popup), value: workspace.bookmarksOpen)

            ZStack(alignment: .topLeading) {
                if let presentation = workspace.bankMenu {
                    BankManagementMenu(
                        workspace: workspace,
                        presentation: presentation,
                        containerSize: size,
                        topInset: insets.top,
                        bottomInset: insets.bottom,
                        onExport: { bank in startExport(bank.id) }
                    )
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
                }
            }
            .animation(MiuixTheme.spring(MiuixSprings.popup), value: workspace.bankMenu?.id)

            dialogLayers(insets: insets)
        }
    }

    @ViewBuilder
    private func dialogLayers(insets: EdgeInsets) -> some View {
        ZStack {
            if let draft = pendingImport {
                NameDialog(
                    title: "导入题库",
                    fieldLabel: "题库名称，留空自动命名",
                    fieldIdentifier: "importName",
                    confirmTitle: "导入",
                    requiresNonBlank: false,
                    initialName: draft.suggestedName,
                    bottomInset: insets.bottom,
                    onCancel: { pendingImport = nil },
                    onConfirm: { name in confirmImport(draft: draft, name: name) }
                )
                .id(draft.id)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(MiuixTheme.spring(MiuixSprings.popup), value: pendingImport?.id)

        ZStack {
            if let target = workspace.renameTarget {
                NameDialog(
                    title: "重命名\(target.kindLabel)",
                    fieldLabel: "\(target.kindLabel)名称",
                    fieldIdentifier: "bankName",
                    confirmTitle: "保存",
                    initialName: target.name,
                    bottomInset: insets.bottom,
                    onCancel: { workspace.renameTarget = nil },
                    onConfirm: { name in confirmRename(target: target, name: name) }
                )
                .id(target.id)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(MiuixTheme.spring(MiuixSprings.popup), value: workspace.renameTarget?.id)

        ZStack {
            if let target = workspace.removeTarget {
                RemoveConfirmDialog(
                    bank: target,
                    bottomInset: insets.bottom,
                    onCancel: { workspace.removeTarget = nil },
                    onConfirm: { confirmRemove(target: target) }
                )
                .id(target.id)
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(MiuixTheme.spring(MiuixSprings.popup), value: workspace.removeTarget?.id)

        ZStack {
            if let origin = nameOnlyDialog {
                NameDialog(
                    title: "新建题单",
                    fieldLabel: "题单名称",
                    fieldIdentifier: "newListName",
                    confirmTitle: "创建",
                    bottomInset: insets.bottom,
                    onCancel: { workspace.newListDialog = nil },
                    onConfirm: { name in confirmNameOnlyNewList(name: name, origin: origin) }
                )
                .id(origin == .bookmark ? "bookmark" : "library")
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(MiuixTheme.spring(MiuixSprings.popup), value: nameOnlyDialog)

        ZStack {
            if showsPicker, let study = store.study {
                CreateListSheet(
                    study: study,
                    workspace: workspace,
                    bottomInset: insets.bottom,
                    onClose: { workspace.newListDialog = nil },
                    onCreate: { name, ids in confirmPickerNewList(name: name, ids: ids) }
                )
                .transition(.opacity)
            }
        }
        .animation(MiuixTheme.spring(MiuixSprings.popup), value: showsPicker)
    }

    @ViewBuilder
    private func toastLayer(toast: ToastMessage?, isWide: Bool, insets: EdgeInsets) -> some View {
        ZStack {
            if let toast {
                MiuixToast(text: toast.text)
                    .id(toast.id)
                    .padding(.leading, MiuixSpacing.pageHorizontal + insets.leading)
                    .padding(.trailing, MiuixSpacing.pageHorizontal + insets.trailing)
                    .padding(.bottom, insets.bottom + (isWide ? MiuixTheme.tabletToastLift : MiuixTheme.phoneToastLift))
                    .frame(maxWidth: MiuixSizes.dialogMaxWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .task(id: toast.id) {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        guard !Task.isCancelled else { return }
                        await MainActor.run {
                            store.dismissToast()
                        }
                    }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: toast?.id)
        .allowsHitTesting(false)
    }

    // MARK: - Actions

    private func toggleSidebar() {
        withAnimation(MiuixTheme.spring(MiuixSprings.sidePanel)) {
            workspace.toggleSidebar()
        }
    }

    private func openDirectory() {
        guard store.study != nil else { return }
        workspace.openDirectory()
    }

    /// 书签按钮位于顶栏右侧两枚 44pt 按钮中靠左的一枚。
    private func bookmarkFallbackAnchor(width: CGFloat, topInset: CGFloat) -> CGRect {
        let button = MiuixSizes.topAppBarButton
        let x = width - MiuixSizes.topAppBarHorizontalPadding - button * 2 - MiuixSpacing.listRowGap
        let y = topInset + (MiuixAppTokens.phoneNavigationHeight - button) / 2
        return CGRect(x: x, y: y, width: button, height: button)
    }

    private func resolvedBookmarkAnchor(size: CGSize, topInset: CGFloat) -> CGRect {
        let anchor = workspace.bookmarksAnchor
        if anchor.width > 0 { return anchor }
        return bookmarkFallbackAnchor(width: size.width, topInset: topInset)
    }

    private func openBookmarkMenu(anchor: CGRect, size: CGSize, topInset: CGFloat) {
        guard store.study != nil else { return }
        let resolved = anchor.width > 0 ? anchor : bookmarkFallbackAnchor(width: size.width, topInset: topInset)
        workspace.openBookmarkMenu(anchor: resolved)
    }

    private func manageBank(_ bank: Bank, anchor: CGRect) {
        guard workspace.bankMenu == nil else { return }
        workspace.renameTarget = nil
        workspace.removeTarget = nil
        workspace.bankMenu = BankMenuPresentation(bank: bank, anchor: anchor)
    }

    private func selectBank(_ id: QID, switchToStudy: Bool) {
        // 长按后手指抬起可能同时触发一次 tap：管理菜单已经打开时忽略这次选择。
        guard workspace.bankMenu == nil, workspace.newListDialog == nil else { return }
        guard let bank = store.banks.first(where: { $0.id == id }), bank.size > 0 else { return }
        let alreadyActive = store.study?.bank.id == id
        let fromLibraryPage = switchToStudy && workspace.phonePage == .library
        workspace.questionDirection = 1
        if fromLibraryPage { workspace.suppressQuestionSlide = true }
        Task { @MainActor in
            if !alreadyActive {
                let ok = await store.select(id)
                guard ok else {
                    workspace.suppressQuestionSlide = false
                    return
                }
            }
            workspace.bookmarksOpen = false
            workspace.bankMenu = nil
            if switchToStudy, workspace.phonePage != .study {
                withAnimation(MiuixTheme.spring(MiuixSprings.page)) {
                    workspace.phonePage = .study
                }
            }
            releaseQuestionSlideSuppression(fromLibraryPage)
        }
    }

    private func openQuestion(bankId: QID, id: QID, switchToStudy: Bool) {
        let fromLibraryPage = switchToStudy && workspace.phonePage == .library
        workspace.questionDirection = searchJumpDirection(bankId: bankId, id: id)
        if fromLibraryPage { workspace.suppressQuestionSlide = true }
        workspace.bookmarksOpen = false
        workspace.bankMenu = nil
        Task { @MainActor in
            let ok = await store.openQuestion(bankId: bankId, id: id)
            guard ok else {
                workspace.suppressQuestionSlide = false
                return
            }
            if switchToStudy, workspace.phonePage != .study {
                withAnimation(MiuixTheme.spring(MiuixSprings.page)) {
                    workspace.phonePage = .study
                }
            }
            releaseQuestionSlideSuppression(fromLibraryPage)
        }
    }

    /// 同一题库内跳题按目标位置与当前位置决定平行滑动方向；跨题库或位置未知时按前进处理（对齐 Kotlin/ArkTS）。
    private func searchJumpDirection(bankId: QID, id: QID) -> CGFloat {
        guard let study = store.study, study.bank.id == bankId,
              let target = study.items.firstIndex(where: { $0.id == id }) else { return 1 }
        return target >= study.position ? 1 : -1
    }

    /// 与 Kotlin `inLibrary` / ArkTS `suppressNav` 对齐：手机从题库页进入学习页时由外层平行滑动负责转场，
    /// 等页面滑动动画结束后再恢复学习页内部的平行切题滑动。
    private func releaseQuestionSlideSuppression(_ suppressed: Bool) {
        guard suppressed else { return }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 450_000_000)
            workspace.suppressQuestionSlide = false
        }
    }

    private func beginImport() {
        workspace.prepareImport()
        showImporter = true
    }

    private func beginCreateList() {
        workspace.prepareCreateList()
        workspace.newListDialog = store.study == nil ? .name(.library) : .picker
    }

    private func confirmRename(target: Bank, name: String) {
        workspace.renameTarget = nil
        Task { await store.rename(target.id, name: name) }
    }

    private func confirmRemove(target: Bank) {
        workspace.removeTarget = nil
        Task { await store.remove(target.id) }
    }

    private func confirmNameOnlyNewList(name: String, origin: NewListOrigin) {
        workspace.newListDialog = nil
        var ids: [QID] = []
        if origin == .bookmark, let current = store.study?.current.id {
            ids = [current]
        }
        Task { await store.createList(name: name, ids: ids) }
    }

    private func confirmPickerNewList(name: String, ids: [QID]) {
        workspace.newListDialog = nil
        Task { await store.createList(name: name, ids: ids) }
    }

    // MARK: - File import / export

    private func handleImportSelection(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let suggested = StudyStore.suggestedImportName(for: url)
        pendingImport = PendingImport(url: url, suggestedName: suggested)
    }

    private func confirmImport(draft: PendingImport, name: String) {
        pendingImport = nil
        let hadStudy = store.study != nil
        Task { @MainActor in
            let ok = await store.importBank(fileURL: draft.url, name: name)
            guard ok else { return }
            workspace.query = ""
            if !hadStudy, workspace.phonePage == .library {
                withAnimation(MiuixTheme.spring(MiuixSprings.page)) {
                    workspace.phonePage = .study
                }
            }
        }
    }

    private func startExport(_ id: QID) {
        Task { @MainActor in
            guard let payload = await store.exportBank(id: id) else { return }
            exportDocument = JSONExportDocument(text: payload.text)
            exportFilename = "\(payload.name).json"
            showExporter = true
        }
    }

    private func handleExportCompletion(_ result: Result<URL, Error>) {
        switch result {
        case .success:
            exportDocument = nil
            store.exportSucceeded()
        case .failure(let error):
            exportDocument = nil
            let nsError = error as NSError
            if nsError.domain == NSCocoaErrorDomain, nsError.code == NSUserCancelledError { return }
            store.exportFailed()
        }
    }
}
