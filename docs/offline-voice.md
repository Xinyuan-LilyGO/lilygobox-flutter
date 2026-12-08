# Windows 离线语音

语音功能在 Windows 上使用 sherpa-onnx 2.0.3 本地推理，与智能体使用的对话模型、角色卡和聊天记录相互独立。模型导入后，录音识别和朗读不需要联网；发送聊天仍使用已配置的模型服务。

## 模型和音色

打开「设置 → 智能体 → 语音 → 导入模型」，直接选择官方 `.tar.bz2` / `.tar.zst` 或本应用导出的模型包，不需要手动解包。上游单模型包的模型文件可在包的根目录或同一个子目录下。

语音页和角色卡库共用列表卡片。顶部提供「导出模型包」和「导入模型」，下方是带主标题、副标题和前置拖动手柄的单列模型列表；拖动卡片可手动调整顺序并自动保存，聊天右上角的模型选择列表会同步按该顺序展示。卡片显示名称、用途与格式或不可用状态，以及绑定的智能体数量；统计包含回收站。合成模型的副标题还显示音色数量，例如「语音合成 · 中文 VITS · 5 种音色」。操作按钮靠右排列，窄窗口时换行。「查看详情」统一打开模型信息弹窗：合成模型可切换音色并试听；识别模型使用默认麦克风录音，边录边在输入框显示识别结果，停止后可编辑、复制。再次录音把结果追加到现有文字下方。测试不需要绑定智能体，不发送聊天消息，关闭弹窗会取消正在进行的录音或识别。

单击卡片可选中，Ctrl／Cmd 单击可增减选区，Shift 单击可连续选中。也可通过右键菜单或 Ctrl／Cmd+A 全选。点击「删除选中」或按 Delete 会打开同一个确认框，列出所选模型和受影响的智能体，包括回收站中和已暂停模型的智能体。确认后解除对应的语音绑定，保留聊天记录、其余语音绑定和原始压缩包。

### 支持的模型类型

| 类别 | 支持格式 | 典型上游模型示例 | 所需文件 / 说明 |
| --- | --- | --- | --- |
| 语音识别（ASR） | 流式 Zipformer（`bilingualZipformer`） | `sherpa-onnx-streaming-zipformer-bilingual-zh-en-2023-02-20`、`streaming-zipformer-zh-*` | `encoder*.onnx`、`decoder*.onnx`、`joiner*.onnx`、`tokens.txt` |
| 语音识别（ASR） | 流式 Paraformer（`streamingParaformer`） | `sherpa-onnx-streaming-paraformer-bilingual-zh-en` | `encoder*.onnx`、`decoder*.onnx`、`tokens.txt` |
| 语音识别（ASR） | 离线 SenseVoice（`senseVoice`） | `sherpa-onnx-sense-voice-zh-en-ja-ko-yue-int8-*` | `model*.onnx`、`tokens.txt` |
| 语音合成（TTS） | VITS（`chineseVits`，中文 / 中英混读） | `sherpa-onnx-vits-zh-ll`、`vits-melo-tts-zh_en`、`vits-zh-hf-*` | `model*.onnx`、`tokens.txt`，以及 `lexicon*.txt` 或 `dict/`（可选 `*.fst`；自动跳过 Git LFS 指针 `.onnx`） |
| 语音合成（TTS） | Supertonic / Supertonic-3（`supertonic`，英文） | `sherpa-onnx-supertonic-3-tts-int8-*`、`sherpa-onnx-supertonic-tts-int8-*` | `duration_predictor*.onnx`、`text_encoder*.onnx`、`vector_estimator*.onnx`、`vocoder*.onnx`、`tts.json`、`unicode_indexer.bin`、`voice.bin` |
| 语音合成（TTS） | Pocket TTS（`pocketTts`，英文） | `sherpa-onnx-pocket-tts-*` | `lm_flow*.onnx`、`lm_main*.onnx`、`encoder*.onnx`、`decoder*.onnx`、`text_conditioner*.onnx`、`vocab.json`、`token_scores.json`（可选 `test_wavs/*.wav` 作内置参考音色） |

> 注：早期曾实验性接入的 **Kokoro**、**Matcha**、**ZipVoice** 已移除，不再支持导入；本地 `library.json` 中若残留已移除格式的旧记录，软件在读取时会自动删除对应模型目录并清理索引。

应用只安装所需文件，保持模型内部路径；上游模型不需要额外清单。模型按文件内容去重，修改文件名不影响去重。导入只加入模型库，不会自动绑定智能体。试听音色只在当前弹窗生效；所有合成模型的音色统一按编号展示（`音色 1`、`音色 2`…），已有智能体保存的音色 ID 不变。

要朗读中文或中英混合回复，可在设置中导入 `vits-melo-tts-zh_en.tar.bz2`（或中文模型 `sherpa-onnx-vits-zh-ll.tar.bz2`）；纯英文可选用 `sherpa-onnx-supertonic-3-tts-int8-*.tar.bz2` 或 `sherpa-onnx-pocket-tts-*.tar.bz2`，然后在聊天右上角的「语音合成」为当前智能体选择对应模型。

点击「导出模型包」打开与角色卡库同款的选择弹窗。可用模型默认全选，点击卡片可取消选择。确认后将所选模型保存为 `lilygobox-voice-model-package-YYYYMMDDHHmm.tar.zst`。包内保留原始推理文件和各模型的名称、格式，不包括音色设置或智能体绑定。重新导入组合包时会跳过已经安装的完整模型。`.tar.bz2` 仅支持导入。压缩在后台分块执行，单个模型最多 512 MiB，整个压缩包和展开的 TAR 均不得超过 1 GiB。

导入和导出复用智能体数据包的进度弹窗。弹窗显示当前阶段、已用时间及可测量的阶段进度。最终保存前可取消，后台退出后清理临时文件，不修改已安装的模型和已有导出文件；最终落盘阶段不可取消。

删除只移除语音库中的副本，不修改原始压缩包。依赖该模型的语音功能停止，也不会自动改用其他模型。缺文件的模型会标记为不可用，重新导入原包可修复。仅导入来自可信来源的模型。

「设置 → 存储」的占用图单列统计本机保存的语音模型文件，并将它们计入总量。导入期间的临时文件和外部压缩包不计入；点击「刷新」可重新统计。

## 聊天使用

- 聊天右上角在角色卡左侧分别提供语音合成和语音识别入口，无论是否启用或绑定，均使用扬声器与麦克风图标，并独立打开对应的模型列表。浮层与角色卡同宽，可搜索当前类型的模型。点击模型卡立即绑定并进入详情。详情的启用开关分别控制朗读和录音识别，关闭时保留模型和音色设定。选择「不使用」解除对应类型。从详情返回保留该类型列表。聊天模型详情和「语音合成设置」使用与模型库一致的副标题。「语音合成设置」沿用角色卡设定的布局，在模型信息下显示音色说明和选择控件，按智能体独立保存。
- 悬停每个语音入口会显示其用途和已绑定模型的完整名称；折叠到纯图标时也可查看。打开另一个语音入口时，当前浮层会自动收起。
- 绑定识别模型后，聊天输入框出现麦克风图标。录音期间识别器在后台持续处理音频；点击停止后，最终转写才追加到当前草稿，并可编辑后手动发送。软件使用默认麦克风，最长一段 90 秒，离开会话会取消录音或仍在运行的识别。
- 合成模型可用时，已结束的 AI 正文旁出现朗读按钮。点击播放，再点停止。播放使用 Windows 默认输出设备，不读取模型思考、工具过程、代码块或错误详情，也不会自动朗读。
- 录音、转写和播放故障会提示，不会阻断普通文字输入和发送。录音和生成音频不写入文件，也不随聊天导出。
- 启动画面展示这 1 秒期间，应用会在后台 `Isolate` 中异步静默预热 `lilygo_aec3.dll`、WASAPI 音频设备枚举以及打包的 `onnxruntime.dll` / `sherpa-onnx-c-api.dll`（[WebRtcAec3Library.prewarm](../lib/features/speech/data/speech_aec3.dart) · [AppStartup](../lib/app/bootstrap/startup.dart)），不阻塞启动渲染，同时减少新安装首次点击麦克风时的界面卡顿。

## 验证

独立验证程序位于 `tool/speech_probe`。在该目录执行 `flutter pub get` 后运行：

```powershell
dart run bin/speech_probe.dart <DLL目录> <识别模型目录> <输入WAV> <合成模型目录> <输出WAV> '是不是频繁的'
```

DLL 目录为对应架构的 `sherpa_onnx_windows` 插件目录，例如 Pub 缓存中 `sherpa_onnx_windows-2.0.3/windows/x64`。使用识别包内 `test_wavs/2.wav` 可校验上面的预期词。验证程序写出 WAV 供人工试听，正式应用不落盘。应用子进程使用随应用打包的 ONNX Runtime，先从可执行文件所在目录加载，避免误用系统目录中的旧版本。

实机验收时完整停止旧的 `flutter run`，用 `flutter run -d windows` 重启。导入模型并试听后，打开聊天的「语音」浮层，分别选择合成和识别模型。在聊天点麦克风说一句中文，确认识别结果进入可编辑的草稿，手动发送后点击回复的朗读按钮，确认听到回复并验证停止按钮。

若录不到声音，先在「Windows 设置 → 系统 → 声音 → 输入」确认有默认麦克风，并确认说话时输入音量有变化，再检查「隐私和安全性 → 麦克风」是否允许桌面应用访问。若听不到声音，检查默认输出设备及应用音量。文件推理、原生播放完成事件和聊天控件测试均不替代这次实机验收。

## 局域网设备与回声消除（AEC）经验

使用局域网硬件（如 ESP32-P4）进行全双工语音对话与外放打断时，遵循**“谁的链路能同时拿到麦与参考音，就只由一侧做一次 AEC”**，避免双层回声消除叠加把正常打断人声压掉：

| 录音设备 | 播放设备 | 回声消除责任方 | 说明 |
| --- | --- | --- | --- |
| 板子麦 | 板子扬声器 | 仅 P4（`esp-sr` AFE） | 桌面端 `LanDeviceAudioBridge` 自动跳过本地 WebRTC AEC3，避免二次衰减。 |
| 电脑麦 | 电脑扬声器 | 仅桌面端（WebRTC AEC3） | 由 `WebRtcAec3LiveCapture` 直接采集与回采。 |
| 板子麦 | 电脑扬声器 | 桌面端 `LanDeviceAudioBridge` | 板子拿不到电脑扬声器输出，由桌面端在播放时实时将 16 kHz 单声道参考流喂给 `feedRenderPcm` 做对消。 |
| 电脑麦 | 板子扬声器 | 桌面端 `LanDeviceAudioBridge` | 桌面端将发往板子的下行 PCM 同时喂给 `feedRenderPcm`，对本机麦采集流做对消。 |

- **只按跨设备录音按需激活**：仅当跨设备录音开始时才调用 `LanDeviceAudioBridge.acquireAec3()`；同设备（板子麦 + 板子扬声器）下 `isAec3Active` 为 `false`，桌面端零额外开销。
