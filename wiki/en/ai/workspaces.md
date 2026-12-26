---
title: Agent Workflow Canvas
description: Organize primary and child agents on a zoomable infinite canvas with supplemental links, copy/paste, 30-step undo/redo, and Recycle Bin.
---

# Agent Workflow Canvas

The **Agents** page provides a zoomable infinite canvas for orchestrating primary agents and nested sub-agents. Your zoom level and viewport center persist locally.

## Node Types & Status Labels

- **Formal nodes (2)**: **Main agent** and **Child agent**.
- **Isolated recovery nodes**: Corrupted records or agents waiting on a parent appear as **fault cards** or **waiting cards** so the rest of the canvas stays usable.
- **Status labels**: Pending, Running, Completed, Awaiting Approval, Awaiting Answer, Failed, Stopped, Ended, Interrupted.

## Edges & Cross-Workflow Merging

- **Delegation tree edges**: Each child has one direct parent (no cycles), driving lifecycle management and auto-layout.
- **Supplemental edges**: Many-to-many links (cycles allowed) inside the same workflow for direct peer communication.
- **Connecting**: Drag from any of the four card ports to another card; cross-workflow links prompt confirmation to merge ownership.

## Viewport & Background Styles

- **Zoom range**: **1% – 200%** (`1.2×` toolbar steps and editable percentage input).
- **Bottom toolbar**: Zoom out, percentage input, zoom in, canvas style, auto-layout, and reset view (`200 ms` animated transition).
- **Background styles** (persisted; default **Dots**): **Dots**, **Grid**, **Plain**.

## Multi-Select, Copy/Paste & Undo/Redo

- Drag empty canvas (> 4 px) to marquee-select; `Shift`/`Ctrl` + click adds/removes selection; double-click or click the bottom-right open icon to open chat.
- Copy/paste uses a tagged clipboard payload that **duplicates full chat history, context summary, memory toggles, compaction threshold, and long-term memories** under new IDs (fault cards cannot be copied).
- **Undo/Redo** keeps up to **30 steps** (cleared when Recycle Bin/fault-card actions alter revisions).

## Recycle Bin

Manage deleted cards under **Settings → Agents → Storage → Recycle Bin**:

- Pressing `Delete` on the canvas moves cards **directly to the Recycle Bin** without a confirmation dialog. Search by name or full ID and **Restore** anytime.
- Auto-delete retention: **7 days**, **30 days (default)**, **90 days**, or **0 (never)**. Checked at startup and every minute.
- **Permanent delete** and **Empty bin** require confirmation and purge associated memories and FTS indexes.

## Canvas Shortcuts

| Shortcut / Action | Description |
| --- | --- |
| `Ctrl + Scroll` | Zoom centered at cursor (`1% – 200%`) |
| `Shift + Scroll` | Pan horizontally |
| `Space + Drag` / `Middle Drag` / `Right Drag` | Pan canvas |
| `Ctrl + A` / `Cmd + A` | Select all agents and edges |
| `Ctrl + C` / `Ctrl + V` | Copy / paste agents or workflows |
| `Ctrl + Z` | Undo (up to 30 steps) |
| `Ctrl + Y` / `Ctrl + Shift + Z` | Redo |
| `Delete` | Move selected cards to Recycle Bin or remove selected edges |
| `Esc` | Clear selection, cancel edge drag, or close menu |
