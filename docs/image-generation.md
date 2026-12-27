# 绘图模型接口与本地媒体图片存储

## 设计原则

- **协议解耦**：绘图接口不混入聊天流式协议 `AiApiProtocol`，独立定义为 `AiImageGenerationProtocol` 与 `ImageGenerationProvider` 接口（[image_generation.dart](../lib/features/assistant/domain/image_generation.dart)），通过 `ImageGenerationClient` 注册表管理，后续扩展 ComfyUI / SD WebUI 等协议时只需注册新实现。
- **内置 2 套通用协议**（[image_generation_client.dart](../lib/features/assistant/data/image_generation_client.dart)）：
  - **OpenAI 兼容**（`POST /images/generations`）：同时兼容 `b64_json` 与临时 `url`（返回 URL 时立即下载落盘，避免链接过期裂图）。
  - **Google Gemini 原生**（`POST /models/<model>:generateContent`）：请求 `responseModalities: ["TEXT", "IMAGE"]`，提取 `inlineData` 图片与说明文本。
- **聊天框工具栏入口**：紧邻右侧文本模型选择器左侧，提供紧凑的 28×28 纯图标按钮 `ImageGenerationButton`：
  - 使用普通图标色（`theme.textColorSecondary`），仅以线框（关闭/未配置）/ 填充（已开启且模型有效）区分状态，避免与右侧带文字的主文本对话模型选择器混淆；
  - 浮层完全复用 `ModelSelector` 的外观与交互：无边框 `PopupMenuSurface`（固定 **16** 圆角、16 px 阴影安全留白、`clipBehavior: Clip.none` 避免圆角裁黑边、`PopupMenuTransition` 入场动画、`TapRegion` 点击外部自动关闭），标题无左侧图标，字体字号与模型选择器一致；
  - **默认关闭「绘图模式」开关**：关闭时仅显示开关与简短提示，不注入 `generate_image` 工具；开启后平滑展开「模型」与「尺寸/比例」两行；
  - **复用 `ModelSelector` 模型选择列表**：带服务分组与搜索（不过滤模型、不显示思考强度/箭头、不影响主对话模型）；保存的服务或模型被删除/缺失时统一回退显示「选择模型」；
  - **协议自动跟随所选服务**，不在界面单独暴露（Google Gemini 服务 → Gemini 原生，其他服务 → OpenAI 兼容 `/images/generations`）；
  - **尺寸 / 比例预设 + 自定义校验**：
    - OpenAI 兼容：`1024x1024`、`1536x1024`、`1024x1536`、`1792x1024`、`1024x1792`、`auto`、`自定义`（校验 `宽x高` 正整数或 `auto`）；
    - Gemini 原生：`1:1`、`16:9`、`9:16`、`4:3`、`3:4`、`自定义`（校验 `宽:高` 正整数）；
    - 选择 `自定义` 后展开输入框，格式非法时显示红框与提示，不写入无效配置。
  - 「模型服务」设置页保持纯粹，不堆叠绘图卡片。

## 本地媒体目录

- **目录位置**（[media_directories.dart](../lib/core/storage/media_directories.dart)）：
  - Windows：`%LOCALAPPDATA%/LILYGO/LilygoBox/data/media/images/`
  - 其他平台：`<appSupport>/data/media/images/`
- 与可重建的 `cache/` 目录分离，因为生成图片一旦源 URL 失效就无法重新下载。
- **命名与去重**（[media_image_store.dart](../lib/features/assistant/data/media_image_store.dart)）：使用内容 **SHA-256 前 32 位十六进制 + 扩展名**（如 `a3f9c1...png`），天然去重并避免非法文件名冲突；读取和清理前都会校验裸文件名防止路径穿越。
- **不膨胀会话数据库**：`AiImageAttachment.mediaFile` 保存裸文件名引用；`ConversationCodec` 序列化时仅写入 `mediaFile` 而不写入 base64。界面通过 `_AttachmentImageTile` 按需异步加载。
- **存储清理联动**：执行「清理存储空间」时，通过 `AgentStorage` 的 `referencedMediaFiles` 扫描所有活跃/回收站会话及压缩对象中的引用，并清理未被任何消息引用的孤立图片。

## 聊天 Markdown 图片渲染

[message_content.dart](../lib/features/assistant/presentation/widgets/message_content.dart) 中的 `_MarkdownImage` 为回复里的 `![alt](url)` 提供：
- 统一 `AppCornerRadius.chatThumbnail`（**12 px**）圆角容器与合理最大宽高限制；
- 加载中占位指示器；
- 请求失败或不支持的协议回退为可点击链接；
- 点击直接复用 `showAppImageViewer` 打开原图缩放预览。
