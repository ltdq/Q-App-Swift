# Q&A · iOS（SwiftUI）

Q&A 的 iOS 17+ 复刻工程。共享行为契约、UI 套件与原生 Miuix 适配说明随本仓库提交在 `docs/`（`porting-spec.md`、`ui-kit.md`、`miuix-native.md`），参考实现为 Q-App 项目中的 `Kotlin/`。

当前状态（2026-12-26）：

- 核心层 `QAppCore`、状态层 `StudyStore`、SQLite 持久化、严格 JSON 解析/校验/导出、搜索与 49 个 SPM 单测**已完成并在 Linux Swift 6.0.3 工具链上实际运行通过**；本次 UI 任务未改动核心语义。
- **完整 SwiftUI 界面已实现**（24 个 App Swift 源文件）：原生 Miuix 组件层、iPhone/iPad 响应式工作区、学习页、题库/收藏页、题目目录、书签菜单、长按管理菜单、重命名/移除/导入/创建题单弹层、Markdown+LaTeX、文件导入导出与深浅色。
- Miuix token 由 canonical `design/miuix-tokens.json` 生成 `QApp/Miuix/MiuixTokens.swift`（**生成物，不要手改**）。两端一致性由 `bash scripts/check-miuix-tokens.sh` 校验；本次使用的派生色包含 `glassStroke` / `glassHighlight` / `press`。
- 本机是 Linux，没有 Xcode / iOS 模拟器：本机实际执行了全部 Swift 文件 `swiftc -parse`、Xcode 工程静态校验、核心测试 49 项、纯 Swift 文本工具与 `WorkspaceState` 的 Linux 真编译+逻辑检查。**真实 Xcode 构建已由 CI 通过**：GitHub Actions [`ltdq/iOS-builer`](https://github.com/ltdq/iOS-builer/actions/runs/51929195348)（`macos-26`，run `51929195348`）对 Q-App-Swift commit `e2aa552` 构建 iphoneos Release 并产出未签名 IPA artifact，结果 `BUILD SUCCEEDED`（此前 `335290d`…`2607ac1` 的 Xcode 构建亦均通过）。**Actions 仅用于 CI 编译与产出未签名 IPA**；运行期测试使用开发者本地设备 + Apple ID 个人团队（见[本地真机测试](#本地真机测试apple-id-个人团队)），本次环境未在模拟器/真机运行，未执行 XCUITest 或 `QAppTests`。
- 本次不 git commit（由 root 统一处理）；`.gitignore` 已忽略 `.build/`、构建产物、`DerivedData/` 与本地 `library.db`。

## 功能

### 学习页（`StudyPage` / `LessonActions`）

- 顶栏：题库/题单名（随侧栏展开/折叠位移）、书签按钮（未收藏 `收藏本题`，已收藏 `管理收藏`，图标实心强调色）、目录按钮（`题目目录`）。顶栏是覆盖在状态栏 + 导航栏高度上的半透明玻璃层，滚动时卡片从下方穿过。
- 题干卡（topic 或 `单选题` + Markdown/LaTeX 题干，22pt）、选项卡（A/B/… 22pt 标签列、最小行高 64、行间发丝线）、讲解卡（作答后显示在选项下方 12pt）。
- 作答：未作答点击任意选项提交；正确项文字/字母/单选指示变强调蓝并选中；错选项文字/字母变错误红、右侧显示 X；其余保持中性；作答后不可改选。`查看讲解`（`answer = -1`）只高亮正确项并显示 `答案 X`，不标错选项。
- 讲解标题：`答案 X` / `答对了，答案是 X` / `你选了 Y，答案是 X`；解析非空白时显示可选中 Markdown/LaTeX 文本（默认 17pt、1.56 倍行高）。
- 上一题（首题禁用）/ 查看讲解↔收起讲解 / 下一题（`bank.size > 1` 可用；末题时无障碍标签为 `从头浏览`，点击回到第一题并清空作答）。收起讲解调用 `focus(当前下标)` 清空 answer、保留位置；空库/无 active 时整组禁用。
- 切题：清空作答并持久化；按方向做整宽平行滑动（旧页向反方向整宽滑出、新页整宽滑入，无覆盖/淡出；弹簧 `MiuixSprings.question`，0.31/0.95）并回到顶部；手机从题库页选择/打开搜索结果时由外层页面滑动接管、不叠加内部滑动；讲解展开/收起只在尾部增减，题干/选项屏幕位置保持。
- 收藏菜单：`已有题单`（可展开/收起，按当前题所属勾选，点击即时加入/移除并更新书签状态；无题单时禁用）与 `新建题单`（命名后创建并把当前题加入）。点击外部关闭。

### 题库 / 收藏（`LibraryPage`、`LibrarySidebar`、`LibraryRows`、`CreateListSheet`）

- 手机：顶部搜索框（占位 `搜索`、放大镜、有内容时清空按钮 `清空搜索`）、`题库`/`收藏` 分段控件、列表；底部导航胶囊 + 右侧操作胶囊（`题库` tab 为 `+`/`导入 JSON`，`收藏` tab 为 `+`/`创建题单`）。学习↔题库两页可左右滑动，点击胶囊或选择/打开题目时双页整宽平行位移切换（`MiuixSprings.page`，无覆盖）；打开目录/书签菜单/创建题单/管理菜单/对话框时禁用滑动。
- 平板（宽 ≥ 740pt）：始终显示学习页 + 可折叠侧栏 + 右下浮动工具栏。侧栏默认展开，宽 `clamp(26%, 240, 312)`；折叠为左上角 44 圆形按钮（`收起侧栏` ↔ `打开题库`），内容裁剪淡出且不再可点/可被读屏。侧栏含搜索框、`题库`（导入题库 + 题目搜索结果）与 `收藏`（全部题单）两个可折叠分组，标题行高 48，右侧 `+` 始终可点（`导入 JSON` / `创建题单`）。
- 列表行：题单带书签图标、名称单行省略、`N 题`、当前项蓝字 + 对勾；空项（0 题）仍显示但点击无效。长按任意位置打开管理浮层（`重命名`、`导出题库/题单`（空项禁用）、`移除题库/题单`（错误红））；浮层优先出现在行下方 16pt，靠近底部自动向上翻转并避开安全区。
- 重命名对话框：标题 `重命名题库/题单`、名称输入框（标签 `题库名称/题单名称`）、`取消` / `保存`（空白名称禁用）；保存 trim 后立即生效。
- 移除确认：标题 `移除「name」？`、说明 `将移除此题库/题单和它的学习记录。其他题库或题单中的相同题目会保留。`、`取消` / `移除`（危险色）。
- 导入确认：`文件选择` → 用文件名去掉结尾 `.json`（不区分大小写）预填名称 → 标题 `导入题库`、输入框标签 `题库名称，留空自动命名`、`取消` / `导入`（始终可用）。取消不读取文件；确认后才读取并导入，错误文案与成功 toast 由 `StudyStore` 给出；导入后总是切换 active 并回学习页（手机原本停留在题库页且此前无题库时）。手机已有题库/平板则停留当前页面。
- 创建题单：手机 `收藏` tab 的 `+`、平板侧栏 `收藏` 的 `+` 触发。`study == nil`（空库）时只弹命名框（`新建题单`、`题单名称`、`取消`/`创建`）；有 study 时弹出带选题的 `创建题单` 底部弹层：题单名称、`选择题目`、搜索框、`全选`/`取消全选`（只作用于当前匹配项）、`已选 N 题`、`创建`（名称非空即可用，可选 0 题）、题目行（heading · 来源、题干 2 行、匹配详情、右侧复选圆点，`pick:<uuid>` 标识）。搜索无结果文案 `没找到相关题目`。创建后不切换 active、不自动选中新题单；手机停留在收藏页。
- 无结果文案：题库 tab / 平板题库分组在搜索完成且无匹配题库与题目时显示 `没找到相关题库或题目`；收藏列表无匹配且查询非空时显示 `没找到相关收藏`；**不加**“还没有题库”等参考中不存在的空库占位。
- 搜索：`trim` 后查询，空查询不请求题目结果；列表名称过滤（大小写不敏感包含）与题目搜索独立；每页 64 条，滚动到末尾哨兵触发下一页，全部加载完才显示无结果；来源题库名按 `banks` 解析；点击结果调用 `store.openQuestion(bankId:id:)`（必要时切 active、保留当前题答案/切换后清空作答），手机自动回学习页，过期的结果由 Store 兜底提示且不崩溃。切换搜索词/分组回到列表顶部；开始导入或创建题单时清空搜索并展开对应分组。

### 题目目录（`DirectoryOverlay`）

- 底部弹层：手机 86% 高（满宽）、平板 97% 高（居中约 70% 宽，≤ 680）；遮罩点击关闭；标题 `题目目录`，右上关闭按钮 `关闭目录`，搜索框（`directorySearch`）。
- 行内容：heading + 当前项 `当前` 标签、题干预览 2 行、可选匹配详情；当前题打开时尽量居中（`ScrollViewReader.scrollTo(..., anchor: .center)`，首尾由可滚动范围自然限制）；搜索只包含当前 study 的题目，无结果 `没找到相关题目`。
- 点击其他题目：关闭目录、清空目录搜索、切题并清空作答、回到顶部；点击当前题：只关闭并保留答案。关闭/重开清空搜索。目录打开期间页面滑动与底栏手势被遮罩拦截，目录搜索/滚动与遮罩过渡独立。
- 打开期间 hidden/权限：整个浮层位于最上层，点击不会穿透到学习页。

### Markdown / LaTeX（`RichText`、`LatexText`）

- 支持：空行分段、段内单换行保留、`**加粗**`、`` `行内代码` ``（等宽 + Miuix 反色小胶囊）、`$...$` 与 `$$...$$` 行内公式、`\$` `\*` `` \` `` `\\` 转义；未闭合标记会被丢弃而不裸露 `**`、`$`、反引号。
- LaTeX 子集：`\times \div \pm \mp \cdot \le \ge \neq \approx \equiv \in \notin \subset \cup \cap \infty` 等常见符号（含希腊字母、箭头、求和/积分/偏导等），`\frac{a}{b}` → `a⁄b`（复合分子/分母自动加括号，如 `(2 × 1.2)⁄(1 × 1.5)`），`^`/`_` 与 `{...}` 分组 → Unicode 上下标（`2¹⁰`、`2⁻²³`、`0.1111₂`、`M₄M₃M₂M₁M₀`、`Lᵢ`、`r₁`），`\sqrt{}` → `√(...)`，`\text{}`/`\mathrm{}` 等取内容，`\left`/`\right` 去掉命令保留定界符，`\{` `\}` 输出字面花括号；未知命令去掉反斜杠保留名字。不保证 KaTeX 级排版。
- 解析结果按「源文本 + 字号 + 字重」用 `NSCache` 缓存（颜色由外层 `foregroundStyle` 决定）；解析/题干/选项/预览均通过 `RichText`；解析可开启系统文本选择。
- 列表/目录/创建题单中的题干预览为最多 2 行、尾部省略号。

### 文件导入 / 导出（`RootView`、`FileModels`）

- 导入：`.fileImporter`（`.json`/`.plainText`/`.text`/`.data`，单选；覆盖未知扩展名的 JSON/二进制文件）→ 预填名称 → `NameDialog`；确认后 `store.importBank(fileURL:name:)`（Store 内部处理安全作用域读取与后台线程）；取消不读文件。成功/失败 toast 由 Store 发出，UI 不重复提示。
- 导出：管理浮层 `导出题库/题单`（空项禁用）→ `store.exportBank(id:)` 取内容 → `.fileExporter`（JSON、`"\(name).json"`）；完成回调成功调用 `exportSucceeded()`（`题库已导出`），用户取消不提示，其他失败调用 `exportFailed()`（`导出失败，请检查文件写入权限。`）。导出不切 active、不改学习进度。
- 导出文件名直接使用题库/题单名 + `.json`（参考实现同义；含 `/` 等非法路径字符的名称由系统保存面板处理，未额外清洗）。

### Edge-to-Edge 全屏延伸（本次按用户反馈补充）

- 背景层铺到屏幕四边，状态栏与 home indicator 后面是页面表面色/顶栏玻璃，不出现白色条带：
  - 根背景 `MiuixColors.surface.ignoresSafeArea()`；学习页与题库页背景 `MiuixTheme.surface.ignoresSafeArea()`；学习页顶栏材质背景 `.ignoresSafeArea(edges: .top)`（覆盖状态栏区域）；对话框与底部弹层的遮罩 `.ignoresSafeArea()`；底部弹层玻璃底色再叠一层 `sheetFill.ignoresSafeArea(edges: .bottom)`（覆盖 home indicator 区域）。
  - 可交互内容不进入不可点区域：根 `GeometryReader` 不再整体忽略安全区，它的 `safeAreaInsets`（根布局跨越安全区时非零）被下发给顶栏、内容、底栏、侧栏、工具栏、toast、弹层与弹出菜单；若根布局已位于安全区内则这些值为 0，内容直接沿用 SwiftUI 原生安全区，不会重复留白。`.ignoresSafeArea` 只出现在背景/遮罩/顶栏材质与弹层底色上，不作用于按钮、列表行、输入框等可点内容。
- 学习页（手机与平板）：滚动内容顶部留白 = `topInset + 56pt + 8pt`，底部留白 = `bottomInset + 100pt`；半透明玻璃顶栏（`.thinMaterial` + `barFill` + 底部分割线，近似原厂 actionBarMask 较重的模糊）覆盖在 `topInset + 56pt` 高度上；滚动时卡片从顶栏下穿过。即使根布局在安全区内（`topInset = 0`），顶栏背景也会伸进状态栏区域，标题与书签/目录按钮仍在安全区内。
- 手机底栏（导航胶囊 + 操作胶囊）浮在页面之上：底边距 = `bottomInset + 10pt`，位于 home indicator 上方；学习页/题库页滚动内容底部留白 = `bottomInset + 100pt`，最后一行不会被底栏遮住；底栏后方与 home indicator 区域继续显示页面表面色。
- 平板：侧栏顶部 = `topInset + 8pt`、首边距 = `leadingInset + 12pt`、高 = 可用高减顶部与底部安全区再减 8/12 边距；右下浮动工具栏右边距 = `trailingInset + 12pt`、底边距 = `bottomInset + 12pt`；折叠后的 44 圆形按钮与标题同排且不压状态栏；横屏刘海安全区参与左右留白与正文（≤ 820pt）居中。
- 弹层/浮层：`MiuixSheet` 背景贴屏幕底边（含 home indicator 区域），内容通过 `bottomInset` 留在其上方；`MiuixPopup` 的位置被限制在 `topInset/bottomInset` 安全范围内，靠近底部自动向上翻转；`MiuixDialog` 在可用区域居中并可按 `bottomInset` 上移，遮罩铺满整屏；toast 底边距在底栏/浮动工具栏之上。
- 键盘：根视图不忽略 `.keyboard`；键盘出现时可用几何高度收缩/安全区变化，底栏、弹层与对话框随之上移，输入框不写死屏幕绝对坐标。
- 以上为代码层面的适配，**未在真机/模拟器验证**（根 `GeometryReader.safeAreaInsets` 的取值、旋转与键盘下的实际 inset 需 Xcode 运行确认；若根布局位于安全区内，代码按 insets 为 0 处理）。

### 深色模式与图标

- 所有颜色为 `MiuixColors` 动态颜色（浅/深色自动切换，含 `glassStroke` / `glassHighlight` / `press`）；页面/卡片/弹层/描边/阴影/文字/强调色/错误色均随系统深浅色变化；未在业务视图硬编码颜色、字号、圆角或弹层尺寸。
- 图标用 SF Symbols（`checkmark.bubble`、`book`/`book.fill`、`bookmark`/`bookmark.fill`、`square.grid.2x2`、`magnifyingglass`、`xmark`、`xmark.circle.fill`、`plus`、`chevron.left/right`、`square.and.pencil`、`square.and.arrow.down`、`trash`、`sidebar.left`、`checkmark`）。AppIcon 1024 与 AccentColor（浅 `#3482FF` / 深 `#277AF7`）沿用资源目录。

### 可访问性标识（SwiftUI `.accessibilityIdentifier` / `.accessibilityLabel` / traits）

- 标识：`librarySearch`、`directorySearch`、`listSearch`、`listName`、`newListName`、`bankName`、`importName`、`directoryList`、`explanation`、`toast`、`phoneNavigation`、`phoneActions`、`tabletActions`、`pick:<uuid>`。
- 语义标签：`上一题`、`下一题`、`从头浏览`、`查看讲解`、`收起讲解`、`收藏本题`、`管理收藏`、`题目目录`、`关闭目录`、`关闭创建题单`、`清空搜索`、`收起侧栏`、`打开题库`、`导入 JSON`、`创建题单`、`收起题库`/`展开题库`、`收起收藏`/`展开收藏`、`重命名`、`保存`、`移除`、`取消`、`创建`、`导入`；选中项带 `.isSelected`，正确选项带 `正确答案`/`你的选择` 无障碍值。
- 空项行仍可被读屏识别为禁用选择（点击无效），长按管理菜单为命名无障碍操作。

## 原生 Miuix 层（`QApp/Miuix/`）

组件全部为应用内 SwiftUI 原生实现，不依赖第三方库，只使用生成的 canonical token（`MiuixColors`、`MiuixTypography`、`MiuixShape`、`MiuixSizes`、`MiuixSpacing`、`MiuixGlass`、`MiuixSprings`、`MiuixDurations`、`MiuixAppTokens` 等）：

| 文件 | 组件 | 说明 |
| --- | --- | --- |
| `MiuixTokens.swift` | 生成 token | 由 `scripts/generate_miuix_tokens.py` 生成，勿手改 |
| `MiuixGlass.swift` | `MiuixGlassSurface` / `MiuixGlassBackground` / `MiuixGlassCapsule` / `MiuixGlassCircle` / `MiuixDivider` / `MiuixPressableStyle` | 按原厂材质映射使用原生 Material：导航/浮动栏/图标按钮/侧栏 `.ultraThinMaterial`（≈puredThin 20dp）、弹层/对话框/浮层 `.regularMaterial`（≈popup/dialog 60dp）、顶栏 `.thinMaterial`（≈actionBarMask 40dp，近似）；卡片、列表行、搜索框按原厂不叠加 Material，仅用派生填充（`cardFill`/`searchFieldFill`/`barFill`/`sheetFill`/`dialogFill`…）+ `glassStroke` 描边 + `glassHighlight` 高光 + 低对比阴影；按下态用缩放/透明度与 `press` 覆盖层；连续圆角 |
| `MiuixCard.swift` | `MiuixCard` | 20pt 圆角卡（半透明填充 + 描边 + 阴影，不背景模糊，对齐原版 GlassCard），可选点击/按下态 |
| `MiuixTheme.swift` | `MiuixTheme`、`MiuixIcon`/`MiuixIconSizes`、`MiuixText`、`MiuixSelectableTextModifier`、`MiuixFrameReporter`、无障碍小工具 | 语义色别名（ink/muted/accent/error/surface/disabledInk）、字阶/行距/弹簧映射、图标封装、文本选择与坐标回报 |
| `MiuixButtons.swift` | `MiuixIconButton`、`MiuixPillButton`、`MiuixDialogButtons` | 44pt 图标按钮（可选玻璃圆底）、primary/secondary/destructive/text 胶囊按钮（含禁用色）、等宽按钮行 |
| `MiuixControls.swift` | `MiuixSearchField`、`MiuixTextField`、`MiuixSegmentedTabs`、`MiuixRadio`、`MiuixCheckbox` | 放大镜/占位/清空/搜索键、单行输入框、胶囊轨道 + `matchedGeometryEffect` 选中指示、单选圈与勾选圆点 |
| `MiuixNavigation.swift` | `MiuixNavigationItem`、`MiuixNavigationBar`、`MiuixFloatingToolbar` | 44/56pt 胶囊底栏（选中胶囊 + `.isSelected`）、浮动工具栏玻璃底 |
| `MiuixOverlays.swift` | `MiuixDialog`、`MiuixSheet`、`MiuixPopup`、`MiuixMenuItem`、`MiuixPopupDivider`、`MiuixPopupMetrics`、`MiuixToast`、`MiuixSidePanel` | 遮罩 + 32 圆角/24 内边距对话框；底部弹层（拖拽条、标题/关闭、28 顶圆角、比例高度）；锚定浮层（16pt 间距、空间不足向上翻转、避开安全区）；菜单项（图标/chevron/勾选/危险色/禁用）；侧栏 28 圆角/折叠 44 圆形按钮与内容裁剪淡出 |

与 Miuix 上游的差异：Compose 的 AGSL/RuntimeShader 玻璃着色器无法直接复用；按“原生等价优先”原则，SwiftUI 用系统 Material（`ultraThin`/`thin`/`regular`）与半透明 token 填充 + 描边/高光 + 阴影近似，不对卡片/搜索框叠加 Material，不引入自定义 Metal 着色器（`MiuixGlass.materialBlur*` 仅作为原厂参数记录供两端对齐）；侧栏折叠/展开与指示胶囊用 SwiftUI `matchedGeometryEffect`/spring 动画；不覆盖 Miuix 上游全部组件，只实现 Q&A 所需子集。侧栏分组 chevron 旋转与折叠用 `MiuixDurations.sectionChevron`（`easeInOut`），其余展开/切换/浮层动效走 `MiuixSprings` 的 response/damping；`MiuixDurations`/`MiuixDelays` 的其余时长与延迟未直接使用。

## 目录结构

```text
Swift/
├── QApp.xcodeproj/                      # 由 scripts/generate_xcodeproj.rb 生成（含共享 scheme QApp）
├── QApp/                                # App target（24 个 Swift 源文件）
│   ├── App/QAppApp.swift                # @main：创建 StudyStore，注入 environment + Miuix primary tint
│   ├── Miuix/                           # 原生 Miuix 层（见上表）
│   ├── State/
│   │   ├── WorkspaceState.swift         # @Observable 界面状态 + 搜索分页/搜索词状态/弹层与页面标志
│   │   └── FileModels.swift             # PendingImport、JSONExportDocument(FileDocument)
│   ├── Util/TextUtilities.swift         # LatexText（LaTeX→Unicode、段落切分）、qnaLetter、trim/包含工具
│   ├── Views/
│   │   ├── RootView.swift               # Edge-to-Edge 根布局、响应式/手势/浮层/导入导出编排
│   │   ├── StudyPage.swift              # 顶栏、题干卡、选项卡、讲解卡
│   │   ├── LessonActions.swift          # 上一题/查看讲解↔收起讲解/下一题
│   │   ├── PhoneBar.swift               # 手机底栏（导航 + 操作胶囊）
│   │   ├── LibraryPage.swift            # 手机题库/收藏页
│   │   ├── LibrarySidebar.swift         # 平板侧栏内容 + 分组标题
│   │   ├── LibraryRows.swift            # BankRow/SearchResultRow/LibraryHint/DirectoryRow/PickerRow
│   │   ├── DirectoryOverlay.swift       # 题目目录
│   │   ├── BookmarkMenu.swift           # 书签菜单
│   │   ├── BankMenus.swift              # 长按管理浮层、NameDialog、RemoveConfirmDialog
│   │   ├── CreateListSheet.swift        # 创建题单（带选题）
│   │   └── RichText.swift               # Markdown 行内解析 + AttributedString 渲染 + 缓存
│   └── Resources/Assets.xcassets/       # AppIcon（1024）、AccentColor（#3482FF/#277AF7）
├── QAppCore/                            # 纯 Swift Package（不依赖 SwiftUI）
│   ├── Package.swift
│   ├── Sources/CSQLite/                 # 非 Apple 平台 sqlite3 module map + shim
│   ├── Sources/QAppCore/{QID,Models,QuestionFile,Library,StudyStore}.swift
│   └── Tests/QAppCoreTests/             # 6 个测试文件、49 个 XCTest
├── QAppTests/AppSmokeTests.swift        # Xcode 宿主单测（bundle 身份 + 核心链接）
├── design/miuix-tokens.json             # canonical token 副本（与仓库根一致）
├── scripts/
│   ├── generate_miuix_tokens.py         # 生成 QApp/Miuix/MiuixTokens.swift（勿手改生成物）
│   ├── generate_xcodeproj.rb            # 重新生成 Xcode 工程与共享 scheme
│   ├── verify_xcodeproj.rb              # 静态校验工程、引用、资源与 token 对齐
│   ├── run_core_tests.sh                # Linux 运行 QAppCore 的 49 个单测
│   ├── run_text_checks.sh + text_checks/main.swift    # Linux 真编译+运行 LaTeX/段落/字母工具检查
│   ├── run_state_checks.sh + state_checks/main.swift  # Linux 真编译+运行 WorkspaceState 搜索/状态检查
├── README.md
└── AGENTS.md
```

## 打开、构建与测试（需 macOS + Xcode 15 或更新）

1. `open QApp.xcodeproj`，选择共享 scheme `QApp`。
2. 选择 iOS 17+ 模拟器或真机运行（⌘R）。真机需在 target `QApp` → Signing & Capabilities 选择自己的 Team（工程未写死 `DEVELOPMENT_TEAM`）；个人 Apple ID 的免费 Personal Team 即可，详见下一节。
3. ⌘U 运行 `QAppTests`：宿主为 `QApp.app`，包含 `QAppCore/Tests/QAppCoreTests` 的 6 个核心测试文件与 `QAppTests/AppSmokeTests.swift`（bundle id `org.cy.qna`、显示名 `Q&A`、核心链接）。
4. 应用配置：target `QApp`、显示名 `Q&A`、bundle id `org.cy.qna`、最低 iOS 17、iPhone/iPad（family 1,2）、iPhone 竖/横屏、iPad 四方向、自动生成 Info.plist、`AppIcon` + `AccentColor`。

### 本地真机测试（Apple ID 个人团队）

GitHub Actions（`ltdq/iOS-builer`）**只做 CI 编译与未签名 IPA 产出**（`xcodebuild -sdk iphoneos -configuration Release`，不签名、不跑模拟器/真机、不运行测试）；运行期验证在开发者本地设备用 Apple ID 完成：

1. 在 Xcode 打开 `QApp.xcodeproj`，选中 `QApp` target → **Signing & Capabilities**，勾选 **Automatically manage signing**，Team 选择你的 Apple ID 个人团队（Personal Team）。工程没有写死 `DEVELOPMENT_TEAM`；若提示 bundle id 已被占用，可临时改成自己的唯一 id（如 `com.<name>.qna`）后重新构建。
2. 用数据线连接 iPhone/iPad，在设备上信任开发者证书；iOS 16+ 需在“设置 → 隐私与安全性 → 开发者模式”中开启开发者模式并重启。**没有数据线时**：若本机 Xcode 26 带 Device Hub，可在 Mac 与 iPhone 连接同一 Wi-Fi 后，打开 Xcode → Open Developer Tool → Device Hub → 工具栏 `+` → “Pair Nearby Device…”，按提示在 iPhone 上允许配对并开启开发者模式（首次配对时 iPhone 才可能出现开发者模式入口）；配对后即可把 iPhone 选作运行目标无线运行。更早的 Xcode（或附近配对不可用）仍需要先用 USB 完成一次性配对，之后在 Devices and Simulators 勾选 Connect via network 才可无线使用。
3. 在 Xcode 选择该设备运行（⌘R）。免费 Personal Team 的签名有效期为 7 天，过期后重新运行即可。
4. 也可以先用 ⌘U 在模拟器/真机跑 `QAppTests`，再手工走 spec §7 的功能路径；本仓库没有 XCUITest。
5. 触发 CI 并下载未签名 IPA artifact（CI 不用于运行期测试）：

```sh
gh workflow run ios-build.yml -R ltdq/iOS-builer
gh run list -R ltdq/iOS-builer --workflow ios-build.yml --limit 5
gh run download <run-id> -R ltdq/iOS-builer -n Q-App-<commit-sha>-unsigned-ipa
gh run view <run-id> -R ltdq/iOS-builer --log-failed
```

CI 每次解析 `ltdq/Q-App-Swift` 指定 ref 的最新提交，执行 iphoneos Release 构建并把 `Payload/QApp.app` 打包为 `Q-App-<sha>-unsigned.ipa`（附 `README.txt`）上传为 artifact；每次手动触发都会重新构建并产出新 artifact，不再用 marker 跳过。`QAppCore/.build` 与 `DerivedData` 跨运行缓存。IPA 未签名，不能直接安装；请按上面的个人 Apple ID 方式在本地签名后安装（Xcode 真机运行或本地重签工具）。

### 新增/删除 Swift 文件后

`QApp.xcodeproj` 是生成物，不要手改 `project.pbxproj`。生成脚本每次从磁盘重建工程并扫描：

- `QApp/**/*.swift` → `QApp` target 的 Sources（含 `App/`、`Views/`、`Miuix/`、`State/`、`Util/`）
- `QApp/Resources/` 的直接子项 → `QApp` target 的 Resources
- `QAppCore/Tests/QAppCoreTests/**/*.swift` + `QAppTests/**/*.swift` → `QAppTests` target 的 Sources
- 本地包 `QAppCore` 同时链接进 `QApp` 与 `QAppTests`；共享 scheme `QApp`（Build/Run `QApp`，Test `QAppTests`）

```bash
cd Swift
ruby scripts/generate_xcodeproj.rb   # 重建 QApp.xcodeproj
ruby scripts/verify_xcodeproj.rb     # 校验工程与磁盘文件一致
```

### Linux 上可运行的检查（不需要 Xcode）

```bash
cd Swift
./scripts/run_core_tests.sh      # QAppCore 的 49 个 XCTest（Swift 6.0.3 工具链 + 系统 sqlite3）
./scripts/run_text_checks.sh     # 真编译 + 运行 TextUtilities（LaTeX→Unicode、段落切分、字母/trim）
./scripts/run_state_checks.sh    # 真编译 WorkspaceState（QAppCore + CoreGraphics shim）+ 运行搜索/状态检查
python3 scripts/generate_miuix_tokens.py --check
cd .. && bash scripts/check-miuix-tokens.sh
```

- `run_core_tests.sh` 默认使用 `/home/cy/.cache/swift-toolchain/usr/bin` 的 Swift 6.0.3；本机 `swift-build`/`FoundationXML` 需要 `libxml2.so.2`，脚本会自动尝试 `$HOME/Project/kernel-project/lineage-24.0/prebuilts/clang/host/linux-x86/clang-r547379/lib`（可用 `QAPP_SWIFT_BIN` / `QAPP_LIBXML2_DIR` 覆盖）。
- `run_state_checks.sh` 先用 `swift build` 构建 `QAppCore`，再生成一个只 `@_exported import Foundation` 的临时 `CoreGraphics` 模块（Linux Foundation 已包含 `CGRect/CGSize/CGFloat`），把 `QApp/Util/TextUtilities.swift`、`QApp/State/WorkspaceState.swift` 与 `scripts/state_checks/main.swift` 一起真实编译并链接 `QAppCore` 目标文件运行。它验证搜索分页 64、去重、`searchTerm`/`searchDone`、来源/详情、查询清空、`prepareImport`/`prepareCreateList`/目录搜索清空、弹层对滑动的禁用、空库/有题库初始页等。

## 验证

以下除 CI 一行外，均为本机（Linux，无 Xcode）实际执行结果：

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| Token 三份 canonical 与双端生成物 | `bash scripts/check-miuix-tokens.sh` | `Miuix tokens OK (canonical == ArkTS == Swift).` |
| Swift token 生成物未漂移 | `python3 scripts/generate_miuix_tokens.py --check` | `Miuix Swift token 与 design/miuix-tokens.json 一致。` |
| 全部 Swift 语法解析 | `mapfile -t files < <(find QApp QAppTests QAppCore/Sources QAppCore/Tests -name '*.swift' -not -path '*/.build/*' \| sort); swiftc -parse "${files[@]}"` | 36 个文件，退出码 0（24 个 App 源文件 + 1 个 App 测试 + 5 个 Core 源 + 6 个 Core 测试） |
| 文本工具真编译+逻辑检查 | `./scripts/run_text_checks.sh` | `TextUtilities checks passed: 19 LaTeX render cases, 19 raw-syntax guards, 3 paragraph cases, letter/trim helpers.` |
| 界面状态真编译+搜索逻辑检查 | `./scripts/run_state_checks.sh` | `WorkspaceState checks passed: load/import/search paging(64)/dedupe/detail/filters/query reset/overlay guards/page init` |
| 核心编译 + 49 个单测 | `./scripts/run_core_tests.sh` | `Executed 49 tests, with 0 failures (0 unexpected)`；`swift test` 无编译 error |
| 工程生成 | `ruby scripts/generate_xcodeproj.rb` | QApp 24 个 Swift 源 + 1 个资源；QAppTests 6 个核心测试 + 1 个 App 测试 |
| 工程静态校验 | `ruby scripts/verify_xcodeproj.rb` | 全部 `ok`，退出码 0（target/配置/本地包/源与资源完整性/scheme/资源/AccentColor 对齐） |
| 真实 Xcode 构建与 IPA（CI，非本机） | GitHub Actions [`ltdq/iOS-builer`](https://github.com/ltdq/iOS-builer/actions/runs/51929195348)（`macos-26`）run `51929195348`，Q-App-Swift commit `e2aa552`；另 `335290d`…`2607ac1` 也已通过 | `xcodebuild BUILD SUCCEEDED`；产物 `Q-App-e2aa552…-unsigned-ipa`（含 `Q-App-…-unsigned.ipa`；未签名，需本地 Apple ID 重签） |

**未验证 / 仅本机静态或逻辑验证的部分（本机没有 Xcode / iOS 模拟器 / 真机）**：

- iOS 模拟器/真机启动与交互、手势/滚动/键盘的运行时行为、XCUITest/手工 UI 流程、`QAppTests`（含 `AppSmokeTests`）均**未在本次环境执行**；CI 只用 `xcodebuild build` 验证可编译（不签名、不跑模拟器/真机）。运行期测试请按[本地真机测试](#本地真机测试apple-id-个人团队)在本地设备 + Apple ID 个人团队完成。
- 本机所有 SwiftUI 视图（`QApp/Views/**`、`QApp/Miuix/Miuix*` 中除生成 token 之外的部分、`QAppApp`）只做了 `swiftc -parse`；其 Swift 类型检查与现实设备表现以 CI 构建和后续模拟器验证为准。
- Edge-to-Edge 在设备上的实际安全区数值、滚动穿透顶栏/底栏效果、旋转、键盘、深浅色、字号动态缩放等运行时表现；
- `.fileImporter` / `.fileExporter` 的真实文件选择/保存/取消回调、iCloud/安全作用域细节；
- 无障碍标识/标签按 spec 编写，但未在 Xcode/XCUITest 中运行验证；`run_core_tests.sh` 覆盖的是 SPM 的 49 个核心测试。

## 核心层（`QAppCore`）

`import QAppCore` 即可使用全部模型、持久层与状态层；模块只依赖 Foundation、Observation 与系统 SQLite3（Linux 经 `CSQLite`），**不依赖 SwiftUI**。

### 模型与行为

- `QID`：16 字节标识符，`Comparable` 按无符号字节序比较（等价于 SQLite BLOB 排序）；`QID.v7()` 与 Kotlin 2.5 `Uuid.generateV7()` 一样使用「48 位毫秒时间戳 + 版本 7 + 12 位单调计数器（rand_a）+ 62 位随机值（rand_b + variant `10`）」；同一毫秒严格递增，时钟回拨沿用上次时间戳递增计数器，溢出时时间戳 +1 并重新播种。提供 `bytes`、`init?(bytes:)`、`init?(uuidString:)`、`description`（标准 36 位小写 UUID 文本）。题单/题目/题库 ID 不写入 JSON。
- `Option` / `Question`：`heading` 为 `topic` 空白时 `"单选题"`，否则原样返回 `topic`（保留前后空格）。`Question.matches(_:)`、`Question.matchDetail(_:)`、`String.excerpt(_:)` 对齐参考实现，供目录与创建题单做本地过滤（不涉及来源/分页）。
- `Bank`（`id/name/size/isList`）、`Item`（`question/id/listIds`，`saved == !listIds.isEmpty`）、`Study`（`banks/bank/items/position/answer`，`current`）：
  - `Study.focus(_ position:)` 总会清空 `answer`；`Study.focus(id:)` 对当前题返回自身（保留答案），找不到返回 `nil`（用于过期搜索结果），其余情况切题并清空答案。
  - `position` 是 `items` 下标；`answer`: `nil` 未答、`-1` 查看讲解、`>= 0` 所选选项下标。
  - `Study.items` 为 `[Item]`，与参考顺序一致：题单/题库内题目按题目 UUID 字节序升序（v7 单调生成，等价于首次导入顺序）。

### 严格 JSON（`QuestionFile.read` / `QuestionFile.write`）

- 手写严格 JSON 解析器（不依赖 `JSONSerialization` 的 Bool/Number 桥接差异）：顶层数组；每项必须恰好含 `type/stem/options` 与可选 `analysis/topic`，拒绝未知字段（含 `id`）；`type` 必须是 JSON 数字整数（32 位范围内且仅为 1；字符串 `"1"`/`"单选题"`、`true`、`1.0`、`1e0`、越界整数都是格式错误）；`stem` 非空白；`options` 为 2..26 个对象，`text` 非空白字符串、`correct` 可省略且必须是布尔、恰好一个 `true`；`analysis`/`topic` 可省略且必须是字符串。
- 先完整解码全部项，再按项、按 `type → stem → options → correct` 顺序做语义校验，错误文案逐字对齐：
  - 结构/类型/语法错误：`JSON 格式或字段有误。请按题库示例检查文件。`
  - 空数组：`题库中没有题目。`
  - 题型错误：`数组第 N 项的题型不支持，目前仅支持单选题。`
  - 缺题干：`数组第 N 项缺少题干。`
  - 选项数量/空白：`数组第 N 项需要 2 至 26 个非空选项。`
  - 正确选项数量：`数组第 N 项必须有且只有一个正确选项。`
- 导出为 4 空格缩进格式化 JSON，字段顺序 `type, stem, options, analysis, topic`，省略 `correct=false`、空 `analysis`、空 `topic`，不写内部 id；空列表导出 `[]`。解析失败不触碰已有数据（`importBank` 在解析成功后才开启写事务）。

### SQLite 持久层（`Library`）

- `try Library(path:)`；`":memory:"` 与文件路径均可；`initialize()` 幂等建表并返回 `Study?`；`close()` 可显式关闭（deinit 也会关闭）。系统 SQLite3 C API，开启 `PRAGMA foreign_keys = ON`，写操作用 `BEGIN IMMEDIATE` 事务，出错回滚。
- 表结构：`banks(id BLOB PK, name, is_list, active, size, current_question BLOB, answer)`、`questions(id BLOB PK, type, stem, analysis, topic)`、`options(question, choice, text, correct)`、`bank_questions(bank, question)`；触发器 `remove_unreferenced_question` 清理不再被任何题库/题单引用的题目及其选项。
- 公开方法：`initialize()`、`importBank(source:name:)`、`createList(name:ids:)`、`toggleList(id:item:)`、`banks()`、`select(id:)`、`remove(id:)`、`rename(id:name:)`、`load()`、`search(query:after:)`、`exportBank(id:)`、`saveProgress(_:)`。
- 语义：`importBank` 总是把新题库设为 active（其余清零）、自动命名从 `未命名题库`、`未命名题库 2`… 选首个未用名称（显式名称可重复）；`createList` 不切 active；`toggleList` 加入时 `size+1` 且原无当前题时指向它，移除当前题时顺延到更大的最近 UUID、否则回到最大 UUID 并清空答案，`size` 变 0 则取消 active，随后在无 active 且存在非空项时选最小 id 的非空项为 active；`remove` 删除题库并走同一 fallback；`select` 只允许非空项；`saveProgress` 持久化 `current_question` 与 `answer`；`load` 恢复 active 题库、当前题、答案与全部 `listIds`。
- 搜索（逐行 SQL 扫描，无 FTS5）：查询空白返回 `[]`；匹配 `topic/stem/选项文本/analysis`（大小写不敏感，SQLite `lower()` 仅 ASCII，与参考相同；`%` `_` 等按普通文本）；若查询是 `"单选题"` 的子串则所有题目命中；按题目去重；来源为包含该题的所有 bank 中 `is_list` 小者优先、同类按 bank id 字节序最小；结果按 `questions.rowid`（创建顺序）排序，每页 64 条，`SearchHit.cursor` 传回 `after` 取下一页。`detail`：题型匹配时 `topic` 空白为 `""` 否则 `"单选题"`；否则 `topic/stem` 命中为空；否则首个命中选项 `"选项 · 摘要"`；否则解析 `"解析 · 摘要"`；摘要从首次匹配前 12 字符开始、最长 64 字符、换行替换空格、按截断加 `…`。
- 已知与参考的差异：搜索未用 FTS5 trigram（性能优化，不影响结果/分页）；`excerpt` 用 Swift `Character` 计数（参考按 UTF-16 下标，仅影响非 BMP 字符窗口边缘）；`select` 对空项/不存在项先校验拒绝（不改 active）。

`StudyStore.defaultDatabasePath()` 返回 Application Support 下的 `library.db`（目录不存在时创建）。

## 状态层（`StudyStore`）

`@MainActor @Observable public final class StudyStore`，在 `QAppCore` 中；UI 直接 `import QAppCore`，用 `@Environment(StudyStore.self)` 读取。数据库操作经私有 actor 串行执行，状态在主线程发布；默认 `init` 会自动调用一次 `load()`。

| 属性 | 说明 |
| --- | --- |
| `study: Study?` | 当前 active 学习状态；`nil` 表示无 active（空库或只剩空题单） |
| `banks: [Bank]` | 全部题库 + 题单，按 id（创建顺序）升序 |
| `isLoaded: Bool` | 首次加载是否成功；`false` 时界面显示加载或 `loadError` |
| `loadError: String?` | 加载失败文案（`无法打开题库，请检查设备存储空间。`）；`load()` 开始时清空 |
| `toast: ToastMessage?` | 当前 toast（`id` + `text`）；FIFO 队列，展示后调用 `dismissToast()` 前进到下一条 |

| 方法 | 说明 / 提示文案 |
| --- | --- |
| `load() async -> Bool` | 打开数据库并建表、发布当前状态；失败时 `isLoaded` 保持 `false`、`loadError` 为加载失败文案；重试再次调用即可 |
| `select(_ id: QID) async -> Bool` | 切换 active 并恢复该题库/题单的当前题与答案；空项/不存在项返回 `false` 且不改状态（`无法打开这个题库。`） |
| `openQuestion(bankId: QID, id: QID) async -> Bool` | 搜索结果/目录跳题：必要时先切 active；目标是当前题则保留答案，否则切题、清空答案并保存；过期题目不崩溃，回读数据库状态并 toast `无法打开这道题。` |
| `createList(name: String, ids: [QID]) async -> Bool` | 以 `name.trim()` 创建题单，`ids` 为选中的题目 id（可空）；不切 active；空名称不做额外校验（UI 禁用“创建”）；重名允许 |
| `toggleList(_ id: QID) async -> Bool` | 当前题加入/移出题单，更新 `listIds`/`saved`、题单 `size`/当前题、fallback 与无引用清理；失败 toast `未能保存收藏。` |
| `remove(_ id: QID) async -> Bool` | 移除题库/题单并级联清理；必要时 fallback（可能 `study == nil`） |
| `rename(_ id: QID, name: String) async -> Bool` | `name.trim()` 后保存，active 不变；失败 toast `重命名失败。` |
| `importBank(source: String, name: String? = nil) async -> Bool` | 解析+校验+写入并设为 active；名称 trim 后为空则自动命名；成功 toast `已将 N 道题导入「bankName」`；解析/校验失败 toast 对应文案且不改数据 |
| `importBank(fileURL: URL, name: String? = nil) async -> Bool` | 后台读取文件（处理安全作用域）后同上；读失败 toast `导入失败，请检查文件是否可读。` |
| `exportBank(id: QID) async -> ExportPayload?` | 返回 `{name, text}`（不弹提示），用于 `.fileExporter`；失败 toast 导出失败文案 |
| `exportBank(id: QID, to url: URL) async -> Bool` | 后台写文件；成功 toast `题库已导出`，失败 toast `导出失败，请检查文件写入权限。` |
| `exportSucceeded()` / `exportFailed()` | `.fileExporter` 完成回调使用：`题库已导出` / `导出失败，请检查文件写入权限。` |
| `search(query: String, after cursor: Int64 = 0) async -> [SearchHit]` | 查询 trim；空/空白返回 `[]`；每页最多 `searchPageSize`（64）条，下一页用上一页最后一条的 `cursor` |
| `respond(_ choice: Int) async -> Bool` | 设置答案（选项下标或 `-1` 查看讲解）并持久化；失败 toast `未能保存学习进度。` |
| `focus(_ position: Int) async -> Bool` | 切到指定下标题目并清空答案（`focus(study.position)` 即收起讲解；末题下一题用 `(position + 1) % bank.size`）；越界返回 `false` 且不改状态 |
| `dismissToast()` | 清空当前 toast 并前进到队列下一条 |
| `static suggestedImportName(for url: URL) -> String` | 去掉结尾 `.json`（不区分大小写），其余原样 |
| `static defaultDatabasePath() -> String` | Application Support/library.db |

### UI 状态层（`QApp/State/WorkspaceState.swift`）

- `@Observable final class WorkspaceState`（仅界面状态，不持久化）：`phonePage`、`sidebarExpanded`、`libraryTab`（0 题库 / 1 收藏）、`banksExpanded`、`favoritesExpanded`、`query`、`searchTerm`、`hits`、`searchDone`、`directoryOpen`、`directoryQuery`、`questionDirection`、`suppressQuestionSlide`（手机从题库页进入学习页时由外层页面滑动接管，学习页内部切题瞬切，页面动画结束后恢复）、`bookmarksOpen`、`bookmarksAnchor`、`bookmarksExpanded`、`bankMenu`、`renameTarget`、`removeTarget`、`newListDialog`。
- `reloadSearch(store:)` / `loadMoreSearch(store:)`（`@MainActor`）：按 `searchTerm` 记录当前结果对应的已 trim 查询词；换代计数丢弃过期页；按 id 去重；`searchDone = page.count < 64`。`loadMoreSearch` 只在查询词与 `searchTerm` 一致、未完成、未加载中时继续。输入变化的那一帧不会展示旧结果或误报“没找到”。
- `prepareImport()` 清空搜索并展开题库分组；`prepareCreateList()` 清空搜索并展开收藏分组；`openDirectory()/closeDirectory()` 清空目录搜索；`openBookmarkMenu(anchor:)` 重置“已有题单”为收起；`swipeEnabled` 在目录/书签/管理菜单/新建题单/重命名/移除任一打开时为 false。
- 导入/导出与对话框状态由 `RootView` 的 `@State` 持有（`pendingImport`、`exportDocument`、`exportFilename`、`showImporter`、`showExporter`）；`PendingImport` 在确认前不读取内容。

## 测试覆盖（`QAppCore/Tests/QAppCoreTests`，49 个）

- `UUIDv7Tests`（3）：v7 版本/变体位、2000 个 id 唯一且严格递增、时间戳范围、字节/字符串往返、字节序排序与 QID 比较一致。
- `QuestionFileTests`（16）：最小与完整题目解析、转义/Unicode 代理对、各类畸形 JSON、严格字段类型/未知字段（`id` 等）、`type` 非数字/浮点/越界、全部语义校验文案与 1-based 下标、错误优先级、导出格式/省略默认字段/转义往返、`heading`/`matches`/`matchDetail`/`excerpt` 窗口与省略号、真实 173 题样例解析（样例存在时）。
- `SearchTests`（5）：145 题跨 64 条分页与去重、共享题单只出现一次、`"单选题"`/引号/下划线/百分号/中文按文本匹配、来源题库优先于先创建的题单、移除来源后的接替、字段匹配与 `detail`（题型/主题/选项/解析/摘要截断）、UUID/数字/空白不匹配。
- `LibraryTests`（11）：空库多次重开、自动命名与显式名称、import/select/rename 持久化恢复、重复导入的独立 v7 id 与 JSON 不含 id、题单共享题目与独立进度、题库/题单移除后的级联与行数/外键检查、混合题单、移除当前题顺延与回到最大 UUID、空题单变空后的 active fallback 与复用、编辑其他题单保留当前题/答案、移除题库 fallback、非法导入不改变数据与选择、空/不存在项 select 被拒绝、真实 173 题 SQLite 往返与分页。
- `StudyStoreTests`（14）：空库加载与默认 autoLoad、加载失败（缺目录）后重试、导入名称 trim/自动命名/重复名称/错误不改变状态/toast 队列、文件导入与文件名预填/读失败、作答/查看讲解/收起讲解/翻题的持久化与重开恢复、创建题单 trim 且不切 active、无 active 时创建空题单、空项 select 拒绝与越界 focus、收藏加入/移除/顺延/fallback/级联/重开、跨题库独立进度、`openQuestion` 切题库/保留当前题答案/过期结果不崩溃、搜索 trim 与 70 题分页、重命名/移除/fallback、导出 payload 与直接写文件/toast。

## 已知限制与未验证项

- **跨端差异（平行翻页对齐后更新）**：翻页两端已统一为平行式。学习页切题均为新旧页同时整宽反向移动、无覆盖/淡出，使用同一弹簧 `MiuixSprings.question`（0.31/0.95）：ArkTS 以 `MiuixNavParallel` + 旧页静态快照实现，SwiftUI 以 `AnyTransition.asymmetric(.move(edge:))` 实现；前进时新页自右侧滑入、旧页向左滑出，后退反向。手机学习↔题库切换两端均为双页整宽平行位移（`MiuixSprings.page`）。从题库页选择/打开搜索结果时由外层页面滑动接管、学习页内部不再叠加滑动的抑制逻辑三端对应（Kotlin `inLibrary` / ArkTS `suppressNav` / SwiftUI `suppressQuestionSlide`）；侧栏切库、搜索结果打开（平板）与目录跳转仍播放学习页内部平行切题。**当前剩余跨端差异仅剩 SwiftUI 端尚未实现的增强项**：ArkTS 的“题库/题单行名称 ↔ 学习页标题”“搜索结果题干 ↔ 学习页题干”共享元素飞行层（SwiftUI 未实现，`MiuixSprings.shared` 已生成供后续使用），以及 TabRow/目录 morph 等局部形变动画未在 SwiftUI 逐一复刻；这些差异不影响交互与布局语义。
- **构建已验证、运行期待本地验证**：真实 Xcode 构建已由 CI 通过（`macos-26`，run `51919859730` / Q-App-Swift `17ed732`，`BUILD SUCCEEDED`）；本机 Linux 只做了 `swiftc -parse`、工程静态校验与纯逻辑检查。**本次环境未在模拟器/真机运行**：Edge-to-Edge 安全区与滚动穿透、键盘、旋转、手势切页、分页哨兵、深浅色、文件选择器、toast 定时与 VoiceOver/XCUITest 均需在本地设备 + Apple ID 个人团队上实测；`QAppTests` 未在本次环境执行。
- Markdown 只实现需求中的行内子集（粗体、行内代码、行内/块级公式、段落与换行）；标题、列表、引用、围栏代码块、链接、表格未实现（参考规格标为可选）。LaTeX 为 Unicode 近似（无斜体/数学字体/真正分式排版），未知命令去反斜杠保留名字；不保证复杂公式的视觉精确度。
- 搜索复用 `StudyStore.search` 的逐行 SQL 扫描（未用 FTS5）；173 题规模无性能问题；`excerpt` 用 Swift Character 计数（非 BMP 字符窗口边缘可能与参考差一个字符）。
- 列表使用 SwiftUI `ScrollView + LazyVStack`；分页哨兵在 iOS 上通过 `onAppear` 触发加载下一页，属于常规但未实机验证的懒加载行为；极少数情况下需要轻微滚动才触发下一页。
- 书签菜单/管理浮层的定位基于 `MiuixFrameReporter` 回报的全局坐标 + `MiuixPopup` 翻转计算；长按菜单的横向锚点为行宽约 20% 处的近似（参考为按压点精确 x）。
- 长按题库行使用 `.onTapGesture` + `.onLongPressGesture`；Root 在选择回调里对“管理菜单已打开”做了防抖保护，避免长按后误触选择（该交互未在真机验证）。
- Edge-to-Edge 未在真机/模拟器验证：根 `GeometryReader.safeAreaInsets` 在 iOS 17/18 上的实际取值、键盘弹出时 `size`/`safeAreaInsets` 的变化、横屏刘海、iPad 分屏与旋转下的布局均需 Xcode 运行确认；顶栏材质背景通过 `.ignoresSafeArea(edges: .top)` 延伸进状态栏。若实机上根布局跨越安全区且 `safeAreaInsets` 非零，按 insets 手动留白；若根布局已在安全区内（insets 为 0），内容沿用原生安全区、背景单独延伸，不应重复 inset。
- 名称可任意（允许重名/含 `/`）；导出默认文件名直接用名称 + `.json`，极端字符由系统保存面板处理。
- 数据库只有初始 schema（`CREATE TABLE IF NOT EXISTS`），无版本迁移表；`library.db` 位于 Application Support，测试使用 `:memory:` 或临时路径。
- 示例题库不随应用分发；测试内联构造数据，另有两个可选核心测试读取 `../examples/计算机组成原理.json`（缺失/不可读时跳过）。
- `QAppTests/AppSmokeTests.swift` 仅 Xcode 可运行，Linux 未执行；本次未改动 `QAppTests`。
- 本机 `.build/` 等构建产物已被 `Swift/.gitignore` 忽略；未做 git commit。
