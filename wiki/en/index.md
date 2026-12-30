---
title: Overview
titleTemplate: LilygoBox Docs
description: Open-source Windows AI workspace user documentation and guides for LILYGO hardware.
outline: [2, 3]
---

# LilygoBox Docs

<p class="lb-lead">
LilygoBox is an open-source Windows AI workspace for orchestrating multi-agent workflows, running local offline speech, managing 61 AI tool permissions, and connecting or controlling LILYGO hardware over LAN and BLE provisioning.
</p>

<div class="lb-actions">
  <a class="lb-btn lb-btn-primary" href="/lilygobox-flutter/docs/en/guide/installation">Download &amp; Install</a>
  <a class="lb-btn lb-btn-secondary" href="/lilygobox-flutter/docs/en/guide/quick-start">5-Minute Quick Start</a>
</div>

<div class="lb-shot">
  <img class="only-light" src="/images/desktop-en-light.png" alt="LilygoBox desktop workspace (light theme)" />
  <img class="only-dark" src="/images/desktop-en-dark.png" alt="LilygoBox desktop workspace (dark theme)" />
</div>

<p><a href="/lilygobox-flutter/docs/images/desktop-en-paper.png">View the Paper theme</a></p>

## Explore Core Capabilities

<div class="lb-card-grid">
  <a class="lb-card" href="/lilygobox-flutter/docs/en/guide/quick-start">
    <span class="lb-card-kicker">Start</span>
    <span class="lb-card-title">Quick Start</span>
    <span class="lb-card-desc">Install the Windows client, add DeepSeek / OpenAI / Gemini providers, and pair your first device.</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/en/ai/workspaces">
    <span class="lb-card-kicker">Workflows</span>
    <span class="lb-card-title">Agent Workflow Canvas</span>
    <span class="lb-card-desc">1%–200% infinite canvas, primary/child agents, supplemental links, 30-step undo/redo, and Recycle Bin.</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/en/ai/permissions">
    <span class="lb-card-kicker">Safety</span>
    <span class="lb-card-title">61 Tools &amp; Approvals</span>
    <span class="lb-card-desc">Manual, automatic, and custom policies with command rules, folder allowlists, and risk blocking.</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/en/devices/overview">
    <span class="lb-card-kicker">Hardware</span>
    <span class="lb-card-title">Device Controls, BLE &amp; OTA</span>
    <span class="lb-card-desc">Live screen, brightness, rotation, lock, audio, haptic controls, battery telemetry, BLE setup, and OTA updates.</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/en/voice/offline-voice">
    <span class="lb-card-kicker">Local Speech</span>
    <span class="lb-card-title">Offline Voice &amp; AEC</span>
    <span class="lb-card-desc">6 sherpa-onnx model formats, WebRTC v2.1 enhancements, GTCRN denoising, and exclusive hardware routing.</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/en/ai/memory-storage">
    <span class="lb-card-kicker">Data</span>
    <span class="lb-card-title">Memory, Compaction &amp; Backups</span>
    <span class="lb-card-desc">Local SQLite WAL storage, FTS5 long-term memory, auto-compaction, and 4 `.tar.zst` package types.</span>
  </a>
</div>

## Supported Platforms & Hardware

| Item | Status |
| --- | --- |
| Desktop OS | **Windows x64** (`LilygoBox-windows-x64-setup.exe`; closing hides to the system tray by default) |
| Other Platforms | Linux, macOS, Android, iOS, and Web are not currently supported release targets |
| Listed Devices | T-Display-P4 Air (V1), T-Display-P4 (V1, V2), T-Glasses-P4 (V1) |
| License | AGPL-3.0 |

<div class="lb-device-banner">
  <img src="/images/t_display_p4.webp" alt="T-Display-P4" />
  <div>
    <strong>Seamless LILYGO Hardware Integration</strong>
    <p style="margin:6px 0 0;color:var(--vp-c-text-2);font-size:0.92rem;">
      Supports encrypted LAN UDP/WSS pairing, Windows BLE Wi-Fi provisioning, live screen/audio/haptic controls, battery telemetry, OTA firmware updates, camera snapshots, and two-way AI chat &amp; speech sync.
    </p>
  </div>
</div>

::: tip Developer Note
This site is written for **LilygoBox users**, verified directly against the current codebase. For internal contributor guidelines (corner radii, dialog templates, commit conventions), see [Build from Source](/en/contributing) or the repository's `docs/` directory.
:::
