# 聊天页内搜索

本页记录 `AssistantPage` 页内搜索（`Ctrl+F`）的控件规范、高亮绘制细节，以及在长对话分段加载与切页动画下踩坑后的实践经验。

## 悬浮搜索栏与交互

- **容器与同心圆角**：右上角浮层复用 `PopupMenuSurface` 与 `PopupMenuSurface.backgroundColorFor(theme)`，按内层 28 px 胶囊与 6 px 内边距通过 `AppCornerRadius.outsetUniformRadius` 计算外框同心圆角，不另造弹窗底色或阴影。
- **输入框与视觉统一**：输入胶囊沿用管理设备搜索栏的 `theme.settingsSearchBackgroundColor`、`InteractionDecoration` 过渡动画及 `SelectionContainer` 兼容配置；未聚焦时无边框，聚焦时平滑过渡到 `1 px` `theme.basePrimary` 边框，正则语法错误时切换为 `colorScheme.error`。输入区强制使用 `ui.BoxWidthStyle.tight` 与 `AppTextSelectionMenu.build`。
- **开关、计数与快捷键**：`Aa`、`ab`、`.*` 沿用代码块折行按钮的中性态切换风格，不引入额外紫色选中环；计数使用 `aiTimeFigures` 等宽数字。支持 `Ctrl+F`（聚焦并全选已有查询词）、`Enter` / `F3`（下一项）、`Shift+Enter` / `Shift+F3`（上一项）与 `Esc`（关闭并归还输入焦点）。
- **显隐动效**：打开与关闭采用 200 ms（`easeOutCubic`）/ 180 ms（`easeInCubic`）的淡入淡出叠加顶部轻微位移；`MediaQuery.disableAnimationsOf(context)` 为真时立即切换。

## 全橙色高亮与字形框合并

- **颜色与线宽**：为避免与鼠标划词的紫色选区混淆，搜索命中全部使用系统警示橙色 `theme.warningColor`：普通命中采用低透明橙色填充，当前命中提高填充透明度并叠加全局统一的 `1.0 px` 实线描边。
- **中文多字连框问题**：`RenderParagraph.getBoxesForSelection` 对同一行内的中文词常按字形拆出多个相邻 `TextBox`，直接逐个绘制会出现“一字一框”。`mergeChatFindLineRects`（`lib/features/assistant/presentation/widgets/chat_find.dart`）会在垂直重叠超过最小行高 40% 时将同行矩形合并为单个连续选区框，跨行折行仍保持逐行独立矩形。
- **索引边界一致**：索引范围限定在已渲染可见消息正文、行内代码、表格与代码块内容内；通过 `ChatFindIgnoreMarker` 排除代码块顶部语言栏，并排除折叠过程卡与消息底部操作/时间栏，保证“第 N 项 / 共 M 项”与屏幕可定位元素一一对应。高亮绘制包裹在 `RepaintBoundary` 中，并在遍历子树时结合可视裁剪框跳过屏外消息与分段。

## 长历史与长消息定位经验

### 1. 分段窗口锁定与双向对齐

长对话同时存在外层历史分页（`ChatHistoryWindow`）与单条长消息/超长代码块分页（`ChatContentWindow`）。跳转匹配时先由 `ChatFindController` 取消主滚动区的自动跟随底部状态（`onNavigate`），再通过 `revealMessageMatch` 锁定分页裁切、根据匹配所在分段比例先挂载目标消息与目标分段，等待布局完成后用 `_scrollParagraphRectIntoView` 精细滚入可视安全区（竖向先对齐至约 38% 高度，超宽未折行代码块再横向滚动到位），最后调用 `endFindSeek()` 释放窗口锁定。

### 2. 多帧连续补载与相邻展开会“顶走”已定位目标

- **现象**：跨多条消息或跳入代码密集的长消息时，首次点击上/下偶尔看似定位偏离、目标不在窗口内，但往返再切一次又正常显示。
- **根因**：`endFindSeek()` 释放窗口锁定后，`ChatHistoryWindow`（`batchMessages = 4`）与 `ChatContentWindow`（`batchChildren = 4`）以及代码块测宽仍会在**随后的多帧**里按批异步补载；尤其是上方邻近长消息向下展开或历史锚点跨层累加修正时，仅靠释放锁定后第 1 帧的单次复核，第 2 帧起的高度变化仍会把刚对齐的命中词顶出视口。二次往返正常，正是因为周围分段已经展开稳定。
- **对策**：定位完成进入跳后 450 ms 的稳态保护窗口（`_startSettling`），在 [page.dart](file:///c:/Information/github/lilygobox-flutter/lib/features/assistant/presentation/pages/page.dart) 中把主视口垂直 `ScrollMetricsNotification`、窗口 `onContentRangeChanged` 接到 `ChatFindController.notifyLayoutChanged()`。一旦补载或相邻内容展开将当前命中词推出 `[76, viewportHeight - 56]` 安全带，自动拉回直至布局收敛；收到用户主动滚轮或拖动通知（`AppUserScrollNotification` / 非闲置 `UserScrollNotification`）时立即 `cancelPostJumpSettling()`，不与手动滚动竞争。定位等待初始渲染也从 3 帧放宽至 5 帧以应对多层嵌套分页。

## 切页动画流畅度与自动收起

聊天页包裹在 `RetainedPageStack` 中，切换页面时会播放整页渐隐/渐显过渡。若在离场或返场帧同时保留带大模糊阴影的悬浮搜索栏与实时渲染的全屏文字高亮层，桌面端容易出现掉帧卡顿。因此当检测到页面 `TickerMode` 失活或 `deactivate()` 时，会调用 `_findController.closeQuietly()` 立即静默收起搜索栏与高亮状态以保证页面切换顺滑，同时保留 `_findInput.text` 中的查询词，切回聊天页后按 `Ctrl+F` 可直接恢复上次关键词查找。

## 相关实现与测试

- 控制、索引与高亮绘制：`lib/features/assistant/presentation/widgets/chat_find.dart`、`lib/features/assistant/presentation/widgets/chat_find_markers.dart`
- 浮层 UI：`lib/features/assistant/presentation/widgets/chat_find_bar.dart`
- 页面与分页接入：`lib/features/assistant/presentation/pages/page.dart`、`lib/features/assistant/presentation/widgets/chat_history_window.dart`、`lib/features/assistant/presentation/widgets/chat_content_window.dart`、`lib/features/assistant/presentation/widgets/code_block.dart`、`lib/features/assistant/presentation/widgets/message_content.dart`
- 自动化测试：`test/features/assistant/chat_find_test.dart`（覆盖快捷键、样式缩放、汉字合并高亮、代码块横向滚动、50 条消息跨分段首击直达、连续补载/相邻展开稳态对齐与切页静默收起保留查询词）
