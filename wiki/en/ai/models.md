---
title: Model Services & Params
description: Configure DeepSeek, OpenAI, and Google Gemini providers, rate limits, image input, 8 reasoning levels, processing speed, and dynamic retries.
---

# Model Services & Params

Manage chat and auxiliary model providers under **Settings → Agents → Model Services**, with drag reordering, multi-select deletion, and standalone `.json.zst` backups.

## Supported Protocols & Presets

| Preset | Default Base URL | Default Protocol |
| --- | --- | --- |
| **DeepSeek** | `https://api.deepseek.com` | OpenAI Chat Completions (`/chat/completions`) |
| **OpenAI** | `https://api.openai.com/v1` | OpenAI Responses (`/responses`, `store: false`) |
| **Google Gemini** | `https://generativelanguage.googleapis.com/v1beta` | Google Gemini (`streamGenerateContent?alt=sse`) |
| **Custom** | User-supplied `http` / `https` URL | Any of the 3 protocols |

Switching presets clears unsaved keys, model lists, and capability caches. API keys are stored in system secure storage (`flutter_secure_storage`), never in plain preferences.

## Rate Limits & Adaptive Scheduling

Per-service optional limits (leave blank for unlimited):
- **Max concurrency**: `1 – 1,000,000`
- **RPM limit**: `1 – 1,000,000` (1-minute sliding window)

An internal dual-queue scheduler prioritizes foreground chat over background tasks like automatic memory consolidation (global initial `16`, max `128`; per-endpoint initial `4`, localhost `1`, max `64`).

## Capabilities: Images, Reasoning & Speed

- **No manual `temperature` / `top_p` / `max_tokens` sliders**: internal budgets are assigned automatically (e.g., auto-approval `512`, memory consolidation `4096`).
- **Image input**: automatically read from model discovery metadata (`input_modalities`, etc.) or manually declared; unknown third-party gateways are never guessed by name.
- **8 Reasoning Effort levels**: `none`, `minimal`, `low`, `medium`, `high`, `xhigh`, `max`, `ultra` — mapped automatically to Responses `reasoning.effort`, Chat `reasoning_effort`, DeepSeek `thinking.type`, or Gemini `thinkingLevel` / `thinkingBudget`.
- **3 Processing Speed tiers**: `standard`, `fast`, `ultrafast` (Gemini supports standard/fast only).

::: tip Independent Auxiliary Models
**Auto-approval**, **Context compaction**, and **Memory consolidation** default to the main chat model, or can each be assigned a lighter dedicated model.
:::

## Streaming, Timeouts & Retries

- All protocols stream via SSE (with full-JSON fallback), separating structured reasoning or leading `<thinking>` / `<think>` blocks from body output.
- **Dynamic header timeout**: **60 s** on first attempt; retries clamp 2× historical average to **15 – 60 s** (+5 s per timeout), returning to **60 s** on attempt 9.
- **Body idle timeout**: **5 min (300 s)**; trailing frame wait **2 s**.
- **Retries**: up to **9 retries** with base backoff `0.5 / 1 / 2 / 4 / 8 / 10 / 10 / 10 / 10 s`, **90%–100%** jitter, and `Retry-After` capped at **30 s**.
- **Replay boundary**: retries stop only after assistant **body text or tool preparation** starts (thinking deltas alone remain retryable).

## Model Service Backups

Exported as `lilygobox-model-services-YYYYMMDDHHmm.json.zst` (max **2 MiB** uncompressed, up to **500** services, **10,000** models/service). Imports merge by service ID without duplicating entries.

::: danger Plaintext API Key Warning
`.json.zst` is **compressed, not encrypted**. Anyone who decompresses the file can read your API keys in plaintext. Store backups securely.
:::
