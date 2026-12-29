# 主题与色彩系统（MD3 语义层级与可配置强调色）

应用采用 **Google Material Design 3 语义表面层级**，在浅色、深色与纸张三套基础材质主题上提供高对比度、无淡紫洗色的中性／暖纸界面，并将主题强调色独立为可配置选项（默认鸢尾紫）。

## 表面层级与角色映射

主阅读与画布区域（`canvas`）对比度最强、最清透；侧栏与顶栏（`sidebar`）退后半级；卡片、气泡与控件以柔和明度差自然浮起，不靠装饰性描边或淡色洗底制造层次。

| 语义角色 | 用途 | 浅色（`light`，默认） | 深色（`dark`） | 纸张（`paper`） |
| --- | --- | --- | --- | --- |
| `sidebar` | 侧栏、顶部标题栏、窗口外框 | `#F4F4F6` | `#1E1E21` | `#F1ECDB` |
| `canvas` | 主阅读、聊天、工作流画布、设置内容区、启动页底色、浅色/纸张标准对话框（`AppDialogStyle.backgroundColor`） | `#FFFFFF` | `#151517` | `#FAF7EE` |
| `card` | 卡片、用户气泡、语音台词底板、浅色/纸张弹窗内列表卡片 | `#F4F4F6` | `#202024` | `#F2EDDD` |
| `popup` | 弹出菜单、下拉浮层、浅色/纸张输入工作面 | `#FFFFFF` | `#26262B` | `#FFFFFDF8` |
| `control` | 搜索框、中性按钮、设置分组内控件底色、深色标准对话框 | `#ECECEF` | `#29292F` | `#EAE3CF` |
| `tertiary` | 第三层嵌套／按下态表面 | `#E6E6EA` | `#303037` | `#E4DCC6` |
| `textColorPrimary` | 主文字 | `#18181B` | `#ECECEF` | `#2B2620` |
| `textColorSecondary` | 次级文字与常规图标 | `#52525B` | `#A8A8B3` | `#5A5146` |
| `textColorTertiary` | 辅助说明与弱化标签 | `#686870` | `#91919E` | `#6A6155` |
| `dividerColor` | 细分割线 | `#E4E4E7` | `#323238` | `#DFD8C2` |

历史兼容字段由语义角色统一赋值：`primary` 映射至 `card`，`secondary` 映射至 `canvas`。新增界面优先直接引用 `sidebar`、`canvas`、`card`、`popup`、`control`。

### Material 3 `ColorScheme` 约束

`MaterialPalette.colorSchemeFor` 会将 `surfaceTint` 设为透明，并把 `primaryContainer` / `secondaryContainer` / `tertiaryContainer` 等容器底色显式覆盖为中性／暖纸表面色，避免 `ColorScheme.fromSeed` 在按钮、芯片和弹窗中自动混入发脏的淡紫或淡彩洗色。

### 状态语义色（WCAG 对比度 ≥ 4.5:1）

状态色独立于用户强调色，确保成功、警告、危险含义稳定且可辨：

| 语义字段 | 浅色 | 深色 | 纸张 |
| --- | --- | --- | --- |
| `errorColor` / `onErrorColor` | `#C5221F` / `#FFFFFF` | `#F47474` / `#18181B` | `#B3261E` / `#FFFFFF` |
| `successColor` | `#136F34` | `#4CC366` | `#176B35` |
| `warningColor` | `#A64B00` | `#F59E0B` | `#9A4300` |

## 三套基础主题与显示顺序

- `ThemeType.light`（浅色 · 素白）：**默认主题**。
- `ThemeType.dark`（深色 · 石墨）。
- `ThemeType.paper`（纸张 · 暖笺）。

个性化设置中的 `ThemePicker` 固定按 **浅色 / 深色 / 纸张** 顺序展示。执行「恢复默认设置」时调用 `ThemeProvider.resetAppearanceDefaults()`，恢复为浅色主题与默认鸢尾紫强调色。

## 可配置主题强调色

强调色仅用于主操作按钮、开关、选中指示条、焦点框和链接，不影响大面积背景纯净度。定义于 `lib/core/theme/definition.dart` 的 `ThemeAccent` 与 `lib/core/theme/material_palette.dart` 的 `MaterialPalette.resolveAccent`：

| 枚举值 | 中文名 | 浅色 | 深色 | 纸张 |
| --- | --- | --- | --- | --- |
| `purple`（默认） | 鸢尾紫 | `#6D58C4` | `#8B78E0` | `#634EB8` |
| `blue` | 谷歌蓝 | `#1A73E8` | `#609BF7` | `#1D63C2` |
| `teal` | 青瓷绿 | `#0F766E` | `#34BFA9` | `#0E6A63` |
| `terracotta` | 赤陶暖橙 | `#B84F30` | `#E58567` | `#A84426` |
| `rose` | 玫瑰莓红 | `#B22960` | `#E474A2` | `#9E2354` |
| `graphite` | 石墨极简 | `#27272A` | `#E4E4E7` | `#38322B` |
| `custom` | 自定义 | `#RRGGBB` 校验解析 | 同左 | 同左 |

- `onAccent` 由 `MaterialPalette.readableForeground` 按对比度自动选择白色或 `#18181B`。
- `accentMutedColor`、`accentForegroundColor` 随当前强调色动态派生，不再在组件内写死紫色。
- 强调色持久化键为 `accent` 与 `customAccent`（经 `ThemeProvider.parseHexColor` / `formatHexColor` 归一化为大写 `#RRGGBB`）。

## 聊天输入区三层明度分离

为避免输入框外框、内层输入区与主画布融色，定义于 `MaterialThemeRoles`：

| 层级 | 浅色／纸张 | 深色 | 用途 |
| --- | --- | --- | --- |
| 主画布 | `canvas` | `canvas` | 对话背景 |
| 外层框架 `assistantFrameColor` | `card` | `card` | 输入框外框（`ai-composer-context-layer`，配合 `AppElevation.floating` 四边阴影与画布和内层自然分层） |
| 内层工作面 `assistantQueueSurfaceColor` | `popup` | `control` | 文字输入区、待发送队列、批准面板、提问面板 |

## 跨模块联动与同步

- **托盘独立窗口**：`TraySync` 通过通道向系统托盘窗口同步 `theme`、`accent`、`customAccent` 与 `reduceMotion`；`TrayMenuApp` 按相同参数实时重建主题。
- **AI 工具**：`SettingsToolHandler` 的 `set_theme` 按 `ThemeType.values` 校验，已支持 `dark`、`light`、`paper`。
- **通用配置导入导出**：`ApplicationConfiguration` 新增 `accent`（缺省回退默认 `purple`）与可选 `customAccent`，详见[配置文件](configuration-file.md)。
- **平滑过渡**：`AppTheme.adaptiveSurface` 配合 `lightProgress` / `darkProgress` 支持三态切换动画，并在减少动画模式下直接跳至目标色。
- **阴影与海拔**：统一由 [海拔与阴影规范](elevation-and-shadows.md) 管理。
- **失焦 / 禁用图标与标题色（`inactiveIconColor`、`inactiveTextColor`）**：三套主题统一按 `text1` 的 **38% 不透明度**派生（对齐 MD3 与 Windows 11 窗口失焦标准），确保标题栏 `LilygoBox` 标题、图标按钮、`— □ ×` 窗口控制按钮与禁用态图标在失焦时同步平滑退淡（`InteractionDecoration.color`，`150 ms`），不与 `text3` 三级文字色混用；彩色按钮失焦时同样按 `alpha * 0.38` 与底色混合（`title_bar_icon_button.dart`）。

## 激活态图标填充（MD3 Material Symbols FILL）

遵循 Google Material Design 3 导航与切换图标规则：未选中／未激活状态使用描边图标（`FILL = 0`），选中／激活状态平滑切换为实心图标（`FILL = 1`）。统一通过 `lib/core/widgets/animated_symbol_icon.dart` 的 `AnimatedSymbolIcon` 驱动 `180 ms`（`Curves.easeOutCubic`，尊重系统减少动画设置）的变量字体 `FILL` 轴过渡。

已接入位置：

- 主侧栏导航项（`lib/app/shell/widgets/sidebar_navigation_item.dart`、`lib/app/shell/pages/page.dart`）：未显式传入 `iconFill` 时自动跟随 `isSelected`。
- 设置侧栏分类导航（`lib/features/settings/presentation/widgets/split_view.dart`）：所有分类图标随选中态切换实心／描边。
- 设备详情底部悬浮导航（`lib/features/devices/presentation/widgets/device_detail_navigation.dart`）：激活标签切为实心。
- 顶部标题栏切换按钮（`lib/core/widgets/title_bar_icon_button.dart`、`lib/app/widgets/title_bar.dart`）：侧栏开关、设置入口与右侧工作区开关通过 `isActive` 驱动实心状态。
- 右键／下拉菜单项（`lib/core/context_menu/right_click_menu.dart`）：带图标的已选中项自动切为实心，未选中项保持 `FILL = 0`。

部分仅含线条的符号（如 `tune`、`link`）本身无内部填充区域，传入 `fill = 1` 时会自动保持线条外观，不会产生报错或变形。

## 主要实现与验证

- 核心定义：`lib/core/theme/definition.dart`、`lib/core/theme/material_palette.dart`、`lib/core/theme/provider.dart`、`lib/core/theme/update_scope.dart`
- 设置界面：`lib/features/settings/presentation/widgets/theme_picker.dart`、`lib/features/settings/presentation/widgets/personalization_content.dart`、`lib/features/settings/presentation/widgets/general_content.dart`、`lib/features/settings/data/application_configuration.dart`
- 托盘与工具：`lib/app/widgets/tray_sync.dart`、`lib/app/tray/menu_app.dart`、`lib/features/assistant/data/settings_tool_handler.dart`
- 本地化：`lib/l10n/app_zh.arb`、`lib/l10n/app_en.arb`（含生成文件）
- 回归测试：`test/core/theme/semantic_colors_test.dart`、`test/core/widgets/animated_symbol_icon_test.dart`、`test/core/widgets/settings/controls_test.dart`、`test/core/widgets/dialog_style_test.dart`、`test/app/startup_test.dart`、`test/features/assistant/service_settings_content_test.dart`
