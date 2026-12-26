---
title: 模型服务与参数
description: 配置 OpenAI、DeepSeek 与 Google Gemini 服务，了解限流、图片能力、8 级思考强度、处理速度与动态重试策略。
---

# 模型服务与参数

在 **设置 → 智能体 → 模型服务** 中统一管理对话与辅助模型服务，支持拖拽调整服务顺序、多选批量删除以及独立的 `.json.zst` 配置备份。

## 支持的协议与官方预设

| 预设名称 | 默认 Base URL | 默认协议 |
| --- | --- | --- |
| **DeepSeek 官方** | `https://api.deepseek.com` | OpenAI Chat Completions（`/chat/completions`） |
| **OpenAI 官方** | `https://api.openai.com/v1` | OpenAI Responses（`/responses`，固定 `store: false`） |
| **Google Gemini 官方** | `https://generativelanguage.googleapis.com/v1beta` | Google Gemini（`streamGenerateContent?alt=sse`） |
| **自定义** | 手填 `http` / `https` 地址 | 三种协议任选 |

- 切换预设会清空已输入密钥、模型列表与能力缓存；同一 origin 修改可复用已保存密钥。
- API 密钥单独存放在 Windows 系统安全存储（`flutter_secure_storage`），不写入普通偏好文件。

## 服务级限流与并发调度

每个模型服务均可单独设置（留空表示不限制）：
- **最大并发数**：`1 ~ 1,000,000`
- **每分钟请求数（RPM）**：`1 ~ 1,000,000`（1 分钟滑窗）

内部采用自适应双队列调度器（全局初始并发 `16`、上限 `128`；单端点初始并发 `4`、本机回环 `1`、上限 `64`），同时存在前台对话与后台任务（如自动整理记忆）时优先保障前台响应。

## 模型能力：图片输入、思考强度与处理速度

- **无手动 `temperature` / `top_p` / `max_tokens`**：软件不暴露这些采样滑块，内部按场景自动分配 `maxTokens`（例如自动审批 `512`、自动记忆整理 `4096`、上下文压缩按预算动态分配）。
- **图片输入能力**：发现模型时自动读取接口声明（`input_modalities` 等）；未声明时可手动标记为支持/不支持（第三方网关不会按名称猜测）。
- **8 级思考强度**：`关闭`（`none`）、`极低`（`minimal`）、`低`（`low`）、`中`（`medium`）、`高`（`high`）、`超高`（`xhigh`）、`最大`（`max`）、`极高`（`ultra`）。会自动映射到 Responses `reasoning.effort`、Chat `reasoning_effort`、DeepSeek `thinking.type` 或 Gemini `thinkingLevel` / `thinkingBudget`（2.5 系列）。
- **3 级处理速度档位**：`标准`（`standard`）、`快速`（`fast`）、`超快速`（`ultrafast`，OpenAI 支持，Gemini 仅支持标准/快速）。

::: tip 辅助模型可独立指定
**自动审批**、**上下文压缩**、**长期记忆整理** 默认跟随当前主对话模型，也可以在对应设置窗口中分别指定更轻量、低延迟的独立模型。
:::

## 流式输出、超时与自动重试策略

- **流式解析**：三类协议均走 SSE 流式（并兼容网关直接返回完整 JSON），自动将结构化思考字段或正文开头的 `<thinking>` / `<think>` 块与正文分离。
- **动态响应头超时**：首次请求等待响应头 **60 秒**；后续重试按历史平均响应头耗时的 2 倍动态调整在 **15 ～ 60 秒**之间（每次超时 +5 秒），第 9 次重试恢复 **60 秒**。
- **响应体空闲超时**：**5 分钟（300 秒）**；收到结束标记后尾帧等待 **2 秒**。
- **重试次数与退避**：最多自动重试 **9 次**；退避基准为 `0.5 / 1 / 2 / 4 / 8 / 10 / 10 / 10 / 10 秒`，带 **90% ～ 100%** 随机抖动；遇 HTTP `429` 时参考 `Retry-After`，但单次等待上限封顶 **30 秒**。
- **可重放边界**：**仅在开始输出正文或进入工具准备阶段后**才禁止重放；如果只产生了思考增量就中断，仍会自动重试。

## 独立备份模型服务

点击 **导出配置** 会生成 `lilygobox-model-services-YYYYMMDDHHmm.json.zst`（解压上限 **2 MiB**，最多 **500 个服务**、每服务 **10,000 个模型**）。导入时按服务 ID 合并更新，新 ID 追加，不产生重复条目。

::: danger 明文 API 密钥提醒
`.json.zst` 仅作 Zstd 压缩、**不加密**，解压即可看到明文 API 密钥，请妥善保管并勿上传至公开渠道。
:::
