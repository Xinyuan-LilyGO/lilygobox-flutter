# 桌面鼠标指针

按指针命中的实际操作决定样式，而不是看控件有没有悬停变色或提示。

- 能点击的按钮、图标、可执行菜单项、跳转链接和选择卡片显示手型 `SystemMouseCursors.click`。支持双击预览的图片也用手型。
- 禁用控件、仅供查看的状态和菜单留白显示箭头 `SystemMouseCursors.basic`。选中项若仍允许点击（如取消选择），继续显示手型。
- 聊天输入框下方的输出速度只有提示，用箭头；缓存、上下文和记忆可打开详情，用手型。
- 回复区与右侧工作区中单独使用 `InkWell` 的可点击项（如回复详情展开行、文件修改汇总卡标题与 `Review` 按钮、Diff 文件折叠头、审阅过滤关闭按钮、工作区标签与终端命令项、任务流与智能体来源跳转行等）必须显式指定 `SystemMouseCursors.click`（若可禁用则用 `WidgetStateMouseCursor.clickable`），不能留空沿用桌面端默认箭头。
- 可编辑或可选择的正文保留文本光标。拖动手柄和画布连线端口使用抓取指针，分栏和窗口边缘保留对应方向的缩放指针。

优先使用 `MenuItemSurface`。单独使用 `InkWell` 或 `SubmenuButton` 时，在实际响应操作的控件上设置 `WidgetStateMouseCursor.clickable`，随禁用状态自动切换。桌面端默认的 `adaptiveClickable` 可能显示箭头，外层 `MouseRegion` 不能覆盖内部已指定的指针。自定义手势区域用 `MouseRegion`，范围与手势一致，嵌套按钮、输入框和拖动手柄按各自状态优先。不要在 `AppTooltip` 上统一设置手型。

## 验证静止鼠标下的状态切换

把鼠标停在工具栏按钮上，不移动指针，依次切换“可用 → 禁用 → 可用”。每次重建后读取 `mouseTracker.debugDeviceActiveCursor`，应依次为手型、箭头、手型。只检查外层 `MouseRegion.cursor` 或每次都移出再移入，会漏掉内层控件覆盖指针、状态变化后指针未更新的问题。见[交互主题测试](../test/core/widgets/interaction_theme_test.dart)。
