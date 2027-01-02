/*
 * @Description: 自动生成的本地化文件
 */

// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get aiCompactionFollowChat => '压缩上下文模型跟随当前聊天模型';

  @override
  String get aiMemoryFollowChat => '整理记忆模型跟随当前聊天模型';

  @override
  String get aiAuxiliaryMemoryUnavailable => '记忆整理模型不可用，请检查模型服务或重新选择模型。';

  @override
  String get aiAuxiliaryFollowMain => '跟随当前聊天模型';

  @override
  String get aiAuxiliaryFollowMainHelp => '开启后使用当前聊天模型及其思考强度。';

  @override
  String get aiAuxiliarySelectRequired => '请选择独立模型后使用。';

  @override
  String aiCompactionBatchEstimated(int current, int total) {
    return '压缩进度 ($current/$total)';
  }

  @override
  String get agentStorageChatContextTitle => '聊天上下文';

  @override
  String get agentStorageChatContextDescription => '决定聊天上下文达到多少时触发自动压缩。';

  @override
  String get agentStorageCompactionContextTitle => '压缩模型上下文';

  @override
  String get agentStorageCompactionContextDescription =>
      '决定压缩模型每次请求可用的预算。请填写模型实际支持的上下文大小，软件不会自动验证。';

  @override
  String get agentStorageCompactionSize => '上下文大小';

  @override
  String get agentStorageCompactionPercent => '请求预算比例';

  @override
  String get agentStorageCompactionRequestBudgetHint =>
      '上下文大小 × 请求预算比例 = 估算请求预算。回车或离开输入框后保存；预算包含指令、摘要和模型输出，实际用量以服务商为准。';

  @override
  String agentStorageCompactionRequestBudget(int tokens) {
    return '估算请求预算：$tokens token';
  }

  @override
  String aiCompactionBatchCurrent(int current) {
    return '压缩第 $current 批';
  }

  @override
  String get aiAverageOutputSpeed => '流式输出速度';

  @override
  String aiOutputTokensPerSecond(String rate) {
    return '$rate tok/s';
  }

  @override
  String get aiAverageOutputSpeedHint => '~ 表示估算，— 表示暂无数据';

  @override
  String get githubSignInDialogDescription =>
      '请在浏览器中完成授权，然后返回此处等待登录完成。关闭此提示框将取消本次登录。';

  @override
  String aiCompactionBatch(int current, int total) {
    return '压缩进度 ($current/$total)';
  }

  @override
  String get bleProvisioning => '蓝牙配网';

  @override
  String get bleUnnamedDevice => 'LilygoBox';

  @override
  String bleSignal(int rssi) {
    return '$rssi dBm';
  }

  @override
  String get bleConnectionFailed => '无法通过蓝牙连接。请将设备移近后重试。';

  @override
  String get bleWifiScanning => '设备正在搜索 Wi-Fi 网络…';

  @override
  String get bleConfirmOnDevice => '请在设备上确认蓝牙配网';

  @override
  String get blePairingPinDescription => '请输入设备屏幕上显示的 6 位配对码；若设备处于锁屏状态，请先解锁屏幕。';

  @override
  String get blePairingPinHint => '输入 6 位配对码';

  @override
  String get blePairingPinInvalid => '配对码不正确，请检查后重试。';

  @override
  String get blePairingPinRequired => '请输入 6 位配对码。';

  @override
  String get blePairingConfirm => '确认配对';

  @override
  String get blePairingVerifying => '正在验证配对码...';

  @override
  String get blePreviousStep => '上一步';

  @override
  String get bleProvisioningRejected => '设备已拒绝蓝牙配网。请重试或返回。';

  @override
  String get bleWifiSelect => '请选择 Wi-Fi 网络。';

  @override
  String get bleWifiSsidHint => 'Wi-Fi 名称（可输入或下拉选择）';

  @override
  String get bleWifiSsidRequired => '请输入或选择 Wi-Fi 名称。';

  @override
  String get bleNoNetworks => '未找到 Wi-Fi 网络。请刷新以重新扫描。';

  @override
  String get bleWifiScanFailed => '设备未能完成 Wi-Fi 扫描，请重试。';

  @override
  String get bleWifiSecured => '需要密码';

  @override
  String get bleWifiOpen => '开放网络';

  @override
  String get bleWifiPassword => 'Wi-Fi 密码';

  @override
  String get bleWifiPasswordHint => 'Wi-Fi 密码（无密码请留空）';

  @override
  String get bleWifiPasswordRequired => '请输入网络密码。';

  @override
  String get bleShowPassword => '显示密码';

  @override
  String get bleHidePassword => '隐藏密码';

  @override
  String get bleWifiJoin => '连接';

  @override
  String get bleWifiConnecting => '正在等待设备加入 Wi-Fi…';

  @override
  String get bleWifiFailed => '设备无法加入 Wi-Fi。请检查密码或选择其他网络，然后重试。';

  @override
  String get theme => '主题';

  @override
  String get themeDescription => '选择你当前的主题';

  @override
  String get font => '字体';

  @override
  String get fontDescription => '选择应用字体。“跟随系统”使用操作系统的默认字体。';

  @override
  String get fontSystem => '跟随系统';

  @override
  String get fontInter => 'Inter';

  @override
  String get fontGoogleSansFlex => 'Google Sans Flex';

  @override
  String get fontRoboto => 'Roboto';

  @override
  String get themeDark => '深色';

  @override
  String get themeLight => '浅色';

  @override
  String get themePaper => '纸张';

  @override
  String get themeAccent => '主题强调色';

  @override
  String get themeAccentDescription => '仅用于按钮、开关、指示条与链接，不影响大面积背景纯净度。';

  @override
  String get accentPurple => '鸢尾紫';

  @override
  String get accentBlue => '谷歌蓝';

  @override
  String get accentTeal => '青瓷绿';

  @override
  String get accentTerracotta => '赤陶暖橙';

  @override
  String get accentRose => '玫瑰莓红';

  @override
  String get accentGraphite => '石墨极简';

  @override
  String get accentCustom => '自定义';

  @override
  String get accentCustomDialogTitle => '自定义主题色';

  @override
  String get accentCustomDialogHint => '请输入 6 位十六进制颜色值，例如 #6D58C4。';

  @override
  String get accentCustomInvalid => '请输入有效的 #RRGGBB 颜色值。';

  @override
  String get settings => '设置';

  @override
  String get moreActions => '更多操作';

  @override
  String get basic => '基础';

  @override
  String get general => '通用';

  @override
  String get application => '应用';

  @override
  String get languageAndRegion => '语言与地区';

  @override
  String get personalization => '个性化';

  @override
  String get about => '关于';

  @override
  String get version => '版本';

  @override
  String get copyright => '版权';

  @override
  String get allRightsReserved => '。保留所有权利。';

  @override
  String get addDevice => '添加设备';

  @override
  String get addDeviceDescription => '这里可以添加你的设备，请选择添加设备的方式';

  @override
  String get addByDeviceType => '通过设备类型添加';

  @override
  String get selectDevice => '选择设备';

  @override
  String get selectDeviceDescription => '点击下方选择你需要添加的设备';

  @override
  String get searchForDeviceModel => '搜索设备型号';

  @override
  String get home => '主页';

  @override
  String get start => '开始';

  @override
  String get homePageContentStartTitle => '欢迎使用 LilygoBox';

  @override
  String get homePageContentStartDescription =>
      'LilygoBox 专为 Lilygo 硬件打造的集成开发与控制中心。';

  @override
  String get language => '语言';

  @override
  String get languageAutoDetect => '自动检测';

  @override
  String get languageEnglish => '英语';

  @override
  String get languageChinese => '中文';

  @override
  String get languageDescription => '自动跟随系统语言，或选择应用程序界面语言';

  @override
  String get deviceSettings => '设备设置';

  @override
  String get homeDeviceCardLabel => '设备';

  @override
  String get deviceBatteryPageTitle => '电池状态';

  @override
  String get deviceDetails => '设备概览';

  @override
  String get deviceControlTab => '设备控制';

  @override
  String get deviceConnectionTab => '设备连接';

  @override
  String get deviceInfoTab => '设备信息';

  @override
  String get deviceNameLabel => '设备名称';

  @override
  String get deviceScreenControls => '屏幕控制';

  @override
  String get deviceScreenDisplay => '屏幕显示';

  @override
  String get deviceBrightness => '亮度';

  @override
  String get deviceSound => '设备提示音';

  @override
  String get deviceDisplaySettings => '显示设置';

  @override
  String get deviceControlUnavailable => '暂不支持';

  @override
  String get deviceControlsUnavailable => '此设备暂未提供这些控制功能。';

  @override
  String get deviceConnectionStatus => '连接状态';

  @override
  String get deviceConnectionMethod => '连接方式';

  @override
  String get deviceSettingsUnavailable => '此设备暂未提供设置选项。';

  @override
  String get refresh => '刷新';

  @override
  String get delete => '删除';

  @override
  String get resetThisSetting => '重置此选项栏';

  @override
  String get controlCenter => '控制中心';

  @override
  String get sidebarHome => '智能体';

  @override
  String get deviceManagement => '设备管理';

  @override
  String get assistantTitle => 'AI 助手';

  @override
  String get assistantGreeting => '今天，有什么可以帮你？';

  @override
  String get assistantDescription => '聊聊你的想法，或让助手帮你调整 LilygoBox。';

  @override
  String get aiPromptDevices => '查看我的设备';

  @override
  String get aiPromptAppearance => '更改应用主题';

  @override
  String get aiPromptLanguage => '更改应用语言';

  @override
  String get aiInputHint => '询问任何问题，或描述你想调整的设置…';

  @override
  String get aiAttachFile => '添加附件';

  @override
  String get aiAttachFilesOption => '选择文件';

  @override
  String get aiAttachFolderOption => '选择文件夹';

  @override
  String get aiStop => '停止生成';

  @override
  String get aiContinue => '继续生成';

  @override
  String get aiIndependentTurn => '插入任务';

  @override
  String get aiIndependentTurnHint => '先执行此任务，完成后自动继续原任务。';

  @override
  String get aiGuideTask => '引导任务';

  @override
  String get aiQueueTask => '排队任务';

  @override
  String get aiQueueTaskHint => '按排队顺序执行，不打断当前任务。';

  @override
  String get aiGuideNowHint => '调整当前任务的执行方向，按此消息继续处理。';

  @override
  String get aiIndependentHint => '独立提问，不打断当前任务…';

  @override
  String get aiTaskSwitchWaiting => '正在等待任务切换';

  @override
  String get aiTaskResuming => '正在恢复任务';

  @override
  String get aiTaskPaused => '已暂停';

  @override
  String get aiGuideTurn => '排队发送';

  @override
  String get aiGuidanceHint => '添加后续消息…';

  @override
  String get aiGuidancePending => '待发送队列';

  @override
  String get aiRemoveGuidance => '移除排队消息';

  @override
  String get aiSendPendingGuidance => '立即引导';

  @override
  String get aiGuidanceAwaitingBoundary => '等待引导生效…';

  @override
  String get aiEditQueuedMessage => '编辑排队消息';

  @override
  String get aiSaveQueuedMessage => '保存修改';

  @override
  String get aiRemoveImage => '移除图片';

  @override
  String get aiViewOriginal => '查看原图';

  @override
  String get aiImagePreviewFailed => '无法加载图片。';

  @override
  String get aiSaveImageAs => '图片另存为';

  @override
  String get aiSaveImageFailed => '保存图片失败，请重试。';

  @override
  String get aiCopyImage => '复制图片';

  @override
  String get aiImageUnsupported =>
      '当前模型已声明仅支持文本，请切换模型后发送图片或继续含图片的对话。输入内容和附件已保留。';

  @override
  String get aiCopyImageFailed => '复制图片失败，请重试。';

  @override
  String get aiPasteImageFailed => '读取剪贴板图片失败，请重试。';

  @override
  String get aiSend => '发送消息';

  @override
  String get aiClearConversation => '清除对话';

  @override
  String get aiConfigureMessage => '请先在设置中配置 AI 服务，然后开始对话。';

  @override
  String get aiSetupAction => '配置 AI 服务';

  @override
  String get aiAssistantThinking => '正在思考';

  @override
  String get aiConnecting => '正在连接';

  @override
  String get aiAwaitingReply => '正在等待模型回复';

  @override
  String aiAgentReports(int count) {
    return '收到子智能体消息 · $count 条';
  }

  @override
  String get aiProcessCompleted => '已完成';

  @override
  String get aiProcessReasoning => '模型思考';

  @override
  String aiProcessActionFailed(String action) {
    return '执行失败：$action';
  }

  @override
  String get aiStreaming => '正在输出';

  @override
  String get aiPreparingTools => '正在准备工具调用';

  @override
  String aiRequestRetryRecord(int attempt) {
    return '模型请求重试 $attempt';
  }

  @override
  String get aiWebInvalidUrl => '网页地址无效，请检查完整网址。';

  @override
  String get aiWebUnsupportedScheme => '仅支持 HTTPS 网页，请提供 HTTPS 地址。';

  @override
  String get aiWebUnsupportedPort => '仅支持默认 HTTPS 端口 443。';

  @override
  String get aiWebCredentialsNotAllowed => '网页地址不能包含用户名或密码。';

  @override
  String get aiWebBlockedAddress => '已拦截本机、私网或保留地址，请使用公开网页地址。';

  @override
  String get aiWebDns => '无法解析网站域名，请检查网址或稍后重试。';

  @override
  String get aiWebConnection => '连接中断或无法建立连接，请检查网络后重试。';

  @override
  String get aiWebTimeout => '网页读取超时。';

  @override
  String get aiWebTls => '无法建立安全连接，请检查网站证书和系统时间。';

  @override
  String get aiWebUnauthorized => '网站要求身份验证（HTTP 401），当前不支持登录态访问。';

  @override
  String get aiWebForbidden => '网站拒绝访问（HTTP 403），请确认该页面允许公开读取。';

  @override
  String get aiWebNotFound => '网页不存在（HTTP 404），请检查网址。';

  @override
  String get aiWebRateLimited => '网站限制访问频率（HTTP 429）。';

  @override
  String aiWebServerError(int status) {
    return '网站服务异常（HTTP $status）。';
  }

  @override
  String aiWebHttpStatus(int status) {
    return '网站返回 HTTP $status，未能读取页面。';
  }

  @override
  String get aiWebInvalidRedirect => '网站返回的跳转地址缺失或无效，未继续访问。';

  @override
  String get aiWebRedirectLoop => '检测到网页循环跳转，已停止访问。';

  @override
  String get aiWebTooManyRedirects => '网页跳转超过 5 次，已停止访问。';

  @override
  String get aiWebContentType => '该地址未返回可读取的文本内容，暂不支持图片或 PDF。';

  @override
  String get aiWebEncoding => '网页字符编码不受支持或内容无法解码。';

  @override
  String get aiWebTooLarge => '网页内容超过 1 MiB 限制，未返回不完整内容。';

  @override
  String get aiWebEmptyContent => '网站返回空内容，未读取到正文。';

  @override
  String get aiWebCancelled => '网页读取已取消。';

  @override
  String get aiAccessingWeb => '正在访问网页';

  @override
  String aiWebSucceeded(String url) {
    return '已访问网页 $url';
  }

  @override
  String aiWebFailed(String url) {
    return '访问网页失败 $url';
  }

  @override
  String get aiExecutingTools => '正在执行工具';

  @override
  String get aiOperationError => '错误详情';

  @override
  String get aiOperationTarget => '操作目标';

  @override
  String aiAgentIdentityLine(Object identity, Object role) {
    return '$role：$identity';
  }

  @override
  String get aiAgentMessageContent => '消息内容';

  @override
  String get aiOperationSummary => '操作结果';

  @override
  String aiDirectoryListed(String target) {
    return '已查看目录 · $target';
  }

  @override
  String aiFileReadCompleted(String target) {
    return '已读取文件 · $target';
  }

  @override
  String aiFileWriteCompleted(String target) {
    return '已写入文件 · $target';
  }

  @override
  String get aiTimeReadCompleted => '已获取当前时间';

  @override
  String get aiWebReadSummary => '已读取网页内容。';

  @override
  String get aiWebSearchSummary => '已搜索网页。';

  @override
  String get aiDirectoryReadSummary => '已查看目录中的项目。';

  @override
  String get aiFileReadSummary => '已读取文件内容。';

  @override
  String get aiFileWriteSummary => '已将内容写入目标文件。';

  @override
  String get aiExecutingListDirectory => '正在查看目录';

  @override
  String get aiExecutingReadFile => '正在读取文件';

  @override
  String get aiExecutingWriteFile => '正在写入文件';

  @override
  String get aiExecutingReadTime => '正在获取当前时间';

  @override
  String get aiExecutingSetTheme => '正在更改主题';

  @override
  String get aiExecutingSetLanguage => '正在更改语言';

  @override
  String get aiExecutingSetFont => '正在更改字体';

  @override
  String get aiExecutingSetSidebarVisibility => '正在调整侧边栏显示';

  @override
  String get aiExecutingSetSidebarWidth => '正在调整侧边栏宽度';

  @override
  String get aiExecutingSetContentSplitWidth => '正在调整内容分栏宽度';

  @override
  String aiExecutingNamedTool(String name) {
    return '正在执行：$name';
  }

  @override
  String get aiResponseFailed => '处理失败';

  @override
  String get aiResponseStopped => '已停止';

  @override
  String get aiTurnFailed => '本轮运行失败';

  @override
  String agentDeviceReplyHttpError(int status) {
    return '本轮回复失败（HTTP $status）';
  }

  @override
  String get aiRetryingRequest => '正在重试模型请求';

  @override
  String get aiModelConnectionInterrupted => '与模型服务的连接中断，请检查网络。';

  @override
  String aiRetryWithReason(String status, String reason) {
    return '$status：$reason';
  }

  @override
  String get aiRetryQueueTimeout => '模型服务繁忙，排队超时';

  @override
  String get aiQueueTimeout => '模型服务繁忙，排队超时。';

  @override
  String get aiRetryTimeout => '模型服务响应超时。';

  @override
  String get aiRetryConnection => '与模型服务的连接中断。';

  @override
  String aiRetryCountdown(int seconds, int attempt, int total) {
    return '$seconds 秒后重试（$attempt/$total）';
  }

  @override
  String aiInitialHeaderWait(int seconds) {
    return '等待模型响应 · 剩余 $seconds 秒';
  }

  @override
  String aiWaitingForModelHeaders(int seconds, int attempt, int total) {
    return '模型请求重试（$attempt/$total） · 剩余 $seconds 秒';
  }

  @override
  String aiRetryAttempt(int attempt, int total) {
    return '模型请求重试（$attempt/$total）';
  }

  @override
  String get aiModelStreamInterrupted => '模型回复流意外中断。';

  @override
  String aiStatusElapsed(String status, String duration) {
    return '$status · $duration';
  }

  @override
  String aiResponseElapsed(String duration) {
    return '用时 $duration';
  }

  @override
  String aiResponseModel(String model) {
    return '模型：$model';
  }

  @override
  String aiThinkingElapsed(String duration) {
    return '正在思考 $duration';
  }

  @override
  String get aiApprovalTitle => '需要批准';

  @override
  String aiRequestCountdown(int seconds) {
    return '$seconds 秒';
  }

  @override
  String get aiRequestCountdownHint => '点击卡片任意位置，取消倒计时并保留本卡片。';

  @override
  String get aiApprovalTimedOut => '等待超时，已拒绝本次授权';

  @override
  String get aiQuestionTimedOut => '等待超时，已取消本次提问';

  @override
  String get aiApprove => '允许一次';

  @override
  String get aiReject => '拒绝';

  @override
  String get aiActionApproved => '已批准';

  @override
  String get aiActionRejected => '已拒绝';

  @override
  String aiActionTheme(String value) {
    return '将主题更改为$value';
  }

  @override
  String aiActionLanguage(String value) {
    return '将语言更改为$value';
  }

  @override
  String aiActionFont(String value) {
    return '将字体更改为$value';
  }

  @override
  String get aiActionShowSidebar => '显示主侧栏';

  @override
  String get aiActionHideSidebar => '隐藏主侧栏';

  @override
  String aiActionSidebarWidth(String value) {
    return '将主侧栏宽度设为 $value px';
  }

  @override
  String aiActionSplitWidth(String value) {
    return '将设备分栏宽度设为 $value px';
  }

  @override
  String aiActionSettingsWidth(String value) {
    return '将设置侧栏宽度设为 $value px';
  }

  @override
  String get aiActionUnknown => '工具操作';

  @override
  String get aiSearchChatHistory => '搜索原始聊天记录';

  @override
  String get aiReadChatHistory => '读取聊天原文';

  @override
  String aiReturnedMessages(int count) {
    return '返回 $count 条消息';
  }

  @override
  String aiReturnedAgents(int count) {
    return '返回 $count 个智能体';
  }

  @override
  String get aiMoreAvailable => '还有更多';

  @override
  String aiHistoryMatches(int count) {
    return '返回了 $count 条匹配消息';
  }

  @override
  String get aiHistoryMessageMissing => '当前对话中未找到该消息。';

  @override
  String aiHistoryMessageRead(String id) {
    return '已读取消息 $id';
  }

  @override
  String get aiServiceTitle => '模型服务';

  @override
  String get aiServiceDescription => '添加模型服务，配置接口、密钥与模型。密钥使用本机系统安全存储。';

  @override
  String get aiProviderLabel => '服务提供商';

  @override
  String get aiProviderDescription =>
      '官方服务自动配置 API 地址与协议；自定义服务可自行填写。切换提供商会清空已输入的密钥和模型列表。';

  @override
  String get aiProviderDeepseek => 'DeepSeek 官方';

  @override
  String get aiProviderOpenAi => 'OpenAI 官方';

  @override
  String get aiProviderGemini => 'Google Gemini 官方';

  @override
  String get aiProviderCustom => '自定义';

  @override
  String get aiProviderCompatible => '兼容 OpenAI 的 API';

  @override
  String get aiBaseUrlLabel => 'API 地址';

  @override
  String get aiBaseUrlDescription => '填写 API 地址，客户端会根据所选协议补充请求路径。';

  @override
  String get aiDragService => '拖动调整服务顺序';

  @override
  String get aiModelLabel => '模型';

  @override
  String get aiModelDescription => '所选服务使用的模型标识。';

  @override
  String get aiApiKeyLabel => 'API 密钥';

  @override
  String get aiApiKeyDescription => '密钥会通过操作系统安全存储保存在本机。';

  @override
  String get aiApiKeyStored => '已有安全保存的密钥；输入新密钥可替换。';

  @override
  String get aiRemoveApiKey => '移除已保存的 API 密钥';

  @override
  String get aiSaveAndTest => '保存并测试连接';

  @override
  String get profile => '个人中心';

  @override
  String get notSignedIn => '未登录';

  @override
  String get accountUnavailable => '账号功能暂未接入。你仍可使用本地设备功能。';

  @override
  String get showSidebar => '显示侧边栏';

  @override
  String get hideSidebar => '隐藏侧边栏';

  @override
  String get minimizeWindow => '最小化';

  @override
  String get maximizeWindow => '最大化';

  @override
  String get restoreWindow => '还原';

  @override
  String get closeWindow => '关闭';

  @override
  String get closeSettings => '关闭设置';

  @override
  String get decreaseValue => '减小数值';

  @override
  String get increaseValue => '增大数值';

  @override
  String get homeDevicesSubtitle => '在这里管理你的 LILYGO 设备';

  @override
  String get homeDevicesEmpty => '还没有添加设备';

  @override
  String get homeDevicesEmptyDescription => '添加你的第一台设备，\n让 LilygoBox 与你的设备相连。';

  @override
  String get homeDeviceSearch => '搜索设备名称或型号';

  @override
  String get homeClearSearch => '清除搜索';

  @override
  String get homeDeviceOnline => '在线';

  @override
  String get homeDeviceOffline => '离线';

  @override
  String get homeDeviceConnecting => '连接中';

  @override
  String get homeDevicesNoResults => '没有找到符合条件的设备';

  @override
  String get back => '返回';

  @override
  String get connectYourDevice => '连接你的设备';

  @override
  String get discoveryDescription => '请确保设备已开机并允许 LilygoBox 连接，然后选择要连接的设备。';

  @override
  String get discoveredDevices => '发现的设备';

  @override
  String get searchingDevices => '正在查找设备…';

  @override
  String get deleteDevice => '删除设备';

  @override
  String get deleteDeviceConfirmTitle => '删除设备？';

  @override
  String deleteDeviceConfirmDescription(String deviceName) {
    return '将断开与「$deviceName」的连接，并清除本机保存的设备配置和配对信息。再次添加时需要重新授权。';
  }

  @override
  String get deleteDeviceSucceeded => '设备已删除。';

  @override
  String get deleteDeviceFailed => '删除设备失败，请重试。';

  @override
  String get discoveryEmpty => '暂未发现设备';

  @override
  String get discoveryEmptyDescription =>
      '请确认设备已开机并允许应用连接。\n局域网连接时，请确认双方处于同一网络。';

  @override
  String get discoveryUnavailable => '自动发现暂不可用';

  @override
  String get discoveryUnavailableDescription => '当前版本尚未开放设备连接功能。';

  @override
  String get discoveryFailed => '暂时无法查找设备';

  @override
  String get discoveryFailedDescription => '搜索未完成，请检查网络连接与应用的网络访问权限，然后重试。';

  @override
  String get searchAgain => '重新查找';

  @override
  String get deviceConnecting => '正在连接设备…';

  @override
  String get lanConnectingDescription => '正在建立连接，请稍候。';

  @override
  String get deviceConnected => '设备已连接';

  @override
  String get deviceConnectionComplete => '连接完成';

  @override
  String get backToHome => '返回主页';

  @override
  String get deviceConnectionFailed => '未能连接设备';

  @override
  String get deviceConnectionFailedDescription =>
      '未能建立连接。请确保设备在线并允许 LilygoBox 连接，然后重试。';

  @override
  String get retryConnection => '重新连接';

  @override
  String get cancelConnection => '取消连接';

  @override
  String get openDevice => '打开设备';

  @override
  String get deviceConnectionHelp => '连接帮助';

  @override
  String get deviceConnectionTroubleshooting => '排查连接问题';

  @override
  String get closeHelp => '关闭帮助';

  @override
  String get deviceHelpPreparation => '准备设备';

  @override
  String get deviceHelpPreparationDescription =>
      '确认设备已开机，并允许 LilygoBox 连接。具体操作请参考对应设备的说明。';

  @override
  String get deviceHelpNetwork => '检查网络';

  @override
  String get deviceHelpNetworkDescription =>
      '局域网连接时，请让电脑或手机与设备连接到同一网络。如果仍无法发现设备，请检查应用的防火墙权限，以及路由器是否禁止设备之间互相访问。';

  @override
  String get deviceHelpApproval => '确认连接';

  @override
  String get deviceHelpApprovalDescription =>
      '首次连接时，请按设备提示确认授权。已授权的设备通常无需重复确认；删除后重新添加需要再次授权。';

  @override
  String get tapToConnect => '点击连接';

  @override
  String get resizeSettingsSidebar => '调整设置侧栏宽度';

  @override
  String get appearanceSettingsDescription => '调整界面外观，选择适合你的主题。';

  @override
  String get languageSettingsDescription => '选择 LilygoBox 使用的显示语言。';

  @override
  String get generalSettingsDescription => '管理应用偏好与默认设置。';

  @override
  String get chatNotificationsTitle => '桌面通知';

  @override
  String get chatNotificationsDescription =>
      '不在对应对话页面或窗口不在前台时，在回复完成、失败或等待审批/提问时发送 Windows 通知；窗口在后台时同时闪烁任务栏图标。';

  @override
  String get chatNotificationReplyCompleted => '回复已完成';

  @override
  String get chatNotificationReplyFailed => '回复失败';

  @override
  String get chatNotificationApprovalNeeded => '等待工具审批';

  @override
  String get chatNotificationInputNeeded => '等待你的回答';

  @override
  String get aboutSettingsDescription => '应用信息与版本。';

  @override
  String get checkForUpdates => '检查更新';

  @override
  String get checkForAppUpdates => '检查应用更新';

  @override
  String get appUpdateTitle => '应用更新';

  @override
  String get appVersion => '应用版本';

  @override
  String get downloadAppUpdate => '下载更新';

  @override
  String get downloadInBackground => '后台下载';

  @override
  String get cancelDownload => '取消下载';

  @override
  String get installAppUpdate => '安装更新';

  @override
  String get preparingAppUpdate => '正在准备安装…';

  @override
  String get downloadingAppUpdate => '正在下载更新…';

  @override
  String appUpdateDownloadingPercent(int percent) {
    return '正在下载更新 $percent%';
  }

  @override
  String get appUpdateReadyToInstall => '更新已就绪，点击安装';

  @override
  String get appUpdateDownloadFailedTooltip => '更新下载失败，点击重试';

  @override
  String appUpdateDownloadProgress(Object received, Object total) {
    return '$received MB / $total MB';
  }

  @override
  String get appUpdateDownloaded => '下载完成，安装程序已通过完整性校验。';

  @override
  String get appUpdateDownloadFailure => '下载更新失败，请检查网络和磁盘空间后重试。';

  @override
  String get appUpdateInstallerNotFound => '发布页找不到更新安装包（HTTP 404）。请等待安装包发布后重试。';

  @override
  String get appUpdateIntegrityFailure => '安装包大小或 SHA-256 校验不匹配，已取消安装。';

  @override
  String get appUpdateInstallerLaunchFailure =>
      '无法启动更新安装程序，请重试。也可以手动打开已下载的安装包。';

  @override
  String get checkingForUpdates => '正在检查更新…';

  @override
  String get upToDate => '当前已是最新版本';

  @override
  String updateAvailable(Object version) {
    return '发现新版本：$version';
  }

  @override
  String get updateCheckFailed => '检查更新失败';

  @override
  String get updateCheckNetworkFailure => '无法连接 GitHub，请检查网络连接或代理设置。';

  @override
  String get updateCheckTimeout => '连接 GitHub 超时，请稍后重试。';

  @override
  String updateCheckManifestMissing(Object channel) {
    return 'GitHub 尚未发布 $channel 通道的更新清单。';
  }

  @override
  String get updateChannelAlpha => 'Alpha';

  @override
  String get updateChannelBeta => 'Beta';

  @override
  String get updateChannelStable => '稳定版';

  @override
  String get updateCheckServerFailure => 'GitHub 服务器发生错误，请稍后重试。';

  @override
  String get updateCheckHttpFailure => 'GitHub 拒绝了更新请求，请确认 Release 已公开。';

  @override
  String get updateCheckInvalidManifest => 'GitHub 返回的更新清单格式无效。';

  @override
  String get updateCheckUnknownFailure => '检查更新时发生未知错误。';

  @override
  String get close => '关闭';

  @override
  String get retry => '重试';

  @override
  String get configurationTitle => '配置文件';

  @override
  String get configurationDescription => '导入或导出外观与布局偏好。账号信息、设备和固件缓存不会包含在内。';

  @override
  String get configurationExport => '导出配置';

  @override
  String get configurationImport => '导入配置';

  @override
  String get configurationExportSucceeded => '配置已成功导出。';

  @override
  String get configurationImportSucceeded => '配置已成功导入。';

  @override
  String get configurationExportFailed => '无法导出配置文件。';

  @override
  String get configurationImportFailed => '无法导入配置文件。';

  @override
  String get configurationImportInvalid => '文件无效或使用了不支持的配置版本。';

  @override
  String get configurationImportConfirmTitle => '导入配置？';

  @override
  String get configurationImportConfirmDescription => '导入此文件将覆盖当前配置。';

  @override
  String get configurationMainSidebar => '主页侧边栏';

  @override
  String get configurationSettingsSidebar => '设置侧边栏';

  @override
  String get configurationContentPane => '内容区域';

  @override
  String get configurationVisible => '显示';

  @override
  String get configurationCollapsed => '收起';

  @override
  String get configurationFileType => 'LilygoBox 配置文件（.json.zst）';

  @override
  String get restoreDefaults => '恢复默认设置';

  @override
  String get restoreDefaultsDescription => '将应用偏好恢复为初始状态，保留账号和已添加的设备。';

  @override
  String get restoreDefaultsConfirmTitle => '恢复默认设置？';

  @override
  String get restoreDefaultsConfirmDescription =>
      '主题将恢复为浅色与默认鸢尾紫强调色，语言恢复为英语，侧栏布局恢复默认。账号与已添加设备会保留。';

  @override
  String get settingsCancel => '取消';

  @override
  String get profileDescription => '查看和管理你的个人资料。';

  @override
  String get signIn => '登录';

  @override
  String get createAccount => '注册';

  @override
  String get githubSignIn => '使用 GitHub 登录';

  @override
  String get githubAccountDescription => '关联 GitHub 公开资料，设备和软件设置仍保存在本地。';

  @override
  String get githubRequesting => '正在获取授权码…';

  @override
  String get githubRestoring => '正在验证登录状态…';

  @override
  String get githubCompleting => '正在完成登录…';

  @override
  String get githubSigningOut => '正在退出登录…';

  @override
  String get githubCodeInstructions => '复制下方验证码，在 GitHub 页面输入并确认授权。完成后回到软件即可。';

  @override
  String get githubWaiting => '等待 GitHub 授权…';

  @override
  String get githubCopyCode => '复制验证码';

  @override
  String get githubCodeCopied => '验证码已复制';

  @override
  String get githubOpenBrowser => '前往 GitHub 授权';

  @override
  String get githubSignOut => '退出登录';

  @override
  String get githubSignOutConfirmTitle => '退出登录？';

  @override
  String get githubSignOutDescription =>
      '退出会清除此设备保存的登录凭证，不会删除 GitHub 账号或本地设备。若要撤销应用权限，可前往 GitHub 的授权应用设置。';

  @override
  String get githubNotConfigured => 'GitHub 登录尚未配置，请暂时使用本地设备功能。';

  @override
  String get githubUnsupported => '当前平台暂未开放 GitHub 登录。';

  @override
  String get githubNetworkError => '暂时无法连接 GitHub，请检查网络后重试。';

  @override
  String get githubDenied => '你已拒绝本次授权，可以重新发起登录。';

  @override
  String get githubExpired => '授权码或登录凭证已失效，请重新登录。';

  @override
  String get githubConfigurationError => 'GitHub 登录配置有误，请联系应用维护者。';

  @override
  String get githubRateLimited => 'GitHub 暂时限制了请求，请稍后再试。';

  @override
  String get githubInvalidResponse => '未能完成 GitHub 授权，请稍后重试。';

  @override
  String get githubStorageError => '无法读写系统安全存储，请检查系统权限后重试。';

  @override
  String get githubBrowserError =>
      '无法打开浏览器，请手动访问 https://github.com/login/device 并输入上方验证码。';

  @override
  String get githubRetryRestore => '重新验证登录';

  @override
  String get githubRetry => '重试';

  @override
  String get workspaceReadError => '工作流未完整加载，已暂停保存以保护原数据。';

  @override
  String get workspaceWriteError => '有更改尚未保存，正在自动重试。请检查磁盘空间和写入权限。';

  @override
  String get workspaceRetryRestore => '重新加载工作流';

  @override
  String get workspaceRetrySave => '立即重试保存';

  @override
  String get workspaceCardLoadFailed => '加载失败';

  @override
  String get workspaceCardRetryFailed => '仍无法加载';

  @override
  String get workspaceCardWaiting => '等待上级恢复';

  @override
  String get workspaceCardProtected => '原记录已保留';

  @override
  String get workspaceCardReload => '重新加载';

  @override
  String get workspaceCardReloading => '正在加载…';

  @override
  String get preferencesReadError => '无法读取本地配置，当前使用默认设置。原配置尚未覆盖，请检查目录权限后重试。';

  @override
  String get preferencesWriteError => '本地配置保存失败，当前修改可能在重启后丢失。请检查磁盘空间和目录权限后重试。';

  @override
  String get preferencesRetry => '重试';

  @override
  String get preferencesExitWithoutSaving => '不保存并退出';

  @override
  String get trayShowWindow => '显示窗口';

  @override
  String get trayExit => '退出';

  @override
  String get lanOffline => '未连接';

  @override
  String get lanModel => '设备型号';

  @override
  String get lanModelVersion => '型号版本';

  @override
  String get lanMacAddress => 'MAC 地址';

  @override
  String get lanIdentityChanged => '设备身份已变化，连接已停止。如果你重置了这台设备，请重新配对。';

  @override
  String get lanRepair => '重新配对';

  @override
  String get lanRepairDescription => '仅当你确实重置了这台设备时继续。将清除本机配对信息，需要在设备上重新允许连接。';

  @override
  String get lanDeviceId => '设备 ID';

  @override
  String get lanAddress => 'IP 地址';

  @override
  String get lanFirmware => '固件版本';

  @override
  String get lanUptime => '设备运行时间';

  @override
  String get uptimeDaySingular => '天';

  @override
  String uptimeDayPlural(int days) {
    return '天';
  }

  @override
  String get lanDisconnect => '断开连接';

  @override
  String get lanDisconnectConfirmTitle => '断开设备连接？';

  @override
  String get lanDisconnectDescription =>
      '断开后将保留配对信息，并暂停本次运行期间的自动连接。你可以手动重新连接，重启应用也会恢复自动连接。';

  @override
  String get lanConnectedDescription => '已连接到设备，设备信息会自动刷新。';

  @override
  String get lanConfirmOnDevice => '请在设备上允许本次连接。';

  @override
  String get lanReconnectDescription =>
      '请确保设备在线并允许 LilygoBox 连接，然后重试。如果仍无法连接，请重新搜索设备。';

  @override
  String get deviceDashboardSubtitle => '屏幕、声音与设备连接';

  @override
  String get deviceDashboardMyDevice => '设备信息';

  @override
  String get deviceDashboardIdentity => '型号与固件信息';

  @override
  String get deviceDashboardViewInfo => '查看设备信息';

  @override
  String get deviceDashboardBattery => '电池';

  @override
  String get deviceDashboardCharging => '充电中';

  @override
  String get deviceDashboardViewBattery => '查看电量与电池状态';

  @override
  String get deviceDashboardSound => '声音';

  @override
  String get deviceDisableVibration => '关闭振动';

  @override
  String get deviceEnableVibration => '开启振动';

  @override
  String get deviceMute => '静音';

  @override
  String get deviceSoundAndHaptics => '声音与触感';

  @override
  String get deviceVibrationIntensity => '振动强度';

  @override
  String get deviceUnmute => '恢复声音';

  @override
  String get deviceScreenTurnOff => '关闭屏幕';

  @override
  String get deviceScreenTurnOn => '开启屏幕';

  @override
  String get deviceScreenUnlock => '解锁屏幕';

  @override
  String get deviceScreenLock => '锁定屏幕';

  @override
  String get deviceScreenLocked => '屏幕已锁定';

  @override
  String get deviceDashboardScreenOn => '屏幕已开启';

  @override
  String get deviceDashboardScreenOff => '屏幕已关闭';

  @override
  String get deviceDashboardRotation => '旋转角度';

  @override
  String get deviceAutoLock => '锁屏时间';

  @override
  String get deviceAutoLockNever => '永不';

  @override
  String deviceAutoLockSeconds(int seconds) {
    return '$seconds 秒';
  }

  @override
  String deviceAutoLockMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String get deviceDashboardConnection => '设备连接';

  @override
  String get deviceInformationTitle => '设备信息';

  @override
  String get deviceInformationIdentity => 'LilygoBox 设备';

  @override
  String get deviceInformationConnection => '设备连接';

  @override
  String get deviceInformationView => '查看';

  @override
  String get connectionReady => '连接已就绪';

  @override
  String get connectionThisComputer => '此电脑';

  @override
  String get connectionInformation => '连接信息';

  @override
  String get connectionStatus => '连接状态';

  @override
  String get connectionMethod => '连接方式';

  @override
  String get connectionManage => '管理连接';

  @override
  String get connectionManualRecovery => '手动断开后，点击“重新连接”即可恢复。';

  @override
  String get connectionCredentialTitle => '连接凭证';

  @override
  String get connectionCredentialDescription =>
      '首次授权后会保存连接凭证，再次连接无需重复确认。手动断开不会删除凭证；删除设备会同时清除本机保存的凭证。';

  @override
  String get deviceConnectionStatusTitle => '设备状态';

  @override
  String get deviceBatteryUnknown => '未知';

  @override
  String get deviceBatteryFull => '已充满';

  @override
  String get deviceBatteryChargingState => '充电中';

  @override
  String get deviceBatteryPowerState => '电池供电';

  @override
  String get deviceBatteryOffline => '设备未连接';

  @override
  String get deviceBatteryNoData => '暂无电池数据';

  @override
  String get deviceBatteryChargerConnected => '充电器已连接';

  @override
  String get deviceBatteryNotCharging => '未充电';

  @override
  String get deviceBatteryVoltage => '电压';

  @override
  String get deviceBatteryTemperature => '温度';

  @override
  String get deviceBatteryChargingStatus => '充电状态';

  @override
  String get deviceBatteryCurrent => '电流';

  @override
  String get deviceRotationConfirmTitle => '更改显示方向？';

  @override
  String get deviceRotationConfirmDescription =>
      '旋转后，设备将关闭当前页面并返回主界面，未保存的内容不会保留。设备处于锁屏时将保持锁屏，不会自动解锁。';

  @override
  String get deviceRotationConfirmAction => '确认旋转';

  @override
  String get deviceBatteryHealth => '电池健康度';

  @override
  String get deviceBatteryTimeToFull => '预计充满时间';

  @override
  String get deviceBatteryTimeToEmpty => '预计剩余使用时间';

  @override
  String deviceBatteryDuration(int hours, int minutes) {
    return '$hours 小时 $minutes 分钟';
  }

  @override
  String get deviceBatteryCapacity => '额定电池容量';

  @override
  String get deviceBatteryCapacityEdit => '编辑';

  @override
  String get deviceBatteryCapacityDescription =>
      '请输入电池标称容量（mAh）。此设置会保存到设备，并用于电量与剩余时间估算，不代表当前剩余容量。';

  @override
  String deviceBatteryCapacityRange(int minimum, int maximum) {
    return '范围：$minimum–$maximum mAh';
  }

  @override
  String get deviceBatteryCapacityInvalid => '请输入范围内的整数容量。';

  @override
  String get deviceBatteryCapacitySaveFailed => '保存失败，请检查设备连接后重试。';

  @override
  String get deviceBatteryCapacitySaving => '保存中…';

  @override
  String get deviceBatteryCapacitySave => '保存';

  @override
  String deviceBatteryEstimateMinutes(int minutes) {
    return '$minutes 分钟';
  }

  @override
  String deviceBatteryEstimateToFull(String duration) {
    return '$duration充满';
  }

  @override
  String deviceBatteryEstimateRemaining(Object duration) {
    return '剩余 $duration';
  }

  @override
  String get deviceBatteryLevel => '电池电量';

  @override
  String get deviceWifiSignal => 'Wi-Fi 信号';

  @override
  String get deviceNameEditDescription => '请输入设备名称（最多 64 个 UTF-8 字节）。名称将保存到设备。';

  @override
  String get deviceNameInvalid => '请输入非空名称，长度不超过 64 个 UTF-8 字节，且不包含控制字符。';

  @override
  String get deviceNameSaveFailed => '名称保存失败，请检查设备连接后重试。';

  @override
  String get deviceNameStorageFailed => '设备未能将名称保存到存储中。已保留输入，请重试。';

  @override
  String get otaUpdating => '更新中';

  @override
  String get otaCheck => '检查更新';

  @override
  String get otaNewVersion => '有新版本';

  @override
  String get otaViewStatus => '查看设备更新状态';

  @override
  String get otaCheckTitle => '检查设备更新';

  @override
  String otaUpdateTo(String version) {
    return '更新到 $version';
  }

  @override
  String get otaUpdateFirmware => '设备更新';

  @override
  String get otaWirelessVersion => '无线固件版本';

  @override
  String get otaMainVersion => '主固件版本';

  @override
  String get otaUnknown => '未知';

  @override
  String get otaCheckDisconnected => '设备已断开或已切换，请重新连接后检查更新';

  @override
  String get otaCheckTimeout => '检查更新超时，请检查网络后重试';

  @override
  String get otaManifestMissing => '没有找到当前设备对应的 OTA 清单（HTTP 404）';

  @override
  String get otaManifestTimeout => 'OTA 清单请求超时，请检查网络后重试';

  @override
  String get otaManifestIncompatible => '当前设备型号、硬件版本或芯片与 OTA 清单不匹配';

  @override
  String get otaManifestNetwork => 'OTA 清单网络请求失败，请检查网络后重试';

  @override
  String otaCheckError(String detail) {
    return '检查更新失败：$detail';
  }

  @override
  String get otaCheckFailed => '检查更新失败';

  @override
  String get otaChecking => '正在检查更新…';

  @override
  String get otaLatest => '当前已是最新版本';

  @override
  String get otaCancel => '取消';

  @override
  String get otaClose => '关闭';

  @override
  String get otaRetry => '重试';

  @override
  String get otaFound => '发现固件更新';

  @override
  String get otaDeviceTitle => '设备更新';

  @override
  String get otaTitle => '设备更新';

  @override
  String get otaRemoteSource => '设备联网更新 · 关闭窗口不影响设备当前任务';

  @override
  String get otaLocalSource => '局域网更新 · 由发起更新的应用提供固件';

  @override
  String get otaDeviceCacheHint => '设备已有本次更新所需的完整固件，可重新校验后直接准备安装。';

  @override
  String get otaCacheChecking => '正在校验本机已下载的固件…';

  @override
  String otaAppCacheHint(String components) {
    return '已下载并校验：$components。可直接使用，缺少的组件会继续下载。';
  }

  @override
  String get otaMainComponent => '主固件';

  @override
  String get otaWirelessComponent => '无线固件';

  @override
  String get otaComponentsSeparator => '、';

  @override
  String get otaCancelling => '正在取消更新…';

  @override
  String get otaCancelUpdate => '取消更新';

  @override
  String get otaRedownload => '重新下载';

  @override
  String get otaUseDeviceCache => '使用设备已有固件';

  @override
  String get otaUseCache => '使用已下载固件';

  @override
  String get otaDownloadUpdate => '下载更新';

  @override
  String get otaInstall => '重启安装';

  @override
  String get otaDownloadingMain => '正在下载主固件';

  @override
  String get otaDownloadingWireless => '正在下载无线固件';

  @override
  String get otaRequestCache => '正在请求设备重新校验已下载的固件…';

  @override
  String get otaCacheTimeout => '设备缓存校验超时';

  @override
  String get otaCacheRejected => '设备未接受缓存复用请求，请重试或重新下载';

  @override
  String otaCacheFailed(String detail) {
    return '设备缓存复用失败：$detail';
  }

  @override
  String get otaDownloadTimeout => '下载超时，请重试';

  @override
  String otaDownloadFailed(String detail) {
    return '下载或校验失败：$detail';
  }

  @override
  String get otaWaitingTransfer => '等待设备接受传输请求…';

  @override
  String get otaTransferTimeout => '设备传输超时';

  @override
  String get otaTransferRejected => '设备未接受传输请求，请确认设备已安装支持分步更新的新固件';

  @override
  String otaTransferFailed(String detail) {
    return '无法传输固件：$detail';
  }

  @override
  String get otaRequestInstall => '正在请求设备重启安装…\n可关闭此窗口，设备将继续安装，请勿断电。';

  @override
  String get otaInstallRejected => '设备未确认重启安装';

  @override
  String get otaInstallConfirmed => '重启安装指令已确认，设备将自动安装并重启，请勿断电。';

  @override
  String get otaDeviceChanged => '设备已切换，本次更新已终止';

  @override
  String get otaInstallDisconnected => '设备连接已断开，正在等待重启安装指令的确认结果…';

  @override
  String get otaObserverDisconnected => '设备连接已断开，请重新连接后查看设备更新状态。';

  @override
  String get otaDisconnected => '设备连接已断开，更新已停止';

  @override
  String get otaTaskChanged => '设备更新任务已切换，请重新打开更新窗口';

  @override
  String get otaOtherTask => '设备已在进行另一项更新，请关闭窗口查看设备当前任务';

  @override
  String get otaLatestComplete => '当前已是最新版本。';

  @override
  String get otaCheckAvailable => '发现新版本，请在设备上或关闭窗口后选择下载更新。';

  @override
  String get otaNoTask => '设备当前没有进行中的更新任务。';

  @override
  String otaDeviceFailed(String detail) {
    return '设备更新失败：$detail';
  }

  @override
  String get otaDeviceCancelled => '设备已取消更新，保留当前固件。';

  @override
  String get otaPrepared => '设备已接收固件并完成校验。点击“重启安装”后，设备将熄屏安装并自动重启。';

  @override
  String get otaPreparedOtherApp => '设备固件已就绪，请在发起更新的应用中确认重启安装。';

  @override
  String get otaInstalling => '设备正在安装并重启，请勿断电。\n关闭窗口不影响安装。';

  @override
  String get otaDeviceChecking => '设备正在联网检查固件更新…';

  @override
  String get otaPaused => '设备已暂停下载，可在设备上继续，或取消本次更新。';

  @override
  String get otaVerifyingMain => '设备正在校验主固件镜像与 SHA-256，请稍候…';

  @override
  String get otaVerifyingWireless => '设备正在校验无线固件镜像与 SHA-256，请稍候…';

  @override
  String get otaPreparing => '设备正在整理固件并准备安装，请稍候…';

  @override
  String get otaCancelled => '更新已取消，保留当前固件。';

  @override
  String get otaCancelRejected => '设备拒绝取消当前任务';

  @override
  String otaCancelUnconfirmed(String detail) {
    return '设备未确认取消更新：$detail';
  }

  @override
  String otaProgress(String action, String received, String total) {
    return '$action · $received / $total';
  }

  @override
  String get otaDownloadMain => '下载主固件';

  @override
  String get otaDownloadWireless => '下载无线固件';

  @override
  String get otaDeviceDownloadMain => '设备下载主固件';

  @override
  String get otaDeviceDownloadWireless => '设备下载无线固件';

  @override
  String get otaTransferMain => '传输主固件';

  @override
  String get otaTransferWireless => '传输无线固件';

  @override
  String otaAwaitingProgress(String action) {
    return '$action · 等待设备报告接收进度';
  }

  @override
  String otaDownloadComplete(String component) {
    return '$component下载完成，等待设备校验结果…';
  }

  @override
  String get redownloadUpdate => '重新下载';

  @override
  String otaIntegrityFailed(String component) {
    return '$component校验失败，请重新下载后继续。其他已校验通过的组件会保留。';
  }

  @override
  String get otaContinueInBackground => '后台继续';

  @override
  String otaStageDownloading(int percent) {
    return '下载 $percent%';
  }

  @override
  String get otaStageDownloadingIndeterminate => '下载中';

  @override
  String otaStageTransferring(int percent) {
    return '传输 $percent%';
  }

  @override
  String get otaStageTransferringIndeterminate => '传输中';

  @override
  String get otaStageVerifying => '校验中';

  @override
  String get otaStageInstalling => '安装中';

  @override
  String get otaStageFailed => '更新失败';

  @override
  String otaTransferComplete(String component) {
    return '$component传输完成，等待设备校验结果…';
  }

  @override
  String get aiSettingsGroup => '智能体';

  @override
  String get aiProtocolLabel => 'API 协议';

  @override
  String get aiProtocolDescription => '选择服务商提供的 API 协议。';

  @override
  String get aiProtocolChatCompletions => 'OpenAI Chat Completions';

  @override
  String get aiProtocolResponses => 'OpenAI Responses';

  @override
  String get aiToolsRequireResponses =>
      '此模型在当前思考强度下无法通过 Chat Completions 调用工具，请将服务协议切换为 OpenAI Responses。';

  @override
  String get aiProtocolGemini => 'Google Gemini';

  @override
  String get aiCurrentService => '当前服务';

  @override
  String get aiResetEdits => '还原';

  @override
  String get aiAvailableActions => '可用的设置操作';

  @override
  String get aiPermissionTheme => '切换应用主题';

  @override
  String get aiPermissionLanguage => '更改界面语言';

  @override
  String get aiPermissionFont => '更改应用字体';

  @override
  String get aiPermissionSidebar => '显示、隐藏或调整主侧栏宽度';

  @override
  String get aiPermissionLayout => '调整设备分栏与设置侧栏宽度';

  @override
  String get aiAddModelService => '添加模型服务';

  @override
  String get aiAddedServices => '已添加的服务';

  @override
  String get aiMoveServiceUp => '上移服务';

  @override
  String get aiMoveServiceDown => '下移服务';

  @override
  String get aiNoServices => '尚未添加模型服务，请先添加一个服务。';

  @override
  String get aiCreateRequiresServiceTitle => '请先配置模型服务';

  @override
  String get aiCreateRequiresServiceDescription =>
      '创建智能体需要可用的模型服务，请先添加服务、填写密钥并配置至少一个模型。';

  @override
  String get aiGoToModelSettings => '前往设置';

  @override
  String get aiServiceName => '服务名称';

  @override
  String get aiServiceNameDescription => '用于在主页模型选择器中识别此服务。';

  @override
  String get aiEditService => '编辑服务';

  @override
  String get aiSaveService => '保存';

  @override
  String get aiDeleteService => '删除服务';

  @override
  String aiDeleteServiceMessage(String name) {
    return '删除“$name”及其本机密钥？已有聊天记录会保留。';
  }

  @override
  String get aiModelsHint => '每行一个模型 ID，也可用逗号分隔。读取失败时可手动填写。';

  @override
  String get aiFetchModels => '读取模型列表';

  @override
  String get aiSelectModel => '选择模型';

  @override
  String get aiSearchModels => '搜索模型或服务商';

  @override
  String get aiSearchModelsDescription => '按模型名称或服务名称筛选。';

  @override
  String get aiForNextMessages => '用于后续消息';

  @override
  String get aiNoMatchingModels => '没有匹配的模型';

  @override
  String get aiInvalidAddress => '请输入有效的 HTTP 或 HTTPS 接口地址，不含参数或账号信息。';

  @override
  String get aiNameRequired => '请输入服务名称。';

  @override
  String get aiModelsRequired => '请填写至少一个模型 ID，或读取模型列表。';

  @override
  String get aiKeyRequired => '请输入 API 密钥。更换服务提供商或域名时需要重新填写。';

  @override
  String get aiStorageError => '无法读取或保存服务配置，请检查本机存储后重试。';

  @override
  String get aiServiceBusy => '请等待当前请求完成或处理待确认操作后再修改服务。';

  @override
  String get aiInvalidResponse => '服务返回的数据格式不正确，请检查接口地址。';

  @override
  String get aiRequestFailed => '连接模型服务失败，请检查地址、网络与密钥后重试。';

  @override
  String get aiRequestTimeout => '服务响应超时。';

  @override
  String get aiCopyMessage => '复制消息';

  @override
  String get aiMessageCopied => '已复制';

  @override
  String get aiTaskLinkUnavailable => '该智能体已删除或当前无法打开。';

  @override
  String get aiOpenLinkFailed => '无法打开此链接。';

  @override
  String get aiCopyCode => '复制代码';

  @override
  String get aiEnableCodeWrap => '开启自动换行';

  @override
  String get aiDisableCodeWrap => '关闭自动换行';

  @override
  String get aiPlainText => '纯文本';

  @override
  String get aiScrollToLatest => '回到最新消息';

  @override
  String aiResponseProcessingSpeed(Object speed) {
    return '处理速度：$speed';
  }

  @override
  String aiResponseReasoningEffort(String effort) {
    return '思考强度：$effort';
  }

  @override
  String get aiReasoningEffort => '思考强度';

  @override
  String get aiReasoningNone => '关闭';

  @override
  String get aiReasoningMinimal => '极低';

  @override
  String get aiReasoningLow => '低';

  @override
  String get aiReasoningMedium => '中';

  @override
  String get aiReasoningHigh => '高';

  @override
  String get aiReasoningXhigh => '超高';

  @override
  String get aiReasoningMax => '最大';

  @override
  String get aiReasoningUltra => '极高';

  @override
  String get aiPermissions => '权限';

  @override
  String get aiPermissionRequest => '人工审批';

  @override
  String get aiPermissionAutomatic => '自动审批';

  @override
  String get aiPermissionAutomaticSummary => '由模型审核工具操作。';

  @override
  String get aiPermissionApprovalModel => '自动审批模型';

  @override
  String aiPermissionApprovalModelUsed(String model) {
    return '自动审批模型：$model';
  }

  @override
  String aiPermissionApprovalModelNotUsed(String model) {
    return '自动审批模型：$model（未调用）';
  }

  @override
  String get aiPermissionApprovalModelHelp =>
      '默认使用当前聊天模型。根据用户请求和操作内容审核工具调用，包括本机命令。应用规则禁止或模型未批准的操作不会执行，也不会转为人工审批。';

  @override
  String aiAuxiliaryModelUnavailable(String model) {
    return '不可用：$model';
  }

  @override
  String get aiPermissionCustom => '自定义审批';

  @override
  String get aiPermissionRequestSummary => '受限操作由你逐次确认。';

  @override
  String get aiPermissionCustomSummary => '按你设置的规则放行或询问。';

  @override
  String get aiPermissionRequestHelp =>
      '软件设置与公开 HTTPS 网页可直接访问。本地文件操作需要逐次确认，或在自定义审批中授权。每次确认仅适用于展示的操作。';

  @override
  String get aiPermissionNetwork => '允许联网';

  @override
  String get aiPermissionNetworkHelp => '允许访问网页，关闭后需请求批准。';

  @override
  String get aiPermissionFiles => '新添加文件夹的默认访问权限';

  @override
  String get aiPermissionFolderAccess => '文件夹权限';

  @override
  String get aiPermissionNone => '每次都请求批准';

  @override
  String get aiPermissionReadOnly => '仅允许读取';

  @override
  String get aiPermissionReadWrite => '允许读取和修改';

  @override
  String get aiPermissionFoldersHelp => '仅限已授权文件夹及其子文件夹，超出范围仍需批准。';

  @override
  String get aiPermissionFolders => '授权文件夹';

  @override
  String get aiPermissionNoFolders => '尚未添加文件夹，所有文件操作均需批准。';

  @override
  String get aiPermissionAddFolder => '添加文件夹';

  @override
  String get aiPermissionRemoveFolder => '移除授权';

  @override
  String get aiPermissionSessionHelp =>
      '审批模式和自定义规则随智能体保存，清空会话时重置。文件内容和命令输出可能发送至配置的模型服务。本机命令未使用系统沙箱，可访问文件、网络和设备。';

  @override
  String get aiAwaitingApproval => '等待批准';

  @override
  String get aiManualApprovalGranted => '人工审批通过';

  @override
  String get aiManualApprovalDenied => '人工审批拒绝';

  @override
  String get aiManualApprovalCancelled => '人工审批已取消';

  @override
  String get aiManualApprovalTimedOut => '人工审批超时';

  @override
  String get aiCustomApprovalGranted => '自定义审批通过';

  @override
  String get aiCustomApprovalNotGranted => '自定义规则未直接放行';

  @override
  String get aiPermissionReviewing => '正在自动审批';

  @override
  String get aiPermissionReviewApproved => '自动审批通过';

  @override
  String get aiPermissionReviewDenied => '自动审批拒绝';

  @override
  String get aiPermissionReviewFailed => '自动审批失败';

  @override
  String get aiPermissionReviewSkipped => '不符合自动审批条件';

  @override
  String get aiPermissionReviewCancelled => '自动审批已取消';

  @override
  String get aiToolDeviceState => '获取设备状态';

  @override
  String get aiToolDevicePage => '打开设备页面';

  @override
  String get aiToolDeviceScreen => '调整设备屏幕';

  @override
  String get aiToolDeviceAudio => '调整设备声音';

  @override
  String get aiToolDeviceHaptic => '调整设备振动';

  @override
  String get aiToolDeviceCamera => '拍摄照片';

  @override
  String get aiToolVoiceListening => '切换语音监听模式';

  @override
  String get aiToolAgentModels => '查看可用模型';

  @override
  String get aiToolTime => '读取当前时间';

  @override
  String get aiToolWeb => '访问网页';

  @override
  String get aiToolWebSearch => '搜索网页';

  @override
  String get aiToolList => '查看目录';

  @override
  String get aiToolRead => '读取文件';

  @override
  String get aiToolWrite => '写入文件';

  @override
  String get aiWritePreview => '批准前请核对文件内容';

  @override
  String get aiBefore => '修改前';

  @override
  String get aiAfter => '修改后';

  @override
  String get aiPermissionResolvedPath => '实际目标';

  @override
  String get aiPermissionFolderFailed => '无法打开文件夹选择器，请重试。';

  @override
  String get aiPermissionCommandNoApproval => '命令免审批';

  @override
  String get aiPermissionCommandNoApprovalHelp => '运行命令时不再请求批准。';

  @override
  String get aiPermissionFullFilesWarningTitle => '要允许访问所有文件吗？';

  @override
  String get aiPermissionAllowAllWarningTitle => '要允许全部权限吗？';

  @override
  String get aiPermissionAllowAllWarningDescription =>
      '开启后，AI 无需逐次询问即可运行非高危命令、访问本地文件和联网。这可能导致敏感信息泄露或本机文件被修改。高危操作仍将被直接拒绝。';

  @override
  String get aiPermissionFullFilesWarningDescription =>
      '开启后，可在系统权限范围内读取、创建、修改或删除任意本地文件，不再受授权文件夹限制。\n\n这可能导致重要文件丢失或敏感信息泄露。';

  @override
  String get aiPermissionCommandNoApprovalWarningTitle => '要开启命令免审批吗？';

  @override
  String get aiPermissionCommandNoApprovalWarningDescription =>
      '开启后，复杂脚本和检测到风险的命令也会直接运行，不再请求批准；明确禁止的命令仍会被拦截。\n\n命令及其子进程可能修改或删除文件、联网以及更改系统设置，造成数据丢失或泄露。';

  @override
  String get aiPermissionWarningFooter => '请仅在信任当前智能体时开启。你可以随时关闭此权限。';

  @override
  String get aiPermissionWarningConfirm => '确认开启';

  @override
  String get aiShowApiKey => '显示密钥';

  @override
  String get aiHideApiKey => '隐藏密钥';

  @override
  String get aiQuestionTitle => '需要你的回答';

  @override
  String get aiAwaitingUserInput => '正在等待你的回答';

  @override
  String get aiAskUser => '提问';

  @override
  String get aiQuestionAnswered => '已收到回答';

  @override
  String get aiQuestionCancelled => '已取消提问';

  @override
  String get aiQuestionAnswerDetails => '问题与回答';

  @override
  String get aiQuestionAnswerLabel => '回答';

  @override
  String get aiQuestionNote => '补充说明，或填写自己的答案';

  @override
  String get aiQuestionSubmit => '提交答案';

  @override
  String get aiQuestionCancel => '取消';

  @override
  String get aiQuestionChoose => '请选择一个选项，或填写自己的答案。';

  @override
  String get aiPermissionExecution => '允许运行本机命令';

  @override
  String get aiPermissionExecutionHelp => '允许在本机运行命令和程序。';

  @override
  String get aiPermissionFullFiles => '允许访问所有文件';

  @override
  String get aiPermissionAllowAll => '允许全部权限';

  @override
  String get aiPermissionAllowAllHelp => '自动允许 AI 执行除高危操作外的所有操作；高危操作仍将被直接拒绝。';

  @override
  String get aiPermissionFullFilesHelp => '允许访问本地文件，无需逐文件夹授权，仍受系统权限限制。';

  @override
  String get aiCommandNoticeTitle => '风险提示';

  @override
  String get aiCommandApprovalNotice => '命令不受沙箱限制；本次批准仅对该命令及其子进程有效。';

  @override
  String get aiCommandReason => '操作目的';

  @override
  String get aiCommandArguments => '命令参数';

  @override
  String get aiCommandDirectory => '工作目录';

  @override
  String get aiToolCommand => '运行本机命令';

  @override
  String get aiToolProcessRead => '读取进程输出';

  @override
  String get aiToolProcessInput => '发送进程输入';

  @override
  String get aiToolProcessStop => '停止进程';

  @override
  String get aiToolEnvironment => '检查运行环境';

  @override
  String get aiCommandSafetyTitle => '命令需要额外确认';

  @override
  String get aiCommandRiskForceDelete => '此命令包含强制或递归删除操作，可能永久删除文件。';

  @override
  String get aiCommandRiskDiscardChanges => '此命令可能丢弃本地文件修改。';

  @override
  String get aiCommandRiskDiskWrite => '此命令可能修改磁盘或分区，导致数据丢失。';

  @override
  String get aiCommandRiskOpaqueScript => '包含脚本或动态表达式，无法完整预判其行为。';

  @override
  String get aiCommandRiskWindowsLaunch => '此命令通过 Windows 应用或系统处理程序打开网址。';

  @override
  String get aiCommandRiskProtectedMetadata => '此命令涉及受保护的应用或仓库元数据。';

  @override
  String get aiCommandRulePrompt => '命令规则要求此次调用先获得批准。';

  @override
  String get aiCommandMatchedRules => '匹配规则';

  @override
  String get aiCommandPolicyForbidden => '命令被执行策略拦截。';

  @override
  String get aiCommandPolicyAutomaticDiskWrite => '命令涉及磁盘或分区操作，自动审批模式下不会执行。';

  @override
  String get aiCommandPolicyInvalidRules =>
      '无法读取或校验命令规则，命令未执行。请检查 command-rules.json。';

  @override
  String get aiCommandPolicyApprovalRequired => '此命令需要批准，尚未执行。';

  @override
  String get aiCommandPolicyChanged => '等待期间命令规则已变更，本次命令未执行，请重新提交并审核。';

  @override
  String aiCommandStarted(String target) {
    return '进程已启动 · $target';
  }

  @override
  String aiCommandFinished(String target) {
    return '命令已完成 · $target';
  }

  @override
  String aiCommandFailed(String target) {
    return '命令执行失败 · $target';
  }

  @override
  String aiCommandTimedOut(String target) {
    return '命令执行超时 · $target';
  }

  @override
  String aiProcessStoppedLabel(String target) {
    return '进程已停止 · $target';
  }

  @override
  String aiProcessOutputRead(String target) {
    return '已读取进程输出 · $target';
  }

  @override
  String get aiProcessRunningSummary => '进程仍在运行，尚未结束。';

  @override
  String aiProcessExitedSummary(int code) {
    return '进程已退出，退出码 $code。';
  }

  @override
  String get aiProcessTimedOutSummary => '执行超时，已请求终止进程。';

  @override
  String get aiProcessStoppedSummary => '进程已停止。';

  @override
  String get aiProcessStoppingSummary => '已请求停止，正在等待进程结束。';

  @override
  String get aiProcessInputSentSummary => '已发送进程输入。';

  @override
  String aiCommandStopping(String target) {
    return '正在停止进程 · $target';
  }

  @override
  String get aiCommandFull => '完整命令';

  @override
  String get aiServiceConfiguration => '模型服务配置';

  @override
  String get aiServiceConfigurationHelp => '单独备份服务与模型配置，导出文件包含明文 API 密钥，请妥善保管。';

  @override
  String get aiServiceConfigurationFileType => 'LilygoBox 模型服务配置（.json.zst）';

  @override
  String get aiServiceConfigurationImportTitle => '导入模型服务配置？';

  @override
  String get aiServiceConfigurationImportHelp =>
      '相同服务 ID 的配置和密钥将被更新，新服务将被添加，其他已有服务保留。';

  @override
  String get aiServiceConfigurationInvalid => '文件无效或不是受支持的模型服务配置。';

  @override
  String get aiAddedServicesHelp => '添加、编辑或删除模型服务。';

  @override
  String get aiWorkspaceTitle => '子智能体';

  @override
  String get aiWorkspaceDescription => '创建独立智能体，查看进度或继续对话。';

  @override
  String get aiWorkspaceCreate => '新建智能体';

  @override
  String get aiWorkspaceEmptyTitle => '还没有子智能体';

  @override
  String get aiWorkspaceEmptyDescription => '从这里创建智能体，也可以让主智能体创建下级。';

  @override
  String get aiWorkspaceTaskTitle => '智能体名称';

  @override
  String get aiWorkspaceTaskPrompt => '工作内容';

  @override
  String get aiWorkspaceCreateDescription => '使用当前服务与模型独立工作。';

  @override
  String get aiWorkspaceRunning => '进行中';

  @override
  String get aiWorkspaceCompleted => '已完成';

  @override
  String get aiWorkspaceNeedsApproval => '等待批准';

  @override
  String get aiWorkspaceNeedsAnswer => '等待回答';

  @override
  String get aiWorkspaceFailed => '执行失败';

  @override
  String get aiWorkspaceStopped => '已停止';

  @override
  String get aiWorkspaceIdle => '待开始';

  @override
  String get aiWorkspaceOpenMain => '返回主智能体';

  @override
  String get aiWorkspaceStop => '停止智能体';

  @override
  String get aiWorkspaceTaskRequired => '请填写工作内容。';

  @override
  String get aiWorkspaceSpawnAction => '创建子智能体';

  @override
  String get aiWorkspaceConfigureAction => '配置子智能体模型';

  @override
  String get aiAgentDetailResume => '恢复智能体';

  @override
  String get aiAgentDetailHistory => '读取智能体历史记录';

  @override
  String get aiAgentListed => '已查看子智能体';

  @override
  String get aiAgentWaited => '已结束等待子智能体';

  @override
  String get aiAgentCreated => '已创建子智能体';

  @override
  String get aiAgentResumed => '已恢复智能体';

  @override
  String get aiAgentHistoryRead => '已读取智能体历史记录';

  @override
  String get aiAgentConfigured => '已完成智能体配置操作';

  @override
  String get aiAgentRenameDone => '已完成重命名操作';

  @override
  String get aiAgentStopRequested => '已请求停止智能体';

  @override
  String get aiAgentDeleteDone => '已完成智能体删除操作';

  @override
  String get aiAgentConnected => '已连接智能体';

  @override
  String get aiAgentDisconnected => '已断开智能体连接';

  @override
  String get aiAgentReparented => '已调整上级智能体';

  @override
  String get aiAgentArranged => '已完成自动布局';

  @override
  String get aiAgentTopologyRead => '已读取智能体拓扑';

  @override
  String get aiAgentModelsListed => '已查看可用模型';

  @override
  String get aiAgentTransferred => '已移交管理权';

  @override
  String get aiAgentTransferUndone => '已撤销管理权移交';

  @override
  String get aiAgentNamed => '已完成首次自动命名';

  @override
  String get aiAgentSent => '已发送智能体消息';

  @override
  String get aiAgentSendMain => '已发送消息给主智能体';

  @override
  String get aiAgentSendChild => '已发送消息给子智能体';

  @override
  String get aiAgentReceivedMain => '收到主智能体消息';

  @override
  String get aiAgentReceivedChild => '收到子智能体消息';

  @override
  String get aiAgentReceivedOther => '收到智能体消息';

  @override
  String get aiAgentDetailDelivered => '已送达';

  @override
  String get aiAgentDetailQueued => '已排队';

  @override
  String get aiAgentDetailDuplicate => '重复消息，未再次投递';

  @override
  String get aiAgentDetailFailed => '发送失败';

  @override
  String get aiAgentDetailWaiting => '等待处理';

  @override
  String get aiAgentDetailDeleted => '已删除';

  @override
  String get aiAgentDetailUnavailable => '不可用';

  @override
  String get aiAgentDetailUnchanged => '未应用配置';

  @override
  String get aiAgentDetailApplied => '已应用配置';

  @override
  String get aiAgentDetailConflict => '名称已变更，未重命名';

  @override
  String get aiAgentDetailCursor => '起始消息索引 / 字符偏移';

  @override
  String get aiWorkspaceSendAction => '发送智能体消息';

  @override
  String get aiWorkspaceConnectAction => '连接智能体';

  @override
  String get aiWorkspaceDisconnectAction => '断开智能体连接';

  @override
  String get aiModelDiscoveryLoading => '正在读取模型列表…';

  @override
  String get aiModelDiscoveryCancel => '取消读取';

  @override
  String get aiModelDiscoveryEmpty => '服务未返回可用模型。';

  @override
  String get aiModelDiscoveryUnchanged => '没有新增模型，现有列表保持不变。';

  @override
  String get aiModelDiscoveryNewModels => '选择要添加的新模型';

  @override
  String get aiModelDiscoveryAdd => '添加所选模型';

  @override
  String get aiModelDiscoveryUpdate => '更新模型信息';

  @override
  String aiModelDiscoverySummary(int total, int added, int existing) {
    return '共读取 $total 个模型，新增 $added 个，已有 $existing 个。';
  }

  @override
  String get aiWorkspaceWaitAction => '等待子智能体';

  @override
  String get aiWorkspaceListAction => '查看子智能体';

  @override
  String get aiWorkspaceStopAction => '停止智能体';

  @override
  String get aiTopologyTitle => '智能体工作流';

  @override
  String get aiTopologyLoading => '正在加载智能体…';

  @override
  String get aiTopologyRestoring => '正在恢复智能体…';

  @override
  String get agentStorageTransferChecksumming => '正在校验数据完整性';

  @override
  String get aiTopologyRestoreFailed => '未能读取已保存的智能体。';

  @override
  String get aiTopologyDescription => '连接各级智能体，协同处理工作。';

  @override
  String get aiTopologyCreatePrimary => '创建主智能体';

  @override
  String get aiTopologyCreateChild => '添加子智能体';

  @override
  String get aiTopologyPrimary => '主智能体';

  @override
  String get aiTopologyPermanent => '子智能体';

  @override
  String get aiTopologyClosed => '已结束';

  @override
  String get aiTopologyRunInterrupted => '运行中断';

  @override
  String get aiTopologyOpen => '打开对话';

  @override
  String get aiRoleplayFileType => '角色卡文件（PNG、JSON、.tar.zst）';

  @override
  String get aiRoleplayCard => '角色卡';

  @override
  String get aiRoleplayCardSettings => '角色卡设定';

  @override
  String get aiRoleplaySaveSettings => '保存';

  @override
  String get aiRoleplayImport => '导入角色卡';

  @override
  String get aiSearchRoleplayCards => '搜索角色名或作者';

  @override
  String get aiNoRoleplayCards => '暂无角色卡';

  @override
  String get aiNoMatchingRoleplayCards => '没有匹配的角色卡';

  @override
  String aiRoleplayAuthor(String value) {
    return '作者：$value';
  }

  @override
  String aiRoleplayCardVersion(String value) {
    return '角色卡版本：$value';
  }

  @override
  String aiRoleplayFormatVersion(String value) {
    return '格式：V$value';
  }

  @override
  String aiRoleplayTags(String value) {
    return '标签：$value';
  }

  @override
  String get aiRoleplayCreatorNotes => '作者说明';

  @override
  String get aiRoleplayImportProfile => '角色设定';

  @override
  String get aiRoleplayImportProfileDetail => '身份、人物背景和性格';

  @override
  String get aiRoleplayImportWorldBook => '世界书';

  @override
  String aiRoleplayImportWorldBookDetail(int count) {
    return '$count 条设定 · 按关键词带入';
  }

  @override
  String get aiRoleplayImportAdvanced => '高级提示词';

  @override
  String get aiRoleplayImportAdvancedDetail => '卡片作者提供的角色扮演指引';

  @override
  String get aiRoleplayContentUnavailable => '当前没有已保存的内容';

  @override
  String get aiRoleplayNotInCard => '这张卡片未包含此内容';

  @override
  String get aiRoleplaySelectOpening => '选择故事开场';

  @override
  String get aiRoleplayStartStory => '开始剧情';

  @override
  String aiRoleplayOpeningPreview(String opening) {
    return '预览：$opening';
  }

  @override
  String get aiRoleplayRestartWarning => '开始剧情会清空当前智能体的全部聊天记录，且无法撤销。';

  @override
  String get aiRoleplayClearAndStart => '清空并开始';

  @override
  String aiRoleplayOpeningNumber(int number) {
    return '开场 $number';
  }

  @override
  String get aiRoleplayConfirmImport => '导入';

  @override
  String get aiRoleplayImportFailed => '无法导入角色卡。请选择有效的 PNG、JSON 或 .tar.zst 文件。';

  @override
  String aiRoleplayImportSkippedFiles(int count) {
    return '已跳过 $count 个无法读取的文件。';
  }

  @override
  String get aiRoleplayCardActive => '角色卡已启用';

  @override
  String get aiRoleplayCardPaused => '角色卡已暂停';

  @override
  String get aiRoleplayEnableCard => '启用角色卡';

  @override
  String get aiRoleplayPlayer => '访客';

  @override
  String get aiRoleplayTemplateOptional => '角色卡模板（可选）';

  @override
  String get aiRoleplayTemplateHelp => '角色的身份、性格与背景。';

  @override
  String get aiRoleplayNoCard => '不使用角色卡';

  @override
  String get aiRoleplayNoCardSummary => '使用默认设定，保留聊天记录。';

  @override
  String get aiRoleplayLibraryDelete => '从卡库删除';

  @override
  String get aiRoleplayLibraryViewDetails => '查看详情';

  @override
  String get aiRoleplayLibraryTitle => '角色卡库';

  @override
  String get aiRoleplayLibraryDescription => '管理智能体可以使用的角色卡。';

  @override
  String get aiRoleplayLibraryAddedTitle => '已导入的角色卡';

  @override
  String get aiRoleplayLibraryAddedDescription =>
      'SillyTavern 角色卡 · PNG / JSON';

  @override
  String get aiRoleplayPackageTitle => '角色卡包';

  @override
  String get aiRoleplayPackageDescription =>
      '支持导入 PNG、JSON 或 .tar.zst 文件，并将所选角色卡导出为 .tar.zst 卡片包。';

  @override
  String get aiRoleplayPackageFileType => '角色卡包（.tar.zst）';

  @override
  String get aiRoleplayPackageExport => '导出卡片包';

  @override
  String get aiRoleplayPackageImport => '导入卡片';

  @override
  String get aiRoleplayPackageSelectExport => '选择要放入卡片包的角色卡。';

  @override
  String aiRoleplayPackageSummary(int total, int added, int duplicates) {
    return '共 $total 张，新增 $added 张，重复 $duplicates 张';
  }

  @override
  String aiRoleplayPackageImportSelected(int count) {
    return '导入所选（$count）';
  }

  @override
  String aiRoleplayPackageExportSelected(int count) {
    return '导出所选（$count）';
  }

  @override
  String aiRoleplayPackageImported(int count) {
    return '已导入 $count 张角色卡。';
  }

  @override
  String aiRoleplayPackageExported(int count) {
    return '已导出 $count 张角色卡。';
  }

  @override
  String get aiRoleplayPackageExportFailed => '无法导出角色卡包。';

  @override
  String get aiRoleplayLibraryEmpty => '导入 SillyTavern 的 PNG 或 JSON 角色卡即可开始使用。';

  @override
  String get aiRoleplayLibraryUnavailable => '角色卡库暂时不可用，请稍后重试。';

  @override
  String aiRoleplayLibraryBoundCount(int count) {
    return '已绑定 $count 个智能体';
  }

  @override
  String aiRoleplayLibraryDeleteTitle(String name) {
    return '从卡库删除「$name」？';
  }

  @override
  String aiRoleplayLibraryDeleteBoundTitle(String name, int count) {
    return '删除「$name」并解绑 $count 个智能体？';
  }

  @override
  String get aiRoleplayLibraryDeleteWarning => '聊天记录和原始 PNG 或 JSON 文件都会保留。';

  @override
  String get aiRoleplayLibraryDeleteBoundWarning =>
      '删除后，以下智能体将恢复默认设定，聊天记录和原始 PNG 或 JSON 文件都会保留。';

  @override
  String aiRoleplayLibraryCardsToDelete(int count) {
    return '将删除的角色卡（$count）';
  }

  @override
  String aiRoleplayLibraryAgentsToUnbind(int count) {
    return '将解绑的智能体（$count）';
  }

  @override
  String get aiRoleplayLibraryDeleteAndUnbind => '删除并解绑';

  @override
  String aiRoleplayLibraryRecycledAgent(String name) {
    return '$name（回收站）';
  }

  @override
  String get aiRoleplayLibraryBusyTitle => '这张角色卡正在使用中';

  @override
  String get aiRoleplayLibraryBusyDetail => '请等待以下智能体结束运行，或停止运行后再试。';

  @override
  String get aiRoleplayLibraryChanged => '卡片的绑定情况已变化，请重新查看受影响的智能体后再确认。';

  @override
  String get aiRoleplayCardDetailsSummary => '查看角色卡详情。';

  @override
  String get aiRoleplayOpeningOptional => '开场白（可选）';

  @override
  String get aiRoleplayOpeningHelp => '角色在对话中的第一条消息。';

  @override
  String get aiRoleplayManualOpening => '手动开场';

  @override
  String get aiRoleplayManualOpeningSummary => '不发送卡片开场白，由你先发消息。';

  @override
  String get aiRoleplayUseOpening => '使用此开场白';

  @override
  String get aiRoleplayOptionalTask => '工作内容（可选）';

  @override
  String get aiRoleplayOptionalTaskHelp => '留空时只打开对话，不自动发送消息。';

  @override
  String get aiTopologyWorkflowActions => '工作流';

  @override
  String get aiTopologyInspect => '查看执行记录';

  @override
  String get aiTopologyBack => '返回智能体工作流';

  @override
  String get aiTopologyCopyWorkflow => '复制智能体工作流';

  @override
  String get aiTopologyPasteAgent => '粘贴智能体';

  @override
  String get aiTopologyPasteWorkflow => '粘贴智能体工作流';

  @override
  String get aiTopologyDuplicate => '复制智能体';

  @override
  String get aiTopologyRenameHelp => '用于在画布和对话中识别智能体，支持换行。';

  @override
  String get aiTopologyFirstAutoName => '首次自动命名';

  @override
  String get aiTopologyFirstAutoNameHelp => '根据首次对话内容自动生成名称。';

  @override
  String get aiTopologyTaskContentRequired => '请填写工作内容。';

  @override
  String get aiTopologyModelHelp => '选择此智能体使用的服务和模型。';

  @override
  String get aiTopologyPermissionsHelp => '设置此智能体可执行的操作范围。';

  @override
  String get aiTopologyTaskHelp => '填写工作目标和必要信息，创建后开始执行。';

  @override
  String get aiTopologyParentLabel => '上级智能体';

  @override
  String get aiTopologyBringToFront => '置于顶层';

  @override
  String get aiTopologyRename => '重命名';

  @override
  String get aiTopologyMakeRootTitle => '将此智能体设为主智能体？';

  @override
  String aiTopologyMakeRootHelp(String task) {
    return '“$task”将变为主智能体，并断开与原智能体组的连接。聊天、下级智能体及子树内部连接会保留。';
  }

  @override
  String get aiTopologyMergeTitle => '调整智能体归属？';

  @override
  String aiTopologyMergeRootHelp(String task, String parent) {
    return '主智能体“$task”将变为子智能体，归属到“$parent”下面。原有下级、聊天和内部连接会保留；与其他分支的沟通连接将断开。';
  }

  @override
  String aiTopologyMergeChildHelp(String task, String parent) {
    return '“$task”及其下级将断开原上级，改为归属到“$parent”下面。原智能体组的其他智能体保持不变，聊天和内部连接会保留；跨分支的沟通连接将断开。';
  }

  @override
  String get aiTopologyMergeConfirm => '确认并连接';

  @override
  String get aiTopologyConnectSelected => '连接所选智能体';

  @override
  String get aiTopologyMakeRoot => '拆为独立工作流';

  @override
  String get aiTopologyMakeWorkflowMain => '设为本工作流的主智能体';

  @override
  String get aiTopologyMakeChild => '更换直属上级';

  @override
  String get aiTopologyChooseParent => '选择上级智能体';

  @override
  String get aiTopologyChooseParentHelp =>
      '选择用于任务委派与布局的上级。此智能体及其下级将成为子智能体，聊天和通信连接会保留。';

  @override
  String get aiTopologyAutoLayout => '自动布局';

  @override
  String get aiTopologyReset => '重置视图';

  @override
  String get aiTopologyZoomIn => '放大';

  @override
  String get aiTopologyZoomOut => '缩小';

  @override
  String get aiTopologyNewPrimaryHelp => '创建独立智能体树的起点，各级子智能体均可继续分派。';

  @override
  String get aiTopologyNewChildHelp => '保留独立对话，也可继续分派下一级智能体。';

  @override
  String get aiTopologyEmptyHelp => '创建主智能体开始工作流，每条相互连通的工作流只能有一个主智能体。';

  @override
  String get aiTopologyDelete => '删除智能体';

  @override
  String get aiTopologyNoParent => '请先选择一个主智能体或子智能体。';

  @override
  String get aiTopologyModel => '执行模型';

  @override
  String get aiWorkspaceDeleteAction => '删除子智能体';

  @override
  String aiTopologyMessageFrom(String title) {
    return '来自智能体：$title';
  }

  @override
  String aiTopologyMessageFromMain(String title) {
    return '来自主智能体：$title';
  }

  @override
  String aiTopologyMessageFromChild(String title) {
    return '来自子智能体：$title';
  }

  @override
  String aiAgentIdValue(String id) {
    return '智能体 ID：$id';
  }

  @override
  String aiAgentModelServiceValue(String value) {
    return '模型服务：$value';
  }

  @override
  String get aiTopologyTaskId => '智能体 ID';

  @override
  String get aiTopologyCopyId => '复制智能体 ID';

  @override
  String get aiTopologyCanvasBackground => '画布背景';

  @override
  String get aiTopologyCanvasDots => '点阵';

  @override
  String get aiTopologyCanvasGrid => '网格';

  @override
  String get aiTopologyCanvasPlain => '纯色';

  @override
  String get aiTopologyStopSelected => '停止所选智能体';

  @override
  String get aiTopologyDeleteSelected => '删除所选智能体';

  @override
  String get aiTopologyDisconnect => '断开连接';

  @override
  String get aiTopologyDisconnectSelected => '断开所选连接';

  @override
  String get aiTopologySelectAll => '全选智能体';

  @override
  String get aiTopologyClearSelection => '取消选择';

  @override
  String get aiTopologyConnectHint => '拖动连接点连接智能体；跨智能体树时需先确认合并。';

  @override
  String get aiTopologyInvalidConnection => '无法连接：请选择有效智能体，且不能形成循环。';

  @override
  String aiTopologySelectedCount(int count) {
    return '已选 $count 项';
  }

  @override
  String get aiTopologySelectionHelp =>
      '左键框选 · Ctrl／Shift＋单击多选 · 右键拖动平移 · 滚轮上下移动 · Shift＋滚轮左右移动 · Ctrl＋滚轮缩放';

  @override
  String get aiTopologyShortcutsHelp =>
      '左键单击：选中卡片或连线\n左键拖动空白：框选卡片与连线\nCtrl／Shift＋单击或框选：追加选择\n双击卡片：打开对话\n拖动卡片：调整位置\n拖动连接点：连接智能体\n右键拖动／中键拖动／空格＋左键拖动：平移画布\n滚轮：上下移动画布\nShift＋滚轮：左右移动画布\nCtrl＋滚轮：缩放画布\nCtrl＋A：全选\nCtrl＋C／Ctrl＋V：复制／粘贴卡片\nCtrl＋Z：撤销\nCtrl＋Y 或 Ctrl＋Shift＋Z：重做\nDelete／Backspace：删除选中卡片或断开选中连线\nEsc：取消选择或连接';

  @override
  String get aiTopologyDisconnectTitle => '断开连接？';

  @override
  String get aiTopologyDisconnectHelp =>
      '断开所选连接。通信连线不改变身份；断开委派关系后，该分支的起点成为主智能体。工作内容与聊天记录会保留。';

  @override
  String get aiProcessingSpeed => '处理速度';

  @override
  String get aiProcessingSpeedStandard => '标准';

  @override
  String get aiProcessingSpeedFast => '快速';

  @override
  String get aiProcessingSpeedUltra => '超快速';

  @override
  String get aiProcessingSpeedCost => '快速与超快速通常费用更高';

  @override
  String get agentStorageScopeHint => '按完整 ID 区分智能体；下方显示完整名称和 ID。';

  @override
  String get agentStorageBackupTitle => '导入与导出';

  @override
  String get agentStorageManageHint => '搜索、添加和编辑当前范围内的长期记忆。';

  @override
  String get agentStorageDevice => '此设备';

  @override
  String get agentStorageDeviceHint => '管理保存在此设备上的聊天、记忆与智能体工作流。';

  @override
  String get agentStorageManageAction => '管理';

  @override
  String get agentStorageCleanAction => '立即清理';

  @override
  String get agentStorageBackupHint => '导入或导出工作流、智能体、聊天记录与长期记忆数据。';

  @override
  String get agentStorageMemoryCategory => '长期记忆';

  @override
  String get agentStorageOtherCategory => '索引与数据库空间';

  @override
  String get agentStorageTitle => '存储';

  @override
  String get agentStorageDescription => '管理聊天记录、长期记忆和可迁移的数据备份。';

  @override
  String get agentStorageMemoryScopeHint =>
      '选择要管理长期记忆的智能体，下方记忆与自动记忆设置仅对该智能体生效。';

  @override
  String get agentStorageScope => '长期记忆归属';

  @override
  String get agentStorageContextScope => '聊天记录与上下文归属';

  @override
  String get agentStorageMemories => '长期记忆';

  @override
  String get agentStorageContextTitle => '聊天记录与上下文';

  @override
  String get agentStorageContextManageHint => '管理聊天上下文、压缩摘要和上下文缓存。';

  @override
  String get agentStorageRecords => '聊天与工作流';

  @override
  String get agentStorageAdd => '添加记忆';

  @override
  String get agentStorageManageContext => '管理聊天记录与上下文';

  @override
  String get agentStorageManage => '管理长期记忆';

  @override
  String get agentStorageImport => '导入数据包';

  @override
  String get agentStorageExportMemory => '导出长期记忆包';

  @override
  String get agentStorageImportMemory => '导入长期记忆包';

  @override
  String get agentStorageExportAgent => '导出智能体包';

  @override
  String get agentStorageExportBranch => '导出智能体分支';

  @override
  String get agentStorageExportChat => '导出聊天记录与上下文包';

  @override
  String get agentStorageExportWorkflow => '导出智能体工作流';

  @override
  String get agentStorageExportAll => '备份全部智能体数据';

  @override
  String get agentStorageDeleteChat => '删除聊天记录与上下文';

  @override
  String get agentStorageDeleteChatHint => '删除此智能体的聊天记录和上下文摘要？已保存的长期记忆会保留。';

  @override
  String get agentStorageDeleteMemoryHint => '删除这条记忆？原始聊天记录不会被删除。';

  @override
  String get agentStorageEmpty => '暂无已保存的记忆。';

  @override
  String get agentStorageMemoriesLoading => '正在加载长期记忆…';

  @override
  String get agentStorageContent => '记忆内容';

  @override
  String get agentStorageSource => '来源';

  @override
  String get agentStorageImportPreview => '导入预览';

  @override
  String get agentStorageImportHint =>
      '智能体会使用新 ID。长期记忆将合并到选定范围，完全重复的条目跳过。导入权限重置，不恢复任何运行操作。';

  @override
  String get agentStorageSuccess => '操作完成';

  @override
  String agentStorageCompactResult(int before, int after) {
    return '上下文压缩完成：$before → $after token（估算）。';
  }

  @override
  String get agentStorageCompactTooShort => '当前聊天记录较少，暂无需要压缩的上下文。';

  @override
  String get agentStorageCompactUnavailable => '请先配置可用的模型服务后再压缩。';

  @override
  String get aiContextCompactionBusy => '上下文压缩已在进行中。';

  @override
  String get agentStorageCompactCancelled => '上下文压缩已取消。';

  @override
  String get agentStorageCompactUnchanged => '本次未生成有效摘要，上下文保持不变。';

  @override
  String get agentStorageCompactFailed => '上下文压缩失败，请检查模型服务后重试。';

  @override
  String get aiCacheHit => '缓存命中';

  @override
  String get aiContextUsed => '上下文已用';

  @override
  String get aiMetricDetailsHint => '点击查看详情';

  @override
  String get aiMetricMoreActionsHint => '左键查看详情，右键更多操作';

  @override
  String get aiMemoryMetricHint => '左键查看详情，右键管理记忆';

  @override
  String get aiCacheUsageDetails => '缓存使用详情';

  @override
  String get aiCacheNotReported => '暂无数据';

  @override
  String get aiCacheNotReportedHint => '当前对话尚未收到此模型的缓存用量统计。';

  @override
  String get aiContextUsageDetails => '上下文使用详情';

  @override
  String get aiContextChatHistory => '对话历史';

  @override
  String get aiContextSummaryUsage => '压缩摘要';

  @override
  String get aiCacheInputTokens => '输入 token';

  @override
  String get aiCacheCachedTokens => '缓存输入 token';

  @override
  String get aiCacheUncachedTokens => '未缓存输入 token';

  @override
  String get aiCacheOutputTokens => '输出 token';

  @override
  String aiMetricTokenCount(int count) {
    return '$count token';
  }

  @override
  String get aiContextBudgetUsage => '估算使用量';

  @override
  String get aiContextCompactionThreshold => '自动压缩阈值';

  @override
  String get aiContextLastCompaction => '上次压缩';

  @override
  String get aiManualCompaction => '手动压缩上下文';

  @override
  String get aiAutoCompactionCompleted => '已完成自动压缩上下文';

  @override
  String get aiAutoCompaction => '自动压缩上下文';

  @override
  String get aiPermissionReviewNoReason => '自动审批模型拒绝了操作，但没有说明原因。';

  @override
  String get aiPermissionReviewProtectedTarget => '目标受应用策略保护，操作未送审。';

  @override
  String get aiPermissionReviewNoAuthorization => '该操作没有有效的用户授权，未送审。';

  @override
  String get aiPermissionReviewDelegationExpired =>
      '委派授权已失效，操作未送审。请重新委派任务或重新授权。';

  @override
  String get aiPermissionReviewEvidenceTooLarge => '操作详情超出审批大小限制，未送审。';

  @override
  String get aiPermissionReviewImageUnsupported =>
      '自动审批模型仅支持文本，无法审查用户图片。请切换到支持图片的审批模型。';

  @override
  String get aiPermissionReviewModelUnavailable => '自动审批模型不可用，请检查服务配置和 API 密钥。';

  @override
  String get aiPermissionReviewInvalidResponse => '未收到有效的自动审批决定。';

  @override
  String get aiPermissionReviewUnexpectedToolCalls => '自动审批模型返回了工具调用，没有给出审批决定。';

  @override
  String get aiPermissionReviewEmptyDecision => '自动审批响应中没有审批决定。';

  @override
  String get aiPermissionReviewDecisionFormat => '自动审批模型返回的决定不符合预期格式。';

  @override
  String get aiPermissionReviewInvalidServiceResponse => '自动审批服务返回了无法解析的响应。';

  @override
  String get aiPermissionReviewIncompleteResponse => '自动审批模型未完整返回审批决定。';

  @override
  String get aiPermissionReviewOutputLimit => '自动审批模型达到输出 token 上限，未能完整返回决定。';

  @override
  String get aiPermissionReviewTimedOut => '自动审批模型未在时限内返回结果。';

  @override
  String get aiPermissionReviewServiceError => '自动审批模型服务出错。';

  @override
  String aiAutoCompactionModel(String model) {
    return '自动压缩模型：$model';
  }

  @override
  String aiMemoryConsolidationModel(String model) {
    return '整理记忆模型：$model';
  }

  @override
  String aiManualCompactionModel(String model) {
    return '手动压缩模型：$model';
  }

  @override
  String aiCompactionDuration(String seconds) {
    return '耗时 $seconds 秒';
  }

  @override
  String aiCompactionTokenChange(int before, int after) {
    return '估算 token 数：$before → $after';
  }

  @override
  String get aiCompactionUnchanged => '上下文未改变';

  @override
  String get aiCompactionFailed => '上下文压缩失败';

  @override
  String get aiCompactionOutputLimitReached =>
      '模型达到输出 token 上限，未能完整生成摘要。若启用了思考，可尝试降低思考强度或更换压缩模型。';

  @override
  String get aiCompactionReasoningOnly =>
      '模型只返回了思考内容，没有给出摘要。服务未报告达到输出上限。可尝试降低压缩模型的思考强度或更换模型。';

  @override
  String get aiCompactionEmptySummary => '模型返回的摘要为空。';

  @override
  String get aiCompactionUnexpectedToolCall => '模型尝试调用工具，没有按要求返回摘要。';

  @override
  String get aiCompactionFiltered => '模型服务过滤了摘要输出。';

  @override
  String get aiCompactionNoTokenSavings => '摘要未减少估算 token 数，已保留原上下文。';

  @override
  String get aiCompactionNoRecordedReason => '这次压缩没有记录具体原因。';

  @override
  String aiModelFinishReason(String reason) {
    return '模型结束原因：$reason';
  }

  @override
  String aiCompactionProviderCode(String code) {
    return '服务错误码：$code';
  }

  @override
  String aiModelOutputLimit(int limit) {
    return '请求的输出上限：$limit token';
  }

  @override
  String aiModelOutputUsage(int used, int limit) {
    return '模型报告的输出量：$used token（请求上限：$limit）';
  }

  @override
  String get aiCompactionCancelledStatus => '已取消';

  @override
  String get aiContextNoCompaction => '暂无记录';

  @override
  String get aiContextCompacting => '正在压缩上下文…';

  @override
  String get aiCancelCompaction => '取消压缩';

  @override
  String get aiCompactionCancelHint => '右键可取消压缩';

  @override
  String get agentStorageCleanFailed => '清理失败，请稍后重试。';

  @override
  String get agentStorageCleanNothing => '暂无需要清理的数据。';

  @override
  String agentStorageCleanResult(int count, String size) {
    return '已清理 $count 项残留数据，释放 $size 空间。';
  }

  @override
  String agentStorageCleanSpaceResult(String size) {
    return '整理完成，释放 $size 空间。';
  }

  @override
  String get agentStoragePackageType => 'LilygoBox 数据包（.tar.zst）';

  @override
  String get agentStorageCompact => '压缩上下文';

  @override
  String agentStorageUpdatedCount(int count) {
    return '更新 $count 条';
  }

  @override
  String agentStorageMergedCount(int count) {
    return '合并 $count 组';
  }

  @override
  String agentStorageSearchCount(int count) {
    return '补查 $count 次';
  }

  @override
  String agentStorageReturnedCount(int count) {
    return '读取 $count 条';
  }

  @override
  String get agentStorageReadMore => '继续读取记忆';

  @override
  String get agentStorageActiveSearch => '主动搜索记忆';

  @override
  String get agentStorageContinueSearch => '检索当前任务记忆';

  @override
  String get agentStorageRetrieving => '检索记忆';

  @override
  String agentStorageAddedCount(int count) {
    return '新增 $count 条';
  }

  @override
  String get agentStorageUnchanged => '无变更';

  @override
  String get agentStorageAddedEntries => '新增记忆';

  @override
  String get agentStorageUpdatedEntries => '更新记忆';

  @override
  String get agentStorageDeletedEntries => '已删除的记忆';

  @override
  String get agentStorageOldContent => '原内容';

  @override
  String get agentStorageNewContent => '新内容';

  @override
  String get agentStorageSavedLabel => '记忆已保存';

  @override
  String get agentStorageDeletedLabel => '记忆已删除';

  @override
  String agentStorageUsedCount(int count) {
    return '采用 $count 条';
  }

  @override
  String get agentStorageNoMatches => '未命中';

  @override
  String agentStorageMatches(int count) {
    return '命中 $count 条';
  }

  @override
  String get agentStorageSaving => '保存记忆';

  @override
  String get agentStorageDeleting => '删除记忆';

  @override
  String get agentStorageMemoryEnabled => '每轮都检索记忆';

  @override
  String get agentStorageMemoryHint =>
      '每轮对话前自动读取相关记忆辅助回答；关闭后仍可由你主动让智能体搜索、保存或删除记忆。';

  @override
  String get agentStorageUsage => '本地存储占用';

  @override
  String get agentStorageSpeechCategory => '语音模型';

  @override
  String get agentStorageUsageLoading => '正在加载本地存储占用…';

  @override
  String get agentStorageSearch => '搜索记忆';

  @override
  String get agentStorageNoAgent => '请先选择智能体。';

  @override
  String get agentStorageBusy => '导入或删除数据前，请先停止相关智能体。';

  @override
  String get agentMemoryDuplicate => '内容相同，跳过';

  @override
  String get agentMemoryConflict => '同一记忆存在不同版本';

  @override
  String get agentMemoryNew => '新增记忆';

  @override
  String get agentMemorySkip => '跳过';

  @override
  String get agentMemoryBoth => '保留两份';

  @override
  String get agentMemoryReplace => '替换已有';

  @override
  String get agentMemoryIncoming => '导入内容（可编辑）';

  @override
  String get agentMemoryExisting => '已有内容';

  @override
  String get agentMemoryReview => '检查记忆条目';

  @override
  String get agentStorageEditMemory => '编辑';

  @override
  String get agentStorageCopyMemoryId => '复制记忆 ID';

  @override
  String get cardSelect => '选定';

  @override
  String get cardDeselect => '取消选定';

  @override
  String settingsDeleteSelected(int count) {
    return '删除选中（$count）';
  }

  @override
  String get aiDeleteServicesMessage => '删除选中的模型服务及其本机密钥？已有聊天记录会保留。';

  @override
  String get cardSelectAll => '全选';

  @override
  String get agentStorageMemoryIdLabel => '记忆 ID：';

  @override
  String agentStorageMemoryId(String id) {
    return '记忆 ID：$id';
  }

  @override
  String get agentStorageClean => '清理存储空间';

  @override
  String get agentStorageCleanHint => '立即清理残留文件，释放存储空间。聊天、记忆和回收站内容会保留。';

  @override
  String get agentStorageContextBudget => '上下文预算';

  @override
  String get agentStorageContextHint =>
      '预算 × 百分比 = 自动压缩阈值。回车或离开输入框后保存；预算需参考服务商模型容量，并为完整请求预留空间。';

  @override
  String get agentStorageArchived => '已归档范围';

  @override
  String get agentStorageFailure => '操作失败，请检查文件或存储权限。';

  @override
  String get agentStorageImportAgentsRunning => '当前有智能体正在运行，请先停止运行后再导入。';

  @override
  String get agentStorageSensitiveHint =>
      '数据包包含所选聊天记录、上下文或长期记忆原文，不包含 API 密钥。请妥善保管。';

  @override
  String aiServiceRequiredLabel(String label) {
    return '$label（必填）';
  }

  @override
  String get aiServiceNameRequired => '请填写服务名称。';

  @override
  String get aiServiceAddressRequired => '请填写 API 地址。';

  @override
  String get aiServiceAddressInvalidHint =>
      '请输入有效的 HTTP 或 HTTPS 地址，例如 https://api.example.com/v1；不能包含账号密码、查询参数或 # 片段。';

  @override
  String get aiServiceKeyRequiredHint => '请填写 API 密钥；更换服务商或地址来源后需要新密钥。';

  @override
  String get aiServiceModelsRequiredHint => '请至少填写一个模型 ID。';

  @override
  String get aiTopologyModelsRequired => '请选择执行模型，并为所有未跟随聊天模型的辅助功能选择可用模型。';

  @override
  String agentStorageTokens(int count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    return '当前上下文用量：约 $countString token';
  }

  @override
  String get agentStorageExportTab => '导出数据';

  @override
  String get agentStorageImportAgents => '导入数据';

  @override
  String get agentStorageImportTab => '导入数据';

  @override
  String get agentStoragePackageKind => '导出内容';

  @override
  String get agentStoragePackageKindHint => '选择要包含的内容，导出为一个 .tar.zst 文件。';

  @override
  String get agentStorageMemoryPackage => '长期记忆包';

  @override
  String get agentStorageChatPackage => '聊天记录与上下文包';

  @override
  String get agentStorageAgentPackage => '智能体包';

  @override
  String get agentStorageWorkflowPackage => '工作流包';

  @override
  String get agentStorageBackupPackage => '完整数据包';

  @override
  String get agentStorageMemoryPackageHint => '只导出所选智能体的长期记忆，可导入另一个智能体。';

  @override
  String get agentStorageChatPackageHint =>
      '导出所选智能体的聊天记录、用时和附件，以及模型、上下文压缩与审批设置。不包含长期记忆。';

  @override
  String get agentStorageAgentPackageHint =>
      '导出一个智能体的名称、模型选择、审批设置、聊天记录、上下文、长期记忆和附件。可选择包含下级智能体。';

  @override
  String get agentStorageWorkflowPackageHint =>
      '导出整个工作流的智能体及其模型选择、审批设置、聊天记录、上下文、长期记忆和附件，以及连接和画布布局。';

  @override
  String get agentStorageBackupPackageHint => '包含智能体工作流和回收站中的聊天记录、附件及记忆。';

  @override
  String get agentStorageIncludeChildren => '同时包含下级智能体';

  @override
  String get agentStorageIncludeChildrenDescription =>
      '开启后，导出的完整数据包也会包含该智能体所有层级的下级智能体。';

  @override
  String get agentStorageChooseAgent => '请选择要导出的智能体';

  @override
  String get agentStorageNoExportAgents => '暂无可导出的智能体';

  @override
  String get agentStorageNoManagedAgents => '暂无可管理的智能体';

  @override
  String get agentStorageNoExportWorkflow => '暂无可导出的智能体工作流';

  @override
  String get agentStorageMemoryDestination => '长期记忆导入到哪里';

  @override
  String get agentStorageMemoryDestinationHint => '选择已有智能体，或新建主智能体来保存这些长期记忆。';

  @override
  String get agentStorageExportTarget => '导出对象';

  @override
  String get agentStorageExportTargetHint => '先选择智能体或智能体工作流，再设置导出内容。';

  @override
  String get agentStorageChooseExportTarget => '请选择导出对象';

  @override
  String get agentStorageAgentTarget => '智能体';

  @override
  String get agentStorageIncludeArchived => '包含回收站中的智能体';

  @override
  String get agentRecycleSearch => '搜索智能体';

  @override
  String get agentRecycleBin => '回收站';

  @override
  String get agentRecycleHint => '已删除的智能体可在这里还原或永久删除。';

  @override
  String get agentRecycleRetention => '自动删除';

  @override
  String get agentRecycleDays7 => '删除 7 天后';

  @override
  String get agentRecycleDays30 => '删除 30 天后';

  @override
  String get agentRecycleDays90 => '删除 90 天后';

  @override
  String get agentRecycleNever => '不自动删除';

  @override
  String get agentRecycleEmpty => '回收站为空';

  @override
  String get agentRecycleRestore => '还原';

  @override
  String get agentRecycleRestoring => '正在还原智能体…';

  @override
  String get agentRecycleRestoreFailed => '还原失败，可在回收站重试。';

  @override
  String get agentRecycleDelete => '永久删除';

  @override
  String get agentRecycleRestoreAll => '全部还原';

  @override
  String agentRecycleRestoreAllConfirm(int count) {
    return '还原回收站中的全部 $count 个智能体？';
  }

  @override
  String get agentRecycleEmptyAction => '全部清空';

  @override
  String get agentRecycleDeleteHint => '聊天记录、附件和记忆将被永久删除，此操作无法撤销。';

  @override
  String get agentRecycleRestoreHint =>
      '保留原来的 ID、聊天记录和记忆。若原上级已不存在，将还原为主智能体；权限需重新确认。软件关闭期间到期的数据会在下次启动时清理。';

  @override
  String get agentRecycleDeletedAt => '删除时间';

  @override
  String get agentRecycleExpiresAt => '自动删除时间';

  @override
  String get agentRecycleRetentionConfirm => '更改保留时间后，已到期的智能体会被永久删除。是否继续？';

  @override
  String get agentTopologyHintSelectAll => 'Ctrl + A · 全选智能体和连接';

  @override
  String get agentTopologyHintCopy => 'Ctrl + C · 复制智能体或工作流';

  @override
  String get agentTopologyHintPaste => 'Ctrl + V · 粘贴智能体或工作流';

  @override
  String get agentTopologyHintUndo => 'Ctrl + Z · 撤销';

  @override
  String get agentTopologyHintRedo => 'Ctrl + Y · 重做';

  @override
  String get agentTopologyHintDelete => 'Delete · 删除选中内容';

  @override
  String get agentTopologyHintEscape => 'Esc · 取消选择或连接';

  @override
  String get agentTopologyHintBoxSelect => '左键拖动 · 框选智能体和连接';

  @override
  String get agentTopologyHintPan => '滚轮 / Shift + 滚轮 · 移动画布';

  @override
  String get agentTopologyHintZoom => 'Ctrl + 滚轮 · 缩放画布';

  @override
  String get agentStorageWorkflowCategory => '工作流';

  @override
  String get agentStorageContextUsage => '当前上下文';

  @override
  String get agentStorageContextUsageHint =>
      '当前聊天历史的本地估算，不含完整请求中的系统指令、工具定义和检索记忆。';

  @override
  String get agentStorageContextInvalid => '请输入大于 0 的整数。';

  @override
  String get agentStorageCompactHint => '总结较早的对话供后续请求使用，原始聊天记录和附件保留。';

  @override
  String get agentStorageCompactionModel => '压缩上下文模型';

  @override
  String get agentStorageCompactionModelHint =>
      '用于自动和手动压缩上下文。默认使用当前聊天模型及其思考强度。';

  @override
  String get agentStorageMemoryModel => '整理记忆模型';

  @override
  String get agentStorageMemoryModelHint =>
      '用于每轮对话后检查并整理长期记忆。默认使用当前聊天模型及其思考强度。';

  @override
  String get agentStorageCompactNow => '立即压缩';

  @override
  String get agentStorageChatDataTitle => '聊天记录与上下文';

  @override
  String get agentStorageContextPercent => '压缩触发百分比';

  @override
  String agentStorageContextTriggerTokens(int count) {
    return '自动压缩阈值：$count token（估算）';
  }

  @override
  String get agentStorageContextPercentInvalid => '百分比请输入 1–100 的整数。';

  @override
  String get agentStorageContextPercentWarning =>
      '百分比过高可能没有足够余量处理新消息、工具和回复；不建议等到窗口填满才压缩。';

  @override
  String get agentTopologyZoomPercentage => '缩放百分比';

  @override
  String get agentTopologyControlHints =>
      'Ctrl + A 全选 · Ctrl + C 复制 · Ctrl + V 粘贴 · Ctrl + Z 撤销 · Ctrl + Y 重做 · Ctrl + 滚轮 缩放';

  @override
  String get agentTopologyShiftHints =>
      'Shift + 滚轮 横向移动 · Shift + 单击 / 框选 增选 · Ctrl + Shift + Z 重做';

  @override
  String get agentTopologySpaceHints => '空格 + 左键拖动 移动画布';

  @override
  String get agentStorageDatabaseLocation => '智能体数据目录（聊天记录、上下文与长期记忆）';

  @override
  String get agentStorageChoosePackage => '选择数据包';

  @override
  String get agentStorageImportAutoHint =>
      '选择 .tar.zst 数据包后自动识别类型，查看内容后确认导入。数据包不包含 API 密钥，请妥善保管。';

  @override
  String get agentStorageImportCreatesAgents => '将创建新的智能体并分配新 ID，不会覆盖已有智能体。';

  @override
  String get agentStorageImportMemoryCreatesAgent =>
      '将新建一个智能体并导入这些长期记忆，不会修改已有智能体。新智能体不会自动运行，请选择模型后使用。';

  @override
  String get agentStorageImportedMemoryAgent => '导入的智能体';

  @override
  String get agentStorageImportMemoryMergeHint =>
      '长期记忆将合并到所选智能体，完全重复的条目会跳过；冲突内容可在导入前确认。';

  @override
  String get agentStorageImportSuccess => '数据导入完成。';

  @override
  String get agentStorageExportSuccess => '数据导出完成。';

  @override
  String get agentStorageTransferCancelled => '操作已取消。';

  @override
  String get agentStorageTransferTitle => '处理数据包';

  @override
  String get agentStorageTransferPreparing => '正在整理数据';

  @override
  String get agentStorageTransferReading => '正在读取数据包';

  @override
  String get agentStorageTransferCompressing => '正在压缩数据';

  @override
  String get agentStorageTransferDecompressing => '正在解压数据';

  @override
  String get agentStorageTransferVerifying => '正在校验数据包';

  @override
  String get agentStorageTransferAnalyzing => '正在分析数据';

  @override
  String get agentStorageTransferWriting => '正在保存文件';

  @override
  String get agentStorageTransferCommitting => '正在完成导入';

  @override
  String get agentStorageTransferCancelling => '正在取消';

  @override
  String agentStorageTransferElapsed(String duration) {
    return '已用时 $duration';
  }

  @override
  String get agentStorageImportFile => '数据包';

  @override
  String get agentStorageChangePackage => '重新选择';

  @override
  String get agentStorageAutoMemoryTitle => '每轮都整理记忆';

  @override
  String get agentStorageAutoMemoryHint =>
      '每轮对话完成后，在后台筛选值得长期保留的信息，对照已有记忆，新增、更新或合并自动记忆。';

  @override
  String get agentStorageOrganizing => '正在整理长期记忆';

  @override
  String get agentStorageOrganizeFailed => '失败';

  @override
  String get agentStorageAutoMemoryAction => '整理长期记忆';

  @override
  String agentStorageAutoMemoryResult(int saved, int duplicates) {
    return '新增 $saved 条长期记忆，跳过 $duplicates 条重复内容。';
  }

  @override
  String get agentStorageImportInvalidKind =>
      '所选数据包不适用于此入口，请选择相应的长期记忆包、智能体包或工作流包。';

  @override
  String get agentStorageTransferFailedTitle => '导入导出失败';

  @override
  String get agentStorageInvalidPackage => '数据包无效、已损坏或格式不受支持，请重新选择有效的数据包。';

  @override
  String agentStorageDeleteSelected(int count) {
    return '删除所选（$count）';
  }

  @override
  String agentStorageRestoreSelected(int count) {
    return '还原所选（$count）';
  }

  @override
  String agentStorageDeleteSelectedHint(int count) {
    return '将永久删除所选的 $count 条长期记忆，此操作无法撤销。';
  }

  @override
  String agentRecycleDeleteSelectedHint(int count) {
    return '将永久删除所选的 $count 个智能体及其聊天记录、上下文和长期记忆，此操作无法撤销。';
  }

  @override
  String agentRecycleDeleteSelected(int count) {
    return '永久删除所选（$count）';
  }

  @override
  String agentRecycleRemainingDays(int count) {
    return '剩余 $count 天后自动删除';
  }

  @override
  String agentRecycleRemainingHours(int count) {
    return '剩余 $count 小时后自动删除';
  }

  @override
  String agentRecycleRemainingMinutes(int count) {
    return '剩余 $count 分钟后自动删除';
  }

  @override
  String get agentRecyclePendingDeletion => '等待自动删除';

  @override
  String get agentMemoryAdd => '导入';

  @override
  String get agentMemoryEmptyContent => '记忆内容不能为空。';

  @override
  String get agentStorageNewAgent => '新建智能体';

  @override
  String get aiAgentTopologyQuery => '读取智能体拓扑';

  @override
  String get aiLeadershipTransfer => '移交管理权';

  @override
  String get aiLeadershipUndo => '撤销管理权移交';

  @override
  String get aiTimerStart => '开始计时';

  @override
  String get aiTimerQuery => '查看计时状态';

  @override
  String get aiTimerWait => '等待计时结束';

  @override
  String get aiTimerCancel => '取消计时';

  @override
  String get speechTitle => '语音';

  @override
  String get speechDescription => '离线语音识别与合成';

  @override
  String get speechLibraryTitle => '语音模型库';

  @override
  String get speechLibraryDescription => '本地模型包 · .tar.zst / .tar.bz2';

  @override
  String get speechImport => '导入模型';

  @override
  String get speechImported => '已导入语音模型。';

  @override
  String speechImportedCount(Object count) {
    return '已导入 $count 个语音模型。';
  }

  @override
  String speechImportBatchPartial(
    Object detail,
    Object failed,
    Object imported,
  ) {
    return '已导入 $imported 个语音模型，$failed 个失败：$detail';
  }

  @override
  String speechImportBatchFailed(Object detail, Object failed) {
    return '$failed 个语音模型导入失败：$detail';
  }

  @override
  String get speechArchiveTypes => '语音模型压缩包（.tar.zst、.tar.bz2）';

  @override
  String get speechZstdType => '语音模型包（.tar.zst）';

  @override
  String get speechExport => '导出模型包';

  @override
  String get speechExportSelection => '选择要放入模型包的语音模型。';

  @override
  String speechExportSelected(int count) {
    return '导出所选（$count）';
  }

  @override
  String get speechExported => '已将语音模型导出为 .tar.zst 模型包。';

  @override
  String get speechExportFailed => '无法导出语音模型。请检查保存位置和可用磁盘空间。';

  @override
  String get speechInvalidPackage => '无法读取语音模型包。请选择 .tar.zst 或 .tar.bz2 文件。';

  @override
  String get speechPackageTooLarge => '语音模型包或解包后的内容超过大小限制。';

  @override
  String get speechRecognition => '语音识别';

  @override
  String get speechRecognitionFormat =>
      '中英双语 Zipformer（2023-02-20，int8 编码器和连接器）';

  @override
  String get speechSynthesis => '语音合成';

  @override
  String get speechSynthesisFormat => '中文 VITS（vits-zh-ll）';

  @override
  String speechChineseVitsCardSubtitle(int count) {
    return '语音合成 · 中文 VITS · $count 种音色';
  }

  @override
  String get speechBilingualZipformerCardSubtitle => '语音识别 · 中英双语 Zipformer';

  @override
  String speechModelFormat(String format) {
    return '模型格式：$format';
  }

  @override
  String get speechImportedModels => '已导入的语音模型';

  @override
  String get speechImportedModelsDescription => '用于离线识别和合成的本地模型。';

  @override
  String get speechViewDetails => '查看详情';

  @override
  String get speechUnavailableModel => '模型不可用';

  @override
  String get speechPreviewVoice => '试听音色';

  @override
  String get speechPreviewVoiceDescription => '选择音色后可播放示例，智能体的音色设置会保留。';

  @override
  String get speechNoSynthesis => '不使用语音合成';

  @override
  String get speechNoSynthesisSummary => '不朗读回复';

  @override
  String get speechNoRecognition => '不使用语音识别';

  @override
  String get speechNoRecognitionSummary => '仅使用文字输入';

  @override
  String get speechSynthesisSettings => '语音合成设置';

  @override
  String get speechRecognitionSettings => '语音识别设置';

  @override
  String get speechAgentVoiceLabel => '音色';

  @override
  String get speechAgentVoiceDescription => '当前智能体朗读回复时使用的声音。';

  @override
  String get speechSave => '保存';

  @override
  String speechVoiceNumber(int number) {
    return '音色 $number';
  }

  @override
  String get speechNoModels => '尚未导入模型';

  @override
  String get speechSearchModels => '搜索语音模型';

  @override
  String get speechNoMatchingModels => '没有匹配的语音模型';

  @override
  String get speechLoading => '正在处理…';

  @override
  String get speechPreview => '试听';

  @override
  String get speechTestRecognition => '测试语音识别';

  @override
  String get speechTestRecognitionDescription => '录音和识别均在本机处理。';

  @override
  String get speechTestTranscript => '识别结果';

  @override
  String get speechStartingRecording => '正在启动麦克风…';

  @override
  String speechVoiceNamed(int number, String name) {
    return '音色 $number · $name';
  }

  @override
  String get speechPreviewText => '你好，这是一段离线语音合成试听。';

  @override
  String get speechStopPlayback => '停止播放';

  @override
  String get speechPlayReply => '朗读回复';

  @override
  String get speechSpokenReply => '语音台词';

  @override
  String get speechStartRecording => '开始语音输入';

  @override
  String get speechStopRecording => '停止录音';

  @override
  String get speechTranscribing => '正在完成识别…';

  @override
  String speechDeleteTitle(String name) {
    return '从语音库删除「$name」？';
  }

  @override
  String get speechDeleteDescription => '删除仅影响语音库中的模型，原始压缩包会保留。';

  @override
  String get speechDeleteBoundDescription =>
      '删除后，以下智能体将解除对应的语音绑定。聊天记录、原始压缩包和其余语音绑定都会保留。';

  @override
  String speechDeleteModelsHeading(int count) {
    return '将删除的语音模型（$count）';
  }

  @override
  String get speechDeleteBindingsChanged => '语音绑定已发生变化，请核对受影响的智能体后重新确认。';

  @override
  String get speechDeleteUnavailable => '暂时无法删除语音模型，请稍后重试。';

  @override
  String get speechEnableSynthesis => '启用语音合成';

  @override
  String get speechAutoRead => '自动朗读';

  @override
  String get speechAutoReadDescription => '收到智能体回复后自动播放合成语音。';

  @override
  String get speechEnableRecognition => '启用语音识别';

  @override
  String get speechEnableEchoCancellation => '回声消除 (AEC)';

  @override
  String get speechEchoCancellationDescription => '消除外放回声；下方增强项随此开关生效。';

  @override
  String get speechEchoCancellationMissingDll =>
      '未检测到 lilygo_aec3.dll，桌面端回声消除不可用。';

  @override
  String get speechRequiresAec3Dll => '需要 lilygo_aec3.dll。';

  @override
  String get speechEnableHpf => '高通滤波 (HPF)';

  @override
  String get speechEnableHpfDescription => '滤除低频震动与喷麦，建议开启。';

  @override
  String get speechEnableAgc2 => '自动增益控制 (AGC2)';

  @override
  String get speechEnableAgc2Description => '自动均衡说话音量大小，提升识别稳定性。';

  @override
  String get speechEnableWebRtcNs => '噪声抑制 (WebRTC NS)';

  @override
  String get speechEnableWebRtcNsDescription => '传统降噪；已开 GTCRN 时建议保持关闭。';

  @override
  String get speechEnableDenoise => '语音降噪 (GTCRN)';

  @override
  String get speechEnableDenoiseDescription => '神经人声降噪，适合键盘声等复杂背景噪声。';

  @override
  String get speechContinuousRecognition => '连续对话';

  @override
  String get speechContinuousRecognitionDescription => '识别结束并发送后自动进入下一轮语音监听。';

  @override
  String get speechVoiceInterrupt => '允许放音时语音打断';

  @override
  String get speechVoiceInterruptDescription =>
      '朗读期间保持监听并启用回声消除，支持外放或耳机下随时开口打断；若极端环境下仍有回声可关闭。';

  @override
  String get speechIdleTimeout => '空闲超时自动暂停';

  @override
  String get speechIdleTimeoutDescription => '无唤醒词时超时将自动暂停监听；有唤醒词时将退回待命。';

  @override
  String get speechIdleTimeoutDuration => '空闲超时时间';

  @override
  String get speechIdleTimeoutDurationDescription => '静默达到此时长后触发自动暂停。';

  @override
  String get speechIdleTimeoutUnit => '秒';

  @override
  String get speechSendSilence => '停顿自动发送时长';

  @override
  String get speechSendSilenceDescription =>
      '说完后停顿多久判定整句结束并自动发送（0.5 ~ 10.0 秒）。';

  @override
  String get speechMinTriggerLength => '最小触发 / 打断字数';

  @override
  String get speechMinTriggerLengthDescription =>
      '少于该字数的短促杂音或片段不触发打断与自动发送（1 ~ 10 字）。';

  @override
  String get speechMinTriggerLengthUnit => '字';

  @override
  String get speechMicGain => '麦克风音量增益';

  @override
  String get speechMicGainDescription => '放大或减小麦克风输入音量（0.1x ~ 3.0x）。';

  @override
  String get speechSynthesisGain => '扬声器音量增益';

  @override
  String get speechSynthesisGainDescription => '放大或减小扬声器输出音量（0.1x ~ 3.0x）。';

  @override
  String get speechSynthesisSpeed => '朗读语速';

  @override
  String get speechSynthesisSpeedDescription => '调节 AI 朗读语速快慢（0.5x ~ 2.0x）。';

  @override
  String get speechFallbackReadBody => '无台词时回退朗读正文';

  @override
  String get speechFallbackReadBodyDescription => '当模型回复未输出语音台词时，自动提取正文纯文本朗读。';

  @override
  String get speechInterruptStopsGeneration => '开口立即停止 AI 生成';

  @override
  String get speechInterruptStopsGenerationDescription =>
      '开启后检测到开口即刻停止当前生成；关闭则等你整句说完再以「引导」介入。';

  @override
  String get speechWakeWords => '唤醒词';

  @override
  String get speechWakeWordsDescription => '说出任一唤醒词即可激活对话；留空则免唤醒直接对话。';

  @override
  String get speechWakeWordHint => '输入唤醒词';

  @override
  String get speechAddWakeWord => '添加';

  @override
  String get speechIncludeWakeWord => '发送唤醒词';

  @override
  String get speechIncludeWakeWordDescription =>
      '开启后，说出唤醒词时无论是否附带后续内容，都会保留唤醒词并发送；关闭则不发送唤醒词（仅说唤醒词时只唤醒待命）。';

  @override
  String get speechStandbyListening => '唤醒词待命中 — 点击切换为直接说话';

  @override
  String get speechContinuousListening => '直接聆听中 — 点击暂停监听';

  @override
  String get speechListeningChip => '聆听中';

  @override
  String get speechStandbyChip => '待命中';

  @override
  String get speechPausedChip => '已暂停';

  @override
  String get speechPlaying => '朗读中';

  @override
  String get speechInterruptAndListen => '打断朗读并开始说话';

  @override
  String get speechPauseListening => '暂停连续对话';

  @override
  String get speechResumeListening => '已暂停 — 点击恢复监听';

  @override
  String get speechSynthesisOptional => '语音合成（可选）';

  @override
  String get speechSynthesisHelp => '朗读回复使用的语音模型、音色与自动朗读。';

  @override
  String get speechRecognitionOptional => '语音识别（可选）';

  @override
  String get speechRecognitionHelp => '语音输入、连续对话与唤醒词设置。';

  @override
  String get speechUnsupportedModel => '压缩包内必须正好包含一个受支持的语音模型。';

  @override
  String get speechMissingFiles => '模型文件缺失或无法读取。请检查原始压缩包后重新导入。';

  @override
  String get speechInvalidModel => '无法加载语音模型。请检查模型文件和版本。';

  @override
  String get speechDuplicateModel => '此语音模型已在语音库中。';

  @override
  String get speechStorageError => '无法访问语音库。请检查本机存储后重试。';

  @override
  String get speechEngineError => '离线语音引擎未能完成本次处理。';

  @override
  String get speechMicrophoneError => '无法从默认麦克风录音。请检查 Windows 麦克风权限和输入设备。';

  @override
  String get speechDeviceOfflineError => '无法使用所选硬件设备。请检查设备是否在线并已连接。';

  @override
  String get speechNoSpeech => '未识别到语音，请重新录制。';

  @override
  String get speechPlaybackError => '无法播放语音，请检查 Windows 默认输出设备。';

  @override
  String get speechHardware => '硬件';

  @override
  String get speechHardwareLocal => '本机设备';

  @override
  String get speechHardwareLocalDescription => '独占使用当前电脑的麦克风与扬声器。';

  @override
  String get speechHardwareNone => '不绑定硬件';

  @override
  String get speechHardwareNoneDescription => '不独占本机音频硬件，允许其他智能体使用。';

  @override
  String get speechHardwareOccupied => '已占用';

  @override
  String get speechHardwareBusy => '运行中';

  @override
  String get speechHardwareBusyNotice => '当前设备正由运行中的智能体占用，暂无法强行接管。';

  @override
  String get speechHardwareTakeoverTitle => '接管硬件设备？';

  @override
  String speechHardwareTakeoverMessage(String name, String id) {
    return '当前设备正由智能体「$name」（ID：$id）占用。保存后将自动解除原智能体的占用（变为无设备）。';
  }

  @override
  String get speechHardwareTakeoverConfirm => '确认接管';

  @override
  String speechHardwareOccupiedBy(String name) {
    return '已被「$name」占用';
  }

  @override
  String get speechHardwareTooltip => '语音硬件';

  @override
  String speechHardwareOccupiedTooltip(String name) {
    return '本机语音硬件已被「$name」占用。';
  }

  @override
  String get speechHardwareOptional => '语音硬件（可选）';

  @override
  String get speechHardwareHelp => '将当前电脑的麦克风与扬声器独占绑定到此智能体；绑定后其他智能体将无法使用。';

  @override
  String get speechNoHardwareDevice => '禁用 · 无设备';

  @override
  String get speechDefaultDevice => '默认设备';

  @override
  String get speechDefaultDeviceDescription => '跟随 Windows 系统默认音频设备。';

  @override
  String speechExternalDeviceLabel(String name) {
    return '设备 · $name';
  }

  @override
  String speechExternalOfflineDeviceLabel(String name) {
    return '离线 · 设备 · $name';
  }

  @override
  String get speechHardwareDeviceTitle => '硬件设备设置';

  @override
  String get speechHardwareInputFieldTitle => '麦克风输入设备';

  @override
  String get speechHardwareInputFieldDescription =>
      '选择用于语音识别的输入硬件；选「禁用 · 无设备」将停用麦克风，选中具体设备后将由当前智能体独占。';

  @override
  String get speechHardwareOutputFieldTitle => '扬声器输出设备';

  @override
  String get speechHardwareOutputFieldDescription =>
      '选择用于语音合成的输出硬件；选「禁用 · 无设备」将停用扬声器播放，选中具体设备后将由当前智能体独占。';

  @override
  String get speechNoAudioDevicesFound => '未检测到可用音频设备。';

  @override
  String get speechRefreshDevices => '刷新设备列表';

  @override
  String get speechDisconnectedDevice => '已断开的设备';

  @override
  String speechDisconnectedNamedDevice(String name) {
    return '已断开 · $name';
  }

  @override
  String get aiMemoryStatusOn => '已打开';

  @override
  String get aiMemoryStatusOff => '已关闭';

  @override
  String aiMemorySavedCount(int count) {
    return '已保存 $count 条';
  }

  @override
  String get aiMemoryEnabledState => '已开启';

  @override
  String get aiMemoryDisabledState => '已关闭';

  @override
  String get aiMemoryFollowChatModel => '跟随当前模型';

  @override
  String get speechStreamingParaformerCardSubtitle => '语音识别 · 流式 Paraformer';

  @override
  String get speechSenseVoiceCardSubtitle => '语音识别 · SenseVoice 高精离线';

  @override
  String get speechStreamingParaformerFormat =>
      '流式 Paraformer（encoder + decoder）';

  @override
  String get speechSenseVoiceFormat => 'SenseVoice 多语高精识别';

  @override
  String get agentDeviceImagePlaceholder => '[图片]';

  @override
  String get bleWifiConnectedLanUnreachableTitle => 'Wi-Fi 已连接，但暂时无法连接到设备';

  @override
  String get bleWifiConnectedLanUnreachableDescription =>
      '设备已成功连接 Wi-Fi，但当前无法建立应用连接。可能是 Wi-Fi 信号较弱、电脑与设备不在同一局域网，或路由器开启了设备隔离，请检查网络后重试。';

  @override
  String speechSupertonicCardSubtitle(int voiceCount) {
    return '语音合成 · Supertonic（$voiceCount 种音色）';
  }

  @override
  String speechPocketTtsCardSubtitle(int voiceCount) {
    return '语音合成 · Pocket TTS（$voiceCount 种音色）';
  }

  @override
  String get speechSupertonicFormat => 'Supertonic 语音合成';

  @override
  String get speechPocketTtsFormat => 'Pocket TTS 语音合成';

  @override
  String get speechEnglishPreviewText =>
      'Hello, welcome to offline speech synthesis.';

  @override
  String get speechDragModel => '拖动调整语音模型顺序';

  @override
  String get aiDragRoleplayCard => '拖动调整角色卡顺序';

  @override
  String get aiServiceRateLimitsLabel => '并发与频率限制';

  @override
  String get aiServiceRateLimitsDescription =>
      '可选的服务级限流配置；留空表示不限制（默认沿用自适应并发控制）。';

  @override
  String get aiServiceMaxConcurrencyLabel => '最大并发数';

  @override
  String get aiServiceRpmLimitLabel => '每分钟请求数（RPM）';

  @override
  String get aiServiceLimitUnlimited => '不限制';

  @override
  String get aiServiceLimitInvalidHint => '请输入 1 到 1,000,000 的整数，或留空表示不限制。';

  @override
  String aiServiceMaxConcurrencySummary(int count) {
    return '最大并发: $count';
  }

  @override
  String aiServiceRpmLimitSummary(int count) {
    return 'RPM 上限: $count';
  }

  @override
  String get aiFindInChatHint => '在聊天中查找';

  @override
  String get aiFindMatchCase => '区分大小写';

  @override
  String get aiFindWholeWord => '全字匹配';

  @override
  String get aiFindRegex => '使用正则表达式';

  @override
  String get aiFindPrevious => '上一项';

  @override
  String get aiFindNext => '下一项';

  @override
  String get aiFindClose => '关闭';

  @override
  String aiFindResultCount(int current, int total) {
    return '第 $current 项，共 $total 项';
  }

  @override
  String get aiFindNoResults => '无结果';

  @override
  String get aiFindInvalidRegex => '正则无效';
}
