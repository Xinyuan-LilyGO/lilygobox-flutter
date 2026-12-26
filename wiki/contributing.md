---
title: 从源码构建与开发参考
description: 获取 LilygoBox 源码、同步 webrtc-audio-processing 子模块、运行 Windows 端以及查阅仓库开发规范。
---

# 从源码构建与开发参考

本维基面向最终使用者。如果你希望自行编译 Windows 客户端或参与开发，可参考以下构建步骤与仓库内的 `docs/` 工程规范。

## 环境要求

- **Flutter**：3.50.0 或更高版本
- **Dart**：3.14.0（兼容的 3.x 版本）
- **Windows 工具链**：已安装 Visual Studio 桌面 C++ 工作负载的 [Flutter Windows 构建环境](https://docs.flutter.dev/platform-integration/windows/setup)

## 获取源码与子模块

`third_party/webrtc-audio-processing` 以 Git 子模块方式引入，首次克隆请带上 `--recurse-submodules`：

```powershell
git clone --recurse-submodules https://github.com/Xinyuan-LilyGO/lilygobox-flutter.git
cd lilygobox-flutter
```

已克隆或每次 `git pull` 后同步子模块：

```powershell
git submodule update --init --recursive
git submodule status
```

- 行首为 `-` 表示尚未初始化；行首为 `+` 表示与主仓库指定版本不一致。

## 运行、构建与自定义配置

```powershell
flutter pub get
flutter gen-l10n
flutter run -d windows
```

构建 Release 版本：

```powershell
flutter build windows
```

可选构建参数：
- 自定义 GitHub OAuth App：`--dart-define=GITHUB_CLIENT_ID=YOUR_CLIENT_ID`（传入空值可禁用登录入口；切勿写入 Client Secret）。
- 应用更新渠道与版本号：编译期常量 `LILYGOBOX_RELEASE_CHANNEL`（`alpha` / `beta` / `stable`，默认 `stable`）与 `LILYGOBOX_RELEASE_VERSION`。

## 仓库目录结构

```text
lib/
  app/              # 壳层、启动预热、托盘入口、窗口与路由
  core/             # 主题、滚轮、右键菜单、剪贴板、更新与共享组件
  features/
    account/        # GitHub Device Flow 登录
    assistant/      # 画布、模型协议、61 项工具、权限、记忆、角色卡
    devices/        # UDP/BLE 配网、WSS 连接、控制、相机与 OTA 固件更新
    settings/       # 通用、个性化、语言与地区、关于
    speech/         # sherpa-onnx 离线语音与 WebRTC v2.1 AEC3
  l10n/             # 多语言翻译源（ARB）
character-cards/    # 内置助手角色卡（lilygobox-assistant.png）
wiki/               # 本使用文档站点（VitePress，部署至 gh-pages/docs/）
docs/               # 内部工程规范与开发说明
```

## 独立语音验证与本地预览文档

```powershell
# 离线语音独立探针
cd tool/speech_probe
flutter pub get
dart run bin/speech_probe.dart <DLL目录> <识别模型目录> <输入WAV> <合成模型目录> <输出WAV> '是不是频繁的'

# 本地预览维基站点
cd wiki
npm install
npm run docs:dev
```

## 相关链接

- [仓库内工程规范 `docs/`](https://github.com/Xinyuan-LilyGO/lilygobox-flutter/tree/master/docs)
- [Issues 问题反馈](https://github.com/Xinyuan-LilyGO/lilygobox-flutter/issues)
- [LILYGO 硬件 Wiki](https://wiki.lilygo.cc/) · [LilygoBox 官网](https://xinyuan-lilygo.github.io/lilygobox-flutter/)
