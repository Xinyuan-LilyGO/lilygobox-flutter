# Windows 测试安装包

使用 Inno Setup 7 的默认安装向导。安装向导默认根据 Windows 显示语言选择简体中文或英语，也可以在语言选择页手动切换。应用内更新下载并校验安装程序后，退出应用并打开同一安装向导。

应用内更新先保存本地配置和工作流，再与安装助手交接。助手确认当前进程正常退出后才打开安装器，超时不会强制结束应用。下载失败与安装交接失败分别提示；交接失败后可直接重试已下载的安装包。

## 安装语言与许可协议

启动安装程序时可以选择简体中文或英文，仅影响安装和卸载向导，不改变应用内的语言设置。

安装向导提供“创建桌面快捷方式”选项，默认勾选，可手动取消。快捷方式创建在当前用户的桌面，卸载时自动移除；开始菜单快捷方式始终创建。

安装完成页提供“立即打开 LilygoBox”选项，默认勾选；静默安装时不会自动启动应用。

安装时检测应用专属互斥量，应用仍在运行时阻止安装，不自动关闭应用。开始写入安装文件前会再次检查，防止安装向导打开后用户又启动应用。请先等待设备固件更新结束，再完全退出应用（包括托盘进程）。静默安装同样不能覆盖正在运行的应用。

## 卸载与用户数据

卸载前必须完全退出应用（包括托盘进程）。从 Windows 设置或控制面板卸载时，在同一个确认窗口中提供默认不勾选的“同时删除 LilygoBox 用户数据”选项，点击“卸载”直接开始，不再弹出第二次确认。取消不会执行清理。静默卸载始终保留用户数据。交互卸载结束后会显示卸载结果：成功时说明应用已卸载以及用户数据的保留状态；若选择删除用户数据但清理失败，会明确显示失败目录。静默卸载不弹出结果提示。

安装完成时将当前用户的普通卸载入口配置为 `/SILENT /LILYGOBOXINTERACTIVE`：前者跳过 Inno Setup 默认确认，后者显示本项目合并后的交互确认窗口；卸载进度仍然显示。系统静默卸载入口保持 Inno Setup 默认配置。

勾选后，在程序卸载阶段结束时清理以下应用专属目录：

- `%APPDATA%\LILYGO\LilygoBox`：设置、加密的登录凭据和设备配对记录。
- `%LOCALAPPDATA%\LILYGO\lilygobox`：固件缓存。

不会删除整个 `LILYGO` 目录、用户自行保存的文件、其他应用共享的安全存储加密密钥，也不会撤销 GitHub 服务器端授权或重置设备。清理失败会显示未能删除的目录，不会静默宣称清理完成。

无论安装界面选择简体中文还是英文，向导都显示仓库根目录 `LICENSE` 中的英文 GNU AGPL v3 原文。接受协议后才能继续安装。协议副本会安装到应用目录下的 `LICENSE.txt`。

构建脚本会自动将英文 `LICENSE` 转为 `build/installer/LICENSE.rtf`，标题居中、正文左对齐并自动换行，仅调整排版，不修改协议文字，无需额外插件。

简体中文语言文件保存在 `languages/ChineseSimplified.isl`，来源为 [Inno Setup 简体中文社区翻译](https://github.com/kira-96/Inno-Setup-Chinese-Simplified-Translation)，文件中保留译者和来源信息。

## 构建

安装 Inno Setup 7，然后在仓库根目录运行：

```powershell
./installer/windows/build.ps1 -FlutterPath 'D:\flutter sdk\bin\flutter.bat'
```

如果已有 Release 构建产物，可以添加 `-SkipFlutterBuild` 跳过 Flutter 构建。默认会自动检查并在缺少 `webrtc-audio-processing` 静态库时调用 `tool\build_aec3.ps1`，同时校验输出目录包含 `lilygo_aec3.dll`（临时跳过可加 `-SkipAec3`）。如果编译器安装在其他目录，请使用 `-IsccPath` 指定路径。

未传 `-SkipFlutterBuild` 时，脚本会在执行 `flutter build windows --release` 前自动清理 `build/flutter_assets` 和 `build/windows/x64/runner/Release`，避免混入 Debug／测试残留（如 `kernel_blob.bin`）或已删除的旧资源／DLL，同时保留 C++ 编译缓存与 `webrtc-audio-processing/build`。`lilygobox.iss` 另通过 `Excludes: "kernel_blob.bin,*.pdb,*.ilk,*.exp,*.lib"` 兜底，防止使用 `-SkipFlutterBuild` 时误打入调试产物。

脚本会从 `pubspec.yaml` 读取版本号，检查完整的 Release 输出，并将安装包写入 `build/installer/`。
构建出来的安装程序文件名会在末尾带上软件版本，例如 `LilygoBox-windows-x64-setup-1.0.0-beta.0.exe`。这样便于区分本地构建产物和归档版本。上传 GitHub Release 时，可以按更新清单约定去掉文件名中的版本后缀；请确保清单中的 `fileName`、下载地址、文件大小和 SHA-256 与实际发布资产一致。

## 手动测试

1. 完全退出 LilygoBox，包括托盘进程。
2. 运行生成的安装程序。默认安装目录为 `%LOCALAPPDATA%\Programs\LilygoBox`。
   分别检查简体中文和英文安装向导，并确认许可协议页面必须选择接受才能继续。
3. 从开始菜单启动 LilygoBox。
4. 测试覆盖安装已有版本前，先退出应用程序。
5. 通过“Windows 设置 > 应用”卸载，分别检查默认保留数据和勾选删除数据两种情况；同时检查取消卸载不会清理数据。

后续升级时请保持脚本中的 `AppId` 不变。此测试安装包没有签名，也没有捆绑 Microsoft Visual C++ 运行库；正式分发前请在干净的计算机上测试。构建脚本不会执行安装或卸载操作。

## GitHub Actions 自动构建与草稿发版

仓库已提供 [`.github/workflows/build.yml`](../../.github/workflows/build.yml)，在 `windows-latest` 上自动安装 Inno Setup 7 并调用 `installer/windows/build.ps1` 生成安装包：

- **打版本 Tag（`v*`）触发**：自动识别版本号与通道（含 `-alpha` / `-beta` 时自动标记 `prerelease`），生成 `LilygoBox-windows-x64-setup-<版本>.exe`、`SHA256SUMS.txt` 与清单存档 `lilygobox-app-update-manifest-<channel>-v1.json`，并筛选上一个 tag 之后的 `feat` / `fix` 提交创建 **Draft 草稿 Release**（草稿阶段不更新公开通道清单）。
- **正式发布（`Publish release`）触发**：点击发布后自动触发 `publish-manifest` 任务，根据已发布 `.exe` 的真实大小与 SHA-256 生成并校验清单 JSON，自动覆盖更新到 `app-update-<channel>` Release。清单格式与说明见 [docs/installation-guide.md](../../docs/installation-guide.md#windows-应用内更新清单与发布流程)。
- **手动触发（`workflow_dispatch`）**：在 GitHub 网页 **Actions → Build & Release Windows → Run workflow** 选择 `channel`、可选 `version` 及是否构建 `AEC3` 库（默认开启并缓存 `third_party/webrtc-audio-processing/build` 与 `subprojects`），产物上传至 **Actions Artifacts**（保留 30 天，不创建 Release）。

> 首次使用请确认 GitHub 仓库 `Settings → Actions → General → Workflow permissions` 已设为 **Read and write permissions**。
