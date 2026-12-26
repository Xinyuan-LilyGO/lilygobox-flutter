---
title: Clipboard, Window & Shortcuts
description: Borderless Win11 snapping window, system tray behavior, smooth scrolling, middle-click reader mode, Win+V / image clipboard, and all keyboard shortcuts.
---

# Clipboard, Window & Shortcuts

## Borderless Window, Win11 Snap & System Tray

- **Frameless design**: Default `1280 × 850` (min `500 × 400`) with rounded corners & compact shadow when floating; **switches automatically to square corners, no shadow, edge-to-edge when maximized or Win11 snapped**. Includes `5 px` resize hit zones and double-click title bar maximize/restore.
- **3D tilt**: Device cards, overview dashboard, and workflow cards apply subtle tilt (max `8°`, disabled when system reduced motion is on).
- **Close to tray**: Clicking the close button hides to the **Windows system tray** by default (preserving active tasks, connections, and sign-in). Right-click the tray icon to **Show window** or **Exit** (flushes workspaces and preferences before exiting).

## Smooth Scrolling & Reader Mode

- Cubic Hermite smooth mouse-wheel scrolling with **`1× – 3×`** rapid-scroll acceleration (respects system reduced motion).
- Hold **`Shift + Scroll`** anywhere to swap vertical/horizontal axes.
- **Windows middle-click reader mode**: Click the middle mouse button to toggle auto-scrolling.

## Win+V History & Image Clipboard

- Built-in key-sequence fix for Windows **Win+V** clipboard history pasting ([Flutter #143997](https://github.com/flutter/flutter/issues/143997)).
- Windows image clipboard writes materialized `PNG` + raw RGBA; reads `png`, `jpg/jpeg/jfif`, `gif`, `webp`, `bmp`, `tiff` (retries up to 3× on `clipboard_busy`). Right-click/double-click offers **View original**, **Copy image**, and **Save image as**.

## Keyboard Shortcuts Reference

| Scope | Shortcut | Action |
| --- | --- | --- |
| Global | `Ctrl + Y` | Text redo |
| Global | `Esc` | Close/back from Settings, Add Device, Help drawer, tray menu, image viewer, search bar & popups |
| Sliders | `← / ↓ / → / ↑` | Adjust capsule sliders (brightness, volume, speed, gain) |
| Image Viewer | `Ctrl + Scroll` | Zoom around cursor (`0.25× – 8×`) |
| Chat | `Enter` / `Shift + Enter` | Send (IME-safe) / New line |
| Chat | `Ctrl + F` / `Cmd + F` | Open or focus in-chat find |
| Chat Find | `Enter` / `F3` · `Shift + Enter` / `Shift + F3` | Next / previous match |
| Chat | `Ctrl + V` / `Win + V` | Paste text or image attachments |
| Chat History | `Ctrl + A` / `Ctrl + C` | Select all / copy messages |
| Canvas | `Ctrl + Scroll` / `Shift + Scroll` | Zoom (`1%–200%`) / pan horizontally |
| Canvas | `Space + Drag` / `Middle` / `Right Drag` | Pan canvas |
| Canvas | `Ctrl + A` / `C` / `V` / `Z` / `Y` / `Ctrl + Shift + Z` | Select all / copy / paste / undo (30) / redo |
| Canvas & Lists | `Shift + Click` / `Ctrl + Click` · `Delete` | Range/toggle select · Recycle Bin (canvas) / delete prompt (lists) |
