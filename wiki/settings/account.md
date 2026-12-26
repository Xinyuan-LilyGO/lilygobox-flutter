---
title: GitHub 登录
description: 使用 GitHub OAuth Device Flow 登录 LilygoBox，了解权限范围、安全存储、离线校验与错误提示。
---

# GitHub 登录

LilygoBox 使用 **GitHub OAuth App 的 Device Flow** 登录，客户端直接访问 GitHub，**无需自建后端或 Client Secret**，仅用于读取并展示你的公开头像与昵称。

## 登录步骤

1. 点击主侧栏底部账号按钮 → **设置**（默认打开 **个人中心**），点击 **使用 GitHub 登录**。
2. 复制弹窗中显示的 `XXXX-XXXX` 一次性验证码。
3. 点击 **打开浏览器**（软件不会自动拉起浏览器），在官方授权页 `https://github.com/login/device` 粘贴验证码并确认。
4. 回到软件后，个人中心会显示你的头像（仅加载 `avatars.githubusercontent.com`）、昵称与 `@login`。

::: info 等待授权期间可正常使用
等待确认时可按每 `5 秒` 轮询（遇到 `slow_down` 自动增加间隔）；关闭个人中心不会中断授权。
:::

## 权限、安全与离线行为

- **最小权限（`scope: ''`）**：仅读取公开资料，不申请仓库、组织、私有邮箱或写入权限。
- **凭证隔离**：令牌使用 `flutter_secure_storage` 保存（键 `lilygobox.github.<clientId>.access_token`），不写入普通偏好文件或日志。
- **启动校验与断网恢复**：启动时请求 `/user` 验证；若返回 `401`（过期/已撤销）会自动清除本机令牌；若只是断网、限流或临时错误，会保留令牌并在 **个人中心** 显示 **重新验证登录** 按钮。
- **无云端同步**：所有对话、记忆、设备配对与设置均仅保存在本地设备。

## 退出登录与撤销授权

- 软件内 **退出登录**：仅清除本机安全存储中的令牌，不会删除 GitHub 账号或本地数据，也不会调用 GitHub API 撤销远端授权。
- 如需彻底撤销授权，请前往 [GitHub Authorized OAuth Apps](https://github.com/settings/applications) 对 **LilygoBox** 执行 Revoke。

## 常见登录提示

| 提示原因 | 说明 |
| --- | --- |
| **尚未配置 / 当前平台暂未开放** | 目前仅支持 Windows 与 Android（Web/macOS/Linux 未开放），或编译时清空了 `GITHUB_CLIENT_ID`。 |
| **授权码或登录凭证已失效** | 超时未确认或令牌已被撤销，重新登录即可。 |
| **暂时限制请求（403/429）** | 触发 GitHub 频率限制，稍后再试。 |
| **无法打开浏览器** | 请手动在浏览器访问 `https://github.com/login/device` 并输入验证码。 |

开发者如需改用自有 OAuth App，可通过 `--dart-define=GITHUB_CLIENT_ID=YOUR_CLIENT_ID` 覆盖默认公开 Client ID（切勿写入任何 Client Secret）。
