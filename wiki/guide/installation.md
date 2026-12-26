---
title: 下载与安装
description: 在 Windows x64 上安装 LilygoBox、了解自动更新与卸载升级时的数据保留机制。
---

# 下载与安装

LilygoBox 当前正式发布面向 **Windows x64** 桌面端。

## 下载安装包

1. 前往 [LilygoBox 官网下载页](https://xinyuan-lilygo.github.io/lilygobox-flutter/download.html) 或 [GitHub Releases](https://github.com/Xinyuan-LilyGO/lilygobox-flutter/releases)。
2. 下载 `LilygoBox-windows-x64-setup.exe` 并运行安装程序。
3. 安装完成后从开始菜单或桌面快捷方式启动 **LilygoBox**。

首次启动时会显示约 `1 秒` 的启动画面（同时在后台 `Isolate` 静默预热离线语音与 WebRTC 动态库，不阻塞界面渲染）。

## 应用内自动检查更新

- LilygoBox 启动后会**自动检查一次**新版本（无后台定期轮询），你也可以在 **设置 → 关于** 中点击 **检查更新** 手动触发。
- 发现新版本后，主窗口顶部标题栏右侧会出现蓝色 **应用更新** 下载按钮；下载优先使用 GitHub Releases，失败时自动回退备用镜像（`gh-proxy.com`）。
- 下载阶段校验文件 SHA-256，校验通过后支持**静默安装并自动重启**（安装过程中会暂时禁用关闭按钮；取消下载会自动清理 `.part` 临时文件）。
- 启动时会自动清理超过 **30 天**、低于或等于当前版本以及未完成的 `.part` 安装包缓存。

## 数据目录与升级保留

所有用户数据均存放在 Windows 用户目录下，与安装目录分离，因此**升级或重装不会丢失数据**：

| 数据类别 | 路径 |
| --- | --- |
| 普通偏好设置 | `%APPDATA%\LILYGO\LilygoBox\shared_preferences.json` |
| 智能体、聊天与长期记忆 | `%LOCALAPPDATA%\LILYGO\LilygoBox\data\main.db` |
| 离线语音模型库 | `%LOCALAPPDATA%\LILYGO\LilygoBox\speech\` |
| 命令安全规则（可选） | `%LOCALAPPDATA%\LILYGO\LilygoBox\command-rules.json` |
| 固件与更新缓存 | `%LOCALAPPDATA%\LILYGO\LilygoBox\cache\{firmware,updates}\` |
| 敏感凭据（密钥与令牌） | Windows 系统安全存储（`flutter_secure_storage`） |

::: tip 想自行编译？
请参考 [从源码构建与开发参考](/contributing)（包含 `third_party/webrtc-audio-processing` 子模块初始化说明）。
:::
