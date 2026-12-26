---
title: Chat Search & Character Cards
description: Use Ctrl+F in-chat search, inspect response timelines and code blocks, attach images, and manage SillyTavern CCv2/CCv3 character cards.
---

# Chat Search & Character Cards

## In-Chat Find (`Ctrl + F`)

Press `Ctrl + F` (`Cmd + F` on macOS) in any conversation to open the top-right search bar:

- **3 toggles**: `Aa` (case-sensitive), `ab` (whole word with Unicode boundaries), `.*` (regular expression).
- **Navigation**: `Enter` / `F3` next match, `Shift + Enter` / `Shift + F3` previous match, `Esc` close.
- **Highlights**: Warm orange inline highlights (merging overlapping CJK line boxes), indexing visible body text, inline code, tables, and code block bodies while skipping collapsed process cards and action bars. Silently collapses when switching pages while keeping your query.

## Responses, Markdown & Actions

- **Reasoning separation**: Uses structured reasoning fields or strips leading `<thinking>` / `<think>` blocks during streaming.
- **Process timeline**: Expands up to `300 px` with per-step timestamps (`MM:SS.mmm`) plus active model, reasoning effort, and processing speed.
- **Code blocks**: Language label (plain text fallback), **word-wrap** toggle (on by default for plain text & shell commands), and **Copy code** preserving trailing newlines.
- **Clickable links**: `http`, `https`, `mailto`, and local `.html`/`.htm` files (including relative HTML created in the same message).
- **Timestamps & copy**: Fixed `yyyy.MM.dd HH:mm:ss` format with text selection and whole-message copy (no per-message edit/regenerate button; send an empty input after a stopped reply to continue).

## Image Attachments

Only **image attachments** are supported (no generic document or archive uploads), with no hard-coded count or size limit:

- **File picker**: `png`, `jpg`, `jpeg`, `gif`, `webp`, `bmp`.
- **Drag/drop & clipboard**: Also supports `jfif`, `tif`, `tiff` (`bmp`/`tif`/`tiff` and raw bitmaps convert to PNG).
- Sent images render as `120 × 120 px` thumbnails; double-click or right-click to **View original** (`Ctrl + Scroll` `0.25× – 8×`), **Copy image**, or **Save image as**.

## Character Cards (SillyTavern CCv2 / CCv3)

Manage cards under **Settings → Agents → Character Cards** (single/multi import `.png`, `.json`, `.tar.zst`, drag reorder, detail viewer):

- **Limits**: PNG prefers `ccv3` chunk before `chara`; supports `{{char}}` / `{{user}}` expansion; single card ≤ **12 MiB** (JSON metadata ≤ **256 KiB**); batch package (`lilygobox-character-cards.tar.zst`) ≤ **1,024 cards** / **256 MiB**.
- **Worldbook (`character_book`)**: Up to **256 entries**, scan depth `4` (`1–12`), injects up to **6 entries / 2,400 chars** with `constant`, `selective`, and case-sensitivity options.
- **In-chat menu**: Toggle character card, **character settings**, **worldbook**, **advanced prompts**, or choose a greeting and start a story (warns before clearing chat).
- **Bundled sample card**: `character-cards/lilygobox-assistant.png` can be imported manually from the Character Cards library.
