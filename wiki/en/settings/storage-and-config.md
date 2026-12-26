---
title: Settings, Storage & Updates
description: Complete Settings menu overview, 7-category storage breakdown, config backups, and app/firmware update caches.
---

# Settings, Storage & Updates

## Settings Menu Structure

Click **Settings** in the title bar (or bottom-left profile button → **Settings**; press `Esc` to close):

| Group | Subpage | Key Controls |
| --- | --- | --- |
| Top card | **Profile** (default) | GitHub Device Flow sign-in, avatar/name, re-verify, sign out |
| **Basic** | **General** | **Export / Import config** (`.json.zst`), **Restore defaults** |
| **App** | **Personalization** | Theme (**Light** / **Dark**, default Light, `180 ms` transition), Font (**System** / **Google Sans Flex** / **Inter** / **Roboto**) |
| **App** | **Language & Region** | **Auto-detect** / **English** / **Chinese** |
| **Agents** | **Model Services** | Add/edit/reorder/delete services, rate limits, config import/export |
| **Agents** | **Storage** | 7-category usage chart, memory manager, chat/context compaction, `.tar.zst` packages, **Clean up now**, **Recycle Bin** |
| **Agents** | **Character Cards** | Import/export `.png`/`.json`/`.tar.zst`, reorder, details, batch delete |
| **Agents** | **Speech** (Windows only) | Model library import/export/reorder/preview, global WebRTC v2.1 toggles (HPF/AGC2/NS) |
| Bottom | **About** | Current version, **Check for updates / Update available**, copyright |

::: info Theme & Motion Behavior
LilygoBox uses fixed neutral grays with solid brand purple (`#7963C6` light / `#7E6DCA` dark) — there is no System theme or custom palette picker. Reduced motion automatically follows Windows animation settings (disabling smooth wheel, 3D tilt, and page fades). Currently **Restore defaults** sets Light theme and English language while keeping the selected font.
:::

## 7-Category Storage Breakdown

Under **Settings → Agents → Storage** (`Refresh` recomputes live; excludes download caches and preferences):

1. **Chats & context** (message objects excluding character cards, conversation state, summaries)
2. **Workflows** (canvas structure, positions, edges)
3. **Character cards** (metadata and embedded avatars)
4. **Speech models** (Windows `%LOCALAPPDATA%\LILYGO\LilygoBox\speech\`)
5. **Recycle Bin** (deleted cards and conversations)
6. **Long-term memory** (`memories` table payloads)
7. **Indexes & database overhead** (remaining SQLite page bytes)

**Clean up now** collects orphaned objects and runs `wal_checkpoint(TRUNCATE)` + `VACUUM` without deleting chats, memories, or Recycle Bin items.

## Config Backups & Limits

- **General config** (`lilygobox-config-YYYYMMDDHHmm.json.zst`, max **`128 KB`** uncompressed / **`192 KB`** compressed): overwrites 7 UI fields (`theme`, `language`, `font`, `sidebarWidth`, `sidebarVisible`, `splitWidth`, `settingsSidebarWidth`).
- **Model services** (`lilygobox-model-services-YYYYMMDDHHmm.json.zst`, max **`2 MB`** uncompressed, ≤ `500` services / `10,000` models): merges by service ID. **Contains plaintext API keys — keep private.**

## Update & Firmware Caches

- **App updates**: Checks once at startup (`gh-proxy.com` fallback), silent SHA-256-verified Inno Setup install + restart on Windows; cleans installers older than **`30 days`**, `<= currentVersion`, and `.part` files.
- **Firmware cache**: `%LOCALAPPDATA%\LILYGO\LilygoBox\cache\firmware` keeps up to **`8`** recent components (`30-day` expiry; `1-day` temp transfer cleanup).
