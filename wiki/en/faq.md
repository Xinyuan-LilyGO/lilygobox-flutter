---
title: FAQ
description: Common questions about LilygoBox installation, tray behavior, model services, permissions, BLE/LAN/OTA, offline speech, and privacy.
---

# FAQ

## Installation, Window & Platforms

### Are macOS, Linux, or mobile supported?
Official releases currently target **Windows x64** (`LilygoBox-windows-x64-setup.exe`). Linux, macOS, Android, iOS, and Web are not currently supported release platforms.

### Why is LilygoBox still running after I click Close?
Closing hides the window to the **system tray** on Windows so active agent runs, device links, and sign-in state stay alive. Right-click the tray icon and choose **Exit** to quit completely.

### Will upgrading or reinstalling erase my data?
No. Preferences live under `%APPDATA%\LILYGO\LilygoBox\` and the database, speech models, and command rules live under `%LOCALAPPDATA%\LILYGO\LilygoBox\`, separate from the install directory.

## AI, Models & Permissions

### Where are `temperature` and `max_tokens` sliders?
Not exposed manually — use **8 reasoning levels**, **3 processing speeds**, and service-level **max concurrency / RPM** instead.

### Which tools are skipped by automatic approval review?
App settings, time, environment, raw chat search, task plans, long-term memory, timers, multi-agent coordination, voice listening mode, and all **6 hardware device control tools** run directly. Process control, web search/fetch, out-of-workspace reads, file writes, and `run_command` are reviewed.

### I accidentally pressed `Delete` on the canvas — is the agent gone?
No. Canvas `Delete` moves cards to the **Recycle Bin** (default **30-day** retention). Restore it from **Settings → Agents → Storage → Recycle Bin**.

### Can I share my exported model services config?
**No.** `lilygobox-model-services-*.json.zst` is compressed only — **not encrypted** — and contains plaintext API keys.

## Devices & OTA

### Why isn't my T-Display-P4 discovered?
Use **BLE provisioning** in **Add device** for unconfigured boards, or ensure **Auto-connect** is enabled on the board, both devices share a non-isolated LAN, and Windows Firewall allows Private networks.

### What does "Device identity changed" mean?
The device's TLS certificate SHA-256 fingerprint differs from the pinned value. Only click **Re-pair** if you intentionally reset or reflashed the board.

### Why does OTA fall back or report 404?
LilygoBox automatically falls back from GitHub Releases to `gh-proxy.com` (including on HTTP `404`). Confirm the model and chip revision match in the **Information** view.

## Offline Speech & Privacy

### Why don't Kokoro, Matcha, or ZipVoice import anymore?
Those experimental formats were removed. Use **Zipformer / Paraformer / SenseVoice** (ASR) and **Chinese VITS / Supertonic / Pocket TTS** (TTS).

### Does LilygoBox upload my chats or recordings to LILYGO servers?
No. Chats and memories stay in local SQLite, audio streams are never written to disk, and prompts go only to the model provider you configure. GitHub sign-in only reads your public avatar and display name.
