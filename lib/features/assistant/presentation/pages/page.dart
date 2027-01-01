/*
 * @Description: 提供 LilygoBox AI 对话主页与设置操作确认。
 */

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../app/navigation/provider.dart';
import '../../../../core/keyboard/shortcut_modifiers.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/app_notice.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/image_clipboard_menu.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/popup_menu_transition.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../../devices/state/lan_connection.dart';
import '../../../devices/state/lan_connection_manager.dart';
import '../../../devices/state/manager_provider.dart';
import '../../../speech/data/lan_device_audio_bridge.dart';
import '../../../speech/data/speech_echo_policy.dart';
import '../../../speech/domain/speech_model.dart';
import '../../../speech/domain/speech_reply_text.dart';
import '../../../speech/presentation/speech_labels.dart';
import '../../../speech/state/speech_provider.dart';
import '../../data/media_image_store.dart';
import '../../domain/models.dart';
import '../../domain/process_timeline.dart';
import '../../state/agent_workspace_provider.dart';
import '../../state/provider.dart';
import '../widgets/ai_duration.dart';
import '../widgets/chat_bottom_fade.dart';
import '../widgets/chat_composer.dart';
import '../widgets/chat_content_window.dart';
import '../widgets/chat_find.dart';
import '../widgets/chat_find_bar.dart';
import '../widgets/chat_history_selection.dart';
import '../widgets/chat_history_window.dart';
import '../widgets/chat_workspace.dart';
import '../widgets/conversation_scroll_controller.dart';
import '../widgets/error_text.dart';
import '../widgets/message_content.dart';
import '../widgets/process_details_scroll_view.dart';
import '../widgets/process_event_view.dart';
import '../widgets/response_model_details.dart';
import '../widgets/workspace_changes.dart';

class AssistantPage extends StatefulWidget {
  const AssistantPage({
    super.key,
    this.header,
    this.readOnly = false,
    this.speechActive,
    this.initialDraft = '',
    this.onManageContext,
    this.onManageMemory,
    this.loadingMessages,
    this.loadingDelay = const Duration(milliseconds: 120),
  });

  final Widget? header;
  final bool readOnly;
  final bool? speechActive;
  final String initialDraft;
  final VoidCallback? onManageContext;
  final VoidCallback? onManageMemory;
  final Widget? loadingMessages;
  final Duration loadingDelay;

  @override
  State<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends State<AssistantPage> {
  final _input = TextEditingController();
  final _speechConversation = SpeechConversation();
  SpeechProvider? _speech;
  bool _canKeepRecording = false;
  String? _recognitionModelId;
  String? _synthesisModelId;
  late final _scroll = ConversationScrollController(
    pinToLatest: () =>
        _initialScrollPositionApplied &&
        _followLatest &&
        !(_scrollToEndPending && _animateScrollToEnd),
  );
  final _inputFocus = FocusNode();
  final _findInput = TextEditingController();
  final _findFocus = FocusNode();
  final _conversationSelectionFocus = FocusNode(skipTraversal: true);
  final _inputScroll = ScrollController();
  final _historyWindow = GlobalKey<ChatHistoryWindowState>();
  final _historySelection = GlobalKey<ChatHistorySelectionState>();
  final _findScopeKey = GlobalKey();
  final _findPaintKey = GlobalKey();
  late final _findController = ChatFindController(
    historyWindowKey: _historyWindow,
    scopeKey: _findScopeKey,
    paintKey: _findPaintKey,
    onNavigate: () {
      _followLatest = false;
      _scrollToEndVersion++;
      _scrollToEndPending = false;
    },
  );
  List<AiMessage> _findMessages = const [];
  final _visibleTurnId = ValueNotifier<String?>(null);
  bool _showLatest = false;
  // 仅在用户仍停留在底部时跟随流式内容；手动向上滚动后暂停跟随。
  bool _followLatest = true;
  bool _initialScrollPositionApplied = false;
  bool _scrollToEndPending = false;
  bool _animateScrollToEnd = false;
  bool _latestButtonUpdatePending = false;
  bool _visibleTurnUpdatePending = false;
  int _scrollToEndVersion = 0;
  List<AiImageAttachment> _attachments = const [];
  String? _lastAutoReadMessageId;
  final Map<LanConnection, StreamSubscription<String>> _lanVoiceActionSubs = {};
  VoidCallback? _onLanVoiceToggle;
  VoidCallback? _onLanVoiceStop;
  String? _lastPushedLanVoiceState;
  String? _lastPushedLanMicMode;
  String? _lastPushedLanSubtitle;
  bool _autoReadInitialized = false;
  bool _continuousStartPending = false;
  bool _continuousErrorBlocked = false;
  bool _silentOfflineOnRestore = true;
  bool _wasContinuousMode = false;
  bool _wasPlaying = false;
  bool _inPlaybackCooldown = false;
  Timer? _playbackCooldownTimer;
  bool _bargedInDuringPlayback = false;
  Timer? _wakeIdleTimer;
  int? _lastIdleTimeoutSeconds;
  double? _continuousSilenceSeconds;
  double? _continuousMicGain;
  bool? _continuousDenoise;
  bool? _continuousEchoCancellation;
  final _messageViews =
      <String, (AiMessage, AppTheme, Widget, List<AiMessage>, bool, bool)>{};

  SpeechEchoPolicy _echoPolicy({required bool echoCancellation}) =>
      SpeechEchoPolicy.forDevices(
        captureDeviceId: _speechConversation.recognitionHardwareId,
        playbackDeviceId: _speechConversation.synthesisHardwareId,
        echoCancellation: echoCancellation,
      );

  void _showReply(String id, {bool alignBottom = false}) {
    if (_historyWindow.currentState?.showReply(id, alignBottom: alignBottom) !=
        true) {
      final zh = Localizations.localeOf(context).languageCode == 'zh';
      showAppNotice(
        ScaffoldMessenger.of(context),
        zh ? '找不到该段回复' : 'Reply unavailable',
      );
      return;
    }
    // 中止尚未结束的回到底部动画，后续仍由主滚动区判断是否恢复跟随。
    _followLatest = false;
    _scrollToEndVersion++;
    _scrollToEndPending = false;
    if (_scroll.hasClients && _scroll.position.isScrollingNotifier.value) {
      _scroll.jumpTo(_scroll.offset);
    }
  }

  void _openFind() {
    _followLatest = false;
    _scrollToEndVersion++;
    _scrollToEndPending = false;
    _findController.updateMessages(_findMessages);
    _findController.open();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_findController.isOpen) return;
      _findFocus.requestFocus();
      _findInput.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _findInput.text.length,
      );
    });
  }

  void _closeFind() {
    if (!_findController.isOpen) return;
    final hadFocus = _findFocus.hasFocus;
    _findController.close();
    if (hadFocus && mounted) {
      _inputFocus.requestFocus();
    }
  }

  void _findNextMatch() {
    if (!_findController.isOpen) return;
    _findController.nextMatch();
  }

  void _findPreviousMatch() {
    if (!_findController.isOpen) return;
    _findController.previousMatch();
  }

  Widget _messageView(
    AiMessage message,
    AppTheme theme,
    List<AiMessage> incoming, {
    required bool paused,
    required bool beforeUser,
  }) {
    final cached = _messageViews[message.id];
    if (cached != null &&
        identical(cached.$1, message) &&
        identical(cached.$2, theme) &&
        cached.$5 == paused &&
        cached.$6 == beforeUser &&
        listEquals(cached.$4, incoming)) {
      return cached.$3;
    }
    final view = Center(
      key: PageStorageKey(message.id),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 772),
        child: _MessageRepaintBoundary(
          key: ValueKey('ai-message-paint-${message.id}'),
          enabled: !ChatMessageBody.usesContentSegments(message),
          child: Provider<SpeechConversation>.value(
            value: _speechConversation,
            child: _MessageView(
              incoming: incoming,
              paused: paused,
              beforeUser: beforeUser,
              key: ValueKey(message.id),
              message: message,
              theme: theme,
            ),
          ),
        ),
      ),
    );
    _messageViews[message.id] = (
      message,
      theme,
      view,
      incoming,
      paused,
      beforeUser,
    );
    return view;
  }

  @override
  void initState() {
    super.initState();
    _input.text = widget.initialDraft;
    _scroll.addListener(_updateLatestButton);
    _scroll.addListener(_updateVisibleTurn);
    HardwareKeyboard.instance.addHandler(_handleHardwareFindKey);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!TickerMode.valuesOf(context).enabled) {
      // 离开聊天页（切回拓扑/设备/设置等）时立即静默收起搜索栏与高亮层，保留窗口过渡动画流畅度；
      // 搜索输入词仍保留在 _findInput 中，回到页面按 Ctrl+F 即可直接恢复查找。
      _findController.closeQuietly();
    }
  }

  @override
  void deactivate() {
    _findController.closeQuietly();
    super.deactivate();
  }

  bool _handleHardwareFindKey(KeyEvent event) {
    if (!mounted || event is! KeyDownEvent) return false;
    if (event.logicalKey != LogicalKeyboardKey.keyF) return false;
    final modifiers = AppShortcutModifiers.instance;
    final hasModifier = modifiers.isPrimaryPressed;
    final hasExtraModifier = modifiers.isAltPressed || modifiers.isShiftPressed;
    if (!hasModifier || hasExtraModifier) return false;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return false;
    final scopeContext = _findScopeKey.currentContext;
    if (scopeContext != null && !TickerMode.valuesOf(scopeContext).enabled) {
      return false;
    }
    _openFind();
    return true;
  }

  void _updateVisibleTurn() {
    if (!mounted) return;
    final next = _historyWindow.currentState?.currentVisibleTurnId;
    if (next != null && next != _visibleTurnId.value) {
      _visibleTurnId.value = next;
    }
  }

  void _syncVisibleTurn() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_visibleTurnUpdatePending) return;
      _visibleTurnUpdatePending = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _visibleTurnUpdatePending = false;
        _updateVisibleTurn();
      });
      return;
    }
    _updateVisibleTurn();
  }

  void _updateLatestButton() {
    if (!mounted || !_scroll.hasClients) return;
    final show =
        _scroll.position.extentAfter > 120 ||
        (_historyWindow.currentState?.hasLater ?? false);
    if (show == _showLatest || _latestButtonUpdatePending) return;
    _latestButtonUpdatePending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _latestButtonUpdatePending = false;
      if (!mounted || !_scroll.hasClients) return;
      final latest =
          _scroll.position.extentAfter > 120 ||
          (_historyWindow.currentState?.hasLater ?? false);
      if (latest != _showLatest) setState(() => _showLatest = latest);
    });
  }

  bool _handleScrollNotification(Notification notification) {
    if (notification is AppUserScrollNotification) {
      if (_scroll.hasClients &&
          identical(notification.position, _scroll.position)) {
        _findController.cancelPostJumpSettling();
      }
      if (_scroll.hasClients &&
          identical(notification.position, _scroll.position) &&
          notification.delta < 0) {
        final cancelFollowAnimation = _scrollToEndPending;
        _followLatest = false;
        _scrollToEndVersion++;
        _scrollToEndPending = false;
        // 只取消仍在运行的底部跟随；反复 jumpTo 会打断用户滚轮动画，
        // 导致向上滚动的连续目标无法累计，表现为向上比向下吃力。
        if (cancelFollowAnimation) _scroll.jumpTo(_scroll.offset);
      }
      return false;
    }
    if (notification is! ScrollNotification &&
        notification is! ScrollMetricsNotification) {
      return false;
    }
    final metrics = notification is ScrollNotification
        ? notification.metrics
        : (notification as ScrollMetricsNotification).metrics;
    // 只处理聊天主滚动区域，详情和横向代码块不影响底部跟随。
    final depth = notification is ScrollNotification
        ? notification.depth
        : (notification as ScrollMetricsNotification).depth;
    if (notification is UserScrollNotification &&
        depth == 0 &&
        metrics.axis == Axis.vertical &&
        notification.direction != ScrollDirection.idle) {
      _findController.cancelPostJumpSettling();
    }
    if (notification is ScrollMetricsNotification &&
        depth == 0 &&
        metrics.axis == Axis.vertical) {
      _findController.notifyLayoutChanged();
    } else {
      _findController.notifyViewportChanged();
    }
    if (metrics.axis != Axis.vertical || depth != 0) return false;
    if ((notification is UserScrollNotification &&
            notification.direction == ScrollDirection.forward) ||
        (notification is ScrollUpdateNotification &&
            (notification.scrollDelta ?? 0) < 0)) {
      _followLatest = false;
      _scrollToEndVersion++;
      _scrollToEndPending = false;
    } else if (notification is ScrollUpdateNotification &&
        (notification.scrollDelta ?? 0) > 0 &&
        metrics.extentAfter <= 1 &&
        !(_historyWindow.currentState?.hasLater ?? false)) {
      _followLatest = true;
    }
    if (notification is ScrollMetricsNotification && notification.depth == 0) {
      if (!_initialScrollPositionApplied) {
        _initialScrollPositionApplied = true;
        _followLatest =
            _scroll.initiallyFollowsLatest &&
            !(_historyWindow.currentState?.hasLater ?? false);
      }
      _updateLatestButton();
      _syncVisibleTurn();
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleHardwareFindKey);
    for (final subscription in _lanVoiceActionSubs.values) {
      subscription.cancel();
    }
    _playbackCooldownTimer?.cancel();
    _wakeIdleTimer?.cancel();
    final speech = _speech;
    scheduleMicrotask(() => speech?.stopConversation(_speechConversation));
    _input.dispose();
    _findInput.dispose();
    _findFocus.dispose();
    _findController.dispose();
    _scroll.dispose();
    _visibleTurnId.dispose();
    _inputFocus.dispose();
    _conversationSelectionFocus.dispose();
    _inputScroll.dispose();
    super.dispose();
  }

  Future<void> _transcribe(SpeechProvider speech) async {
    final modelId = context.read<AiAssistantProvider>().speechRecognitionId;
    if (modelId == null) return;
    final draft = _input.text;
    final separator = draft.trimRight().length == draft.length ? '\n' : '';
    void updateInput(String text, {bool focus = false}) {
      if (!mounted ||
          !_canKeepRecording ||
          context.read<AiAssistantProvider>().speechRecognitionId != modelId) {
        return;
      }
      final value = draft.isEmpty || text.isEmpty
          ? '$draft$text'
          : '$draft$separator$text';
      if (_input.text != value) {
        _input.value = TextEditingValue(
          text: value,
          selection: TextSelection.collapsed(offset: value.length),
        );
      }
      if (focus) _inputFocus.requestFocus();
    }

    final assistant = context.read<AiAssistantProvider>();
    final (:text, :error) = await speech.startRecording(
      _speechConversation,
      modelId: modelId,
      denoise: assistant.speechRecognitionDenoise,
      echoCancellation: assistant.speechRecognitionEchoCancellation,
      onPartial: updateInput,
    );
    if (!mounted ||
        !_canKeepRecording ||
        context.read<AiAssistantProvider>().speechRecognitionId != modelId) {
      return;
    }
    if (text != null) {
      updateInput(text, focus: true);
    } else if (error != null) {
      showAppNotice(
        ScaffoldMessenger.of(context),
        speechErrorLabel(context.l10n, error),
      );
    }
  }

  void _resetWakeIdleTimer() {
    _wakeIdleTimer?.cancel();
    if (!mounted) return;
    final assistant = context.read<AiAssistantProvider>();
    final timeoutSeconds = assistant.speechIdleTimeoutSeconds;
    _lastIdleTimeoutSeconds = timeoutSeconds;
    if (!assistant.speechContinuousRecognition ||
        timeoutSeconds <= 0 ||
        assistant.speechContinuousPaused ||
        _continuousErrorBlocked) {
      return;
    }
    if (assistant.speechWakeWords.isNotEmpty && !assistant.speechWakeActive) {
      return;
    }
    _wakeIdleTimer = Timer(Duration(seconds: timeoutSeconds), () {
      if (!mounted) return;
      final current = context.read<AiAssistantProvider>();
      if (!current.speechContinuousRecognition) return;
      if (current.speechWakeWords.isNotEmpty) {
        if (current.speechWakeActive) {
          current.setSpeechContinuousState(wakeActive: false);
        }
      } else {
        current.setSpeechContinuousState(paused: true, wakeActive: false);
        _speech?.stopConversation(_speechConversation, kind: .recognition);
      }
    });
  }

  Future<void> _sendRecognized(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty || widget.readOnly || !mounted) return;
    final assistant = context.read<AiAssistantProvider>();
    if (assistant.busy && assistant.speechInterruptStopsGeneration) {
      assistant.stopGeneration();
      for (var i = 0; i < 60 && mounted && assistant.busy; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      if (!mounted) return;
    }
    if (!assistant.canSendMessage) return;
    _input.value = TextEditingValue(
      text: trimmed,
      selection: TextSelection.collapsed(offset: trimmed.length),
    );
    await _send(
      assistant,
      fromKeyboard: false,
      steerIfBusy: assistant.busy && assistant.canGuideNow,
    );
  }

  Future<void> _runContinuousListening(SpeechProvider speech) async {
    if (_continuousStartPending || !mounted) return;
    final assistant = context.read<AiAssistantProvider>();
    final modelId = assistant.speechRecognitionId;
    if (modelId == null ||
        !_canKeepRecording ||
        !assistant.speechContinuousRecognition ||
        assistant.speechContinuousPaused ||
        _continuousErrorBlocked ||
        (!assistant.speechVoiceInterrupt &&
            (_inPlaybackCooldown ||
                speech.hasPlaybackFor(_speechConversation) ||
                assistant.busy)) ||
        speech.busy ||
        speech.hasCaptureFor(_speechConversation)) {
      return;
    }
    _continuousStartPending = true;
    var activeStart = false;
    final silenceSeconds = assistant.speechSendSilenceSeconds;
    final micGain = assistant.speechMicGain;
    final denoise = assistant.speechRecognitionDenoise;
    final echoCancellation = assistant.speechRecognitionEchoCancellation;
    _continuousSilenceSeconds = silenceSeconds;
    _continuousMicGain = micGain;
    _continuousDenoise = denoise;
    _continuousEchoCancellation = echoCancellation;
    final error = await () async {
      try {
        activeStart = true;
        return await speech.startContinuousListening(
          _speechConversation,
          modelId: modelId,
          allowDuringPlayback: assistant.speechVoiceInterrupt,
          silenceSeconds: silenceSeconds,
          micGain: micGain,
          denoise: denoise,
          echoCancellation: echoCancellation,
          onPartial: (partial) {
            if (!mounted) return;
            final current = context.read<AiAssistantProvider>();
            if (current.speechContinuousPaused) return;
            final wakeWords = current.speechWakeWords;
            final playingText = speech.playingTextFor(_speechConversation);
            if (playingText != null || current.busy) {
              if (wakeWords.isNotEmpty && !current.speechWakeActive) {
                final match = matchSpeechWakeWord(partial, wakeWords);
                if (!match.matched ||
                    isLikelyPlaybackEcho(
                      partial,
                      playingText,
                      rejectShort: false,
                    )) {
                  return;
                }
                _bargedInDuringPlayback = true;
                if (playingText != null) {
                  speech.stopConversation(
                    _speechConversation,
                    kind: .synthesis,
                  );
                }
                current.setSpeechContinuousState(wakeActive: true);
                _resetWakeIdleTimer();
                if (match.command.isNotEmpty) {
                  final preview = current.speechIncludeWakeWordInCommand
                      ? partial
                      : match.command;
                  if (_input.text != preview) {
                    _input.value = TextEditingValue(
                      text: preview,
                      selection: TextSelection.collapsed(
                        offset: preview.length,
                      ),
                    );
                  }
                }
                return;
              }
              final minLength = current.speechMinTriggerLength;
              final effectiveLength = partial
                  .replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '')
                  .runes
                  .length;
              if (playingText == null) {
                if (current.busy &&
                    current.speechInterruptStopsGeneration &&
                    effectiveLength >= minLength) {
                  _bargedInDuringPlayback = true;
                  current.stopGeneration();
                }
              } else if (isLikelyPlaybackEcho(
                    partial,
                    playingText,
                    rejectShort: true,
                  ) ||
                  effectiveLength < minLength) {
                return;
              } else {
                _bargedInDuringPlayback = true;
                if (current.busy && current.speechInterruptStopsGeneration) {
                  current.stopGeneration();
                }
                speech.stopConversation(_speechConversation, kind: .synthesis);
              }
            }
            if (wakeWords.isNotEmpty && !current.speechWakeActive) {
              return;
            }
            final echoPolicy = _echoPolicy(echoCancellation: echoCancellation);
            if (speech.activeOrRecentPlayingTextFor(
                  _speechConversation,
                  retention: echoPolicy.recentTextWindow,
                )
                case final recent?
                when isLikelyPlaybackEcho(
                  partial,
                  recent,
                  rejectShort: false,
                )) {
              return;
            }
            if (partial.trim().isNotEmpty) _resetWakeIdleTimer();
            if (partial.isNotEmpty && _input.text != partial) {
              _input.value = TextEditingValue(
                text: partial,
                selection: TextSelection.collapsed(offset: partial.length),
              );
            }
          },
          onUtterance: (utterance) {
            if (!mounted) return;
            final current = context.read<AiAssistantProvider>();
            if (current.speechContinuousPaused) return;
            final wakeWords = current.speechWakeWords;
            final echoPolicy = _echoPolicy(echoCancellation: echoCancellation);
            final echoSource = speech.activeOrRecentPlayingTextFor(
              _speechConversation,
              retention: echoPolicy.recentTextWindow,
            );
            final wasBargeIn = _bargedInDuringPlayback;
            _bargedInDuringPlayback = false;
            if (echoSource != null && !wasBargeIn) {
              final stillPlaying =
                  speech.playingTextFor(_speechConversation) != null;
              if (wakeWords.isNotEmpty && !current.speechWakeActive) {
                final match = matchSpeechWakeWord(utterance, wakeWords);
                if (!match.matched ||
                    isLikelyPlaybackEcho(
                      utterance,
                      echoSource,
                      rejectShort: false,
                    )) {
                  return;
                }
                if (stillPlaying) {
                  speech.stopConversation(
                    _speechConversation,
                    kind: .synthesis,
                  );
                }
                current.setSpeechContinuousState(wakeActive: true);
                if (match.command.isNotEmpty ||
                    current.speechIncludeWakeWordInCommand) {
                  speech.stopConversation(
                    _speechConversation,
                    kind: .recognition,
                  );
                  unawaited(
                    _sendRecognized(
                      match.command.isEmpty ||
                              current.speechIncludeWakeWordInCommand
                          ? utterance
                          : match.command,
                    ),
                  );
                } else {
                  _resetWakeIdleTimer();
                }
                return;
              }
              final effectiveLength = utterance
                  .replaceAll(RegExp(r'[\s\p{P}\p{S}]', unicode: true), '')
                  .runes
                  .length;
              if (effectiveLength < current.speechMinTriggerLength ||
                  isLikelyPlaybackEcho(
                    utterance,
                    echoSource,
                    rejectShort: stillPlaying && !echoPolicy.hasLocalAec3,
                  )) {
                _input.clear();
                return;
              }
              if (stillPlaying) {
                speech.stopConversation(_speechConversation, kind: .synthesis);
              }
              speech.clearRecentPlayingTextFor(_speechConversation);
            } else if (echoSource == null) {
              speech.clearRecentPlayingTextFor(_speechConversation);
            }
            if (wakeWords.isEmpty || current.speechWakeActive) {
              if (wakeWords.isNotEmpty && wasBargeIn) {
                final match = matchSpeechWakeWord(utterance, wakeWords);
                if (match.matched &&
                    match.command.isEmpty &&
                    !current.speechIncludeWakeWordInCommand) {
                  _input.clear();
                  _resetWakeIdleTimer();
                  return;
                }
                final command = match.matched
                    ? (match.command.isEmpty ||
                              current.speechIncludeWakeWordInCommand
                          ? utterance
                          : match.command)
                    : utterance;
                if (command.isEmpty) {
                  _input.clear();
                  _resetWakeIdleTimer();
                  return;
                }
                _wakeIdleTimer?.cancel();
                speech.stopConversation(
                  _speechConversation,
                  kind: .recognition,
                );
                unawaited(_sendRecognized(command));
                return;
              }
              if (utterance.trim().runes.length <
                  current.speechMinTriggerLength) {
                _input.clear();
                return;
              }
              _wakeIdleTimer?.cancel();
              if (!current.speechWakeActive) {
                current.setSpeechContinuousState(wakeActive: true);
              }
              speech.stopConversation(_speechConversation, kind: .recognition);
              unawaited(_sendRecognized(utterance));
              return;
            }
            final match = matchSpeechWakeWord(utterance, wakeWords);
            if (!match.matched) return;
            current.setSpeechContinuousState(wakeActive: true);
            if (match.command.isNotEmpty ||
                current.speechIncludeWakeWordInCommand) {
              speech.stopConversation(_speechConversation, kind: .recognition);
              unawaited(
                _sendRecognized(
                  match.command.isEmpty ||
                          current.speechIncludeWakeWordInCommand
                      ? utterance
                      : match.command,
                ),
              );
            } else {
              _resetWakeIdleTimer();
            }
          },
        );
      } finally {
        if (activeStart) _continuousStartPending = false;
      }
    }();
    if (!mounted) return;
    final silentOffline = _silentOfflineOnRestore && error == .deviceOffline;
    _silentOfflineOnRestore = false;
    if (error != null) {
      assistant.setSpeechContinuousState(paused: true, wakeActive: false);
      if (!silentOffline) {
        setState(() => _continuousErrorBlocked = true);
      }
      showAppNotice(
        ScaffoldMessenger.of(context),
        speechErrorLabel(context.l10n, error),
      );
    }
  }

  Future<void> _autoPlayReply(
    SpeechProvider speech,
    Object owner,
    String text,
    SpeechVoiceSelection selection, {
    required bool allowContinuousCapture,
    required double gain,
    required double speed,
  }) async {
    final error = await speech.play(
      owner,
      text,
      selection: selection,
      allowContinuousCapture: allowContinuousCapture,
      gain: gain,
      speed: speed,
    );
    if (error != null && mounted) {
      showAppNotice(
        ScaffoldMessenger.of(context),
        speechErrorLabel(context.l10n, error),
      );
    }
  }

  Future<void> _send(
    AiAssistantProvider assistant, {
    required bool fromKeyboard,
    bool steerIfBusy = false,
    bool queueOnly = false,
  }) async {
    if (widget.readOnly) return;
    final text = _input.text;
    final continuing =
        text.trim().isEmpty && _attachments.isEmpty && assistant.canContinue;
    if ((text.trim().isEmpty && _attachments.isEmpty && !continuing) ||
        !assistant.canSendMessage ||
        (steerIfBusy && !assistant.canGuideNow)) {
      return;
    }
    if (!assistant.busy && !assistant.hasApiKey) {
      context.read<AppNavigationProvider>().openAiSettings();
      return;
    }
    _input.clear();
    final attachments = _attachments;
    setState(() => _attachments = const []);
    final request = continuing
        ? assistant.continueGeneration()
        : assistant.sendMessage(
            text,
            attachments: attachments,
            steer: steerIfBusy,
            queueOnly: queueOnly,
          );
    if (fromKeyboard) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _inputFocus.requestFocus();
      });
    } else {
      _inputFocus.unfocus();
    }
    _scrollToEnd(force: true);
    try {
      await request;
    } catch (_) {
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          context.l10n.aiRequestFailed,
        );
      }
    }
    if (_followLatest) _scrollToEnd();
  }

  void _scrollToEnd({bool force = false, bool animate = false}) {
    if (force) {
      _followLatest = true;
      _scrollToEndPending = false;
      _historyWindow.currentState?.showLatest();
    }
    if (!_followLatest || _scrollToEndPending) return;
    _scrollToEndPending = true;
    _animateScrollToEnd = animate && !MediaQuery.disableAnimationsOf(context);
    final version = ++_scrollToEndVersion;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        // 图片解码或响应输出可能继续改变内容高度。
        // 同一次跟随等待布局后校正，不因每次高度通知重复启动动画。
        for (var attempt = 0; attempt < 16; attempt++) {
          if (!mounted ||
              !_scroll.hasClients ||
              !_followLatest ||
              version != _scrollToEndVersion ||
              !_scroll.position.hasContentDimensions ||
              !_scroll.position.hasViewportDimension) {
            return;
          }
          final target = _scroll.position.maxScrollExtent;
          if (_scroll.position.extentAfter > 1) {
            if (!_animateScrollToEnd || attempt > 0) {
              _scroll.jumpTo(target);
            } else {
              await _scroll.animateTo(
                target,
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
              );
            }
          }
          if (!mounted ||
              !_scroll.hasClients ||
              !_followLatest ||
              version != _scrollToEndVersion ||
              !_scroll.position.hasContentDimensions ||
              !_scroll.position.hasViewportDimension) {
            return;
          }
          await WidgetsBinding.instance.endOfFrame;
          if (!mounted ||
              !_scroll.hasClients ||
              !_followLatest ||
              version != _scrollToEndVersion) {
            return;
          }
          _updateLatestButton();
          _updateVisibleTurn();
          if (_scroll.position.extentAfter <= 1) return;
        }
      } finally {
        if (version == _scrollToEndVersion) _scrollToEndPending = false;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().themeData;
    final visible = TickerMode.valuesOf(context).enabled;
    final assistant = context.read<AiAssistantProvider>();
    final (
      recognitionOccupiedBy,
      synthesisOccupiedBy,
    ) = context.select<AiWorkspaceProvider?, (String?, String?)>(
      (workspaces) => (
        workspaces?.speechHardwareOwnerNameForAssistant(
          .recognition,
          assistant,
        ),
        workspaces?.speechHardwareOwnerNameForAssistant(.synthesis, assistant),
      ),
    );
    final speechActive = widget.speechActive ?? visible;
    final recognitionReady =
        assistant.speechRecognitionHardwareId != null &&
        recognitionOccupiedBy == null;
    final synthesisReady =
        assistant.speechSynthesisHardwareId != null &&
        synthesisOccupiedBy == null;
    context.select<AiAssistantProvider, Object>(
      (value) => visible
          ? value.revision
          : speechActive
          ? (
              value.busy,
              value.speechBindings,
              value.speechContinuousPaused,
              value.speechWakeActive,
              value.pendingApproval != null,
              value.pendingUserInput != null,
              value.messages.lastOrNull?.id,
              value.messages.lastOrNull?.finishedAt != null,
              value.messages.lastOrNull?.requestError == null,
              value.messages.lastOrNull?.content.contains('</speech>') ?? false,
            )
          : -1,
    );
    // 其他子智能体占用或释放运行槽后，同步刷新当前会话的发送可用状态。
    context.select<AiWorkspaceProvider?, int>(
      (workspaces) =>
          visible || speechActive ? workspaces?.runningCount ?? 0 : -1,
    );
    final (messages, incoming, beforeUser) = _chatRows(assistant.chatMessages);
    final l10n = context.l10n;
    final ready = assistant.credentialLoaded && assistant.hasApiKey;
    final recognitionId = recognitionReady
        ? assistant.speechRecognitionId
        : null;
    final synthesisId = synthesisReady ? assistant.speechVoice?.modelId : null;
    final (
      speech,
      hasModel,
      phase,
      canRecord,
      hasPlayback,
      isContinuous,
    ) = context.select(
      (SpeechProvider? voice) => (
        voice,
        voice?.library.recognitionModel(recognitionId) != null,
        voice?.capturePhase(_speechConversation),
        voice != null &&
            !voice.busy &&
            !voice.hasCaptureFor(_speechConversation) &&
            assistant.speechRecognitionHardwareId != null,
        voice?.hasPlaybackFor(_speechConversation) ?? false,
        voice?.isContinuousListening(_speechConversation) ?? false,
      ),
    );
    _speech = speech;
    _speechConversation
      ..agent = assistant
      ..recognitionHardwareId = assistant.speechRecognitionHardwareId
      ..synthesisHardwareId = assistant.speechSynthesisHardwareId;
    final liveStandby =
        assistant.speechContinuousRecognition &&
        assistant.speechWakeWords.isNotEmpty &&
        !assistant.speechWakeActive;
    if (speech != null && _speechConversation.standby != liveStandby) {
      scheduleMicrotask(
        () =>
            speech.updateConversationStandby(_speechConversation, liveStandby),
      );
    }
    final canKeepRecording =
        speechActive &&
        recognitionReady &&
        !widget.readOnly &&
        assistant.pendingApproval == null &&
        assistant.pendingUserInput == null;
    if (!speechActive) {
      scheduleMicrotask(
        () => speech?.stopConversation(_speechConversation, kind: .recognition),
      );
    } else {
      if (phase != null &&
          (!hasModel ||
              recognitionId != _recognitionModelId ||
              (_canKeepRecording && !canKeepRecording))) {
        scheduleMicrotask(
          () =>
              speech?.stopConversation(_speechConversation, kind: .recognition),
        );
      }
      if (_synthesisModelId != null && synthesisId != _synthesisModelId) {
        scheduleMicrotask(
          () => speech?.stopConversation(_speechConversation, kind: .synthesis),
        );
      }
    }
    if (speechActive &&
        synthesisId != null &&
        synthesisId != _synthesisModelId) {
      final selection = assistant.speechVoice;
      if (selection != null) {
        scheduleMicrotask(() => speech?.warmUpSynthesis(selection));
      }
    }
    _recognitionModelId = recognitionId;
    _synthesisModelId = synthesisId;
    _canKeepRecording = canKeepRecording;
    final latestStreaming = messages
        .where(
          (message) =>
              message.role == 'assistant' &&
              message.finishedAt == null &&
              !message.isRoleplayOpening &&
              message.requestError == null,
        )
        .lastOrNull;
    final latestFinished = messages
        .where(
          (message) =>
              message.role == 'assistant' &&
              message.finishedAt != null &&
              !message.isRoleplayOpening &&
              message.requestError == null,
        )
        .lastOrNull;
    final voiceInterrupt = assistant.speechVoiceInterrupt;
    var willAutoPlay = false;
    if (!_autoReadInitialized) {
      _autoReadInitialized = true;
      _lastAutoReadMessageId = latestFinished?.id;
    } else if (speechActive &&
        speech != null &&
        !speech.busy &&
        !speech.hasManualCaptureFor(_speechConversation)) {
      final selection = assistant.speechVoice;
      if (synthesisReady &&
          selection != null &&
          speech.library.synthesisModel(selection) != null) {
        if (latestStreaming != null &&
            latestStreaming.id != _lastAutoReadMessageId &&
            !speech.hasAutoRead(latestStreaming.id) &&
            assistant.speechAutoPlay) {
          final parsed = parseSpeechReply(latestStreaming.content);
          final spoken = parsed.speech;
          if (!parsed.pendingSpeech && spoken != null && spoken.isNotEmpty) {
            _lastAutoReadMessageId = latestStreaming.id;
            speech.markAutoRead(latestStreaming.id);
            willAutoPlay = true;
            final owner = (_speechConversation, latestStreaming.id);
            scheduleMicrotask(
              () => _autoPlayReply(
                speech,
                owner,
                spoken,
                selection,
                allowContinuousCapture: voiceInterrupt,
                gain: assistant.speechSynthesisGain,
                speed: assistant.speechSynthesisSpeed,
              ),
            );
          } else {
            // 若上一次打断杀掉了常驻合成进程，趁模型思考/流式吐字期间提前热身。
            scheduleMicrotask(() => speech.warmUpSynthesis(selection));
          }
        } else if (latestFinished != null &&
            latestFinished.id != _lastAutoReadMessageId &&
            !speech.hasAutoRead(latestFinished.id)) {
          _lastAutoReadMessageId = latestFinished.id;
          speech.markAutoRead(latestFinished.id);
          final finishedAt = latestFinished.finishedAt;
          final justFinished =
              finishedAt != null &&
              DateTime.now().difference(finishedAt).abs() <
                  const Duration(seconds: 5);
          if (justFinished) {
            final parsed = parseSpeechReply(latestFinished.content);
            final spoken =
                parsed.speech ??
                (assistant.speechFallbackReadBody
                    ? speechReplyText(latestFinished.content)
                    : null);
            if (spoken != null && spoken.isNotEmpty) {
              if (assistant.speechAutoPlay) {
                willAutoPlay = true;
                final owner = (_speechConversation, latestFinished.id);
                scheduleMicrotask(
                  () => _autoPlayReply(
                    speech,
                    owner,
                    spoken,
                    selection,
                    allowContinuousCapture: voiceInterrupt,
                    gain: assistant.speechSynthesisGain,
                    speed: assistant.speechSynthesisSpeed,
                  ),
                );
              } else {
                scheduleMicrotask(
                  () => speech.preSynthesize(
                    spoken,
                    selection: selection,
                    gain: assistant.speechSynthesisGain,
                    speed: assistant.speechSynthesisSpeed,
                  ),
                );
              }
            }
          }
        }
      }
    } else if (!assistant.speechAutoPlay) {
      _lastAutoReadMessageId = latestFinished?.id;
    }
    final continuousMode = assistant.speechContinuousRecognition;
    if (hasPlayback) {
      _wasPlaying = true;
      _playbackCooldownTimer?.cancel();
      _inPlaybackCooldown = false;
    } else if (_wasPlaying) {
      _wasPlaying = false;
      if (!voiceInterrupt &&
          continuousMode &&
          speechActive &&
          !assistant.speechContinuousPaused) {
        _inPlaybackCooldown = true;
        _playbackCooldownTimer?.cancel();
        final cooldown = _echoPolicy(
          echoCancellation: assistant.speechRecognitionEchoCancellation,
        ).playbackCooldown;
        _playbackCooldownTimer = Timer(cooldown, () {
          if (!mounted) return;
          setState(() => _inPlaybackCooldown = false);
        });
      }
    }
    if (continuousMode != _wasContinuousMode) {
      _wasContinuousMode = continuousMode;
      _continuousErrorBlocked = false;
      _silentOfflineOnRestore = true;
      if (!continuousMode) {
        _playbackCooldownTimer?.cancel();
        _inPlaybackCooldown = false;
        _wakeIdleTimer?.cancel();
        if (isContinuous) {
          scheduleMicrotask(
            () => speech?.stopConversation(
              _speechConversation,
              kind: .recognition,
            ),
          );
        }
      }
    }
    if (speechActive &&
        continuousMode &&
        canKeepRecording &&
        hasModel &&
        !assistant.speechContinuousPaused &&
        !_continuousErrorBlocked &&
        speech != null) {
      final shouldListen =
          !speech.busy &&
          (voiceInterrupt ||
              (!assistant.busy &&
                  !hasPlayback &&
                  !willAutoPlay &&
                  !_inPlaybackCooldown));
      if (shouldListen) {
        if (isContinuous &&
            (_continuousSilenceSeconds != assistant.speechSendSilenceSeconds ||
                _continuousMicGain != assistant.speechMicGain ||
                _continuousDenoise != assistant.speechRecognitionDenoise ||
                _continuousEchoCancellation !=
                    assistant.speechRecognitionEchoCancellation)) {
          scheduleMicrotask(
            () => speech.stopConversation(
              _speechConversation,
              kind: .recognition,
            ),
          );
        } else if (!speech.hasCaptureFor(_speechConversation) &&
            !_continuousStartPending) {
          scheduleMicrotask(() => _runContinuousListening(speech));
        }
        final idleTimeout = assistant.speechIdleTimeoutSeconds;
        if (idleTimeout <= 0 ||
            hasPlayback ||
            (assistant.speechWakeWords.isNotEmpty &&
                !assistant.speechWakeActive)) {
          _wakeIdleTimer?.cancel();
        } else if (!(_wakeIdleTimer?.isActive ?? false) ||
            _lastIdleTimeoutSeconds != idleTimeout) {
          _resetWakeIdleTimer();
        }
      } else {
        _wakeIdleTimer?.cancel();
        if (isContinuous) {
          scheduleMicrotask(
            () => speech.stopConversation(
              _speechConversation,
              kind: .recognition,
            ),
          );
        }
      }
    } else {
      _wakeIdleTimer?.cancel();
      if (assistant.speechContinuousPaused && isContinuous) {
        scheduleMicrotask(
          () =>
              speech?.stopConversation(_speechConversation, kind: .recognition),
        );
      }
    }
    final voiceButton =
        speech == null || !canKeepRecording || (!hasModel && phase == null)
        ? null
        : _voiceButton(
            speech,
            assistant,
            phase,
            canRecord,
            hasPlayback,
            isContinuous,
            theme,
          );
    final workspaces = context.read<AiWorkspaceProvider?>();
    final lanManager = context.watch<LanConnectionManager?>();
    final legacyConnection = lanManager == null
        ? context.watch<LanConnection?>()
        : null;
    if (lanManager != null) {
      workspaces?.attachDeviceManager(
        lanManager,
        context.read<DeviceManagerProvider?>(),
      );
    }
    final agentId =
        workspaces?.sessions
            .where((s) => identical(s.assistant, assistant))
            .firstOrNull
            ?.id ??
        'main';
    final recLanId = parseLanDeviceAudioId(
      assistant.speechRecognitionHardwareId,
    );
    final synLanId = parseLanDeviceAudioId(assistant.speechSynthesisHardwareId);
    final boundConnections = {
      for (final connection
          in lanManager?.connectedConnections ??
              [
                if (legacyConnection != null && legacyConnection.connected)
                  legacyConnection,
              ])
        if (connection.device?.id case final id?)
          if (id == recLanId || id == synLanId) connection,
    };
    final isBoundToConnectedLan = boundConnections.isNotEmpty;
    final bindingsChanged = !setEquals(
      _lanVoiceActionSubs.keys.toSet(),
      boundConnections,
    );
    for (final connection in _lanVoiceActionSubs.keys.toList()) {
      if (!boundConnections.contains(connection)) {
        _lanVoiceActionSubs.remove(connection)?.cancel();
      }
    }
    for (final connection in boundConnections) {
      _lanVoiceActionSubs.putIfAbsent(
        connection,
        () => connection.voiceActions.listen((action) {
          if (!mounted) return;
          if (action == 'toggle') {
            _onLanVoiceToggle?.call();
          } else if (action == 'stop') {
            _onLanVoiceStop?.call();
          }
        }),
      );
    }
    if (isBoundToConnectedLan && speech != null && canKeepRecording) {
      _onLanVoiceToggle = () => _handleLanVoiceToggle(
        speech,
        assistant,
        phase,
        hasPlayback,
        isContinuous,
      );
      _onLanVoiceStop = () =>
          _handleLanVoiceStop(speech, assistant, phase, hasPlayback);
    } else {
      _onLanVoiceToggle = null;
      _onLanVoiceStop = null;
    }

    final hasWakeWords = assistant.speechWakeWords.isNotEmpty;
    final standby = hasWakeWords && !assistant.speechWakeActive;
    final paused = assistant.speechContinuousPaused || _continuousErrorBlocked;
    if (isBoundToConnectedLan) {
      final latest = messages.lastOrNull;
      final companionSubtitle = latest?.role == 'assistant'
          ? parseSpeechReply(latest!.content).speech ?? ''
          : '';
      final wireState = hasPlayback
          ? 'speaking'
          : assistant.busy
          ? 'thinking'
          : assistant.speechContinuousRecognition
          ? (paused
                ? 'muted'
                : standby
                ? 'standby'
                : 'listening')
          : (phase == .recording ? 'listening' : 'muted');
      final micMode = switch ((
        voiceButton != null,
        assistant.speechContinuousRecognition,
      )) {
        (false, _) => 'disabled',
        (true, true) =>
          paused
              ? 'idle'
              : standby
              ? 'standby'
              : 'listening',
        (true, false) => switch (isContinuous ? null : phase) {
          .recording => 'recording',
          .starting || .transcribing => 'working',
          null => canRecord ? 'idle' : 'disabled',
        },
      };
      if (bindingsChanged ||
          wireState != _lastPushedLanVoiceState ||
          micMode != _lastPushedLanMicMode ||
          companionSubtitle != _lastPushedLanSubtitle) {
        _lastPushedLanVoiceState = wireState;
        _lastPushedLanMicMode = micMode;
        _lastPushedLanSubtitle = companionSubtitle;
        final agentTitle = workspaces?.find(agentId)?.title ?? 'AI';
        scheduleMicrotask(() {
          if (!mounted) return;
          for (final connection in boundConnections) {
            if (!_lanVoiceActionSubs.containsKey(connection)) continue;
            connection.sendVoiceState(
              state: wireState,
              micMode: micMode,
              agentName: agentTitle,
              subtitle: companionSubtitle,
            );
          }
        });
      }
    } else {
      _lastPushedLanVoiceState = null;
      _lastPushedLanMicMode = null;
      _lastPushedLanSubtitle = null;
    }

    if (!identical(_findMessages, messages)) {
      _findMessages = messages;
      if (_findController.isOpen) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _findController.isOpen) {
            _findController.updateMessages(_findMessages);
          }
        });
      }
    }

    return ClipRRect(
      borderRadius: const BorderRadius.only(topLeft: Radius.circular(10)),
      child: ColoredBox(
        color: theme.secondary,
        child: ChatWorkspace(
          header: widget.header,
          assistant: assistant,
          theme: theme,
          activeTurnId: _visibleTurnId,
          onJumpToMessage: _showReply,
          onJumpToChanges: (id) => _showReply(id, alignBottom: true),
          onEditQueued: (id) => editQueuedMessage(
            id,
            assistant,
            _input,
            _inputFocus,
            _attachments,
            (items) => setState(() => _attachments = items),
          ),
          child: ListenableBuilder(
            listenable: _findController,
            builder: (context, child) => CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyF, control: true):
                    _openFind,
                const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
                    _openFind,
                if (_findController.isOpen) ...{
                  const SingleActivator(LogicalKeyboardKey.f3): _findNextMatch,
                  const SingleActivator(LogicalKeyboardKey.f3, shift: true):
                      _findPreviousMatch,
                  const SingleActivator(LogicalKeyboardKey.escape): _closeFind,
                },
              },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  child!,
                  Positioned(
                    top: 8,
                    left: 16,
                    right: 48,
                    child: IgnorePointer(
                      ignoring: !_findController.isOpen,
                      child: ExcludeFocus(
                        excluding: !_findController.isOpen,
                        child: Align(
                          alignment: Alignment.topRight,
                          child: !TickerMode.valuesOf(context).enabled
                              ? const SizedBox.shrink()
                              : AnimatedSwitcher(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 200),
                                  reverseDuration:
                                      MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 180),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            layoutBuilder: (currentChild, previousChildren) =>
                                Stack(
                                  alignment: Alignment.topRight,
                                  children: [
                                    ...previousChildren,
                                    ?currentChild,
                                  ],
                                ),
                            transitionBuilder: (child, animation) =>
                                FadeTransition(
                                  opacity: animation,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0, -0.14),
                                      end: Offset.zero,
                                    ).animate(animation),
                                    child: child,
                                  ),
                                ),
                            child: _findController.isOpen
                                ? KeyedSubtree(
                                    key: const ValueKey('ai-find-visible'),
                                    child: ChatFindBar(
                                      controller: _findController,
                                      textController: _findInput,
                                      inputFocusNode: _findFocus,
                                      theme: theme,
                                      onClose: _closeFind,
                                    ),
                                  )
                                : const SizedBox.shrink(
                                    key: ValueKey('ai-find-hidden'),
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            child: CustomMultiChildLayout(
              delegate: _ConversationLayout(hasMessages: messages.isNotEmpty),
            children: [
              LayoutId(
                id: _ConversationSlot.messages,
                child: _ConversationMessages(
                  loading: widget.loadingMessages,
                  loadingDelay: widget.loadingDelay,
                  bottomInset: messages.isNotEmpty
                      ? _ConversationLayout.messageOverlap
                      : 0,
                  child: messages.isEmpty
                      ? _Welcome(theme: theme)
                      : TextFieldTapRegion(
                          onTapOutside: (event) {
                            if (event.buttons == kPrimaryMouseButton &&
                                _conversationSelectionFocus.hasFocus) {
                              _conversationSelectionFocus.unfocus();
                            }
                          },
                          child: ChatHistorySelection(
                            key: _historySelection,
                            focusNode: _conversationSelectionFocus,
                            messages: messages,
                            onSelectionChanged: () =>
                                _historyWindow.currentState?.selectionChanged(),
                            hasUnloadedMessages: () =>
                                (_historyWindow.currentState?.hasEarlier ??
                                    false) ||
                                (_historyWindow.currentState?.hasLater ??
                                    false) ||
                                (_historyWindow
                                        .currentState
                                        ?.hasUnloadedSelectionContent ??
                                    false),
                            child: NotificationListener<Notification>(
                              key: PageStorageKey(
                                'assistant-history-${assistant.memoryOwner}',
                              ),
                              onNotification: _handleScrollNotification,
                              child: ChatHistoryWindow(
                                key: _historyWindow,
                                messages: messages,
                                controller: _scroll,
                                scrollbar: true,
                                historyId: assistant.memoryOwner,
                                followsLatest: () => _followLatest,
                                hasSelection: () =>
                                    _historySelection
                                        .currentState
                                        ?.hasSelection ??
                                    false,
                                onContentRangeChanged: () {
                                  _updateLatestButton();
                                  _syncVisibleTurn();
                                  _findController.notifyLayoutChanged();
                                },
                                itemBuilder: (message) => _messageView(
                                  assistant.chatSegment(message),
                                  theme,
                                  incoming[message.id] ?? const [],
                                  beforeUser: beforeUser.contains(message.id),
                                  paused:
                                      assistant.isParkedReply(message.id) ||
                                      assistant.isFlowPaused(message.id),
                                ),
                                onRangeChanged: (ids) => _messageViews
                                    .removeWhere((id, _) => !ids.contains(id)),
                                viewportBuilder: (context, child) =>
                                    ChatBottomFade(
                                      backgroundColor: theme.secondary,
                                      topFadeHeight: chatTopFadeHeight,
                                      child: Stack(
                                        fit: StackFit.expand,
                                        children: [
                                          KeyedSubtree(
                                            key: _findScopeKey,
                                            child: ScrollConfiguration(
                                              behavior: const AppScrollBehavior(
                                                scrollbars: false,
                                              ),
                                              child: SingleChildScrollView(
                                                key: const ValueKey(
                                                  'ai-message-scroll',
                                                ),
                                                controller: _scroll,
                                                padding:
                                                    const EdgeInsets.fromLTRB(
                                                      24,
                                                      chatTopFadeHeight,
                                                      24,
                                                      56,
                                                    ),
                                                child: child,
                                              ),
                                            ),
                                          ),
                                          Positioned.fill(
                                            child: IgnorePointer(
                                              child: ChatFindHighlightOverlay(
                                                controller: _findController,
                                                theme: theme,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                              ),
                            ),
                          ),
                        ),
                ),
              ),
              LayoutId(
                id: _ConversationSlot.composer,
                child:
                    widget.readOnly &&
                        assistant.pendingApproval == null &&
                        assistant.pendingUserInput == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 6),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          heightFactor: 1,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 820),
                            child: ChatComposer(
                              input: _input,
                              focusNode: _inputFocus,
                              scrollController: _inputScroll,
                              theme: theme,
                              assistant: assistant,
                              ready: ready && widget.loadingMessages == null,
                              onManageContext: widget.onManageContext,
                              onManageMemory: widget.onManageMemory,
                              voiceButton: voiceButton,
                              voiceRecording: phase != null && !isContinuous,
                              onSend: (fromKeyboard) => _send(
                                assistant,
                                fromKeyboard: fromKeyboard,
                                queueOnly: assistant.busy && !fromKeyboard,
                              ),
                              attachments: _attachments,
                              onAttachmentsChanged: (attachments) =>
                                  setState(() => _attachments = attachments),
                            ),
                          ),
                        ),
                      ),
              ),
              if (messages.isNotEmpty)
                LayoutId(
                  id: _ConversationSlot.latest,
                  child: IgnorePointer(
                    ignoring: !_showLatest,
                    child: ExcludeFocus(
                      excluding: !_showLatest,
                      child: ExcludeSemantics(
                        excluding: !_showLatest,
                        child: AnimatedSwitcher(
                          duration: MediaQuery.disableAnimationsOf(context)
                              ? Duration.zero
                              : PopupMenuTransition.duration,
                          switchInCurve: InteractionDecoration.animationCurve,
                          switchOutCurve: InteractionDecoration.animationCurve,
                          transitionBuilder: (child, animation) =>
                              FadeTransition(opacity: animation, child: child),
                          child: _showLatest
                              ? AppTooltip(
                                  key: const ValueKey('ai-latest-visible'),
                                  message: l10n.aiScrollToLatest,
                                  child: Semantics(
                                    label: l10n.aiScrollToLatest,
                                    button: true,
                                    child: TitleBarIconButton(
                                      key: const ValueKey(
                                        'ai-scroll-to-latest',
                                      ),
                                      theme: theme,
                                      isFocused: true,
                                      icon: Symbols.arrow_downward_rounded,
                                      size: 28,
                                      iconSize: 18,
                                      backgroundColor:
                                          theme.iconBackgroundColor,
                                      surfaceColor: theme.secondary,
                                      hoverColor: theme.interactionHoverColor(
                                        theme.iconBackgroundColor,
                                      ),
                                      onPressed: () => _scrollToEnd(
                                        force: true,
                                        animate: true,
                                      ),
                                    ),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        ),
      ),
    );
  }

  void _handleLanVoiceToggle(
    SpeechProvider speech,
    AiAssistantProvider assistant,
    SpeechCapturePhase? phase,
    bool hasPlayback,
    bool isContinuous,
  ) {
    if (assistant.speechContinuousRecognition) {
      final hasWakeWords = assistant.speechWakeWords.isNotEmpty;
      final standby = hasWakeWords && !assistant.speechWakeActive;
      final paused =
          assistant.speechContinuousPaused || _continuousErrorBlocked;
      if (hasPlayback && !isContinuous) {
        _playbackCooldownTimer?.cancel();
        _inPlaybackCooldown = false;
        _wasPlaying = false;
        speech.stopConversation(_speechConversation, kind: .synthesis);
        _silentOfflineOnRestore = false;
        setState(() => _continuousErrorBlocked = false);
        assistant.setSpeechContinuousState(paused: false, wakeActive: true);
        _resetWakeIdleTimer();
        return;
      }
      if (paused) {
        _silentOfflineOnRestore = false;
        setState(() => _continuousErrorBlocked = false);
        assistant.setSpeechContinuousState(
          paused: false,
          wakeActive: !hasWakeWords,
        );
        if (!hasWakeWords) _resetWakeIdleTimer();
        return;
      }
      if (standby) {
        assistant.setSpeechContinuousState(wakeActive: true);
        _resetWakeIdleTimer();
        return;
      }
      _wakeIdleTimer?.cancel();
      assistant.setSpeechContinuousState(paused: true, wakeActive: false);
      speech.stopConversation(_speechConversation, kind: .recognition);
      return;
    }
    if (phase == .recording) {
      speech.finishRecording(_speechConversation);
    } else if (phase == null && !speech.busy) {
      unawaited(_transcribe(speech));
    }
  }

  void _handleLanVoiceStop(
    SpeechProvider speech,
    AiAssistantProvider assistant,
    SpeechCapturePhase? phase,
    bool hasPlayback,
  ) {
    if (hasPlayback) {
      _playbackCooldownTimer?.cancel();
      _inPlaybackCooldown = false;
      _wasPlaying = false;
      speech.stopConversation(_speechConversation, kind: .synthesis);
    }
    if (assistant.speechContinuousRecognition) {
      _wakeIdleTimer?.cancel();
      assistant.setSpeechContinuousState(paused: true, wakeActive: false);
      speech.stopConversation(_speechConversation, kind: .recognition);
      return;
    }
    if (phase != null) {
      speech.stopConversation(_speechConversation, kind: .recognition);
    }
  }

  Widget _voiceButton(
    SpeechProvider speech,
    AiAssistantProvider assistant,
    SpeechCapturePhase? phase,
    bool canRecord,
    bool hasPlayback,
    bool isContinuous,
    AppTheme theme,
  ) {
    final l10n = context.l10n;
    if (assistant.speechContinuousRecognition) {
      final hasWakeWords = assistant.speechWakeWords.isNotEmpty;
      final standby = hasWakeWords && !assistant.speechWakeActive;
      final paused =
          assistant.speechContinuousPaused || _continuousErrorBlocked;
      final surface = theme.assistantQueueSurfaceColor;
      final directListening = !paused && !standby;
      final background = directListening
          ? theme.materialColors.error
          : !paused && standby
          ? theme.basePrimary
          : surface;
      final hover = directListening || (!paused && standby)
          ? theme.hoverColorForBackground(background)
          : null;
      final tooltip = paused
          ? l10n.speechResumeListening
          : standby
          ? l10n.speechStandbyListening
          : hasPlayback
          ? l10n.speechInterruptAndListen
          : l10n.speechContinuousListening;

      void handlePrimaryPress() {
        if (hasPlayback && !isContinuous) {
          _playbackCooldownTimer?.cancel();
          _inPlaybackCooldown = false;
          _wasPlaying = false;
          speech.stopConversation(_speechConversation, kind: .synthesis);
          _silentOfflineOnRestore = false;
          setState(() => _continuousErrorBlocked = false);
          assistant.setSpeechContinuousState(paused: false, wakeActive: true);
          _resetWakeIdleTimer();
          return;
        }
        if (paused) {
          _silentOfflineOnRestore = false;
          setState(() => _continuousErrorBlocked = false);
          assistant.setSpeechContinuousState(
            paused: false,
            wakeActive: !hasWakeWords,
          );
          if (!hasWakeWords) _resetWakeIdleTimer();
          return;
        }
        if (standby) {
          assistant.setSpeechContinuousState(wakeActive: true);
          _resetWakeIdleTimer();
          return;
        }
        _wakeIdleTimer?.cancel();
        assistant.setSpeechContinuousState(paused: true, wakeActive: false);
        speech.stopConversation(_speechConversation, kind: .recognition);
      }

      return GestureDetector(
        onSecondaryTapUp: paused
            ? null
            : (_) {
                _wakeIdleTimer?.cancel();
                assistant.setSpeechContinuousState(
                  paused: true,
                  wakeActive: false,
                );
                speech.stopConversation(
                  _speechConversation,
                  kind: .recognition,
                );
              },
        child: AppTooltip(
          message: tooltip,
          child: Semantics(
            label: tooltip,
            button: true,
            child: MenuItemSurface(
              key: const ValueKey('ai-voice-input'),
              theme: theme,
              surfaceColor: surface,
              backgroundColor: background,
              hoverColor: hover,
              borderRadius: BorderRadius.circular(15),
              onPressed: handlePrimaryPress,
              child: SizedBox(
                width: 30,
                height: 30,
                child: Icon(
                  paused ? Symbols.mic_rounded : Symbols.graphic_eq_rounded,
                  fill: 0,
                  size: 19,
                  color: directListening
                      ? theme.materialColors.onError
                      : !paused && standby
                      ? theme.materialColors.onPrimary
                      : theme.textColorPrimary,
                ),
              ),
            ),
          ),
        ),
      );
    }
    final manualPhase = isContinuous ? null : phase;
    final manualLabel = switch (manualPhase) {
      .recording => l10n.speechStopRecording,
      .starting => l10n.speechLoading,
      .transcribing => l10n.speechTranscribing,
      null => l10n.speechStartRecording,
    };
    final manualOnPressed = switch (manualPhase) {
      .recording => () => speech.finishRecording(_speechConversation),
      null when canRecord => () => unawaited(_transcribe(speech)),
      _ => null,
    };
    final manualRecording = manualPhase == .recording;
    final manualActiveColor = theme.materialColors.error;
    return AppTooltip(
      message: manualLabel,
      child: Semantics(
        label: manualLabel,
        button: true,
        enabled: manualOnPressed != null,
        child: MenuItemSurface(
          key: const ValueKey('ai-voice-input'),
          theme: theme,
          surfaceColor: theme.assistantQueueSurfaceColor,
          backgroundColor: manualRecording
              ? manualActiveColor
              : theme.assistantQueueSurfaceColor,
          hoverColor: manualRecording
              ? theme.hoverColorForBackground(manualActiveColor)
              : null,
          borderRadius: BorderRadius.circular(15),
          onPressed: manualOnPressed,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              switch (manualPhase) {
                .recording => Symbols.stop_rounded,
                .starting || .transcribing => Symbols.hourglass_top_rounded,
                null => Symbols.mic_rounded,
              },
              fill: 0,
              size: 19,
              color: manualRecording
                  ? theme.materialColors.onError
                  : manualPhase == null
                  ? theme.textColorPrimary
                  : theme.textColorSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageRepaintBoundary extends RepaintBoundary {
  const _MessageRepaintBoundary({
    required super.key,
    required super.child,
    required this.enabled,
  });

  final bool enabled;

  @override
  RenderRepaintBoundary createRenderObject(BuildContext context) =>
      _RenderMessageRepaintBoundary(enabled);

  @override
  void updateRenderObject(
    BuildContext context,
    covariant _RenderMessageRepaintBoundary renderObject,
  ) => renderObject.enabled = enabled;
}

class _RenderMessageRepaintBoundary extends RenderRepaintBoundary {
  _RenderMessageRepaintBoundary(this._enabled);

  bool _enabled;

  set enabled(bool value) {
    if (_enabled == value) return;
    _enabled = value;
    markNeedsCompositingBitsUpdate();
    markNeedsPaint();
  }

  @override
  bool get isRepaintBoundary => _enabled;
}

/// 仅在异步读取完成时交接进度提示和正文。已缓存的会话只播放外层切页动画。
class _ConversationMessages extends StatefulWidget {
  const _ConversationMessages({
    required this.loading,
    required this.loadingDelay,
    required this.bottomInset,
    required this.child,
  });

  final Widget? loading;
  final Duration loadingDelay;
  final double bottomInset;
  final Widget child;

  @override
  State<_ConversationMessages> createState() => _ConversationMessagesState();
}

class _ConversationMessagesState extends State<_ConversationMessages>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 180);
  late final AnimationController _fade;
  Timer? _delay;
  Widget? _indicator;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(vsync: this, duration: _duration, value: 1);
    if (widget.loading != null) _waitForMessages();
  }

  void _waitForMessages() {
    // 快读不显示进度条，防止数据到达后才闪出提示。
    _delay = Timer(widget.loadingDelay, () {
      setState(() => _indicator = widget.loading);
    });
  }

  @override
  void didUpdateWidget(_ConversationMessages oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.loading != null) {
      if (oldWidget.loading == null) _waitForMessages();
      if (_indicator != null) _indicator = widget.loading;
    } else if (oldWidget.loading != null) {
      _delay?.cancel();
      if (!_animate) {
        _indicator = null;
        return;
      }
      _fade.value = 0;
      // 首次排版 Markdown 和恢复滚动位置不应消耗正文渐变的时间。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || widget.loading != null) return;
        if (_indicator != null) setState(() => _indicator = null);
        if (!_fade.isCompleted) _fade.forward();
      });
    }
  }

  bool get _animate =>
      TickerMode.valuesOf(context).enabled &&
      !MediaQuery.disableAnimationsOf(context);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_animate && !_fade.isCompleted) _fade.value = 1;
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (widget.loading == null)
          FadeTransition(opacity: _fade, child: widget.child),
        if (_animate)
          IgnorePointer(
            child: Padding(
              padding: EdgeInsets.only(bottom: widget.bottomInset),
              child: AnimatedSwitcher(duration: _duration, child: _indicator),
            ),
          )
        else if (widget.loading != null && _indicator != null)
          IgnorePointer(
            child: Padding(
              padding: EdgeInsets.only(bottom: widget.bottomInset),
              child: _indicator,
            ),
          ),
      ],
    );
  }

  @override
  void dispose() {
    _delay?.cancel();
    _fade.dispose();
    super.dispose();
  }
}

enum _ConversationSlot { messages, composer, latest }

/// 先布局输入区，使渐变范围跟随输入区的实际可变高度。
/// 消息延伸到输入区上缘后方，避免产生单独的接缝。
class _ConversationLayout extends MultiChildLayoutDelegate {
  _ConversationLayout({required this.hasMessages});

  static const messageOverlap = 16.0;
  final bool hasMessages;

  @override
  void performLayout(Size size) {
    final composerSize = layoutChild(
      _ConversationSlot.composer,
      BoxConstraints(maxWidth: size.width, maxHeight: size.height),
    );
    final composerTop = size.height - composerSize.height;
    final overlap = hasMessages ? messageOverlap : 0.0;
    layoutChild(
      _ConversationSlot.messages,
      BoxConstraints.tight(Size(size.width, composerTop + overlap)),
    );
    positionChild(_ConversationSlot.messages, Offset.zero);
    positionChild(_ConversationSlot.composer, Offset(0, composerTop));
    if (hasChild(_ConversationSlot.latest)) {
      final buttonSize = layoutChild(
        _ConversationSlot.latest,
        BoxConstraints.tight(const Size(32, 32)),
      );
      final rightInset = ((size.width - 820) / 2).clamp(24.0, size.width);
      positionChild(
        _ConversationSlot.latest,
        Offset(
          (size.width - rightInset - buttonSize.width).clamp(0, size.width),
          (composerTop - buttonSize.height - 4).clamp(0, size.height),
        ),
      );
    }
  }

  @override
  bool shouldRelayout(_ConversationLayout oldDelegate) =>
      hasMessages != oldDelegate.hasMessages;
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.theme});

  final AppTheme theme;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 28,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 740),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: SvgPicture.asset(
                          'assets/images/branding/lilygobox_logo.svg',
                          width: 56,
                          height: 56,
                          fit: BoxFit.contain,
                          colorFilter: ColorFilter.mode(
                            theme.textColorPrimary,
                            BlendMode.srcIn,
                          ),
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        l10n.assistantGreeting,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 27,
                          fontWeight: FontWeight.w500,
                          height: 1.3,
                          color: theme.textColorPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.assistantDescription,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          height: 1.5,
                          color: theme.textColorTertiary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// 续接关系不是暂停状态。仅隐藏已被续接且没有实质内容的调度段，
// 不按耗时过滤：很短的工具操作、重试及审批也必须能展开查看。
bool _emptySwitchSegment(AiMessage item) =>
    item.nextReplyId != null &&
    item.role == 'assistant' &&
    item.status == AiResponseStatus.completed &&
    !item.isRoleplayOpening &&
    item.content.trim().isEmpty &&
    item.attachments.isEmpty &&
    item.processingSteps.isEmpty &&
    item.retries.isEmpty &&
    item.requestError == null &&
    item.toolName == null &&
    item.processEvents.every(
      (e) =>
          e.type == AiProcessEventType.status &&
          e.operationId == null &&
          e.toolName == null &&
          e.text.isEmpty &&
          (e.status == AiResponseStatus.connecting ||
              e.status == AiResponseStatus.awaitingReply ||
              e.status == AiResponseStatus.completed),
    );

// 仅投影聊天窗口，不改变模型上下文、历史消息或授权归属。未配对的记录单独折叠。
(List<AiMessage>, Map<String, List<AiMessage>>, Set<String>) _chatRows(
  List<AiMessage> source,
) {
  Set<String>? beforeUser;
  List<AiMessage>? rows;
  final incoming = <String, List<AiMessage>>{};
  var start = -1;
  for (var i = 0; i < source.length; i++) {
    final item = source[i];
    if (start < 0 && _emptySwitchSegment(item)) {
      rows ??= source.sublist(0, i);
      continue;
    }
    if (i > 0 && item.role == 'user' && !_isAgentInput(item)) {
      final previous = rows == null ? source[i - 1] : rows.lastOrNull;
      if (previous?.role == 'assistant') {
        (beforeUser ??= <String>{}).add(previous!.id);
      }
    }
    if (_isAgentInput(item)) {
      if (start < 0) start = i;
      continue;
    }
    if (start >= 0) {
      if (item.role == 'assistant' &&
          !item.isRoleplayOpening &&
          item.elapsed != null) {
        rows ??= source.sublist(0, start);
        incoming[item.id] = source.sublist(start, i);
      } else {
        rows?.addAll(source.getRange(start, i));
      }
      start = -1;
    }
    rows?.add(item);
  }
  if (start >= 0) rows?.addAll(source.skip(start));
  return (rows ?? source, incoming, beforeUser ?? const <String>{});
}

bool _isAgentInput(AiMessage message) => isStandaloneAgentInputMessage(message);

class _MessageView extends StatefulWidget {
  const _MessageView({
    super.key,
    required this.message,
    required this.theme,
    required this.incoming,
    required this.paused,
    required this.beforeUser,
  });

  final bool paused;
  final bool beforeUser;

  final List<AiMessage> incoming;

  final AiMessage message;
  final AppTheme theme;

  @override
  State<_MessageView> createState() => _MessageViewState();
}

class _MessageViewState extends State<_MessageView> {
  static const _maxUserBubbleHeight = 800.0;

  bool _detailsExpanded = false;
  bool _detailsHovered = false;
  bool _detailsFocused = false;
  bool _detailsRestored = false;
  ConversationScrollController? _userBubbleScrollController;
  ChatContentRegistry? _bubbleRegistry;
  ChatContentRegistry? _historyRegistry;

  ConversationScrollController _ensureUserBubbleScrollController() =>
      _userBubbleScrollController ??= ConversationScrollController(
        startAtEnd: false,
      );

  /// 长气泡跟踪自己的阅读位置，不把内部文字的补载位移传给历史列表。
  Widget _windowBubbleContent(Widget child) {
    final registry = _bubbleRegistry ??= ChatContentRegistry(
      controller: _ensureUserBubbleScrollController(),
      followsLatest: () => false,
      hasSelection: () => _historyRegistry?.hasSelection() ?? false,
      storageId: ('user-bubble', widget.message.id),
      onChanged: () {
        final registry = _bubbleRegistry;
        if (registry == null) return;
        registry.controller.hasUnloadedBefore = registry.hasEarlier;
        registry.controller.hasUnloadedAfter = registry.hasLater;
      },
    );
    _historyRegistry?.registerBubble(registry);
    return ChatContentScope(state: registry, child: child);
  }

  @override
  void dispose() {
    if (_bubbleRegistry case final registry?) {
      _historyRegistry?.unregisterBubble(registry);
      registry.dispose();
    }
    _userBubbleScrollController?.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final history = ChatContentScope.maybeOf(context);
    if (!identical(history, _historyRegistry)) {
      if (_bubbleRegistry case final registry?) {
        _historyRegistry?.unregisterBubble(registry);
        history?.registerBubble(registry);
      }
      _historyRegistry = history;
    }
    if (_detailsRestored) return;
    _detailsRestored = true;
    _detailsExpanded =
        PageStorage.maybeOf(context)?.readState(
          context,
          identifier: ValueKey('chat-details-${widget.message.id}'),
        ) ==
        true;
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    if (_isAgentInput(message)) {
      return AiProcessEventView.incoming(
        message,
        widget.theme,
        standalone: true,
      );
    }
    final isUser = message.role == 'user';
    final isCompaction = message.role == 'compaction';
    final l10n = context.l10n;
    final requestError = message.requestError;
    final errorText = isCompaction && message.status == AiResponseStatus.failed
        ? '${l10n.aiCompactionFailed}  ${switch (message.processingSteps.lastOrNull) {
            final step? => aiCompactionFailureText(l10n, step).split('\n').first,
            _ => requestError == null ? l10n.aiCompactionNoRecordedReason : aiErrorText(l10n, requestError),
          }}'
        : requestError == null
        ? null
        : '${l10n.aiTurnFailed}  ${aiErrorText(l10n, requestError)}';
    final events = isCompaction && message.processEvents.isEmpty
        ? [
            AiProcessEvent(
              type: message.processingSteps.isEmpty
                  ? AiProcessEventType.status
                  : AiProcessEventType.action,
              status: message.processingSteps.isEmpty ? message.status : null,
              toolName: 'compact_context',
              operationId: message.id,
              elapsed: message.elapsed ?? Duration.zero,
              action: message.processingSteps.lastOrNull,
            ),
          ]
        : message.processEvents;
    final unchanged =
        isCompaction &&
        message.processingSteps.lastOrNull?.arguments['outcome'] == 'unchanged';
    final timeline = visibleAiProcessTimeline(
      unchanged
          ? [
              for (final event in events)
                if (event.status != AiResponseStatus.completed) event,
            ]
          : events,
    );
    final turnFinished =
        !widget.paused &&
        switch (message.status) {
          AiResponseStatus.completed ||
          AiResponseStatus.failed ||
          AiResponseStatus.stopped => true,
          _ => false,
        };
    // 普通过程列表会隐藏完成状态。聊天详情单独在末尾展示一次，
    // 没有结束事件的旧记录和暂挂分段使用本段已保存的用时。
    Duration? completedAt;
    if (_detailsExpanded &&
        message.role == 'assistant' &&
        !widget.paused &&
        message.status == AiResponseStatus.completed) {
      completedAt = message.elapsed;
      for (final event in events.reversed) {
        if (event.type == AiProcessEventType.status &&
            event.operationId == null &&
            event.status == AiResponseStatus.completed) {
          completedAt = event.elapsed;
          break;
        }
      }
    }
    const singleLineVerticalPadding = 10.0;
    final verticalPadding = message.attachments.isNotEmpty
        ? 12.0
        : singleLineVerticalPadding;
    final horizontalPadding = isUser || message.attachments.isNotEmpty
        ? 12.0
        : 14.0;
    final bubbleContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (message.attachments.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final attachment in message.attachments)
                _AttachmentImageTile(
                  attachment: attachment,
                  theme: widget.theme,
                  isAssistant: !isUser,
                ),
            ],
          ),
        if (message.attachments.isNotEmpty && message.content.isNotEmpty)
          const SizedBox(height: 8),
        // 纯图片消息不构建空正文，避免空正文占用一行高度。
        if (message.content.isNotEmpty || message.attachments.isEmpty)
          ChatMessageBody(
            message: message,
            theme: widget.theme,
            allowExternalContent: !message.isRoleplayOpening,
            useParentSelectionArea: true,
          ),
      ],
    );
    // 即使每个字符独占一行也放得下时，短消息不创建内层滚动视口。
    final needsBubbleViewport =
        isUser &&
        (message.attachments.isNotEmpty ||
            (message.content.length + 1) *
                    MediaQuery.textScalerOf(context).scale(14) *
                    1.5 >
                _maxUserBubbleHeight);
    var bubbleRadius = const BorderRadius.all(Radius.circular(10));
    if (isUser) {
      // Measure a reference line, not the message or its attachments, so
      // wrapping and added content cannot change the corner radius.
      final painter = TextPainter(
        text: TextSpan(
          style: DefaultTextStyle.of(context).style
              .merge(ChatMessageBody.textStyle),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
        locale: Localizations.maybeLocaleOf(context),
      );
      bubbleRadius = capsuleRadiusForHeight(
        painter.preferredLineHeight + 2 * singleLineVerticalPadding,
      );
      painter.dispose();
    }
    final bubble = DecoratedBox(
      decoration: BoxDecoration(
        color: isUser ? widget.theme.primary : Colors.transparent,
        borderRadius: bubbleRadius,
      ),
      child: needsBubbleViewport
          ? Padding(
              padding: EdgeInsets.symmetric(vertical: verticalPadding),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxHeight: _maxUserBubbleHeight,
                ),
                child: ScrollableSelectionGuard(
                  child: AppScrollbar(
                    controller: _ensureUserBubbleScrollController(),
                    crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
                    child: SingleChildScrollView(
                      key: ValueKey('ai-user-bubble-scroll-${message.id}'),
                      controller: _ensureUserBubbleScrollController(),
                      padding: EdgeInsets.symmetric(
                        horizontal: horizontalPadding,
                      ),
                      child: ChatMessageBody.usesContentSegments(message)
                          ? _windowBubbleContent(bubbleContent)
                          : bubbleContent,
                    ),
                  ),
                ),
              ),
            )
          : Padding(
              padding: EdgeInsets.symmetric(
                horizontal: horizontalPadding,
                vertical: verticalPadding,
              ),
              child: bubbleContent,
            ),
    );
    final messageContent = Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Padding(padding: const EdgeInsets.only(bottom: 4), child: bubble),
    );
    final content = Semantics(
      container: true,
      explicitChildNodes: true,
      child: messageContent,
    );
    // 聊天标题与展开的时间轴都从本段开始计时。
    final elapsed =
        message.elapsed ??
        (message.interrupted ? events.lastOrNull?.elapsed : null);
    final terminalEventAt =
        _detailsExpanded && message.interrupted && turnFinished
        ? elapsed
        : completedAt;
    if (isUser ||
        (!widget.paused &&
            !isCompaction &&
            elapsed == null &&
            !message.interrupted &&
            message.previousReplyId == null &&
            message.nextReplyId == null)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message.role == 'assistant')
            SpeechReplyCard(
              key: ValueKey('ai-voice-reply-${message.id}'),
              message: message,
              theme: widget.theme,
            ),
          content,
          if (isUser || turnFinished)
            ChatMessageActions(message: message, theme: widget.theme),
        ],
      );
    }
    final waiting =
        message.flowInputId != null &&
        message.status == null &&
        context.read<AiAssistantProvider>().isIndependentPending(
          message.flowInputId!,
        );
    final resuming =
        message.previousReplyId != null &&
        !turnFinished &&
        message.processEvents.isEmpty &&
        message.content.isEmpty;
    final processSummary = widget.paused
        ? (
            label: l10n.aiTaskPaused,
            icon: Symbols.pause_circle_rounded,
            fill: 0.0,
            highlight: false,
          )
        : message.status == AiResponseStatus.executingTools &&
              context.read<AiAssistantProvider>().organizingReply(message.id)
        ? (
            label: l10n.agentStorageOrganizing,
            icon: Symbols.memory,
            fill: 0.0,
            highlight: false,
          )
        : waiting || resuming
        ? (
            label: waiting ? l10n.aiTaskSwitchWaiting : l10n.aiTaskResuming,
            icon: waiting
                ? Symbols.hourglass_empty_rounded
                : Symbols.play_circle_rounded,
            fill: 0.0,
            highlight: false,
          )
        : aiMessageProcessSummary(context, message);
    final statusColor = message.interrupted && turnFinished
        ? widget.theme.warningColor
        : processSummary?.highlight == true
        ? Theme.of(context).colorScheme.error
        : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Focus(
              onFocusChange: (focused) =>
                  setState(() => _detailsFocused = focused),
              child: MouseRegion(
                onEnter: (_) => setState(() => _detailsHovered = true),
                onExit: (_) => setState(() => _detailsHovered = false),
                child: MenuItemSurface(
                  key: ValueKey('ai-response-details-${message.id}'),
                  theme: widget.theme,
                  backgroundColor: Colors.transparent,
                  surfaceColor: widget.theme.primary,
                  hoverColor: widget.theme.secondaryTextHoverColor,
                  borderRadius: AppCornerRadius.settingsPanel,
                  onPressed: () {
                    final selection = context
                        .findAncestorStateOfType<SelectionAreaState>();
                    selection?.selectableRegion.clearSelection();
                    selection?.selectableRegion.hideToolbar();
                    setState(() => _detailsExpanded = !_detailsExpanded);
                    PageStorage.maybeOf(context)?.writeState(
                      context,
                      _detailsExpanded,
                      identifier: ValueKey('chat-details-${message.id}'),
                    );
                  },
                  child: InteractionDecoration.color(
                  palette: widget.theme,
                  color: _detailsHovered || _detailsFocused
                      ? widget.theme.textColorPrimary
                      : widget.theme.textColorTertiary,
                  builder: (context, color) => Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (processSummary != null) ...[
                          Icon(
                            processSummary.icon,
                            size: 12,
                            fill: processSummary.fill,
                            color: statusColor ?? color,
                          ),
                          const SizedBox(width: 8),
                        ],
                        Flexible(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                if (processSummary != null) ...[
                                  TextSpan(text: processSummary.label),
                                  if (elapsed != null || !message.interrupted)
                                    const TextSpan(text: ' · '),
                                ],
                                if (elapsed != null || !message.interrupted)
                                  TextSpan(
                                    text: l10n.aiResponseElapsed(
                                      aiDuration(
                                        context,
                                        elapsed ?? Duration.zero,
                                        live: !turnFinished && !widget.paused,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            style: TextStyle(
                              color: statusColor ?? color,
                              fontSize: 12,
                              fontFeatures: aiTimeFigures,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        AnimatedRotation(
                          turns: _detailsExpanded ? .25 : 0,
                          duration: const Duration(milliseconds: 150),
                          child: Icon(
                            Symbols.chevron_right_rounded,
                            size: 16,
                            color: statusColor ?? color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              ),
            ),
          ),
        ),
        Divider(height: 1, color: widget.theme.dividerColor),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          reverseDuration: const Duration(milliseconds: 200),
          switchInCurve: Curves.easeOut,
          switchOutCurve: Curves.easeIn,
          transitionBuilder: (child, animation) => SizeTransition(
            sizeFactor: animation,
            alignment: Alignment.topCenter,
            child: FadeTransition(opacity: animation, child: child),
          ),
          layoutBuilder: (currentChild, previousChildren) => Stack(
            alignment: Alignment.topCenter,
            children: [
              for (final child in [...previousChildren, ?currentChild])
                ProcessDetailsInteraction(
                  key: child.key,
                  enabled: identical(child, currentChild),
                  child: child,
                ),
            ],
          ),
          child: _detailsExpanded
              ? Padding(
                  key: const ValueKey('ai-response-details-expanded'),
                  padding: const EdgeInsets.fromLTRB(0, 10, 0, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ...responseModelDetails(l10n, widget.theme, message),
                      const SizedBox(height: 8),
                      if (events.isNotEmpty ||
                          widget.incoming.isNotEmpty ||
                          terminalEventAt != null)
                        Builder(
                          builder: (context) {
                            final visibleTimeline = [
                              for (final entry in timeline)
                                if (!(turnFinished &&
                                    entry.event.type ==
                                        AiProcessEventType.status &&
                                    entry.event.status ==
                                        AiResponseStatus.thinking))
                                  entry,
                            ];
                            final incomingCount = widget.incoming.length;
                            final totalCount =
                                incomingCount +
                                visibleTimeline.length +
                                (terminalEventAt != null ? 1 : 0);
                            return ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 300),
                              child: ScrollableSelectionGuard(
                                child: ProcessDetailsScrollView.builder(
                                  active: !turnFinished && !widget.paused,
                                  itemCount: totalCount,
                                  itemBuilder: (context, index) {
                                    if (index < incomingCount) {
                                      return AiProcessEventView.incoming(
                                        widget.incoming[index],
                                        widget.theme,
                                      );
                                    }
                                    final timelineIndex = index - incomingCount;
                                    if (timelineIndex <
                                        visibleTimeline.length) {
                                      final entry =
                                          visibleTimeline[timelineIndex];
                                      return AiProcessEventView(
                                        key: ValueKey(entry.id),
                                        event: entry.event,
                                        processSnapshot: context
                                            .read<AiAssistantProvider>()
                                            .processSnapshot,
                                        onStopProcess: context
                                            .read<AiAssistantProvider>()
                                            .stopProcess,
                                        theme: widget.theme,
                                        operationEvents: entry.events,
                                        reasoningEnd: entry.reasoningEnd,
                                        liveElapsed:
                                            !turnFinished && !widget.paused
                                            ? context
                                                  .read<AiAssistantProvider>()
                                                  .liveProcessElapsed(
                                                    message,
                                                    entry.event,
                                                  )
                                            : null,
                                        inlineCompaction: !isCompaction,
                                        isThinking:
                                            message.status ==
                                                AiResponseStatus.thinking &&
                                            !widget.paused &&
                                            identical(entry.event, events.last),
                                      );
                                    }
                                    return AiProcessEventView(
                                      key: ValueKey(
                                        message.interrupted
                                            ? 'ai-interrupted-${message.id}'
                                            : 'ai-completed-${message.id}',
                                      ),
                                      event: AiProcessEvent(
                                        type: AiProcessEventType.status,
                                        status: message.status,
                                        elapsed: terminalEventAt!,
                                      ),
                                      theme: widget.theme,
                                      interrupted: message.interrupted,
                                    );
                                  },
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                )
              : const SizedBox(
                  key: ValueKey('ai-response-details-collapsed'),
                  width: double.infinity,
                ),
        ),
        if (message.role == 'assistant')
          SpeechReplyCard(
            key: ValueKey('ai-voice-reply-${message.id}'),
            message: message,
            theme: widget.theme,
          ),
        if (message.content.isNotEmpty) content,
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Symbols.error_outline_rounded,
                  fill: 0,
                  size: 16,
                  color: Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    errorText,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (turnFinished && message.role == 'assistant')
          MessageChangesCard(
            message: message,
            theme: widget.theme,
            topSpacing: message.content.isEmpty && errorText == null ? 10 : 4,
          ),
        if (turnFinished || (widget.paused && message.finishedAt != null))
          ChatMessageActions(
            message: message,
            theme: widget.theme,
            visibleError: errorText,
          )
        // 暂未显示操作栏时，沿用操作栏下方的留白，避免下一条气泡贴住分割线。
        else if (widget.beforeUser)
          const SizedBox(height: 16),
      ],
    );
  }
}

class _AttachmentImageTile extends StatefulWidget {
  const _AttachmentImageTile({
    required this.attachment,
    required this.theme,
    required this.isAssistant,
  });

  final AiImageAttachment attachment;
  final AppTheme theme;
  final bool isAssistant;

  @override
  State<_AttachmentImageTile> createState() => _AttachmentImageTileState();
}

class _AttachmentImageTileState extends State<_AttachmentImageTile> {
  Future<Uint8List?>? _loadFuture;

  @override
  void initState() {
    super.initState();
    _initLoad();
  }

  @override
  void didUpdateWidget(covariant _AttachmentImageTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.attachment.mediaFile != widget.attachment.mediaFile ||
        oldWidget.attachment.bytes.length != widget.attachment.bytes.length) {
      _initLoad();
    }
  }

  void _initLoad() {
    final attachment = widget.attachment;
    if (attachment.bytes.isNotEmpty) {
      _loadFuture = null;
    } else if (attachment.isStoredLocally) {
      _loadFuture = MediaImageStore.instance.readBytes(attachment.mediaFile!);
    } else {
      _loadFuture = null;
    }
  }

  Widget _buildBox(Uint8List bytes) {
    final maxWidth = widget.isAssistant ? 360.0 : 100.0;
    final maxHeight = widget.isAssistant ? 280.0 : 100.0;
    return ImageClipboardMenu(
      bytes: bytes,
      theme: widget.theme,
      resolveFilePath: widget.attachment.isStoredLocally
          ? () async => (await MediaImageStore.instance.fileFor(
              widget.attachment.mediaFile!,
            )).path
          : null,
      child: ClipRRect(
        borderRadius: AppCornerRadius.chatThumbnail,
        child: ColoredBox(
          color: widget.theme.secondary,
          child: widget.isAssistant
              ? ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: maxWidth,
                    maxHeight: maxHeight,
                  ),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                )
              : Image.memory(
                  bytes,
                  width: 100,
                  height: 100,
                  fit: BoxFit.contain,
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.attachment.bytes.isNotEmpty) {
      return _buildBox(widget.attachment.bytes);
    }
    final size = widget.isAssistant ? 160.0 : 100.0;
    if (_loadFuture == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: widget.theme.secondary,
          borderRadius: AppCornerRadius.chatThumbnail,
        ),
        alignment: Alignment.center,
        child: Icon(
          Symbols.broken_image_rounded,
          color: widget.theme.textColorTertiary,
        ),
      );
    }
    return FutureBuilder<Uint8List?>(
      future: _loadFuture,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (snapshot.connectionState != ConnectionState.done) {
          return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: widget.theme.secondary,
              borderRadius: AppCornerRadius.chatThumbnail,
            ),
            alignment: Alignment.center,
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: widget.theme.textColorTertiary,
              ),
            ),
          );
        }
        if (data == null || data.isEmpty) {
          return Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              color: widget.theme.secondary,
              borderRadius: AppCornerRadius.chatThumbnail,
            ),
            alignment: Alignment.center,
            child: Icon(
              Symbols.broken_image_rounded,
              color: widget.theme.textColorTertiary,
            ),
          );
        }
        return _buildBox(data);
      },
    );
  }
}
