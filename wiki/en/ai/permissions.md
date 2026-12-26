---
title: Task Plans & Tool Permissions
description: Explore all 61 registered AI tools, 3 approval modes, command-rules.json policies, task plans, and question cards.
---

# Task Plans & Tool Permissions

LilygoBox registers **61 AI tools** governed by per-agent **3 approval modes**, an optional local command rule file, and interactive task plans.

## 3 Approval Modes

| Mode | Default Behavior | Details |
| --- | --- | --- |
| **Manual approval** (default) | Prompts **Allow once / Deny** | Exempt tools and public HTTPS pages run directly; local file ops and shell commands require confirmation (**no permanent allow**). |
| **Automatic approval** | Reviewed by an approval model | Exempt tools and workspace read-only tools pass; process control, web tools, out-of-workspace reads, writes, and `run_command` are reviewed. Disk-write risks, forbidden rules, and protected paths are blocked directly without falling back to manual prompts. |
| **Custom approval** | Toggle switches & folder allowlist | Fine-grained controls for shell commands, command auto-allow (`prompt`-level only), all files, network (default on), plus a confirmed **Allow all permissions** override (hard risks & forbidden rules remain blocked). |

- **Folder allowlist**: Per-folder access (`none` = ask every time, `readOnly` = default for new folders, `readWrite`), matched by most-specific canonical path to prevent symlink escapes.
- **Countdown**: Manual approval and question cards share a **30 s** countdown (clicking or focusing a question card cancels its countdown).

## Local Command Rules (`command-rules.json`)

Place an exact-prefix JSON rule file (max **64 KiB**, up to **256 rules**, no wildcards) at:

```text
%LOCALAPPDATA%\LILYGO\LilygoBox\command-rules.json
```

```json
{
  "version": 1,
  "rules": [
    { "prefix": ["git", "push"], "decision": "prompt" },
    { "prefix": ["rm", "-rf"], "decision": "forbidden" }
  ]
}
```

Strictest rule wins (`allow < prompt < forbidden`). Six built-in risk detectors (force delete, discard changes, disk write, opaque script, Windows launch, protected metadata) inspect wrappers up to depth **8**.

## All 61 Registered AI Tools

### 1. Approval-Exempt Tools (49)

| Category | Count | Tools |
| --- | --- | --- |
| App settings | 7 | `set_theme`, `set_language`, `set_font`, `set_sidebar_visibility`, `set_sidebar_width`, `set_content_split_width`, `set_settings_sidebar_width` |
| Environment, time & prompts | 3 | `get_execution_environment`, `get_current_time`, `request_user_input` (interactive card) |
| Raw chat history | 2 | `search_chat_history`, `read_chat_history` |
| Task plans & naming | 4 | `list_tasks`, `manage_tasks`, `control_task_flow` (confirmation required), `first_auto_name` |
| Long-term memory | 3 | `search_memory`, `save_memory`, `delete_memory` |
| Timers | 4 | `start_timer` (1–86,400 s), `get_timer`, `wait_timer`, `cancel_timer` |
| Multi-agent workflows | 19 | `get_agent_topology`, `reparent_agent`, `layout_workflow`, `list_agent_models`, `spawn_agent`, `configure_agent(s)`, `rename_agent`, `list_agents`, `read_agent_history`, `connect_agents`, `disconnect_agents`, `send_agent_message`, `wait_agents`, `resume_agent`, `stop_agent(s)`, `delete_agent(s)` |
| Voice listening | 1 | `set_voice_listening_mode` (`standby` / `paused`) |
| Hardware controls | 6 | `get_device_state`, `open_device_page` (9 pages), `set_device_screen`, `set_device_audio`, `set_device_haptic`, `capture_device_camera` |

### 2. Policy-Controlled Tools (12)

| Category | Tools | Limits / Notes |
| --- | --- | --- |
| Shell execution | `run_command` | Max 1,024 args; default timeout `600 s` (`1–3600`); CPU-core FIFO queue |
| Process control | `read_process`, `write_process_input`, `stop_process` | Allowed in manual/custom; **reviewed in automatic mode** |
| Web access | `web_search` (keyless Bing / DuckDuckGo fallback), `read_webpage` (public HTTPS:443, ≤8 MiB) | Controlled by Network toggle in custom; **reviewed in automatic mode** |
| Directory & read-only | `list_directory`, `read_file` (≤1 MiB), `glob`, `grep` (prefers `rg`) | Workspace-scoped exempt in automatic mode; out-of-workspace reviewed |
| File writes | `write_file` (≤8 MiB, optimistic lock), `edit_file` (atomic replace, ≤1 MiB) | Blocks `.git`, `.ssh`, and `command-rules.json` |

## Task Plans, Question Cards & Queueing

- **Task plans**: Multi-group tracking, up to **100** history items and **100** ops/batch, **8** statuses (Pending, In Progress, Paused, Interrupted, Blocked, Completed, Cancelled, Failed), cycle detection, and pause checkpoints.
- **Question cards**: 1–3 questions, 2–3 options each, optional custom note (≤16,000 chars); preserves composer draft/attachments.
- **Queued guidance**: Messages sent while busy can be dragged to reorder, marked **Insert** (priority standalone turn, max 8) or **Guide** (redirect current turn), edited, or removed.
