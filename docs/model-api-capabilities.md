# 模型思考强度与处理速度

两者独立：思考强度决定模型的推理深度，处理速度对应服务商的请求档位。模型目录明确声明 `service_tiers` 时，以声明为准；没有声明时按已知模型识别。实际获得的档位仍取决于服务商、账号和配额。

| 模型或协议 | 思考参数 | 处理速度参数 |
| --- | --- | --- |
| OpenAI GPT‑6.2 Sol / Astra | `low`、`medium`、`high`、`xhigh`、`max`。Responses 用 `reasoning.effort`，Chat Completions 用 `reasoning_effort` | `service_tier: default / fast`；Responses 还可用 `ultrafast` |
| OpenAI GPT‑6.3 Astra | 同上，不支持 `none` 或 `ultra` | `service_tier: default / fast`，不支持 `ultrafast` |
| Google Gemini 原生 GenerateContent | 3/4 系按型号发送 `generationConfig.thinkingConfig.thinkingLevel`（REST 枚举）；2.5 系沿用 `thinkingBudget` | 已知支持型号发送顶层 `serviceTier: standard / priority`，不使用 OpenAI 的字段名 |
| DeepSeek Flash / V4 Pro | `none`、`low`、`high`、`max`；Chat Completions 用 `thinking.type` 及 `reasoning_effort`，Responses 用 `reasoning.effort`。继续识别官方仍接受的 `deepseek-v4-flash` 系旧名 | 官方 API 没有可选择的 Fast / Ultrafast 请求档 |

`auto/`、`group/` 和 `magicai/` 的既有 GPT‑6.2 网关思考档是兼容规则，不代表 OpenAI 官方支持 `ultra`。旧 OpenAI 速度模型在目录未声明时可继续发送兼容值 `priority`。模型识别不会改写保存的模型 ID。

官方资料：[OpenAI Fast](https://developers.openai.com/api/docs/guides/fast-mode)、[Ultrafast](https://developers.openai.com/api/docs/guides/ultrafast-mode)、[价格与档位清单](https://developers.openai.com/api/docs/pricing?latest-pricing=fast)、[Gemini Thinking](https://aistudio.google.com/docs/thinking)、[Priority](https://aistudio.google.com/docs/priority-inference)、[GenerateContent REST Discovery](https://generativelanguage.googleapis.com/$discovery/rest?version=v1beta)、[DeepSeek Thinking](https://api-docs.deepseek.com/guides/thinking_mode) 与 [Responses](https://api-docs.deepseek.com/guides/responses_api)。
