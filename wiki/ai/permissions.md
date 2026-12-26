---
title: 任务计划与工具权限
description: 查看 LilygoBox 的 61 项注册 AI 工具、3 种审批模式、命令规则文件与任务计划/提问卡片机制。
---

# 任务计划与工具权限

LilygoBox 共注册了 **61 项 AI 工具**，配合按智能体独立的 **3 种审批模式**、本机命令规则文件与交互式任务计划，让智能体既能干实事又可控可追责。

## 3 种审批模式

| 模式 | 默认行为 | 说明 |
| --- | --- | --- |
| **人工审批**（默认） | 敏感操作逐次请求 **允许一次 / 拒绝** | 豁免工具与公开网页可直接执行；本地文件操作与命令需人工确认（**不提供「永久允许」**，清空会话恢复默认）。 |
| **自动审批** | 由审核模型自动把关（可指定独立模型） | 豁免工具与工作区内只读工具直接通过；进程控制、网页访问、工作区外只读、写入与命令均送审。磁盘写入风险、禁令规则与受保护路径直接拦截，拒绝/失败**不会回退到人工审批**。 |
| **自定义审批** | 按开关与文件夹白名单细粒度控制 | 支持 **允许运行本机命令**、**命令免审批**（仅放行 `prompt` 级风险）、**允许访问所有文件**、**允许联网**（默认开），以及高危总开关 **允许全部权限**（需确认；硬风险命令与禁令仍会拦截）。 |

- **文件夹白名单**：每个目录可设为 `每次都请求批准`（`none`）、`仅允许读取`（`readOnly`，新增目录默认）或 `允许读取和修改`（`readWrite`），按最具体路径匹配并校验规范路径，防符号链接越权。
- **审批倒计时**：人工审批卡片与提问卡片共用 **30 秒** 倒计时，超时自动拒绝并回传模型（提问卡片点击或聚焦内部输入框可取消倒计时）。

## 本机命令规则文件（`command-rules.json`）

如需长期自定义特定命令前缀的放行或禁止策略，可在以下位置维护 JSON 规则（上限 **64 KiB**、最多 **256 条规则**、精确前缀匹配、无通配符）：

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

规则优先级遵循**最严覆盖原则**：`allow < prompt < forbidden`。此外系统内置 **6 类风险检测**（强制删除、丢弃更改、磁盘写入、不透明脚本、Windows 启动、受保护元数据，最多递归解析 8 层包装命令如 `sudo`、`cmd`、`powershell -enc`）。

## 61 项注册 AI 工具一览

### 1. 豁免审批类（在人工、自定义、自动审批下均直接执行）

| 分类 | 数量 | 工具列表 |
| --- | --- | --- |
| 应用设置 | 7 | `set_theme`、`set_language`、`set_font`、`set_sidebar_visibility`、`set_sidebar_width`、`set_content_split_width`、`set_settings_sidebar_width` |
| 环境、时间与提问 | 3 | `get_execution_environment`、`get_current_time`、`request_user_input`（自带交互卡片） |
| 原始聊天检索 | 2 | `search_chat_history`、`read_chat_history` |
| 任务计划与命名 | 4 | `list_tasks`、`manage_tasks`、`control_task_flow`（强制二次确认）、`first_auto_name` |
| 长期记忆 | 3 | `search_memory`、`save_memory`、`delete_memory` |
| 定时器 | 4 | `start_timer`（1～86,400 秒）、`get_timer`、`wait_timer`、`cancel_timer` |
| 多智能体协作 | 19 | `get_agent_topology`、`reparent_agent`、`layout_workflow`、`list_agent_models`、`spawn_agent`、`configure_agent(s)`、`rename_agent`、`list_agents`、`read_agent_history`、`connect_agents`、`disconnect_agents`、`send_agent_message`、`wait_agents`、`resume_agent`、`stop_agent(s)`、`delete_agent(s)` |
| 语音监听 | 1 | `set_voice_listening_mode`（`standby` / `paused`） |
| 硬件设备控制 | 6 | `get_device_state`、`open_device_page`（9 页面）、`set_device_screen`、`set_device_audio`、`set_device_haptic`、`capture_device_camera` |

### 2. 受审批/策略管控类（12 项）

| 分类 | 工具 | 关键限制 |
| --- | --- | --- |
| 命令执行 | `run_command` | 最多 1024 参数；默认超时 `600 秒`（`1～3600`）；按 CPU 核数排队 |
| 进程控制 | `read_process`、`write_process_input`、`stop_process` | 人工/自定义直接允许；**自动审批送审** |
| 网络访问 | `web_search`（Bing 优先 / DuckDuckGo 回退，免 Key）、`read_webpage`（仅公开 HTTPS:443，禁私网，≤8 MiB） | 人工默认允许；自定义受「允许联网」控制；**自动审批送审** |
| 目录与文件只读 | `list_directory`、`read_file`（≤1 MiB）、`glob`、`grep`（优先 `rg`） | 人工逐次询问；自动审批下工作区内豁免、区外送审 |
| 文件写入 | `write_file`（≤8 MiB，乐观锁）、`edit_file`（原子替换，≤1 MiB） | 禁写 `.git`、`.ssh`、`command-rules.json`；人工/自动均管控 |

## 任务计划与提问卡片

- **任务计划**：支持多分组管理，保留最多 **100 条** 变更历史与单批 **100 项** 操作；包含 **8 种状态**（`待处理`、`进行中`、`已暂停`、`运行中断`、`受阻`、`已完成`、`已取消`、`失败`），支持依赖环检测、手动排序和用户暂停断点保护。
- **用户提问卡片**（`request_user_input`）：每次 1～3 题、每题 2～3 个选项，支持附加自填说明（≤16,000 字符），**替换输入区但保留草稿/附件**；点击或聚焦卡片即取消 30 秒倒计时。
- **排队引导**：AI 执行中发送消息不会丢失，可拖拽重排、设为 **插入任务**（独立优先回合，最多挂起 8 个）或 **引导任务**（重定向当前回合），也可编辑或移除排队消息。
