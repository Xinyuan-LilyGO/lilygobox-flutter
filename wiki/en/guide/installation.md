---
title: Download & Install
description: Install LilygoBox on Windows x64, understand in-app updates, and see where user data is stored.
---

# Download & Install

LilygoBox currently ships officially for **Windows x64** desktops.

## Download the Installer

1. Visit the [LilygoBox Downloads](https://xinyuan-lilygo.github.io/lilygobox-flutter/download.html) page or [GitHub Releases](https://github.com/Xinyuan-LilyGO/lilygobox-flutter/releases).
2. Download `LilygoBox-windows-x64-setup.exe` and run the installer.
3. Launch **LilygoBox** from the Start Menu or desktop shortcut.

On startup, a ~`1 s` splash screen prewarms the offline speech and WebRTC native libraries in a background `Isolate` without blocking UI rendering.

## In-App Update Checks

- LilygoBox checks for updates **once on startup** (no periodic background polling). You can also trigger a manual check under **Settings → About → Check for updates**.
- When an update is available, a blue download button appears on the right side of the title bar. Downloads use GitHub Releases with an automatic fallback mirror (`gh-proxy.com`).
- Installers are verified with SHA-256 and support **silent installation with automatic restart** (the close button is disabled during installation; canceling cleans up `.part` files).
- Cached installers older than **30 days**, versions `<= currentVersion`, and leftover `.part` files are cleaned automatically at startup.

## Data Directories & Upgrades

User data is kept in your Windows profile directory separate from the install folder, so **upgrades and reinstalls preserve your data**:

| Data Type | Path |
| --- | --- |
| General preferences | `%APPDATA%\LILYGO\LilygoBox\shared_preferences.json` |
| Agents, chats & memory | `%LOCALAPPDATA%\LILYGO\LilygoBox\data\main.db` |
| Offline speech models | `%LOCALAPPDATA%\LILYGO\LilygoBox\speech\` |
| Command rules (optional) | `%LOCALAPPDATA%\LILYGO\LilygoBox\command-rules.json` |
| Firmware & update caches | `%LOCALAPPDATA%\LILYGO\LilygoBox\cache\{firmware,updates}\` |
| Secrets (API keys & tokens) | Windows secure storage (`flutter_secure_storage`) |

::: tip Building from Source?
See [Build from Source](/en/contributing) for Flutter/Dart versions and `third_party/webrtc-audio-processing` submodule setup.
:::
