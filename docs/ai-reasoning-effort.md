# AI 思考强度

思考强度滑块使用 Material Symbols `neurology_rounded` 非填充图标，与过程记录中的思考状态保持一致；不要使用带人头轮廓的 `psychology_rounded` 或填充样式。

当前模型支持思考强度时，点击主页模型入口先显示强度面板；点击面板顶部的模型名称进入模型列表。当前模型不支持强度时直接显示模型列表。选择支持强度的模型后进入对应面板，普通模型选中即关闭菜单。点击菜单外关闭。输入区显示当前模型及已保存的强度，不支持强度时只显示模型名称。

处理速度的闪电按钮只在支持该功能的思考强度面板中显示，不放在“选择模型”标题栏。模型列表有足够内容和空间时保留 280 逻辑像素的可滚动区域，短列表按内容收缩；空间不足时按弹层可用高度缩短列表。

## 模型列表定位与分组标题

每次打开模型列表（包括从思考强度面板点击模型名称进入）时，布局完成后自动将当前选中模型定位到服务标题下的第一个可见位置，不再居中；为标题预留其实际高度，接近列表首尾时按实际滚动范围限制。仅进入列表时定位一次，不能在用户滚动或输入搜索时反复拉回选中项。搜索框不自动聚焦，重开菜单清空搜索并重新定位当前选择。

服务标题滚出视口后，在列表顶部固定显示当前浏览分组的服务名称，滚入下一分组时切换。固定标题复用原分组标题的字体、间距和菜单背景，不增加边框，也不拦截鼠标；搜索过滤后依据实际可见分组更新，没有匹配项时隐藏。固定标题只属于模型列表，不覆盖搜索框或思考强度面板。

## 交互与滑条

强度面板使用 `lib/core/widgets/app_capsule_slider.dart` 的共享胶囊滑条。设备音量、亮度和振动保持原有连续滑条行为；强度滑条使用 `snapToDivisions`，固定等级点按模型能力生成。拖动时位置连续跟随鼠标，等级文字预览最近档位；松手后以 150ms 动画吸附到最近节点并保存，方向键每次移动一档。不在每个拖动事件中写入磁盘。白色圆形滑块半径从 7 动画放大到 10，松手恢复。保留键盘焦点和离散档位无障碍语义。强度面板与模型列表之间使用 150ms 渐变淡入淡出；系统减少动画时直接切换或定位。

不设置“默认”节点或恢复默认按钮。初次使用没有强度记录时，统一选择整个滑条从左到右的第二个位置，“关闭”也计入；只有一个位置时选择该位置，没有可选档位时不设置强度。默认值不按“中”等固定名称选择，也不为统一名称增加官方未提供的档位。例如低／中／高默认中，DeepSeek 的关闭／低／高／最大默认低，GPT-5 的极低／低／中／高默认低，GPT-5.1、GPT-5.2、GPT-5.4 的关闭／低／中／高等档位默认低。已有保存的有效选择保持不变。支持关闭思考的模型才有“关闭”档位。模型的可选等级通过 `AiReasoningCapabilities` 统一管理，UI、持久化校验及请求编码使用同一份定义。

## 能力范围

当前识别 GPT-6.3 Astra、GPT-6.2 Astra、GPT-6.2 Sol、代码中明确列出的 GPT-6、GPT-5.6、早期 GPT-5 型号，以及 o1、o3、o3-mini 和 o4-mini。GPT-6.3 Astra 和 GPT-6.2 Astra / Sol 提供 `low`、`medium`、`high`、`xhigh` 和 `max`，不支持关闭思考。已验证的 Magpie `auto/`、`group/` 和 `magicai/` GPT-6.2 路由额外提供 `ultra`。DeepSeek 的 `deepseek-flash`、`deepseek-v4-flash` 和 `deepseek-v4-pro` 提供关闭、低、高、最大，不将服务端接受的 `medium` 等映射别名作为独立档位展示。

标准模型发现接口不保证返回思考强度能力。软件自行维护已知模型标识及能力表，不依赖 Magpie 等第三方服务的 `reasoning_levels` 或 `supported_reasoning_levels` 扩展字段。统一入口 `AiReasoningCapabilities.forModel` 先识别已知网关路由，再对其余模型名进行不区分大小写的连续子字符串搜索。例如 `gpt-6.2-sol` 与 `ai-apizn/gpt-6.2-sol` 使用相同的通用档位；`gpt-6.2-xxx-sol` 不匹配该标识。

按标识长度从长到短匹配，较具体型号优先于 `gpt-5` 等通用标识。同一长度按标识字典序保持确定结果。未知的 GPT-5 小版本不沿用初代 `gpt-5` 的档位。其他包含通用标识的名称仍使用其通用规则，例如 `o1-pro` 匹配 `o1`。名称不含已知标识时不显示强度选择；旧版 `deepseek-chat`／`deepseek-reasoner` 也继续不提供强度。

界面、默认强度、持久化校验和请求参数编码共用这一个入口。识别不改写实际模型 ID，发送请求和保存配置时保留完整名称；不将不同前缀的模型合并。新增能力仍需核实支持档位，不能从名称推导新档位。第三方别名可能不对应真实型号或限制参数，实际兼容性取决于服务端。

### 品牌图标与能力判断

模型名看起来相似时，分三步检查：

1. **图标看完整型号。** [`modelBrandForId`](../lib/features/assistant/domain/model_brand.dart) 只取最后一个 `/` 后的片段，转为小写后匹配已知 ID。`openai/gemini-4-neon` 显示 Gemini，`group/GPT-6.2-SOL` 显示 OpenAI；`openai/custom-model`、`gpt-image-2-fast` 不因前缀或局部命中获得品牌图标。
2. **档位看能力表和服务目录。** 品牌列表只用于绘图，不能据此推断思考强度、处理速度或[图片能力](ai-image-input.md)。即使支持网关 `ultra`，向 `api.openai.com` 发送请求时也不带该扩展值，不擅自改成别的档位。
3. **请求看原始配置。** 显示图标时忽略的路由前缀不能从保存和请求使用的模型 ID 中删除。新增图标时在[图标测试](../test/features/assistant/model_brand_icon_test.dart)同时验证一个精确命中和一个带未知后缀的反例。

模型选择器的按钮、列表和强度面板标题共用 16px 图标位置。已识别的 OpenAI 模型显示居中的 14px OpenAI 标志，随界面前景色切换；DeepSeek 标志平时保留 `#4D6BFE` 品牌蓝，鼠标悬停在可点击的模型项时随高亮前景变白；Gemini 图标也保留品牌色并跟随菜单悬停前景；未识别的模型显示默认点阵图标。默认字号下模型项统一为 28px 高，放大文字时行高统一增长，不受图标或选中状态影响。品牌识别不影响能力判断。标志来自 [Lobe Icons](https://github.com/lobehub/lobe-icons)，MIT 许可证随资源保留。

## 请求参数

| API | 强度参数编码 |
| --- | --- |
| OpenAI Chat Completions | 顶层 `reasoning_effort` |
| OpenAI Responses | `reasoning.effort` |
| DeepSeek Chat Completions | `thinking.type` 为 `enabled`，并设置 `reasoning_effort`；关闭时只设置 `thinking.type: disabled` |
| DeepSeek Responses | `reasoning.effort`，关闭时为 `none` |
| Google Gemini 原生协议 | 按[型号](model-api-capabilities.md)在 `generationConfig.thinkingConfig` 下使用 `thinkingLevel` 或 `thinkingBudget` |

未指定强度或当前模型不支持的等级不写入请求。等级选择按“服务 ID + 模型 ID”保存在现有 `ai.services.v2` 配置中；切换模型后分别恢复，删除服务或从服务移除模型时清除相应记录。写入失败恢复原先的选择，不覆盖密钥。不在加载时迁移或改写旧档位记录。

直连 OpenAI 时，GPT-6.2 的工具调用需要使用 OpenAI Responses 协议；更改强度不会自动切换已配置的协议。第三方网关是否支持 Chat Completions 的工具调用以该网关为准。

每轮发送时冻结服务、模型和强度配置。生成期间可修改下一轮的强度；本轮重试、工具调用后的后续请求继续使用本轮快照。展开消息的“用时”栏时，模型名称下方显示本轮实际使用的思考强度；不支持强度或没有强度记录的消息不显示该行。切换模型或强度不会回写旧消息。

## 参考来源

- [OpenAI 模型目录](https://developers.openai.com/api/docs/models)、[GPT-6.2 迁移指南](https://developers.openai.com/api/docs/guides/latest-model) 和 [reasoning 文档](https://developers.openai.com/api/docs/guides/reasoning/)：模型档位、工具调用协议与请求参数。
- [DeepSeek thinking mode 文档](https://api-docs.deepseek.com/guides/thinking_mode)：思考开关、有效强度和 Responses 映射。

回归验证覆盖Chat Completions、Responses 和 Gemini 原生协议参数、未指定参数省略、不支持等级过滤、按服务及模型隔离、保存恢复与失败回滚、生成中的配置快照，处理记录的强度快照，以及明暗主题和中英文窄窗口下的面板布局。

当前模型服务只读取服务目录中的显式 protocol 字段和按服务 ID 独立保存的密钥，不兼容旧 provider 别名、单服务偏好或无服务 ID 的密钥键。加载时不执行旧档位迁移或自动写回旧配置；不支持的强度按当前能力规则选择可用初始值，用户下次明确保存时按当前格式写入。
