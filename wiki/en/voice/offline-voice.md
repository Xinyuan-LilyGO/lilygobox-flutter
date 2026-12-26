---
title: Models & Chat Speech
description: Import sherpa-onnx offline speech models on Windows and configure TTS speed, auto-read, continuous conversation, wake words, and exclusive hardware routing.
---

# Models & Chat Speech

Windows offline speech runs locally via **sherpa-onnx 2.0.3**, completely independent of chat models. After importing a model, **ASR and TTS work offline**.

## 6 Supported Model Formats

Open **Settings → Agents → Speech → Import model** and select official `.tar.bz2` / `.tar.zst` archives (multi-select supported, skips Git LFS pointers, prefers `.int8.onnx`, deduplicates by content hash):

| Kind | Format | Notes |
| --- | --- | --- |
| ASR | **Bilingual Zipformer** (`bilingualZipformer`) | Streaming (`encoder`/`decoder`/`joiner` + `*tokens.txt`) |
| ASR | **Streaming Paraformer** (`streamingParaformer`) | Streaming (`encoder`/`decoder` + `*tokens.txt`) |
| ASR | **SenseVoice** (`senseVoice`) | Offline multilingual (`auto` lang + ITN) |
| TTS | **Chinese VITS** (`chineseVits`) | `vits-melo-tts-zh_en`, `sherpa-onnx-vits-zh-ll`, etc. |
| TTS | **Supertonic / Supertonic-3** (`supertonic`) | English synthesis |
| TTS | **Pocket TTS** (`pocketTts`) | English synthesis (optional `test_wavs/*.wav` reference voices) |

::: info Removed Formats & Exports
**Kokoro**, **Matcha**, and **ZipVoice** have been removed and old entries are cleaned automatically. Export bundles save as `lilygobox-voice-model-package-YYYYMMDDHHmm.tar.zst` (max 4,096 entries; `.tar.bz2` is import-only). Models live in `%LOCALAPPDATA%\LILYGO\LilygoBox\speech\` alongside built-in `gtcrn_simple.onnx`.
:::

## Library & Chat Popups

Drag to reorder models (synced to chat pickers), multi-select to delete (unbinds agents without deleting chats), and click **Details** to preview numbered voices or live-test mic transcription without binding. Non-continuous recordings cap at **`90 s`** and audio streams are never written to disk.

### 1. Speech Synthesis Settings

| Setting | Default | Range / Description |
| --- | --- | --- |
| **Auto-read replies** | `true` | Automatically play TTS after assistant replies |
| **Fallback to body text** | `false` | Read plain body text when no speech lines are emitted |
| **Speech speed** | **`1.00x`** | **`0.5x – 2.0x`** (`0.05` steps) |
| **Voice + Preview** | `Voice 1` | Saved per agent with inline preview |

### 2. Speech Recognition Settings

| Setting | Default | Range / Description |
| --- | --- | --- |
| **Continuous conversation** | `true` | Resume listening automatically after sending |
| **Allow barge-in while speaking** | `true` | Keep AEC listening during playback |
| **Stop AI generation on speech** | `true` | Stop immediately on speech, or wait and inject as guidance |
| **Idle auto-pause** | `true` | Pause (or return to standby with wake words) when idle |
| **Idle timeout** | **`60 s`** | Positive integer seconds (`maxLength: 5`) |
| **Silence auto-send** | **`1.0 s`** | **`0.5 – 10.0 s`** |
| **Min trigger / interrupt chars** | **`2`** | **`1 – 10` chars** |
| **Send wake word** | `true` | Include spoken wake words in the message |
| **Wake words** | Empty | Case-insensitive deduplicated list; empty means wake-free |

### 3. Hardware Device Settings

- Select local WASAPI/WebRTC devices, connected **LAN hardware devices**, or **Disabled / No device** for mic and speaker independently.
- **Mic gain / Speaker gain**: **`0.1x – 3.0x`** (default **`1.0x`**, `0.1` steps).
- **Exclusive ownership**: Choosing a device claimed by an *idle* agent prompts takeover confirmation; *running* agents cannot be forcibly overridden.
