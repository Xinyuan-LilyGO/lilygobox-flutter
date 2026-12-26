---
title: Build from Source
description: Clone LilygoBox with submodules, build on Windows, and browse internal engineering docs.
---

# Build from Source

This wiki targets end users. Contributors can follow the steps below and refer to the repository's `docs/` folder for engineering conventions.

## Requirements

- **Flutter**: 3.50.0 or newer
- **Dart**: 3.14.0 (compatible 3.x)
- **Windows Toolchain**: [Flutter Windows desktop setup](https://docs.flutter.dev/platform-integration/windows/setup) (Visual Studio C++ desktop workload)

## Clone & Submodules

```powershell
git clone --recurse-submodules https://github.com/Xinyuan-LilyGO/lilygobox-flutter.git
cd lilygobox-flutter
```

After pulling or if cloned without submodules:

```powershell
git submodule update --init --recursive
git submodule status
```

A leading `-` means uninitialized; `+` means the checkout differs from the commit pinned by the main repository.

## Run & Build on Windows

```powershell
flutter pub get
flutter gen-l10n
flutter run -d windows
flutter build windows
```

Optional build-time flags:
- `--dart-define=GITHUB_CLIENT_ID=YOUR_CLIENT_ID` (override public GitHub OAuth Client ID; empty string disables sign-in).
- `LILYGOBOX_RELEASE_CHANNEL` (`alpha` / `beta` / `stable`, default `stable`) and `LILYGOBOX_RELEASE_VERSION`.

## Local Wiki Preview

```powershell
cd wiki
npm install
npm run docs:dev
```

## Links

- [Internal engineering docs (`docs/`)](https://github.com/Xinyuan-LilyGO/lilygobox-flutter/tree/master/docs)
- [GitHub Issues](https://github.com/Xinyuan-LilyGO/lilygobox-flutter/issues)
- [LILYGO Hardware Wiki](https://wiki.lilygo.cc/) · [LilygoBox Website](https://xinyuan-lilygo.github.io/lilygobox-flutter/)
