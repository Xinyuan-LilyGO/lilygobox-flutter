# 海拔与阴影规范（MD3 双层物理阴影）

应用内所有阴影统一收口至 `lib/core/widgets/card_shadow.dart` 中的 `AppElevation` 与 `CardShadow`。业务组件不得直接散写 `BoxShadow(...)`；唯一例外是 `lib/core/widgets/window_shadow.dart` 中供独立窗口回退使用的静态常量 `appWindowShadows`。

## 主题墨色

阴影墨色随基础材质主题切换，避免纸张主题发冷发灰或深色主题失去层次：

- **浅色（`light`）**：`#18181B`
- **纸张（`paper`）**：暖笺棕墨 `#5C4D35`（保持纸张色相，避免低饱和黑灰在暖底上显灰）
- **深色（`dark`）**：`Colors.black`

`_ink` 使用 `AppTheme.adaptiveSurface` 及 `lightProgress` / `darkProgress` 在主题切换动画中平滑插值。

## 海拔分级表

`card`、`floating`、`overlay` 沿用官方 **Google Material Design 3** Elevation Level 1 / 2 / 3（`1dp` / `3dp` / `6dp`）的双层阴影几何（接触影 Key + 环境影 Ambient，采用 `spreadRadius >= 0` 以保证四边均有清晰接触边，避免负扩展半径吃掉上、左、右三边阴影）；透明度在官方 `0.30 / 0.15` 基础上按桌面高分屏观感等比收浅至 `2:1` 柔和档位：

| 等级 | 对应 MD3 | Key 接触影（浅/纸张 · 深） | Ambient 环境影（浅/纸张 · 深） | 适用控件 |
| --- | --- | --- | --- | --- |
| `none` | Level 0 | 无 | 无 | 聊天正文、用户气泡、**语音台词卡（无边框无阴影）**、代码块、设置内联分组底板 |
| `chip` | 低于 Level 1 | `(0,1)` blur `2` spread `0`（`0.12` · `0.30`） | `(0,0.5)` blur `1` spread `0`（`0.06` · `0.18`） | `chat_workspace.dart` 分段切换滑块 |
| `card` | Level 1（`1dp`） | `(0,1)` blur `2` spread `0`（`0.18` · `0.36`） | `(0,1)` blur `3` spread `1`（`0.09` · `0.18`） | 画布智能体节点卡、主页设备卡、设备详情控制卡、工作流恢复卡（`CardShadow` 默认值） |
| `floating` | Level 2（紧凑贴边） | `(0,1)` blur `2` spread `0`（`0.10 / 0.12` · `0.26`） | `(0,1.5)` blur `5` spread `0`（`0.06 / 0.08` · `0.18`） | 聊天输入框、批准/提问面板、画布悬浮工具条、设备详情悬浮导航、待发送队列拖动代理（`queueDragProxyFor(theme)`） |
| `overlay` | Level 3（`6dp`） | `(0,1)` blur `3` spread `0`（`0.22` · `0.46`） | `(0,4)` blur `8` spread `3`（`0.11` · `0.24`） | `PopupMenuSurface.shadowsFor(theme)`、应用内右键/下拉/账号菜单、左侧大纲悬浮气泡（`workspace_outline.dart`） |
| `windowFor(theme)` | 独立原生窗口 | 5 层紧凑贴边：blur `5..1`、spread `-1..-5`、alpha `0.30 / 0.30 / 0.20 / 0.20 / 0.10` | — | 主窗口外框（`window_frame.dart`）与后台系统托盘右键菜单（`menu_app.dart`） |

### 为什么「语音台词」和用户气泡不加阴影

两者均属于长对话滚动阅读流中的 **Filled Card（Level 0）**，靠底色阶区分即可；在几十轮对话中叠加阴影会显得浮躁并抢夺底部输入框与弹出菜单的视觉层级。「语音台词」卡（`ai-voice-card-*`）已同步移除边框，保持纯粹无边框无阴影风格。

### 为什么桌面窗口与托盘右键菜单单独使用 `windowFor(theme)`

主窗口外框仅预留 `10 px` 透明边距（`window_frame.dart`），原生系统托盘菜单窗口预留 `16 px`（`TrayMenuApp.shadowPadding` 与 `windows/runner/tray_icon.cpp` 中的 `kShadowPadding = 16` 耦合）。`windowFor(theme)` 通过负 `spreadRadius` 收紧外缘，保证在卡片外约 `9 px` 内完全淡出到透明、绝不裁出矩形边；同时复用 `_ink(theme, ...)` 保持与三套主题的墨色一致。

## 历史调整备忘

此前 `card` 层曾使用负 `spreadRadius`（`-1` / `-2`）、较大纵偏（`offset: (0, 3)`）与偏低透明度（浅色 `0.14 / 0.10`，纸张 `0.15 / 0.11`），导致纸张与浅色画布上的卡片仅底边可见淡影、上左右三边几乎与背景贴平。改为官方 MD3 Level 1 / 2 / 3 的 `spread >= 0` 参数后，四边接触影清晰且无需添加卡片描边。

## 迁移与验证清单

- 统一入口：`lib/core/widgets/card_shadow.dart`（`AppElevation`、`CardShadow`）、`lib/core/widgets/popup_menu_surface.dart`
- 主要调用点：`window_frame.dart`、`menu_app.dart`、`chat_composer.dart`、`approval_panel.dart`、`user_input_panel.dart`、`chat_workspace.dart`、`workspace_outline.dart`、`queue_reorder.dart`、`task_flow_dialog.dart`、`task_topology_page.dart`、`device_detail_navigation.dart`、`device_dashboard.dart`、`connected_page.dart`、`home_device_card.dart`、`workspace_recovery.dart`
- 无边框 Level 0 调整：`lib/features/assistant/presentation/widgets/message_content.dart`（`ai-voice-card-*`）
- 验证：`dart analyze lib` 零问题；运行 `test/app/widgets/tray_menu_test.dart` 验证 1.0× / 1.25× / 1.5× 缩放下托盘菜单四边像素透明不裁切；在浅色、深色、纸张三套主题下实机核对画布卡片、输入框、右键菜单、托盘菜单与主窗口外框阴影。
