# 可复制文本的选区样式

应用内只读可选文本与可编辑输入框统一采用贴合每行文字的横向选区。只读文本（对话消息、设备详情、登录验证码等）示例：

```dart
import 'dart:ui' as ui;

SelectableText(
  text,
  selectionWidthStyle: ui.BoxWidthStyle.tight,
  contextMenuBuilder: AppTextSelectionMenu.build,
)
```

Flutter 桌面端默认的 `BoxWidthStyle.max` 会把跨行选区扩展至整个文本区域宽度，导致短行右侧出现大片高亮。普通只读文本应显式指定 `BoxWidthStyle.tight`，不要依赖平台默认值；代码块（包括超宽代码）也使用 `tight`，不能为了让空行高亮而把短行右侧全部填满。

此设置只改变高亮区域的横向绘制，不修改内容、换行、文字布局宽度或复制结果。保留连续拖选、跨行选择、全选、Ctrl+C，以及项目统一的右键菜单。文本中实际存在的空格仍属于原文，不能为了缩短选区而删除、裁剪或拆分原文。空行和换行处可能仍有表示换行被选中的窄选区。

不要把每行拆为独立的 `SelectableText`，也不要通过缩小整个消息布局、改变字体或移除换行来模拟选区效果。所有 `TextField`、`TextFormField` 也显式使用 `selectionWidthStyle: ui.BoxWidthStyle.tight`，包括公共设置输入框、搜索框和多行聊天编辑器；不得只修聊天输入而遗漏表单。短行右侧的空白不扩展高亮，真实空格和换行仍保留。输入框其他样式见[全局输入框样式](text-input-style.md)。

修改后检查长短行混合、空行、自动折行、中英文内容，以及鼠标拖选、全选、复制和右键菜单；复制结果应保留原有内容和换行。菜单接入见 [右键与文本操作菜单](context-menus.md)。

AI Markdown 富文本使用一个 `SelectionArea` 包含所有段落，保留跨段落连续选择；普通 Markdown 段落在保留原有富文本样式和排版的基础上，使用下文的同行等高高亮。不要开启 Markdown 库逐段独立的 `SelectableText` 模式。消息下方的复制按钮复制完整原始 Markdown，选择后复制则复制当前选中的可见文本。

聊天代码块仅在文本超宽时使用横向滚动；可直接容纳的纯文本代码同样注册到外层 `SelectionArea`，保持 `BoxWidthStyle.tight`；代码块复制按钮保留原文换行，空行标记不注入占位字符或铺满整行。聊天页中的超宽代码也注册到外层 `SelectionArea`，确保右键“全选”覆盖完整代码；独立组件测试仍使用普通文本，避免嵌套选区截断跨代码块拖选。横向滚动条保持可点击拖动。聊天页面的统一 `SelectionArea` 必须包住外层垂直滚动视口，使拖选到视口边缘时外层滚动器可以自动延伸选区。可容纳的代码和表格继续参与正文跨段落选区。不要为每个代码块、表格无条件增加横向滚动层，Windows 长消息中这会影响后续内容的鼠标选区定位。

## 聊天 Markdown 正文的中文选区高低不齐

**现象：**在聊天回复里拖选「两处都已改好：」，或选中粗体和普通文字混排的列表项，同一行高亮的上下边缘可能出现小台阶。这个问题不只发生在围栏代码块。多行选区因文字长短不同而右边缘不齐是预期行为；如果出现漏选或漏复制，应另按功能问题排查。

**原因与修复：**Flutter 默认的 [`BoxHeightStyle.tight`](https://api.flutter.dev/flutter/dart-ui/BoxHeightStyle.html) 会按各文字片段的字体度量绘制选区；中文标点、字体回退或粗体混排时，同一行的选区框可能高度不同。聊天 Markdown 普通段落和代码块共用 [`ChatSelectionText`](../lib/features/assistant/presentation/widgets/chat_selection_text.dart)，由 [`message_content.dart`](../lib/features/assistant/presentation/widgets/message_content.dart) 在构建常规 Markdown 文本时接入。仅在绘制选区时使用 `BoxHeightStyle.max` 统一同一行的上下边缘，横向继续使用 `BoxWidthStyle.tight`，不改变换行、选择命中、选区范围或复制内容。

**性能与回归：**常规富文本在构建时接入，拖选时不重新解析 Markdown、不额外重排文字，也不新增整条聊天记录的遍历。本次 95 项相关自动化测试通过，覆盖中文与标点、粗体混排的实际高亮绘制和复制，以及长消息滚动拖选、跨段复制、代码块滚动与状态恢复。尚未用 Windows 原会话目视验收或测量帧率；后续若调整选区实现，应复测这些场景，不能用组件测试代替桌面性能实测。

聊天页的用户气泡（含长消息分段）、用时和过程文字、时间戳，以及含行内代码的 Markdown 也使用同行等高绘制。行内代码保留圆角底色和留白；不拉齐不同行长的右边缘。系统无障碍行高和字距覆盖与选区样式可同时生效。

### 行内代码换行后复制顺序错乱

如果高亮看起来正确，但复制时后半句跑到了行内代码前面，先查**片段排序**，不要继续调行高。`WidgetSpan` 和两侧正文分别参与选择。后半句换行后，整个片段的外接矩形可能从下一行的行首开始，按这个矩形的左边缘排序会把正文排到代码前面。

`ChatSelectionText` 只为含行内控件的段落建立局部 `SelectionContainer`，用每个片段**第一行**的实际文字框比较阅读顺序，允许居中控件和字形有少量垂直偏差。选段时把行内代码与两侧文字视为一个段落，跨段拖选和复制仍交给外层 `SelectionArea`。

[混排回归用例](../test/features/assistant/message_content_test.dart)用“确认了，`gpt-image-2` 是 OpenAI 模型。”作为开头，延长后半句并把正文宽度收窄到 250 px。分别在默认字距和系统字距覆盖下全选：既要核对同一行高亮的上下沿，也要核对复制得到的纯文本，确保前文、代码、后文顺序正确，代码只出现一次。

## 点击空白取消选区

聊天里的用户气泡没有独立选区。按住鼠标左键快速跨消息拖选时，滚轮动画改变正文位置后也要更新选区终点；松开左键后，继续滚动不再延长选区。短用户消息直接随历史滚动，长气泡仍限制正文高度为 800 逻辑像素，超长正文在气泡自己的视口中分段挂载。键盘或右键全选复制包含尚未挂载的正文。

聊天正文使用持久的 `FocusNode` 管理只读选区，并通过 `TextFieldTapRegion.onTapOutside` 在左键点击外部空白或其他非文本控件时释放该焦点。Flutter 随焦点离开清除选区，不能只依赖文本内部点击，否则聊天区两侧空白无法取消高亮。用户消息、Markdown 和嵌套的超宽代码块都需要验证。

公共文本右键菜单的实际菜单面板也放在 `TextFieldTapRegion` 内，与正文和输入框使用 Flutter 默认的 `EditableText` 分组，保证点击“复制”“全选”时不会提前清除选区。不要将覆盖整个窗口的菜单定位层加入分组，否则菜单打开后，窗口空白也会被当成文本内部。只处理外部左键按下，不在鼠标移动、拖选过程或右键按下时强制清除；普通输入框继续使用自身的焦点和编辑选区逻辑。

## 空行被选中的显示

公共表单输入框、聊天输入框及聊天文本使用 `EmptyLineSelection` 补充空行的选区反馈。选区包含真实空行的换行符时，在该行起点绘制约 3–6 px 的窄高亮，颜色继承当前文本选区；取消选择或只选择普通文字时不显示。仍使用 `BoxWidthStyle.tight`，不把短行右侧铺满。末尾没有换行符的空白插入行不属于实际文本，不额外制造选区。

此组件只补充绘制，不插入空格、零宽字符或其他占位符，不改动选区偏移、原文、复制内容、删除行为或 Markdown 结构。输入框通过编辑器绘制器跟随原有选择和滚动更新；只读段落依据实际选区绘制。新增同类文本容器应复用该组件，不用 `BoxWidthStyle.max` 或修改原文模拟空行反馈。

## 嵌套滚动区与跨消息拖选

Flutter 的 `_ScrollableSelectionContainerDelegate._inferPositionRelatedToOrigin` 在选区起点位于嵌套 `Scrollable` 外部时，若指针横向越界（`localPosition.dx < 0`）会优先返回 `Offset.zero`，导致位于右侧的窄滚动区（如带图片附件或超长正文的右对齐用户气泡）在用户拖选下方左侧 AI 文本时误返回 `SelectionResult.previous`，使外层 `SelectionArea` 的 `_initSelection` 提前中断。

聊天页的用户气泡内层 `SingleChildScrollView` 与 `ProcessDetailsScrollView` 统一使用 `ScrollableSelectionGuard`（`lib/features/assistant/presentation/widgets/chat_history_selection.dart`）：当 `SelectionEdgeUpdateEvent` 位于滚动容器上下边界之外且横向越界时，将事件的 `dx` 钳位到容器水平范围内再交由 `StaticSelectionContainerDelegate` 处理，既防止上方右侧气泡截断下方左侧 AI 文本的拖选，也保留从上方跨气泡拖选到下方时对气泡内文字（含图片与文字组合消息）的正常选中。同时，`ChatHistorySelection` 在鼠标左键按下且当前无有效选区时会清理残留选区状态，AI 详情区 `AnimatedSwitcher` 的退场节点通过 `SelectionContainer.disabled` 隔离，避免影响后续拖选排序。
