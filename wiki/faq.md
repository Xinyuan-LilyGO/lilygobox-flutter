---
title: 常见问题（FAQ）
description: 汇总 LilygoBox 安装、托盘、模型服务、工具权限、设备配网/OTA、离线语音与数据备份的常见疑问。
---

# 常见问题（FAQ）

## 安装、窗口与平台

### 支持 macOS、Linux 或手机端吗？
目前官方发布仅支持 **Windows x64**（`LilygoBox-windows-x64-setup.exe`）。Linux、macOS、Android、iOS 和 Web 暂不是已支持的发布版本（源码仅在 Android 预留了部分 GitHub 登录能力）。

### 为什么点右上角「×」后软件还在运行？
Windows 端关闭按钮默认**隐藏到系统托盘**，以便保留进行中的智能体任务、设备连接与登录状态。需要彻底退出时，请右键系统托盘图标并点击 **退出**。

### 升级或重装后，数据会丢失吗？
不会。偏好设置位于 `%APPDATA%\LILYGO\LilygoBox\`，数据库、离线语音模型与命令规则位于 `%LOCALAPPDATA%\LILYGO\LilygoBox\`，均与安装目录分离。

## AI、模型与工具权限

### 怎么调 `temperature` 或 `max_tokens`？
当前版本不提供手动 `temperature` / `top_p` / `max_tokens` 滑块；你可以通过 **8 级思考强度**、**3 级处理速度**以及服务级的 **最大并发数 / RPM** 控制行为与吞吐。

### 自动审批模式下，哪些工具会被送审、哪些直接放行？
应用设置、时间、环境、原始聊天搜索、任务计划、长期记忆、定时器、多智能体协作、语音监听模式以及全部 **6 个硬件设备控制工具**均直接放行；进程控制（`read_process`/`write_process_input`/`stop_process`）、网页搜索/访问、工作区外只读文件工具、文件写入和 `run_command` 会由审核模型把关。详见 [任务计划与工具权限](/ai/permissions)。

### 导出的模型服务配置可以分享给别人吗？
**切勿直接分享！** `lilygobox-model-services-*.json.zst` 仅使用 Zstd 压缩、**不加密**，解压即可看到明文 API 密钥。

### 画布上不小心按 `Delete` 删错了卡片怎么办？
画布按 `Delete` 是移入 **回收站**（默认保留 **30 天**），不会立即销毁。前往 **设置 → 智能体 → 存储 → 回收站** 搜索并点击 **还原** 即可恢复。

## 硬件设备连接与 OTA

### 搜不到 T-Display-P4 设备怎么办？
1. 若设备尚未配网，可在 Windows **添加设备** 中直接走 **BLE 蓝牙配网**（靠近电脑、输入 6 位配对码即可）。
2. 若设备已连 Wi-Fi，确认设备端 **Settings → More Connections → LilygoBox App → Auto-connect** 已开启，电脑与设备不在隔离的访客网络或 AP 隔离环境下，并在 Windows 专用网络防火墙放行。

### 连接提示「设备身份已变化，连接已停止」怎么办？
说明设备 TLS 证书 SHA-256 指纹与本机上次配对记录不同。**仅在确认设备确实被重置或重新烧录后**点击 **重新配对** 并重新在设备上点击 **Allow**。

### 固件更新下载很慢或报 404 怎么办？
应用会在 GitHub Releases 失败（包括 HTTP `404`）时自动切换至备用镜像 `gh-proxy.com`。也可在 **设备信息** 页确认设备型号与芯片版本无误后再试。

## 离线语音与回声消除

### 导入语音模型后需要联网吗？为什么旧文档里的 Kokoro / Matcha / ZipVoice 用不了？
模型导入后，**识别（ASR）和朗读（TTS）完全在本地运行**。Kokoro、Matcha、ZipVoice 已被移除，请改用 **Zipformer / Paraformer / SenseVoice**（识别）和 **中文 VITS / Supertonic / Pocket TTS**（合成）。

### 为什么板子外放时电脑端没开本地 AEC3？
这是正常的单侧 AEC 策略：「板子麦 + 板子扬声器」仅由 ESP32-P4 的 `esp-sr` AFE 执行一次回声消除，避免双层叠加压制人声；只有「电脑麦 + 电脑扬声器」或跨设备组合时桌面端才会启用 WebRTC AEC3。详见 [回声消除与音频增强](/voice/aec)。

## 隐私与账号

### 聊天记录和录音会上传到 LILYGO 服务器吗？
不会。聊天与记忆保存在本机 SQLite，录音与合成音频不落盘；对话文本仅直连你配置的模型服务商。GitHub 登录仅用于读取公开头像与昵称，退出登录只清除本机令牌。
