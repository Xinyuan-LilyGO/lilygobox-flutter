---
title: Echo Cancellation & Audio
description: Understand WebRTC AudioProcessing v2.1 (M131), GTCRN neural denoising, single-side AEC policy, and LAN audio pacing.
---

# Echo Cancellation & Audio

On Windows, LilygoBox bundles **Google WebRTC Audio Processing v2.1 (M131)** (`lilygo_aec3.dll`) and **`gtcrn_simple.onnx`**, silently prewarming them alongside WASAPI device enumeration and ONNX Runtime in a background `Isolate` during the startup splash screen.

## Single-Side AEC Policy

Stacking two echo cancellers suppresses normal barge-in speech, so LilygoBox applies AEC **only on the side that holds both mic input and speaker reference**:

| Mic Input | Speaker Output | AEC Executed By | Notes |
| --- | --- | --- | --- |
| **Board mic** | **Board speaker** | ESP32-P4 (`esp-sr` AFE) only | Desktop `LanDeviceAudioBridge` skips local AEC3. |
| **PC mic** | **PC speaker** | Desktop WebRTC AEC3 only | Handled locally by `WebRtcAec3LiveCapture`. |
| **Board mic** | **PC speaker** | Desktop `LanDeviceAudioBridge` | Feeds 16 kHz mono render reference to `feedRenderPcm`. |
| **PC mic** | **Board speaker** | Desktop `LanDeviceAudioBridge` | Mirrors outbound board PCM into `feedRenderPcm`. |

## WebRTC v2.1 & Denoising Toggles

Available in the chat **Speech Recognition** popup and **Settings → Agents → Speech**:

| Toggle | Default | Scope | Description |
| --- | --- | --- | --- |
| **Echo cancellation (AEC)** | `true` | Per agent | Master switch; enables the three WebRTC enhancements below |
| **High-pass filter (HPF)** | `true` | Global `speech.apm.hpf` | Cuts low-frequency desk thumps and rumble at negligible cost |
| **Auto gain control (AGC2)** | `false` | Global `speech.apm.agc2` | Balances quiet and loud speech for steadier ASR |
| **Noise suppression (WebRTC NS)** | `false` | Global `speech.apm.ns` | Classic steady-noise filter; keep off when **GTCRN** is enabled |
| **Neural denoising (GTCRN)** | `false` | Per agent | Handles complex background noise such as keyboards |

::: tip Cooldown & Pacing Parameters
- **Post-playback cooldown**: `200 ms` local AEC3 / `1,200 ms` LAN audio / `1,500 ms` AEC off.
- **Text echo window**: `2 s` local AEC3 / `12 s` LAN audio.
- **LAN downlink pacing**: 16 kHz mono `1,280 B` (`40 ms`) chunks, capped at ~`360 ms` ahead buffer with clock reset after sentence pauses.
:::

## Troubleshooting No Audio

1. Verify default input device & meter under **Windows Settings → System → Sound → Input**.
2. Confirm desktop app microphone permission under **Privacy & security → Microphone**.
3. Check **Hardware device settings** in chat (not set to Disabled; verify `0.1x – 3.0x` gain).
