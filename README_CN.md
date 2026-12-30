<p align="center">
  <img src="assets/images/branding/lilygobox_app_icon.png" alt="LilygoBox 标志" width="104" />
</p>

<h1 align="center">LilygoBox</h1>

<p align="center">
  <strong>面向 LILYGO 硬件的 AI 工作空间与设备管理助手。</strong>
</p>

<p align="center">
  <img alt="Windows x64" src="https://img.shields.io/badge/Windows-x64-6750A4?style=flat-square" />
  <a href="LICENSE"><img alt="AGPL-3.0" src="https://img.shields.io/badge/License-AGPL--3.0-6750A4?style=flat-square" /></a>
</p>

<p align="center">
  <a href="README.md">英语</a> · <b>简体中文</b> · <a href="https://xinyuan-lilygo.github.io/lilygobox-flutter/">官网</a>
</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./images/desktop-zh-dark.png" />
    <img src="./images/desktop-zh-light.png" alt="LilygoBox 完整桌面窗口，包含左侧导航与 AI 智能体工作流示例" width="100%" />
  </picture>
</p>


## 概述

LilygoBox 是一款基于 Flutter 开发的开源 Windows 桌面应用。在一个工作空间中创建 AI 智能体、组织协作工作流，并管理已连接的 LILYGO 设备。

## 目录

- [概述](#概述)
- [功能特性](#功能特性)
- [支持的设备](#支持的设备)
- [快速开始](#快速开始)
- [相关资源](#相关资源)
- [项目文档](docs/README.md)

## 功能特性

- **可视化 AI 工作流** — 创建主智能体与子智能体，分配任务、交换消息，在交互式画布中组织协作团队。[工作流指南](docs/assistant-workspaces.md)
- **灵活的 AI 模型** — 独立配置模型服务，为每个智能体选择模型，并根据模型能力调整思考强度与处理速度。[模型能力](docs/model-api-capabilities.md)
- **工具与任务规划** — 在可配置的权限范围内使用文件、命令和已连接设备等工具，支持任务进度展示和操作批准。[工具权限](docs/assistant-permissions.md)
- **设备管理** — 在局域网中发现和配对 LILYGO 设备，查看连接状态与设备信息，使用设备支持的控制功能。[设备连接](docs/device-connection.md)
- **离线语音** — 导入受支持的语音模型，在本地完成语音识别与语音合成。[语音指南](docs/offline-voice.md)
- **记忆与个性化** — 在本地保存聊天记录和智能体记忆，导入角色卡，自定义深浅主题、字体与界面语言。[记忆与存储](docs/agent-memory-storage.md)

## 支持的设备

| 设备型号 | 硬件版本 |
| --- | --- |
| T-Display-P4 Air | V1 |
| T-Display-P4 | V1、V2 |
| T-Glasses-P4 | V1 |

可用的控制功能取决于设备型号与固件。配对和连接方式请参阅[设备连接指南](docs/device-connection.md)。

## 快速开始

从源码运行 LilygoBox 需要 Flutter 3.50.0 或更高版本、Dart 3.14.0（兼容的 3.x 版本），以及 [Windows 桌面构建工具链](https://docs.flutter.dev/platform-integration/windows/setup)。

### 获取源码和子模块

首次克隆时，一并拉取子模块。

```bash
git clone --recurse-submodules https://github.com/Xinyuan-LilyGO/lilygobox-flutter.git
cd lilygobox-flutter
```

如果已经克隆了项目，在项目根目录执行以下命令。以后每次 `git pull` 后再执行一次，即可将子模块同步到主仓库指定的版本。

```bash
git submodule update --init --recursive
```

运行 `git submodule status` 检查状态。如果 `third_party/webrtc-audio-processing` 所在行以 `-` 开头，表示尚未初始化；以 `+` 开头，表示当前版本与主仓库指定的版本不一致。

### 在 Windows 上运行

```bash
flutter pub get
flutter gen-l10n
flutter run -d windows
```

使用 `flutter build windows` 构建 Windows Release。

<details>
<summary>项目结构</summary>

```text
lib/
  app/        # 应用壳层、启动逻辑与路由
  core/       # 公共服务与复用 UI 组件
  features/   # AI 智能体、设备、语音与设置
  l10n/       # 可编辑的翻译文件
  generated/  # 生成的多语言代码
  main.dart   # 应用入口
```

详细说明见[源码目录约定](lib/README.md)、[开发文档](docs/README.md)和 [Windows 安装包文档](installer/windows/README.md)。

</details>

## 相关资源

- [角色卡](character-cards/README.md) — 导入 LilygoBox 助手，协助使用软件和排查设备问题。
- [LilygoBox 官网](https://xinyuan-lilygo.github.io/lilygobox-flutter/) · [LILYGO 官网](https://lilygo.cc/) · [硬件 Wiki](https://wiki.lilygo.cc/)
- [问题反馈](https://github.com/Xinyuan-LilyGO/lilygobox-flutter/issues)
