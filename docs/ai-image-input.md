# 模型图片输入能力声明

图片能力在“获取模型”时自动识别，按“模型服务 + 模型 ID”保存，不提供手动设置入口。保存服务后持久化，取消弹窗不保存。旧版可能含手动设置的 `imageInputs` 不参与判断；自动读取结果使用 `discoveredImageInputs` 保存，重新获取模型即可更新。

优先读取服务明确返回的 `input_modalities`、`inputModalities`、`input` 或 `architecture.input_modalities` 字符串列表。包含 `image` 表示支持图片；包含 `text` 而没有 `image` 表示仅文本。缺失、空值、格式错误或只有其他模态时没有有效声明。成功刷新目录时用新结果替换旧结果，不发送额外探测请求，也不从 HTTP 524 等错误猜测能力。

**同名 Gemini 模型在两个服务显示不同能力时**，先核对协议和主机。只有通过 Gemini 原生协议读取 `generativelanguage.googleapis.com` 目录且没有有效声明时，才按[客户端的 `_geminiVision` 列表](../lib/features/assistant/data/chat_completion_client.dart)识别已知视觉型号。明确的仅文本声明始终优先。第三方代理即使返回相同 ID，也不能套用官方默认值；无有效声明时仍为未知。

未声明允许发送图片，实际能否处理仍由模型服务决定。仅文本模型在发送前通过共用 `showAppNotice` 底部通知提示，保留输入内容和附件，不追加聊天消息、不发起请求。历史对话已经包含图片时也阻止继续向仅文本模型回放历史；可切换支持图片的模型，或清空会话后发送纯文本。不能静默丢弃图片后继续发送。

能力声明不会改变图片附件、剪贴板和各 API 协议的请求格式。删除模型时删除对应声明；修改服务地址、API 协议或供应商预设时清除旧声明，避免将原端点能力误用于新端点。API 密钥不写入能力声明。

## Gemini 目录缺项时的检查顺序

1. 按所选协议和服务地址读取 `models.list`，保留配置的 `v1` 或 `v1beta` 路径，每页都使用 `x-goog-api-key` 请求头。`nextPageToken` 是不透明值，作为下一页的 `pageToken` 交给 URI 参数编码，不能手工拆分或重复编码。记录所有已见令牌，遇到 `A → B → A` 也要停止并报错。
2. 若目录声明了 `supportedGenerationMethods`，只保留可用 `generateContent` 或 `streamGenerateContent` 的模型。去掉开头的 `models/`，跨页去重并排序。模型出现在生成列表中并不表示它一定支持图片。
3. 用[目录回归测试](../test/features/assistant/gemini_catalog_protocol_test.dart)对照官方与代理的相同返回值，再模拟取消第二页读取。应释放该页订阅，不能用半份结果覆盖已保存的目录，也不能打断另一个并发请求。
