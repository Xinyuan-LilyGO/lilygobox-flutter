---
title: Quick Start
description: Add a model provider, create your first agent workflow, import character cards and offline speech models, and pair a LILYGO device.
---

# 5-Minute Quick Start

Follow these 5 steps to explore LilygoBox's core features.

## 1. Add a Model Service

1. Click **Settings** in the top-right title bar (or bottom-left profile button → **Settings**).
2. Open **Agents → Model Services** and add a service.
3. Choose a preset (**DeepSeek**, **OpenAI**, **Google Gemini**, or **Custom**), enter your API key, and fetch or list models. See [Model Services & Params](/en/ai/models).

::: info Local-First Design
Requests go directly from your PC to the provider you configure. GitHub sign-in is only used to show your public avatar and display name.
:::

## 2. Create Your First Agent

1. Switch to **Agents** in the left sidebar and click **Create main agent**.
2. Double-click the card (or click its bottom-right open button) to enter chat.
3. Send prompts with `Enter` (`Shift+Enter` inserts a newline). For file writes or shell commands, approve **Allow once** or adjust the mode as needed — see [Task Plans & Tool Permissions](/en/ai/permissions).

## 3. Import the Built-in Assistant Card (Optional)

The repository includes `character-cards/lilygobox-assistant.png`. Import it manually under **Settings → Agents → Character Cards → Import**. See [Chat Search & Character Cards](/en/ai/chat-search).

## 4. Enable Windows Offline Speech (Optional)

1. Open **Settings → Agents → Speech → Import model** and pick an official sherpa-onnx `.tar.bz2` or `.tar.zst` archive.
2. In chat, click the **speaker** and **microphone** icons (left of the character card button) to bind TTS and ASR models per agent.
3. Configure local WASAPI or connected LAN hardware in **Hardware device settings**. See [Models & Chat Speech](/en/voice/offline-voice).

## 5. Pair a LILYGO Hardware Device (Optional)

1. Switch to **Devices** in the left sidebar and click **Add device**.
2. Windows runs **LAN UDP discovery** and **BLE Bluetooth scanning** simultaneously — unprovisioned boards can be provisioned over BLE, while networked devices with **Auto-connect** enabled appear under LAN.
3. Tap **Allow** on the device (or enter the 6-digit BLE PIN) to unlock live controls, battery telemetry, and OTA updates. See [Provisioning, Pairing & OTA](/en/devices/connection).
