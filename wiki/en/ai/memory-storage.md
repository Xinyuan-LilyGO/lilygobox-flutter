---
title: Memory, Compaction & Backups
description: Understand local SQLite WAL storage, FTS5 long-term memory, automatic context compaction, and the 4 .tar.zst package types.
---

# Memory, Compaction & Backups

LilygoBox persists all agents, chats, context summaries, and long-term memories in a local **SQLite WAL** database, compressing deduplicated payloads larger than `256` chars with **Zstd level 3** (max `512 MiB` per object).

```text
%LOCALAPPDATA%\LILYGO\LilygoBox\data\main.db
```

## Long-Term Memory

- **Scope**: Strictly isolated per agent; clearing chat history **keeps** long-term memory intact.
- **Toggles** (**Settings → Agents → Storage → Long-term memory → Manage**): **Retrieve memory every turn** (default on) and **Auto-save memory** (default on; supports dedicated consolidation model).
- **Retrieval & budget**: SQLite FTS5 `trigram` + short-term substring matching (no vector embeddings). Queries up to **96** rows, injects up to **24** deduplicated items within `((threshold - context) ÷ 10)` tokens (capped at `6,000`).
- **Auto-consolidation queue**: Low-priority queue holds up to **8 turns**, writing up to 8 new/edited items per batch (`<= 1,000` chars each).
- **Manager UI**: Paginated (`50`/page), supports search, exact ID lookup, add/edit, multi-select delete, and copy ID.

## Context Budget & Auto-Compaction

- **Defaults**: **272,000 tokens** budget, auto-compacts at **90% (244,800 tokens)** (`1%–100%` configurable; `≥95%` shows a red warning).
- **Dedicated compaction model**: Configurable with its own context size and threshold ratio.
- **Estimation**: ASCII 4 chars ≈ 1 token, non-ASCII 1 char ≈ 1 token, images fixed at **1,024 tokens**, encrypted reasoning at `0`.
- **Live footer indicators**: Streaming output speed (`~` estimate during output), cache hit ratio (click for token breakdown), and context usage bar (click for details; right-click to compact or cancel).

## Single-File `.tar.zst` Packages (4 Types)

Format `LilygoBox.agent-data` v1 (`manifest.json` + `data.json`, max **512 MiB**). **Never includes API keys or Recycle Bin items**:

| Type | Contents | Notes |
| --- | --- | --- |
| **Memory package** (`memory`) | Selected agent's long-term memories | Import into an existing agent or a new main agent |
| **Chat & context** (`chat`) | Messages, attachments, timings, summary, settings & bound card | Excludes long-term memory |
| **Agent package** (`agent`) | Full chat & context + long-term memory | Optional toggle to include child agents |
| **Workflow package** (`workflow`) | Selected group/team, edges, layout & deduplicated cards | Migrates an entire multi-agent workflow |

Memory conflicts are detected by content hash/lineage; exact duplicates are skipped and conflicts offer per-item **Skip**, **Keep both**, or **Replace** (hash-checked).

## Database Maintenance & Recycle Bin

- Idle garbage collection runs after **10 s**; auto-`VACUUM` triggers when freelist ≥ **8 MiB** and ≥ **20%** of total pages.
- **Settings → Agents → Storage → Clean up now** manually runs object GC, `wal_checkpoint(TRUNCATE)`, and `VACUUM` without deleting chats, memories, or Recycle Bin items.
- Recycle Bin retention defaults to **30 days** (`7 / 30 / 90 / 0`); see [Agent Workflow Canvas](/en/ai/workspaces#recycle-bin).
