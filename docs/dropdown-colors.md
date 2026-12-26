# 设置下拉控件颜色

普通选择菜单按内容收缩，最多显示 326 个逻辑像素（10 行加内边距），窗口上下预留 16 个逻辑像素。优先向下展开；下方不足时选择空间更大的一侧，小窗口内进一步缩短。较长列表在菜单内滚动，不截断选项。右键命令菜单使用单独的 640 高度上限，并受窗口可用高度限制，让常用操作尽量无需滚动；模型和权限等包含多种控件的面板保留各自的限高。

`SettingSelect` 通过 `surfaceColor` 接收所在页面或弹窗的背景；默认使用设置内容区的 `theme.secondary`。
收起控件底色由 `selectControlColorForSurface` 根据实际承载背景派生。展开菜单与承载层分开，使用 `popupSurfaceColor`：浅色主题为纯白 `#FFFFFF`，纸张主题为暖白 `#FFFFFDF8`，深色主题为 `#26262B`（高于 `#151517` 主画布，保持清晰的层级浮起）；不要把承载背景混入菜单内容底色。选中、悬停和文字颜色继续使用共享菜单组件的主题配置。

存储管理的归属、导出范围和包类型、导入目标与记忆冲突处理、回收站保留期限、压缩模型选择，统一使用模型服务表单的弹窗表面作为收起底色的计算基准。展开菜单仍使用共享浮层配色。

设置页普通灰色文字按钮（包括“添加模型服务”和其他复用 `AppActionButton` 的普通操作）与模型服务卡片统一使用 `settingsControlBackgroundColor`（当前映射至语义角色 `theme.control`）。普通按钮显式提供承载背景时仍按该背景由 `secondary` 向 `textColorPrimary` 插值派生（`selectControlColorForSurface`：浅色/纸张 6%，深色 10%）；悬停从按钮实际背景通过 `hoverColorForBackground` 派生。主题强调色主要操作、红色删除按钮、弹窗专用底色、第三层卡片上的专用按钮以及显式覆盖颜色继续保留各自规则。

设置文本输入框（`SettingTextField`、`SettingControlledTextField`）也统一使用 `selectControlColorForSurface` 派生底色，与同一承载背景上的下拉框一致，亮色和深色主题均适用。弹窗取实际弹窗背景，嵌入式面板取 `AppDialogScope` 的背景，普通设置页默认取 `secondary`；不要修改页面背景色来调整输入框颜色。

展开菜单的圆角、内边距、勾选位置及展开收起动画在浅色、深色与纸张主题中保持一致；只通过公共主题色改变明暗与暖度。遵循 Google MD3 状态层层级：**已选中项**使用实心主题强调色（`basePrimary` + `onPrimary` 高对比前景，已选中悬停微调至 `baseTertiary` 保持色系不回退为灰底），**未选中悬停项**使用柔和中性状态层（`interactionHoverColor(popupSurfaceColor)` + `textColorPrimary`），不再用刺眼的实心主题色抢夺选中态焦点。所有复用公共浮层的下拉、角色卡、模型、权限、离线语音及右键菜单使用同一套背景、悬停／选中配色与 `AppElevation.overlay` 阴影。
