---
title: 概览
titleTemplate: LilygoBox 文档
description: 面向 LILYGO 硬件的开源 Windows AI 工作空间使用文档与教程。
outline: [2, 3]
---

# LilygoBox 文档

<p class="lb-lead">
LilygoBox 是一款开源的 Windows AI 工作空间，用于编排多智能体协作工作流、运行全本地离线语音、管理 61 项 AI 工具权限，并通过局域网或 BLE 配网连接与控制 LILYGO 硬件设备。
</p>

<div class="lb-actions">
  <a class="lb-btn lb-btn-primary" href="/lilygobox-flutter/docs/guide/installation">下载与安装</a>
  <a class="lb-btn lb-btn-secondary" href="/lilygobox-flutter/docs/guide/quick-start">5 分钟上手指南</a>
</div>

<div class="lb-shot">
  <img class="only-light" src="/images/desktop-zh-light.png" alt="LilygoBox 浅色桌面工作空间" />
  <img class="only-dark" src="/images/desktop-zh-dark.png" alt="LilygoBox 深色桌面工作空间" />
</div>

<p><a href="/lilygobox-flutter/docs/images/desktop-zh-paper.png">查看纸张主题</a></p>

## 探索核心能力

<div class="lb-card-grid">
  <a class="lb-card" href="/lilygobox-flutter/docs/guide/quick-start">
    <span class="lb-card-kicker">入门</span>
    <span class="lb-card-title">快速开始</span>
    <span class="lb-card-desc">从安装客户端、添加 DeepSeek / OpenAI / Gemini 服务到创建工作流并连接设备。</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/ai/workspaces">
    <span class="lb-card-kicker">工作流</span>
    <span class="lb-card-title">智能体工作流画布</span>
    <span class="lb-card-desc">1%–200% 无限画布、主/子智能体、补充沟通连线、30 步撤销重做与回收站。</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/ai/permissions">
    <span class="lb-card-kicker">安全</span>
    <span class="lb-card-title">61 项工具与权限审批</span>
    <span class="lb-card-desc">人工审批、自动审批与自定义策略（含命令规则文件、目录白名单与风险拦截）。</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/devices/overview">
    <span class="lb-card-kicker">硬件</span>
    <span class="lb-card-title">设备控制、BLE 与 OTA</span>
    <span class="lb-card-desc">屏幕/亮度/旋转/锁屏/声音/振动控制、电池遥测、BLE 蓝牙配网与固件 OTA 更新。</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/voice/offline-voice">
    <span class="lb-card-kicker">本地语音</span>
    <span class="lb-card-title">离线语音与跨设备 AEC</span>
    <span class="lb-card-desc">sherpa-onnx 6 种模型格式、WebRTC v2.1 音频增强、GTCRN 降噪与硬件独占路由。</span>
  </a>
  <a class="lb-card" href="/lilygobox-flutter/docs/ai/memory-storage">
    <span class="lb-card-kicker">数据</span>
    <span class="lb-card-title">记忆、压缩与 .tar.zst 备份</span>
    <span class="lb-card-desc">SQLite WAL 本地持久化、FTS5 长期记忆检索、自动压缩与 4 类单文件数据包。</span>
  </a>
</div>

## 当前支持平台与硬件

| 项目 | 支持状态 |
| --- | --- |
| 桌面端系统 | **Windows x64**（安装包 `LilygoBox-windows-x64-setup.exe`，关闭窗口默认隐藏到系统托盘） |
| 其他平台 | Linux、macOS、Android、iOS、Web 暂不是已支持的发布平台（Android 仅部分账号登录能力预留） |
| 已列示设备 | T-Display-P4 Air（V1）、T-Display-P4（V1、V2）、T-Glasses-P4（V1） |
| 开源协议 | AGPL-3.0 |

<div class="lb-device-banner">
  <img src="/images/t_display_p4.webp" alt="T-Display-P4" />
  <div>
    <strong>与 LILYGO 硬件深度联动</strong>
    <p style="margin:6px 0 0;color:var(--vp-c-text-2);font-size:0.92rem;">
      支持局域网 UDP/WSS 加密配对、Windows BLE 蓝牙配网、屏幕/音量/振动实时控制、电池遥测、固件 OTA 更新、AI 拍照抓拍以及双向聊天与语音同步。
    </p>
  </div>
</div>

::: tip 开发者提示
本站点面向 **LilygoBox 使用者**，所有参数与入口均依据最新应用源码核对。如需查阅代码规范（圆角公式、弹窗模板、提交格式等），请前往 [从源码构建与开发参考](/contributing) 或仓库内的 `docs/` 目录。
:::
