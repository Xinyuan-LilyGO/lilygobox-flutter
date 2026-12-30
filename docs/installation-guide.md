# 安装说明

LilygoBox 当前支持 Windows 桌面端。Linux、macOS、Android、iOS 和 Web 暂不是已支持的发布平台。

## Windows

使用 LilygoBox Release 提供的 `LilygoBox-windows-x64-setup.exe` x64 安装程序。安装器可选择英文或简体中文，会显示项目的 AGPL v3 许可协议，并提供创建桌面快捷方式的选项。开始菜单快捷方式始终创建。安装完成页默认勾选“立即打开 LilygoBox”。软件版本由发布清单和 GitHub Release 标签标识。

默认安装目录：

```text
%LOCALAPPDATA%\Programs\LilygoBox
```

安装器不会强制关闭 LilygoBox。安装或升级前，请完全退出应用，包括系统托盘进程。如果设备固件正在更新，请等待更新结束后再退出应用并运行安装程序。

### 升级

运行较新版本的安装程序，并安装到现有位置。安装器使用相同的应用标识进行升级。用户设置、已保存的登录信息、设备配对记录和固件缓存会保留。

### 卸载

先完全退出应用，包括系统托盘进程，然后打开 **Windows 设置 > 应用** 卸载 LilygoBox。卸载窗口默认保留用户数据；勾选“同时删除 LilygoBox 用户数据”会一并删除本机设置、登录信息、设备配对记录和固件缓存。此操作不会重置已连接的设备，也不会删除用户的 GitHub 网站账号。

静默卸载会保留用户数据。安装包未捆绑 Microsoft Visual C++ 运行库，在干净的 Windows 系统上可能需要单独安装。

## 其他平台

Linux、macOS、Android、iOS 和 Web 当前不是已支持的发布平台。仓库中可能存在对应 Flutter 工程目录，但尚未验证其安装包和运行行为。

## 开发构建

开发环境要求和 `flutter run` 命令请参阅[中文 README 的快速开始](../README_CN.md)。Windows 安装包的构建和维护方式见 [installer/windows/README.md](../installer/windows/README.md)。

## Windows 应用内更新清单与发布流程

桌面端检查更新（[app_update_service.dart](../lib/core/app_info/app_update_service.dart)）按通道读取固定地址的滚动清单，而不是读取某个具体版本 Release 或调用 GitHub API：

```text
https://github.com/Xinyuan-LilyGO/lilygobox-flutter/releases/download/app-update-<channel>/lilygobox-app-update-manifest-<channel>-v1.json
```

`<channel>` 取值为 `alpha`、`beta` 或 `stable`。使用独立固定通道清单的原因：

- **多通道互不干扰**：GitHub 自带的 `releases/latest/download/` 仅指向 `stable` 正式版，不支持 `beta` / `alpha` 预发布通道。
- **不触发 API 限流**：直接走静态下载链接，避免调用 `api.github.com` 遇到匿名 60 次/小时限流。
- **支持安全回滚与灰度**：若新版本存在严重问题，只需将对应通道清单指回上一版本，无需删除或重写已发布的 Release；旧版客户端（如已发布的 `beta.1`~`beta.11`）也继续兼容同一地址。

### 清单 JSON 格式

清单文件总大小不得超过 32 KiB，字段约定如下：

```json
{
  "kind": "lilygobox#appUpdateManifest",
  "channel": "beta",
  "release": {
    "version": "1.0.0-beta.12"
  },
  "windows": {
    "x64": {
      "fileName": "LilygoBox-windows-x64-setup-1.0.0-beta.12.exe",
      "downloadUrl": "https://github.com/Xinyuan-LilyGO/lilygobox-flutter/releases/download/v1.0.0-beta.12/LilygoBox-windows-x64-setup-1.0.0-beta.12.exe",
      "sizeBytes": 12345678,
      "sha256": "<64 位小写十六进制 SHA-256>"
    }
  }
}
```

### 全自动发布流程

[`.github/workflows/build.yml`](../.github/workflows/build.yml) 已实现从打标签到更新滚动清单的全自动衔接：

1. **打版本 Tag（`v*`）**：自动编译安装包，并同时生成 `SHA256SUMS.txt` 与对应版本的 `lilygobox-app-update-manifest-<channel>-v1.json` 存档副本，连同自动汇总的 `feat` / `fix` 提交列表一起放入 **Draft 草稿 Release**。此时**不会**覆盖公开的 `app-update-<channel>` 清单，避免草稿下载链接 404。
2. **人工审核并点击 Publish release**：在 GitHub 网页整理发布说明并正式发布该 Release。
3. **自动更新滚动清单**：`release: [published]` 事件自动触发 `publish-manifest` 任务，重新读取已发布 `.exe` 的真实 `sizeBytes` 与 `sha256`，生成并校验清单 JSON，然后覆盖上传（`--clobber`）到 `app-update-<channel>` Release（不存在时自动创建），无需手动计算哈希或手工搬运文件。

> 若需要紧急撤回某次推送，可在对应的 `app-update-<channel>` Release 中将清单手动替换回上一版本的存档 JSON。
