# 原生 Miuix 适配层（ArkUI · SwiftUI）

Q&A 的 Kotlin 参考实现直接使用 [Miuix](https://github.com/compose-miuix-ui/miuix)（Compose Multiplatform 组件库）。两端复刻不引入 Compose，而是分别用 **ArkUI 原生组件**与 **SwiftUI 原生组件**适配一层可复用的 Miuix 设计系统；业务界面只使用这层组件与 token。

上游基准：`compose-miuix-ui/miuix`，commit `07186eb17090a5a4f8e49c4819cf0a4fd5039466`（2026-12-25，Apache-2.0）。颜色/字体/尺寸/圆角/动效均从该 commit 的源码提取，来源文件列在 token 文件的 `meta.upstream.sources` 中。

## 1. Token 单一来源

唯一事实来源是 `design/miuix-tokens.json`（各仓库内路径一致；根目录 `docs` 工作区也保存一份用于协作）：

```text
design/miuix-tokens.json
ArkTS/design/miuix-tokens.json        # 与上面逐字节相同
Swift/design/miuix-tokens.json        # 与上面逐字节相同
```

两端的 token 文件由生成脚本产生，**不要手改**：

| 平台 | 生成器 | 产物 |
| --- | --- | --- |
| ArkTS | `ArkTS/scripts/generate-miuix-tokens.mjs` | `entry/src/main/ets/miuix/MiuixTokens.ets`、`resources/base/element/miuix_color.json`、`resources/dark/element/miuix_color.json` |
| SwiftUI | `Swift/scripts/generate_miuix_tokens.py` | `QApp/Miuix/MiuixTokens.swift` |

```sh
# 校验三份 canonical 相同 + 两端生成物未过期
bash scripts/check-miuix-tokens.sh

# 修改 design/miuix-tokens.json 后
node ArkTS/scripts/generate-miuix-tokens.mjs
python3 Swift/scripts/generate_miuix_tokens.py
```

两端都提供相同的 token 分组与命名：

- `colors.light` / `colors.dark`：Miuix `Colors.kt` 的全部 53 个颜色角色（ARGB）。ArkTS 生成 `$r('app.color.miuix_*')` 资源并自动跟随深浅色；Swift 生成 `UIColor` 动态颜色（`Color(uiColor:)`），同样跟随系统。
- 派生玻璃色（由 token 文件统一给定，两端一致）：`cardFill`、`sheetFill`、`dialogFill`、`barFill`、`searchFieldFill`、`segmentedTrackFill`、`segmentedIndicatorFill`、`navigationIndicatorFill`、`scrim`、`glassStroke`、`glassHighlight`、`press`。ArkTS 中对应 `MiuixColors.cardFill`、`MiuixColors.glassStroke`、`MiuixColors.press` 等；Swift 中对应同名 `MiuixColors.*`。
- `typography`：Miuix `TextStyles.kt` 全部 14 个样式。ArkTS 用 `MiuixTypography.title3`（`MiuixTextStyle`），Swift 用 `MiuixTypography.title3`（含 `Font.Weight`）。
- `shape`：`card=20`、`plainCard=16`、`textField=16`、`dialog=32`、`dialogButton=16`、`popup=24`、`bottomSheet=28`、`glassSurface=24`、`floatingToolbar=50`、`navigationRailExpanded=20`、`navigationRailCollapsed=22`、`navigationBar=27`、`pill=999` 等。
- `size` / `spacing`：Miuix 组件的公开默认尺寸（导航栏、顶栏、侧栏、弹层、列表等）与 Q&A 应用排版间距。
- `motion`：页面、侧栏、导航胶囊、目录、弹层的弹簧参数（response/damping）与近似时长；两端都用同一组数值映射到各自的动画 API。
- `glass`：卡片/面板透明度、遮罩、描边、阴影参数，以及原厂材质模糊半径 `materialBlurPuredThin=20`、`materialBlurActionBarLight=40`、`materialBlurActionBarDark=60`、`materialBlurPopup=60`、`materialBlurDialog=60`；原生端使用系统 blur/Material + 这些 token 近似上游着色器玻璃效果（边界与映射见下方“玻璃与 AGSL 边界”）。
- `motion.spring.question`（response 0.31s / damping 0.95）与 `shared`（0.29s / 0.94）：按 Kotlin Q&A 的切题 `AnimatedContent` 整宽平行滑动与共享元素飞行提取；`page`（0.24s / 0.95）用于 `HorizontalPager` 手机页面切换。翻页采用**平行式**（新旧页同时整宽滑动，无覆盖视差与透明度衰减），与 Kotlin 参考一致；上游 `miuix-nav` 的 `MiuixDefault` 是覆盖式预设，未用于 Q&A 翻页。
- `app`：应用级常量（断点 740、侧栏宽 26% clamp 240–312、底栏 56、动作胶囊宽度公式、目录/创建题单弹层高度比例、正文最大宽 820 等）。

> 说明：Compose 端的 AGSL/RuntimeShader 玻璃着色器无法在 ArkUI/SwiftUI 中直接复用；原生适配用系统材质 + 半透明填充 + 高光描边 + 阴影逼近。颜色角色、字体、圆角、组件尺寸、间距与动效参数保持一致，因此两端观感统一且可逐项核对。

### 玻璃与 AGSL 边界（原生等价优先）

- 上游 `miuix-glass` 用 AGSL RuntimeShader 叠加多层模糊、颜色混合（PlusDarker/SoftLight/HardLight）、边缘高光与阴影；无 AGSL 时有 fallback。它不是一个可直接在原生端复用的着色器。
- ArkTS（API 26 SDK）：未发现公开的自定义 runtime shader 接口；原生等价为 `backdropBlur` / `backgroundBlurStyle` / `visualEffect(Filter)`。API 12+ 的 `linearGradientBlur` 只作用于组件前景内容，不能做背景渐进模糊；曾用于目录列表顶部做近似，但滚动时会错误模糊可见行并显著拖慢首帧，已移除。实际只用原生 blur/material，不伪造 AGSL 代码。
- SwiftUI（iOS 17+）：平台有 Metal `Shader`，但按“原生等价优先”仍使用系统 Material；不引入自定义 Metal 着色器。`.ultraThinMaterial` ≈ PuredThin，`.regularMaterial` ≈ Popup/Dialog，顶栏 `.thinMaterial` 近似 ActionBarMask（系统 Material 无逐像素半径控制）。
- 材质模糊半径已进入 token（上节）；ArkTS 实际使用 PuredThin 20（导航栏/浮动工具栏/侧栏）、Popup/Dialog/Sheet 60、顶栏浅色 40；深色 60 与玻璃图标按钮 20 的独立材质因性能未启用/为近似。卡片、列表行、搜索框按原厂 `GlassCard`/`GlassTextField` **不自身模糊背景**，只保留半透明填充/描边/阴影；SwiftUI 对应组件 `material: .none`，导航/按钮 `.ultraThinMaterial`、顶栏 `.thinMaterial`、弹层 `.regularMaterial`。
- 目录 BottomSheet：ArkTS 用原生 `backdropBlur` 60 + `sheetFill` + 描边/高光/阴影；列表/内容延伸到屏幕底边，用 `contentEndOffset(bottomInset+12)` 保留滚动余量；搜索框/输入框聚焦时加 2vp primary 边框（130ms）。**未实现**上游 header 悬浮 + AGSL 渐进背景模糊（平台无等价公开 API，前景近似已撤回）；SwiftUI 同样无渐进模糊，且未移植目录整卡 morph/共享元素层。原生组件混搭时统一走 `MiuixGlass*`/Material 语义 token，不再为单个组件手写不同模糊或填充。

## 2. 原生组件层（两端对应）

两端各建一个 `miuix/` 目录（ArkTS：`entry/src/main/ets/miuix/`；Swift：`QApp/Miuix/`），实现应用需要的 Miuix 组件子集；业务视图不得再硬编码颜色、字号、圆角或弹层尺寸。

| Miuix 上游 | 原生组件 | 覆盖的形态/能力 |
| --- | --- | --- |
| 主题（`MiuixTheme`/`ThemeController`） | ArkTS `MiuixTheme` 常量/工具 + 资源；Swift `MiuixTheme` 环境/工具 | 自动深浅色、语义色、字阶、间距、弹簧 |
| `GlassCard` / `Card` | `MiuixCard` | 20 圆角、半透明填充、细描边、低阴影、按下态、可选点击、超椭圆近似（连续圆角） |
| `GlassTextField` | `MiuixTextField` / `MiuixSearchField` | 浅色/深色填充、圆角 16、放大镜、占位、清空按钮、14/16 字阶 |
| `GlassSegmentedTabRow` | `MiuixSegmentedTabs` | 胶囊轨道 + 选中指示胶囊 + 等分 tab + 选中态动画 |
| `GlassNavigationBar` + `GlassFloatingToolbar` | `MiuixNavigationBar`、`MiuixFloatingToolbar`、`MiuixPillButton` | 胶囊底栏图标+标签、选中指示、圆形工具按钮、可变宽/形变 |
| `GlassIconButton` | `MiuixIconButton` | 44×44 圆形/胶囊按钮、玻璃背景、按下态、语义标签 |
| `GlassDialog` + `GlassDialogButton` | `MiuixDialog`、`MiuixDialogButtons` | 遮罩、32 圆角、标题/说明、取消/主操作/危险操作按钮 |
| `GlassBottomSheet` | `MiuixSheet` | 遮罩 + 底部拖拽条、28 顶部圆角、标题/关闭按钮、键盘避让、高度比例 |
| `GlassPopup` / `GlassIconDropdownMenu` | `MiuixPopup` / `MiuixMenu` | 24 圆角、锚定/自动上下翻转、菜单项 44 最小高、图标、危险项、分割线、点击外关闭 |
| `RadioButton` / `Checkbox` | `MiuixRadio`、`MiuixCheckbox` | 选项单选圈、正确态、错误态、多选圆点 |
| `Text`（字阶） | `MiuixText`/样式映射 | 字阶、行高、次级色、截断、可选中 |
| `GlassNavigationRail` | `MiuixSidePanel` | 展开宽度、收起胶囊、圆角 28、边缘高光、内容淡入淡出、分组折叠 |
| Kotlin `AnimatedContent` 切题 + `HorizontalPager` 切页（Q&A 参考） | ArkTS `MiuixNav` 平行滑动 helper；SwiftUI 转场 `.move`/双页 offset | 平行式翻页：新旧页同时整宽滑动，无覆盖视差与淡出；切题用 `MiuixSprings.question`，页面切换用 `MiuixSprings.page`，共享元素飞行用 `MiuixSprings.shared`（与 Kotlin 的 `.31/.95`、`.24/.95`、`.29/.94` 一致）。 |
| `SharedTransitionLayout`（参考 Q&A 的 `Modifier.shared`） | ArkUI `geometryTransition` / 自绘共享元素层；SwiftUI `matchedGeometryEffect` | 元素复用：题库/题单行名称 ↔ 学习页标题、搜索结果题干 ↔ 学习页题干、目录当前项等。ArkTS 完全可实现；若 `geometryTransition` 的绑定限制不适用，使用测量 rect 的 overlay 飞行层。 |
| `GlassShape` / squircle | 统一圆角 + `.clipShape(RoundedRectangle(style: .continuous))` / `clip(true)` | 连续曲率近似 |

组件是**应用内自有的原生实现**，不依赖第三方库，也不声称覆盖 Miuix 上游所有组件；实现列表与差异记录在各仓库 README 与本节。

## 3. 与 Q&A 视觉的映射

参考截图来自 Compose 版，Miuix 的默认 token 恰好对应截图：

- 页面 `surface` 浅色 `#F7F7F7`、深色 `#000000`；
- 卡片使用 `surfaceContainer` 白色 54.9% 覆盖在页面上 → 截图里的 `#FBFBFB`（两端 `glass.cardFillLight` 即 `#8CFFFFFF`；深色 `#12FFFFFF`）；
- 主色 `primary` = `#3482FF`（深色 `#277AF7`）、错误色 `error` = `#E94634`（深色 `#F12522`）；
- 卡片圆角 20、弹层 28/32、搜索框 16、按钮高度与图标按钮 44、导航栏 54/56、动作胶囊 56；
- 字体 17/20/22 的题干、16/17 选项、14 次级、13 脚注、11 导航标签；
- 选中胶囊、搜索框、侧栏/底栏玻璃填充使用 `glass.*` 派生 token。

## 4. 一致性检查与验收

1. `bash scripts/check-miuix-tokens.sh` 通过：三份 canonical 逐字节相同，两端生成物与 JSON 同步。
2. ArkTS 构建通过，生成的颜色资源可被 `MiuixColors` 引用；SwiftUI 源 `swiftc -parse` 通过，Xcode 工程包含 `MiuixTokens.swift` 与组件文件。
3. 业务视图搜索检查：不应再出现魔法色值（除应用图标、品牌图形），颜色/字号/圆角/动效应来自 `MiuixColors`、`MiuixTypography`、`MiuixShape`、`MiuixSpacing`、`MiuixSizes`、`MiuixSprings`、`MiuixAppTokens` 或 Miuix 组件。
4. 深色模式：两端切换系统深色后，背景/卡片/文字/强调色自动跟随；实际验证结果记录在 README 与最终验收中。
5. 对照 Kotlin 截图逐屏检查：手机学习/题库、平板学习/侧栏、目录、创建题单、长按菜单、收藏菜单、对话框、空库与作答态。

## 5. 新增/调整 token 的流程

1. 只编辑 `design/miuix-tokens.json`（或在 `ArkTS/design` 修改后同步到三处）。
2. 运行两端生成器（见 §1），不要手改生成文件。
3. 运行 `bash scripts/check-miuix-tokens.sh`。
4. 若新增 token 名称，在两端 `miuix/` 组件层补充对应语义映射；不要在业务层绕开 token。

## 6. 资产与参考位置

- 截图/录屏：`captures/kotlin/`（Kotlin 参考）与 `captures/arkts/`（ArkTS 验证）；不随源码仓库提交。
- 示例 JSON：`examples/计算机组成原理.json`（173 题）与 `examples/smoke.json`（5 题）；ArkTS 核心自测与 Swift 可选样例测试读取工作区 `../examples`。
- 说明文档：`docs/`（本文件、`porting-spec.md`、`ui-kit.md`）；Kotlin 参考源码在 `Kotlin/`，构建缓存与测试输出不入库。
- 参考版本：Q-App-Kotlin 已更新到 `057c9f0`（新增考试模式/题库分类/资源化与新的 `QuestionTransition` 等）。本轮 ArkTS/Swift 只对齐了与反馈相关的目录整卡/即时起飞/讲解收起/Sheet/搜索框；新版 Kotlin 的考试功能等尚未同步到两端。
