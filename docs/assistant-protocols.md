# 模型接口排障与回归

排查时先分清四件事：连接是否还在传数据、模型是否有新输出、这次请求是否成功结束、下一次请求能否正确回放历史。最容易出错的是把前一项当成后一项的证据。以下是客户端的判定规则，适用于排查兼容网关，不表示每个服务都支持相同字段。

## 一直在传数据，为什么仍然超时

[ChatCompletionClient](../lib/features/assistant/data/chat_completion_client.dart) 负责传输与计时，协议解码器负责报告进度。排查卡在“正在思考”的请求时，分别记录收到响应头、最近一次有效增量和结束信号的时间，不要只看最后一个网络包。

| 等待阶段 | 默认上限 | 哪些数据算进展 |
| --- | --- | --- |
| 模型生成请求等待响应头 | 每次尝试 60 秒 | 收到响应头后改用响应体计时。连接成功不代表已有正文。 |
| Chat Completions、Gemini 流 | 空闲 300 秒 | 新的正文、思考或工具调用数据。心跳、空候选、单独的用量或签名不能续期。 |
| Responses 流 | 空闲 300 秒 | 新的文本、推理或工具参数。重复的完整快照、状态通知不能续期。 |
| 普通 JSON 响应体 | 空闲 300 秒 | 收到非空白内容。仅有空格或换行不能让残缺 JSON 一直挂起。 |
| 模型目录单页 | 响应头 60 秒，响应体 60 秒 | 收到响应头后重新计时，整页读取限时 60 秒，不随数据分块续期。 |
| Chat、Gemini 已收到结束原因 | 最多再等 2 秒 | 接收可能迟到的用量；不因后续心跳延长，也不强求代理关闭连接。 |

- **断在中文或换行处**：网络分块不等于 SSE 事件。先增量解码 UTF-8，再拆分 CR、LF 和跨包 CRLF；同一事件的多行 `data:` 用换行拼接，遇空行才分发。即使请求了流式输出，网关也可能返回完整 JSON，不能只按请求参数选解析器。
- **停止一个会话，另一个也停了**：连接池可以共享，订阅、计时器和取消信号必须按请求隔离。用同一客户端并发两个请求，先结束一个，另一个仍应能接收正文；关闭客户端则应释放它的全部活动订阅。取消发生在响应头到达前时，还要检查迟到的响应体不再被监听。
- **断线后重复输出**：已经收到思考，即使正文仍为空，也不能按“尚无输出”重发。仅显示“正在思考”则不能证明收到过思考增量。详见[请求失败与重试](assistant-response-details.md#请求失败与重试)。

## 工具参数已经齐了，为什么不能执行

先判断整个响应是否成功，再验证整批调用，最后才进入正常的权限检查和批准流程。HTTP 200、参数能解析、单项 `done` 或连接关闭，都不能单独作为成功依据。

| 协议 | 流式结束与工具校验 | 最小反例 |
| --- | --- | --- |
| [Chat Completions](../lib/features/assistant/data/chat_decoder.dart) | 按 `tool_calls[].index` 组装交错片段。流需要 `finish_reason` 或 `[DONE]`；若给出结束原因，只接受 `stop`、`tool_calls`、`function_call`。 | 参数已是完整对象，但最后返回 `length`，不能执行。没有结束信号就断流也不是成功。 |
| [Responses](../lib/features/assistant/data/responses_decoder.dart) | 流必须收到完整的 `response.completed` 事件，并核对事件名、载荷、响应和各输出项的状态。非空 `output` 优先；仅当它是空列表时，才按顺序使用完整且不冲突的 `output_item.done` 快照恢复调用。 | `function_call_arguments.done` 的 `item_id` 不是 `call_id`。只有参数、单项完成或 `[DONE]`，都不能放行工具。 |
| [Gemini](../lib/features/assistant/data/gemini_protocol.dart) | 工具调用在流和完整 JSON 中都需要明确的 `STOP`，并检查 `promptFeedback` 与候选的拦截结果。只有工具、没有正文也可以是有效结果。 | `STOP` 同时带有 `blocked: true` 时按拦截处理。`MAX_TOKENS` 和 `CONTINUATION` 都不是成功结束。 |

验证整批调用时要故意让**第二个**调用出错：例如 ID 重复、名称为空或参数是数组。断言第一个调用也没有执行，而不只是断言最后显示了错误。Gemini 未提供 ID 时可用本地标识配对，但不能把这个标识当作服务端 ID 发回。

## 续轮历史回放排查

比对第二次请求的实际请求体，而不是拿聊天气泡拼接历史。`response_items` 既可能保存 Responses 输出项，也可能保存 Gemini 部件。切换协议时先判断来源，不能同时发送原生条目和由同一条消息重建的工具调用。

- **OpenAI 与 DeepSeek**：检查[请求编码](../lib/features/assistant/data/openai_request.dart)。OpenAI Responses 保留 `phase`、调用标识和加密推理项；DeepSeek 使用自己的 `reasoning_content` 或 `reasoning_text`。不能拿界面摘要、其他服务的推理或 Gemini 签名补齐缺失字段。跨协议时检查正文和调用结果仍逐一配对。
- **Gemini**：按原顺序回放原生 `parts`。空文本部件也可能携带 `thoughtSignature`，不能因为界面不显示就丢弃。并行调用用 ID 关联结果，图片和文件仍按媒体部件传递，不转成普通字符串。
- **首轮就报参数错误**：核对实际服务地址、协议和模型 ID。设置输出上限时，OpenAI Chat 使用 `max_completion_tokens`，DeepSeek Chat 使用 `max_tokens`，Responses 使用 `max_output_tokens`，Gemini 使用 `generationConfig.maxOutputTokens`。不要同时发送多个上限字段。官方 OpenAI 的工具限制不能直接套给第三方网关，也不能为绕过报错自动改协议。参见[模型能力表](model-api-capabilities.md)。

**网关拒绝流式用量参数**与普通网络重试不同。只有 Chat 请求携带 `stream_options.include_usage`、返回 HTTP 400 或 422，且错误体提到 `stream_options` 或 `include_usage` 时，才去掉该选项重发。按服务地址和模型记住这一结果，不要因为一处网关不支持，就关闭其他模型的用量统计。

## 如何做离线回归

在仓库根目录按问题选择测试。使用模拟响应，分别覆盖完整 JSON 和分片 SSE；至少核对界面收到的增量、最终结果、工具调用次数和下一轮请求体中与问题有关的项。

```text
flutter test test/features/assistant/openai_stream_lifecycle_test.dart test/features/assistant/chat_decoder_protocol_test.dart
flutter test test/features/assistant/responses_protocol_test.dart test/features/assistant/openai_request_protocol_test.dart
flutter test test/features/assistant/gemini_protocol_test.dart test/features/assistant/gemini_catalog_protocol_test.dart
flutter test test/features/assistant/assistant_reasoning_interrupt_test.dart test/features/assistant/reasoning_text_filter_test.dart test/features/assistant/reply_speed_test.dart
```

模拟慢流时分别构造“只发心跳”“先发思考再停住”“完成后只补用量”三种序列。它们应分别触发无输出时的有限重试、已有输出后的失败收尾，以及成功结算且不无限等待。不要用一次正常联网回复代替这三种检查。
