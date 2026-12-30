<p align="center">
  <img src="assets/images/branding/lilygobox_app_icon.png" alt="LilygoBox logo" width="104" />
</p>

<h1 align="center">LilygoBox</h1>

<p align="center">
  <strong>An AI workspace and device companion for LILYGO hardware.</strong>
</p>

<p align="center">
  <img alt="Windows x64" src="https://img.shields.io/badge/Windows-x64-6750A4?style=flat-square" />
  <a href="LICENSE"><img alt="AGPL-3.0" src="https://img.shields.io/badge/License-AGPL--3.0-6750A4?style=flat-square" /></a>
</p>

<p align="center">
  <b>English</b> · <a href="README_CN.md">Simplified Chinese</a> · <a href="https://xinyuan-lilygo.github.io/lilygobox-flutter/">Website</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./images/desktop-en-dark.png" />
    <img src="./images/desktop-en-light.png" alt="Full LilygoBox desktop window with sidebar navigation and a sample AI agent workflow" width="100%" />
  </picture>
</p>


## Overview

LilygoBox is an open-source Windows desktop application built with Flutter. Create AI agents, organize collaborative workflows, and manage connected LILYGO devices from one workspace.

## Directory

- [Overview](#overview)
- [Features](#features)
- [Supported devices](#supported-devices)
- [Quick start](#quick-start)
- [Resources](#resources)
- [Documentation](docs/README.md)

## Features

- **Visual AI workflows** — Create main agents and subagents, delegate tasks, exchange messages, and organize teams on an interactive canvas. [Workflow guide (Chinese)](docs/assistant-workspaces.md)
- **Flexible AI models** — Configure model services independently, select models for each agent, and adjust reasoning effort and processing speed where supported. [Model capabilities (Chinese)](docs/model-api-capabilities.md)
- **Tools and task planning** — Let agents work with files, commands, and connected devices under configurable permissions, with task progress and approval prompts. [Permissions (Chinese)](docs/assistant-permissions.md)
- **Device management** — Discover and pair LILYGO devices on your local network, monitor connection status and device information, and access supported device controls. [Device connection (Chinese)](docs/device-connection.md)
- **Offline voice** — Import supported speech models for local speech recognition and text-to-speech. [Voice guide (Chinese)](docs/offline-voice.md)
- **Memory and personalization** — Save conversations and agent memories locally, import character cards, and customize the theme, font, and interface language. [Memory and storage (Chinese)](docs/agent-memory-storage.md)

## Supported devices

| Model | Hardware version |
| --- | --- |
| T-Display-P4 Air | V1 |
| T-Display-P4 | V1, V2 |
| T-Glasses-P4 | V1 |

Available controls depend on the device model and firmware. For pairing and connection instructions, see the [device guide (Chinese)](docs/device-connection.md).

## Quick start

To run LilygoBox from source, install Flutter 3.50.0 or later, Dart 3.14.0 (compatible 3.x versions), and the [Windows desktop build toolchain](https://docs.flutter.dev/platform-integration/windows/setup).

### Get the source and submodules

For a fresh checkout, clone the repository with its submodules.

```bash
git clone --recurse-submodules https://github.com/Xinyuan-LilyGO/lilygobox-flutter.git
cd lilygobox-flutter
```

If you already have a checkout, run the following command from the project root. Run it again after `git pull` to sync submodules to the revisions pinned by the project.

```bash
git submodule update --init --recursive
```

Run `git submodule status` to verify the checkout. A leading `-` means `third_party/webrtc-audio-processing` is uninitialized. A leading `+` means its revision differs from the one pinned by the project.

### Run on Windows

```bash
flutter pub get
flutter gen-l10n
flutter run -d windows
```

Build a Windows release with `flutter build windows`.

<details>
<summary>Project structure</summary>

```text
lib/
  app/        # App shell, bootstrap, and navigation
  core/       # Shared services and reusable UI
  features/   # AI assistants, devices, speech, and settings
  l10n/       # Editable translation files
  generated/  # Generated localization code
  main.dart   # Application entry point
```

See [source code conventions (Chinese)](lib/README.md), [developer documentation (Chinese)](docs/README.md), and [Windows installer documentation (Chinese)](installer/windows/README.md).

</details>

## Resources

- [Character cards](character-cards/README.md) — Import the LilygoBox Assistant for software guidance and device troubleshooting.
- [LilygoBox website](https://xinyuan-lilygo.github.io/lilygobox-flutter/) · [LILYGO official website](https://lilygo.cc/) · [Hardware wiki](https://wiki.lilygo.cc/)
- [Report an issue](https://github.com/Xinyuan-LilyGO/lilygobox-flutter/issues)
