/*
 * @Description: 构建双层 AI 输入区，承载附件与待处理引导并提供键盘发送和模型选择。
 */

import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../core/clipboard/image_clipboard.dart';
import '../../../../core/context_menu/right_click_menu.dart';
import '../../../../core/context_menu/text_selection_menu.dart';
import '../../../../core/keyboard/shortcut_modifiers.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/definition.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/widgets/app_notice.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/card_shadow.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/empty_line_selection.dart';
import '../../../../core/widgets/image_clipboard_menu.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/popup_menu_surface.dart';
import '../../../../core/widgets/popup_menu_transition.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../data/local_process_runner.dart' show LocalRunningProcess;
import '../../domain/models.dart';
import '../../state/agent_workspace_provider.dart';
import '../../state/provider.dart';
import 'agent_message_source.dart';
import 'approval_panel.dart';
import 'chat_workspace.dart';
import 'composer_metric_style.dart';
import 'image_generation_button.dart';
import 'model_selector.dart';
import 'permissions_button.dart';
import 'process_terminal.dart';
import 'queue_reorder.dart';
import 'task_plan_card.dart';
import 'usage_chart_colors.dart';
import 'user_input_panel.dart';

enum _ComposerTool { permissions, model }

/// 后层承载队列与附件，前层保留独立文字输入区。
void editQueuedMessage(
  String id,
  AiAssistantProvider assistant,
  TextEditingController input,
  FocusNode focusNode,
  List<AiImageAttachment> attachments,
  ValueChanged<List<AiImageAttachment>> onAttachmentsChanged,
) {
  final message = assistant.takePendingGuidance(id);
  if (message == null) return;
  final draft = input.text;
  final text = [
    message.content,
    if (draft.isNotEmpty) draft,
  ].where((part) => part.isNotEmpty).join('\n');
  input.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
  onAttachmentsChanged([...message.attachments, ...attachments]);
  focusNode.requestFocus();
}

class ChatComposer extends StatelessWidget {
  static const _attachmentButtonSize = 28.0;
  static const _toolGap = 4.0;
  static const _sendButtonSize = 30.0;
  static const _labelPreviewWidth = 96.0;
  static const framePadding = EdgeInsets.all(5);
  // Keep the editor and frame corners aligned without using the live height.
  static const _frameReferenceHeight = 56.0;
  static final outerRadius = capsuleRadiusForHeight(_frameReferenceHeight);
  static final inputRadius = capsuleRadiusForHeight(
    _frameReferenceHeight - framePadding.vertical,
  );

  const ChatComposer({
    super.key,
    required this.input,
    required this.focusNode,
    required this.scrollController,
    required this.theme,
    required this.assistant,
    required this.ready,
    required this.onSend,
    required this.attachments,
    required this.onAttachmentsChanged,
    this.onManageContext,
    this.onManageMemory,
    this.voiceButton,
    this.voiceRecording = false,
    this.readClipboardImage,
    this.readClipboardImages = ImageClipboard.readPngs,
  });

  final TextEditingController input;
  final FocusNode focusNode;
  final ScrollController scrollController;
  final AppTheme theme;
  final AiAssistantProvider assistant;
  final bool ready;
  final ValueChanged<bool> onSend;
  final List<AiImageAttachment> attachments;
  final ValueChanged<List<AiImageAttachment>> onAttachmentsChanged;
  final VoidCallback? onManageContext;
  final VoidCallback? onManageMemory;
  final Widget? voiceButton;
  final bool voiceRecording;
  final Future<Uint8List?> Function()? readClipboardImage;
  final Future<List<({String name, Uint8List bytes, String mimeType})>>
  Function()
  readClipboardImages;

  Future<void> _pickFiles(BuildContext context) async {
    final files = await openFiles();
    if (files.isEmpty) return;
    final selected = <AiImageAttachment>[...attachments];
    final paths = <String>[];
    var addedImage = false;
    for (final file in files) {
      final target = file.path.isNotEmpty ? file.path : file.name;
      if (ImageClipboard.isSupportedImagePath(target)) {
        final image = await ImageClipboard.readImageAttachment(
          target,
          await file.readAsBytes(),
        );
        selected.add(
          AiImageAttachment(
            name: image.name,
            bytes: image.bytes,
            mimeType: image.mimeType,
          ),
        );
        addedImage = true;
      } else if (file.path.isNotEmpty) {
        paths.add(file.path);
      }
    }
    if (addedImage) onAttachmentsChanged(selected);
    if (paths.isNotEmpty) _insertPaths(paths);
  }

  Future<void> _pickFolders(BuildContext context) async {
    try {
      final selected = await getDirectoryPaths();
      if (!context.mounted) return;
      final paths = [
        for (final path in selected.whereType<String>())
          if (path.isNotEmpty) path,
      ];
      if (paths.isNotEmpty) _insertPaths(paths);
    } catch (_) {
      if (context.mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          context.l10n.aiPermissionFolderFailed,
        );
      }
    }
  }

  void _insertText(String text) {
    if (text.isEmpty) return;
    final selection = input.selection;
    final start = selection.isValid ? selection.start : input.text.length;
    final end = selection.isValid ? selection.end : start;
    if (focusNode.context case final editingContext?) {
      if (editingContext.mounted) {
        Actions.invoke(
          editingContext,
          ReplaceTextIntent(
            input.value.copyWith(
              selection: TextSelection.collapsed(offset: end),
            ),
            text,
            TextRange(start: start, end: end),
            SelectionChangedCause.keyboard,
          ),
        );
        return;
      }
    }
    final nextText = input.text.replaceRange(start, end, text);
    input.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + text.length),
    );
  }

  void _insertPaths(List<String> paths) {
    final cleaned = [
      for (final path in paths)
        if (path.isNotEmpty) path,
    ];
    if (cleaned.isEmpty) return;
    final selection = input.selection;
    final start = selection.isValid ? selection.start : input.text.length;
    final previous = start > 0 ? input.text[start - 1] : '';
    final needsSeparator =
        previous.isNotEmpty &&
        previous != ' ' &&
        previous != '\n' &&
        previous != '\r' &&
        previous != '\t';
    final separator = cleaned.length > 1 ? '\n' : ' ';
    _insertText('${needsSeparator ? separator : ''}${cleaned.join('\n')}');
    focusNode.requestFocus();
  }

  Future<void> _pasteImage(BuildContext context) async {
    var images = <({String name, Uint8List bytes, String mimeType})>[];
    var paths = const <String>[];
    try {
      if (readClipboardImage case final singleReader?) {
        final single = await singleReader();
        if (single != null) {
          images = [
            (name: 'clipboard.png', bytes: single, mimeType: 'image/png'),
          ];
        }
      } else if (readClipboardImages != ImageClipboard.readPngs) {
        images = await readClipboardImages();
      } else {
        final payload = await ImageClipboard.readImagesAndPaths();
        images = payload.images;
        paths = payload.paths;
      }
    } catch (error, stack) {
      developer.log(
        'Image clipboard read failed',
        name: 'ImageClipboard',
        error: error,
        stackTrace: stack,
      );
      if (context.mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          context.l10n.aiPasteImageFailed,
        );
      }
    }
    if (!context.mounted) return;
    if (images.isNotEmpty || paths.isNotEmpty) {
      if (images.isNotEmpty) {
        onAttachmentsChanged([
          ...attachments,
          for (final image in images)
            AiImageAttachment(
              name: image.name,
              bytes: image.bytes,
              mimeType: image.mimeType,
            ),
        ]);
      }
      if (paths.isNotEmpty) _insertPaths(paths);
      return;
    }
    final text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    if (text == null || text.isEmpty) return;
    _insertText(text);
  }

  Widget _attachmentStrip(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: assistant.runningProcessesRevision,
      builder: (context, _, _) {
        final running = assistant.runningProcesses;
        final hasRunning = running.isNotEmpty;
        final hasQueue = assistant.pendingGuidance.isNotEmpty;
        final hasFiles = attachments.isNotEmpty;
        final child = !hasRunning && !hasQueue && !hasFiles
            ? const SizedBox.shrink()
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (hasRunning)
                    _RunningProcessesStrip(
                      bottomInset: hasQueue || hasFiles ? 0 : 7,
                      theme: theme,
                      assistant: assistant,
                      processes: running,
                    ),
                  if (hasRunning && (hasQueue || hasFiles))
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Divider(
                        key: const ValueKey('ai-running-processes-divider'),
                        height: 1,
                        thickness: 1,
                        color: theme.dividerColor,
                      ),
                    ),
                  if (hasQueue)
                    _PendingGuidance(
                      bottomInset: hasFiles ? 0 : 7,
                      theme: theme,
                      assistant: assistant,
                      onEdit: (id) => editQueuedMessage(
                        id,
                        assistant,
                        input,
                        focusNode,
                        attachments,
                        onAttachmentsChanged,
                      ),
                    ),
                  if (hasFiles && hasQueue)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Divider(
                        key: const ValueKey('ai-queue-attachments-divider'),
                        height: 1,
                        thickness: 1,
                        color: theme.dividerColor,
                      ),
                    ),
                  if (hasFiles)
                    _ComposerAttachments(
                      topInset: hasQueue || hasRunning ? 0 : 7,
                      attachments: attachments,
                      theme: theme,
                      onAttachmentsChanged: onAttachmentsChanged,
                    ),
                ],
              );
        // 零时长 AnimatedSize 在附件改变尺寸时可能在布局中再次标记自身。
        if (MediaQuery.disableAnimationsOf(context)) return child;
        return AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.bottomCenter,
          child: child,
        );
      },
    );
  }

  Widget _actionButton({
    required AppTheme theme,
    required Key key,
    required String label,
    String? hint,
    required IconData icon,
    bool filled = false,
    double size = 32,
    required VoidCallback? onPressed,
  }) => AppTooltip(
    message: hint == null ? label : '$label\n$hint',
    child: Semantics(
      label: label,
      hint: hint,
      button: true,
      child: TitleBarIconButton(
        key: key,
        theme: theme,
        isFocused: true,
        isActive: filled,
        icon: icon,
        size: size,
        iconSize: 20,
        backgroundColor: theme.textColorPrimary,
        hoverColor: theme.textColorSecondary,
        iconColor: theme.assistantQueueSurfaceColor,
        onPressed: onPressed,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final request = assistant.pendingApproval;
    final question = assistant.pendingUserInput;
    final card = PopupMenuPageTransition(
      child: request != null
          ? _pendingCard(
              request.id,
              (countdown) => AssistantApprovalPanel(
                request: request,
                theme: theme,
                inputFocus: focusNode,
                countdown: countdown,
                onResolve: (approve) =>
                    assistant.resolveTool(request.id, approve: approve),
              ),
            )
          : question != null
          ? _pendingCard(
              question.id,
              (countdown) => AssistantUserInputPanel(
                request: question,
                theme: theme,
                inputFocus: focusNode,
                countdown: countdown,
                onSubmit: (answers) =>
                    assistant.resolveUserInput(question.id, answers),
                onCancel: () => assistant.cancelUserInput(question.id),
              ),
            )
          : EmptyLineSelection(child: _buildInput(context)),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(child: card),
        _ComposerMetrics(
          key: ObjectKey(assistant),
          theme: theme,
          assistant: assistant,
          onManageContext: onManageContext,
          onManageMemory: onManageMemory,
        ),
      ],
    );
  }

  Widget _pendingCard(String id, Widget Function(Widget) panel) => Listener(
    key: ValueKey(id),
    behavior: HitTestBehavior.opaque,
    onPointerDown: (_) => assistant.keepPendingRequest(id),
    child: Focus(
      canRequestFocus: false,
      onFocusChange: (focused) {
        if (focused) assistant.keepPendingRequest(id);
      },
      child: panel(
        ValueListenableBuilder(
          valueListenable: assistant.requestCountdown,
          builder: (context, countdown, _) {
            if (countdown == null || countdown.id != id) {
              return const SizedBox.shrink();
            }
            final l10n = context.l10n;
            return Padding(
              padding: const EdgeInsetsDirectional.only(start: 8),
              child: AppTooltip(
                message: l10n.aiRequestCountdownHint,
                child: Text(
                  l10n.aiRequestCountdown(countdown.seconds),
                  key: const ValueKey('ai-request-countdown'),
                  style: TextStyle(
                    color: theme.textColorSecondary,
                    fontSize: 12,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    ),
  );

  ({bool permissionCompact, bool modelCompact}) _toolbarLayout(
    BuildContext context,
    double width,
  ) {
    final l10n = context.l10n;
    var space =
        width -
        (_attachmentButtonSize +
            _toolGap +
            ImageGenerationButton.buttonSize +
            _toolGap +
            AssistantPermissionsButton.compactWidth +
            ModelSelector.compactWidth +
            _toolGap +
            _sendButtonSize +
            (voiceButton == null ? 0 : _toolGap + _sendButtonSize));
    final labelStyle = DefaultTextStyle.of(context).style.copyWith(
      fontSize: 12,
      fontWeight: MediaQuery.boldTextOf(context) ? FontWeight.bold : null,
    );
    final painter = TextPainter(
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
      maxLines: 1,
      ellipsis: '…',
    );
    double measure(String label) {
      painter.text = TextSpan(text: label, style: labelStyle);
      painter.layout();
      return painter.width.ceilToDouble();
    }

    final permissionWidth =
        measure(
          AssistantPermissionsButton.labelFor(l10n, assistant.permissions.mode),
        ) +
        AssistantPermissionsButton.labelChromeWidth;
    final modelLabelWidth = measure(
      ModelSelector.labelFor(
        l10n,
        assistant.selectedModel,
        assistant.reasoningEffort,
      ),
    );
    painter.dispose();

    final modelPreview = math.min(modelLabelWidth, _labelPreviewWidth);
    final candidates = [
      (tool: _ComposerTool.permissions, width: permissionWidth),
      (
        tool: _ComposerTool.model,
        width: modelPreview + ModelSelector.labelChromeWidth,
      ),
    ]..sort((first, second) => first.width.compareTo(second.width));
    final expanded = <_ComposerTool>{};
    for (final (:tool, :width) in candidates) {
      if (space < width) break;
      expanded.add(tool);
      space -= width;
    }

    return (
      permissionCompact: !expanded.contains(_ComposerTool.permissions),
      modelCompact: !expanded.contains(_ComposerTool.model),
    );
  }

  Widget _buildInput(BuildContext context) {
    final l10n = context.l10n;
    return _ComposerDropTarget(
      theme: theme,
      onDropImages: (dropped) =>
          onAttachmentsChanged([...attachments, ...dropped]),
      onDropPaths: _insertPaths,
      child: Padding(
        padding: framePadding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _attachmentStrip(context),
            AnimatedBuilder(
              animation: focusNode,
              builder: (context, child) => TextFieldTapRegion(
                // 第一层空白属于输入区，按住时不能被当作框外点击而失焦。
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTapDown: (_) => focusNode.requestFocus(),
                  child: AnimatedContainer(
                    key: const ValueKey('ai-composer-input-layer'),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    decoration: BoxDecoration(
                      borderRadius: inputRadius,
                      border: Border.all(
                        color: focusNode.hasFocus
                            ? theme.basePrimary
                            : Colors.transparent,
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: inputRadius,
                      child: ColoredBox(
                        key: const ValueKey('ai-composer-input-background'),
                        color: theme.assistantQueueSurfaceColor,
                        child: child,
                      ),
                    ),
                  ),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 9),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Focus(
                      onKeyEvent: (_, event) {
                        // 不截获输入法候选确认，也不改变 Shift+Enter 换行行为。
                        if (event is KeyDownEvent &&
                            event.logicalKey == LogicalKeyboardKey.enter &&
                            !AppShortcutModifiers.instance.isShiftPressed &&
                            input.value.composing.isCollapsed) {
                          if (!voiceRecording &&
                              assistant.canSendMessage &&
                              (input.text.trim().isNotEmpty ||
                                  attachments.isNotEmpty)) {
                            onSend(true);
                          }
                          return KeyEventResult.handled;
                        }
                        return KeyEventResult.ignored;
                      },
                      child: Actions(
                        actions: <Type, Action<Intent>>{
                          PasteTextIntent: CallbackAction<PasteTextIntent>(
                            onInvoke: (_) {
                              if (!voiceRecording) {
                                unawaited(_pasteImage(context));
                              }
                              return null;
                            },
                          ),
                        },
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight:
                                MediaQuery.textScalerOf(context).scale(14) *
                                1.5 *
                                8,
                          ),
                          child: AppScrollbar(
                            scrollbarKey: const ValueKey('ai-input-scrollbar'),
                            controller: scrollController,
                            child: SingleChildScrollView(
                              controller: scrollController,
                              primary: false,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: TextField(
                                  key: const ValueKey('ai-message-input'),
                                  contextMenuBuilder: (menuContext, editable) =>
                                      AppTextSelectionMenu.buildWithPaste(
                                        menuContext,
                                        editable,
                                        () => unawaited(_pasteImage(context)),
                                      ),
                                  controller: input,
                                  readOnly: voiceRecording,
                                  selectionWidthStyle: ui.BoxWidthStyle.tight,
                                  focusNode: focusNode,
                                  minLines: 1,
                                  maxLines: null,
                                  scrollPhysics:
                                      const NeverScrollableScrollPhysics(),
                                  textInputAction: TextInputAction.newline,
                                  cursorColor: theme.basePrimary,
                                  style: TextStyle(
                                    color: theme.textColorPrimary,
                                    fontSize: 14,
                                    height: 1.5,
                                  ),
                                  decoration: InputDecoration(
                                    hintText: assistant.busy
                                        ? l10n.aiGuidanceHint
                                        : l10n.aiInputHint,
                                    hintStyle: TextStyle(
                                      color: theme.textColorTertiary,
                                    ),
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    disabledBorder: InputBorder.none,
                                    filled: false,
                                    isCollapsed: true,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.only(left: 16, right: 10),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final (:permissionCompact, :modelCompact) =
                              _toolbarLayout(context, constraints.maxWidth);
                          return Row(
                            children: [
                              _AttachMenuButton(
                                theme: theme,
                                size: _attachmentButtonSize,
                                onPickFiles: () => _pickFiles(context),
                                onPickFolders: () => _pickFolders(context),
                              ),
                              const SizedBox(width: _toolGap),
                              AssistantPermissionsButton(
                                theme: theme,
                                assistant: assistant,
                                compact: permissionCompact,
                              ),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      ImageGenerationButton(
                                        theme: theme,
                                        assistant: assistant,
                                      ),
                                      const SizedBox(width: _toolGap),
                                      Flexible(
                                        child: ModelSelector(
                                          theme: theme,
                                          assistant: assistant,
                                          compact: modelCompact,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (voiceButton case final button?) ...[
                                const SizedBox(width: _toolGap),
                                button,
                              ],
                              const SizedBox(width: _toolGap),
                              ValueListenableBuilder<TextEditingValue>(
                                valueListenable: input,
                                builder: (context, value, _) =>
                                    (assistant.busy ||
                                            assistant.organizingMemory) &&
                                        value.text.trim().isEmpty &&
                                        attachments.isEmpty
                                    ? _actionButton(
                                        theme: theme,
                                        key: const ValueKey('ai-stop-button'),
                                        label: l10n.aiStop,
                                        icon: Symbols.stop_rounded,
                                        filled: true,
                                        size: _sendButtonSize,
                                        onPressed: assistant.busy
                                            ? assistant.stopGeneration
                                            : assistant.stopMemoryConsolidation,
                                      )
                                    : assistant.canContinue &&
                                          value.text.trim().isEmpty &&
                                          attachments.isEmpty
                                    ? _actionButton(
                                        theme: theme,
                                        key: const ValueKey(
                                          'ai-continue-button',
                                        ),
                                        label: l10n.aiContinue,
                                        icon: Symbols.play_arrow_rounded,
                                        filled: true,
                                        size: _sendButtonSize,
                                        onPressed: voiceRecording
                                            ? null
                                            : () => onSend(false),
                                      )
                                    : _actionButton(
                                        theme: theme,
                                        key: assistant.busy
                                            ? const ValueKey('ai-queue-button')
                                            : const ValueKey('ai-send-button'),
                                        label: assistant.busy
                                            ? l10n.aiQueueTask
                                            : ready
                                            ? l10n.aiSend
                                            : l10n.aiSetupAction,
                                        hint: assistant.busy
                                            ? l10n.aiQueueTaskHint
                                            : null,
                                        icon: assistant.busy
                                            ? Symbols.playlist_add_rounded
                                            : Symbols.arrow_upward_rounded,
                                        size: _sendButtonSize,
                                        onPressed:
                                            voiceRecording ||
                                                !assistant.canSendMessage ||
                                                value.text.trim().isEmpty &&
                                                    attachments.isEmpty
                                            ? null
                                            : () => onSend(false),
                                      ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ComposerMetrics extends StatelessWidget {
  const _ComposerMetrics({
    super.key,
    required this.theme,
    required this.assistant,
    required this.onManageContext,
    required this.onManageMemory,
  });

  final AppTheme theme;
  final AiAssistantProvider assistant;
  final VoidCallback? onManageContext;
  final VoidCallback? onManageMemory;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: assistant,
    builder: (context, _) {
      final l10n = context.l10n;
      final plan = assistant.viewedPlan;
      final zh = Localizations.localeOf(context).languageCode == 'zh';
      final cacheUsage = assistant.latestCacheUsage;
      final compacting = assistant.compacting.value;
      final totalUsedTokens = assistant.estimatedTotalContextTokens;
      final displayRatio =
          (totalUsedTokens / assistant.contextBudgetTokens).clamp(0.0, 1.0);
      return Padding(
        padding: const EdgeInsetsDirectional.only(start: 8, end: 8, top: 5),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _OutputSpeedMetric(theme: theme, assistant: assistant),
            _ComposerMetric(
              key: const ValueKey('ai-cache-usage-metric'),
              theme: theme,
              label: l10n.aiCacheHit,
              ratio: cacheUsage?.cacheHitRatio,
              detailTitle: l10n.aiCacheUsageDetails,
              figures: switch (cacheUsage) {
                AiTokenUsage(:final cachedTokens?, :final inputTokens?) =>
                  '${_compactTokenCount(cachedTokens)} / ${_compactTokenCount(inputTokens)}',
                _ => null,
              },
              details: _CacheUsageDetails(theme: theme, usage: cacheUsage),
            ),
            _ComposerMetric(
              key: const ValueKey('ai-context-usage-metric'),
              theme: theme,
              label: compacting ? l10n.aiContextCompacting : l10n.aiContextUsed,
              busyHint: compacting ? l10n.aiCompactionCancelHint : null,
              ratio: displayRatio,
              detailBarColor: UsageChartColors.green,
              contextMenuItems: (close) => [
                if (onManageContext case final manageContext?)
                  RightClickMenuItem(
                    key: const ValueKey('ai-context-menu-manage-chat'),
                    label: l10n.agentStorageManageContext,
                    icon: Symbols.chat_rounded,
                    onTap: () {
                      close();
                      manageContext();
                    },
                  ),
                RightClickMenuItem(
                  key: const ValueKey('ai-compaction-context-menu-action'),
                  label: compacting
                      ? l10n.aiCancelCompaction
                      : l10n.agentStorageCompactNow,
                  icon: compacting
                      ? Symbols.stop_rounded
                      : Symbols.compress_rounded,
                  isEnabled: !assistant.stopRequested,
                  showDivider: true,
                  onTap: () {
                    close();
                    if (compacting) {
                      assistant.cancelContextCompaction();
                    } else {
                      unawaited(_compactContext(context, assistant));
                    }
                  },
                ),
                RightClickMenuItem(
                  key: const ValueKey('ai-context-menu-delete-chat'),
                  label: l10n.agentStorageDeleteChat,
                  icon: Symbols.delete_rounded,
                  isEnabled: !assistant.busy,
                  onTap: () {
                    close();
                    unawaited(_confirmClearChat(context, theme, assistant));
                  },
                ),
              ],
              detailTitle: l10n.aiContextUsageDetails,
              figures:
                  '~${_compactTokenCount(totalUsedTokens)} / ${_compactTokenCount(assistant.contextBudgetTokens)}',
              progress: _ContextUsageProgressBar(
                theme: theme,
                totalRatio: displayRatio,
                systemPromptRatio:
                    assistant.estimatedSystemPromptTokens /
                    assistant.contextBudgetTokens,
                toolDefinitionRatio:
                    assistant.estimatedToolDefinitionTokens /
                    assistant.contextBudgetTokens,
                summaryRatio:
                    assistant.estimatedSummaryTokens /
                    assistant.contextBudgetTokens,
                toolOutputRatio:
                    assistant.estimatedToolOutputTokens /
                    assistant.contextBudgetTokens,
                attachmentRatio:
                    assistant.estimatedAttachmentTokens /
                    assistant.contextBudgetTokens,
                roleplayRatio:
                    assistant.estimatedRoleplayTokens /
                    assistant.contextBudgetTokens,
                streamedRatio:
                    assistant.estimatedStreamedTokens /
                    assistant.contextBudgetTokens,
              ),
              details: _ContextUsageDetails(theme: theme, assistant: assistant),
            ),
            _ComposerMetric(
              key: const ValueKey('ai-task-plan-metric'),
              theme: theme,
              label: zh ? '计划进度' : 'Plan Progress',
              ratio: plan.total == 0 ? null : plan.done / plan.total,
              reading: plan.total == 0
                  ? '--'
                  : '${(plan.done * 100 / plan.total).round()}%',
              hint: zh ? '查看当前计划' : 'View Current Plan',
              detailTitle: plan.tasks.isEmpty ? '' : plan.groupTitle,
              popupWidth: 540,
              detailReading: plan.tasks.isEmpty ? '' : plan.progress,
              taskOwner: assistant,
              progress: TaskSegments(theme: theme, plan: plan),
              details: TaskPlanDetails(
                key: ValueKey(plan.groupId),
                theme: theme,
                assistant: assistant,
              ),
            ),
            if (onManageMemory case final manageMemory?)
              _MemoryMetric(
                key: const ValueKey('ai-memory-metric'),
                theme: theme,
                assistant: assistant,
                onManageMemory: manageMemory,
              ),
          ],
        ),
      );
    },
  );
}

class _OutputSpeedMetric extends StatelessWidget {
  const _OutputSpeedMetric({required this.theme, required this.assistant});

  final AppTheme theme;
  final AiAssistantProvider assistant;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final active = assistant.isSelectedReplyActive;
    final completedRate = assistant.latestReplySpeed;
    return AppTooltip(
      key: const ValueKey('ai-output-speed-metric'),
      message: l10n.aiAverageOutputSpeedHint,
      child: Padding(
        padding: ComposerMetricStyle.padding,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Symbols.speed_rounded,
              size: 16,
              color: theme.textColorTertiary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                l10n.aiAverageOutputSpeed,
                style: ComposerMetricStyle.barLabel(theme),
              ),
            ),
            const SizedBox(width: 4),
            ValueListenableBuilder<double?>(
              valueListenable: assistant.liveReplySpeed,
              builder: (context, estimate, _) {
                final rate = active ? estimate : completedRate;
                return Text(
                  rate == null
                      ? '—'
                      : l10n.aiOutputTokensPerSecond(
                          '${active ? '~' : ''}${rate.toStringAsFixed(1)}',
                        ),
                  style: ComposerMetricStyle.barValue(theme),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _confirmClearChat(
  BuildContext context,
  AppTheme theme,
  AiAssistantProvider assistant,
) async {
  if (assistant.busy) return;
  final l10n = context.l10n;
  final workspaces = context.read<AiWorkspaceProvider?>();
  final confirmed = await showAppConfirmation(
    constraints: const BoxConstraints(maxWidth: 440),
    context: context,
    theme: theme,
    actionKey: 'delete-chat',
    destructive: true,
    title: l10n.agentStorageDeleteChat,
    description: l10n.agentStorageDeleteChatHint,
    confirmLabel: l10n.delete,
  );
  if (confirmed && !assistant.busy) {
    assistant.clearConversation();
    if (workspaces != null) {
      // 保存失败由工作区自动重试，避免未等待的异步错误冒泡。
      unawaited(workspaces.flush().catchError((Object _) {}));
    }
  }
}

String _compactTokenCount(int tokens) {
  for (final (scale, suffix) in const [
    (1000000000, 'B'),
    (1000000, 'M'),
    (1000, 'K'),
  ]) {
    if (tokens >= scale) {
      final number = (tokens / scale).toStringAsFixed(1);
      return '${number.endsWith('.0') ? number.substring(0, number.length - 2) : number}$suffix';
    }
  }
  return '$tokens';
}

class _ComposerMetric extends StatefulWidget {
  const _ComposerMetric({
    super.key,
    required this.theme,
    required this.label,
    required this.ratio,
    required this.detailTitle,
    required this.details,
    this.figures,
    this.detailBarColor,
    this.reading,
    this.hint,
    this.popupWidth = 300,
    this.detailReading,
    this.taskOwner,
    this.progress,
    this.busyHint,
    this.contextMenuItems,
  });

  final AppTheme theme;
  final String label;
  final double? ratio;
  final String detailTitle;
  final Widget details;
  final String? figures;
  final Color? detailBarColor;
  final double popupWidth;
  final String? reading, hint, detailReading;
  final AiAssistantProvider? taskOwner;
  final Widget? progress;
  final String? busyHint;
  final List<RightClickMenuItem> Function(VoidCallback close)? contextMenuItems;

  @override
  State<_ComposerMetric> createState() => _ComposerMetricState();
}

class _ComposerMetricState extends State<_ComposerMetric> {
  final _detailsMenu = MenuController();
  final _contextMenu = RightClickMenuController();
  var _openRevision = 0;

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final ratio = widget.ratio;
    final tenthsOfPercent = ratio == null ? null : (ratio * 1000).round();
    final percentText =
        widget.reading ??
        switch (tenthsOfPercent) {
          null => '—',
          0 when ratio! > 0 => '<0.1%',
          1000 when ratio! < 1 => '>99.9%',
          _ => '${(tenthsOfPercent / 10).toStringAsFixed(1)}%',
        };
    final l10n = context.l10n;
    final reading =
        widget.reading ??
        (ratio == null ? l10n.aiCacheNotReported : percentText);
    final owner = widget.taskOwner;
    final menuItems = owner == null
        ? widget.contextMenuItems
        : (VoidCallback close) => [
            RightClickMenuItem(
              key: const ValueKey('ai-task-plan-menu-manage'),
              label: Localizations.localeOf(context).languageCode == 'zh'
                  ? '管理任务计划'
                  : 'Manage task plans',
              icon: Symbols.assignment_rounded,
              onTap: () {
                close();
                WorkspaceOpenTasks().dispatch(context);
              },
            ),
          ];
    final tooltip =
        widget.hint ??
        widget.busyHint ??
        (menuItems == null
            ? l10n.aiMetricDetailsHint
            : l10n.aiMetricMoreActionsHint);
    final busy = widget.busyHint != null;
    final semanticLabel = busy ? widget.label : '${widget.label}: $reading';
    final detailsAnchor = RawMenuAnchor(
      controller: _detailsMenu,
      onOpen: () {
        if (mounted) setState(() => _openRevision++);
      },
      overlayBuilder: (context, info) {
        const inset = 8.0;
        final size = info.overlaySize;
        final anchor = info.anchorRect;
        final width = math.min(
          widget.popupWidth,
          math.max(0.0, size.width - inset * 2),
        );
        final left = (anchor.right - width)
            .clamp(inset, math.max(inset, size.width - width - inset))
            .toDouble();
        final above = math.max(0.0, anchor.top - inset * 2);
        final below = math.max(0.0, size.height - anchor.bottom - inset * 2);
        final opensAbove = above >= 190 || above >= below;
        return Positioned(
          left: left,
          width: width,
          top: opensAbove ? null : anchor.bottom + inset,
          bottom: opensAbove ? size.height - anchor.top + inset : null,
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            onTapOutside: (_) => _detailsMenu.close(),
            child: Focus(
              autofocus: true,
              onKeyEvent: (_, event) {
                if (event.logicalKey != LogicalKeyboardKey.escape) {
                  return KeyEventResult.ignored;
                }
                if (event is KeyDownEvent) _detailsMenu.close();
                return KeyEventResult.handled;
              },
              child: PopupMenuTransition(
                key: ValueKey(_openRevision),
                alignment: opensAbove
                    ? Alignment.bottomRight
                    : Alignment.topRight,
                child: PopupMenuSurface.panel(
                  key: ValueKey('${widget.key}-details'),
                  theme: theme,
                  maxHeight: opensAbove ? above : below,
                  topInset: 10,
                  child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: _MetricDetailsFrame(
                        theme: theme,
                        title: widget.detailTitle,
                        reading: widget.detailReading ?? percentText,
                        prefix: owner != null
                            ? (Localizations.localeOf(context).languageCode == 'zh'
                                  ? '当前计划'
                                  : 'Current Plan')
                            : widget.detailReading == null
                            ? null
                            : widget.label,
                        progress: widget.progress,
                        figures: widget.figures,
                        ratio: ratio,
                        barColor: widget.detailBarColor ?? theme.basePrimary,
                        child: widget.details,
                      ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      builder: (context, controller, _) => AppTooltip(
        message: tooltip,
        child: Semantics(
          label: semanticLabel,
          hint: widget.busyHint,
          button: true,
          expanded: controller.isOpen,
          child: MenuItemSurface(
            theme: theme,
            backgroundColor: theme.secondaryTextHoverColor.withValues(alpha: 0),
            surfaceColor: theme.secondary,
            hoverColor: theme.secondaryTextHoverColor,
            borderRadius: AppCornerRadius.actionButton,
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
            child: Padding(
              padding: ComposerMetricStyle.padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 14,
                    child: CircularProgressIndicator(
                      value: busy ? null : ratio ?? 0,
                      strokeWidth: 2,
                      backgroundColor: theme.textColorTertiary.withValues(
                        alpha: 0.28,
                      ),
                      color: theme.basePrimary,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      widget.label,
                      style: ComposerMetricStyle.barLabel(theme),
                    ),
                  ),
                  if (!busy) ...[
                    const SizedBox(width: 4),
                    Text(
                      percentText,
                      style: ComposerMetricStyle.barValue(theme),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final trigger = Semantics(
      container: true,
      explicitChildNodes: true,
      child: detailsAnchor,
    );
    if (menuItems == null) return trigger;
    return RightClickMenuBuilder.buildMenuAnchor(
      context: context,
      controller: _contextMenu,
      menuItems: menuItems(_contextMenu.close),
      theme: theme,
      fitWidthToItems: true,
      onSecondaryTap: _detailsMenu.close,
      child: trigger,
    );
  }

  @override
  void dispose() {
    _contextMenu.close();
    super.dispose();
  }
}

class _MemoryMetric extends StatefulWidget {
  const _MemoryMetric({
    super.key,
    required this.theme,
    required this.assistant,
    required this.onManageMemory,
  });

  final AppTheme theme;
  final AiAssistantProvider assistant;
  final VoidCallback onManageMemory;

  @override
  State<_MemoryMetric> createState() => _MemoryMetricState();
}

class _MemoryMetricState extends State<_MemoryMetric> {
  final _detailsMenu = MenuController();
  final _contextMenu = RightClickMenuController();
  var _openRevision = 0;
  Future<int>? _countFuture;

  Future<int> _loadCount() async =>
      (await widget.assistant.storage?.memories(widget.assistant.memoryOwner))
          ?.length ??
      0;

  @override
  void dispose() {
    _contextMenu.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = widget.theme;
    final assistant = widget.assistant;
    final statusText = assistant.useMemory
        ? l10n.aiMemoryStatusOn
        : l10n.aiMemoryStatusOff;
    final semanticLabel = '${l10n.agentStorageMemories}: $statusText';
    final detailsAnchor = RawMenuAnchor(
      controller: _detailsMenu,
      onOpen: () {
        if (!mounted) return;
        setState(() {
          _openRevision++;
          _countFuture = _loadCount();
        });
      },
      overlayBuilder: (context, info) {
        const inset = 8.0;
        final size = info.overlaySize;
        final anchor = info.anchorRect;
        final width = math.min(300.0, math.max(0.0, size.width - inset * 2));
        final left = (anchor.right - width)
            .clamp(inset, math.max(inset, size.width - width - inset))
            .toDouble();
        final above = math.max(0.0, anchor.top - inset * 2);
        final below = math.max(0.0, size.height - anchor.bottom - inset * 2);
        final opensAbove = above >= 190 || above >= below;
        return Positioned(
          left: left,
          width: width,
          top: opensAbove ? null : anchor.bottom + inset,
          bottom: opensAbove ? size.height - anchor.top + inset : null,
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            onTapOutside: (_) => _detailsMenu.close(),
            child: Focus(
              autofocus: true,
              onKeyEvent: (_, event) {
                if (event.logicalKey != LogicalKeyboardKey.escape) {
                  return KeyEventResult.ignored;
                }
                if (event is KeyDownEvent) _detailsMenu.close();
                return KeyEventResult.handled;
              },
              child: PopupMenuTransition(
                key: ValueKey(_openRevision),
                alignment: opensAbove
                    ? Alignment.bottomRight
                    : Alignment.topRight,
                child: PopupMenuSurface.panel(
                  key: ValueKey('${widget.key}-details'),
                  theme: theme,
                  maxHeight: opensAbove ? above : below,
                  topInset: 10,
                  child: SingleChildScrollView(
                    primary: false,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: FutureBuilder<int>(
                        future: _countFuture,
                        builder: (context, snapshot) {
                          final count = snapshot.data;
                          final memoryModel = assistant.memoryFollowsChat
                              ? l10n.aiMemoryFollowChatModel
                              : assistant.auxiliaryModels.memory?.model ??
                                    l10n.aiAuxiliarySelectRequired;
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              OverflowBar(
                                spacing: 8,
                                overflowSpacing: 2,
                                alignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    l10n.agentStorageMemories,
                                    style: ComposerMetricStyle.heading(theme),
                                  ),
                                  if (count != null)
                                    Text(
                                      l10n.aiMemorySavedCount(count),
                                      style: ComposerMetricStyle.value(theme),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              _MetricDetailRow(
                                theme: theme,
                                label: l10n.agentStorageMemoryEnabled,
                                value: assistant.useMemory
                                    ? l10n.aiMemoryEnabledState
                                    : l10n.aiMemoryDisabledState,
                              ),
                              const SizedBox(height: 4),
                              _MetricDetailRow(
                                theme: theme,
                                label: l10n.agentStorageAutoMemoryTitle,
                                value: assistant.autoSaveMemory
                                    ? l10n.aiMemoryEnabledState
                                    : l10n.aiMemoryDisabledState,
                              ),
                              const SizedBox(height: 4),
                              _MetricDetailRow(
                                theme: theme,
                                label: l10n.agentStorageMemoryModel,
                                value: memoryModel,
                              ),
                            ],
                          );
                        },
                      ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
      builder: (context, controller, _) => AppTooltip(
        message: l10n.aiMemoryMetricHint,
        child: Semantics(
          label: semanticLabel,
          button: true,
          expanded: controller.isOpen,
          child: MenuItemSurface(
            theme: theme,
            backgroundColor: theme.secondaryTextHoverColor.withValues(alpha: 0),
            surfaceColor: theme.secondary,
            hoverColor: theme.secondaryTextHoverColor,
            borderRadius: AppCornerRadius.actionButton,
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
            child: Padding(
              padding: ComposerMetricStyle.padding,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Symbols.memory,
                    size: 16,
                    color: theme.textColorTertiary,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      l10n.agentStorageMemories,
                      style: ComposerMetricStyle.barLabel(theme),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(statusText, style: ComposerMetricStyle.barValue(theme)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    return RightClickMenuBuilder.buildMenuAnchor(
      context: context,
      controller: _contextMenu,
      menuItems: [
        RightClickMenuItem(
          key: const ValueKey('ai-memory-menu-manage'),
          label: l10n.agentStorageManage,
          icon: Symbols.memory,
          onTap: () {
            _contextMenu.close();
            widget.onManageMemory();
          },
        ),
      ],
      theme: theme,
      fitWidthToItems: true,
      onSecondaryTap: _detailsMenu.close,
      child: detailsAnchor,
    );
  }
}

class _MetricDetailsFrame extends StatelessWidget {
  const _MetricDetailsFrame({
    required this.theme,
    required this.title,
    required this.reading,
    required this.figures,
    required this.ratio,
    this.prefix,
    this.progress,
    required this.barColor,
    required this.child,
  });

  final AppTheme theme;
  final String? prefix;
  final String title;
  final String reading;
  final String? figures;
  final double? ratio;
  final Widget child;
  final Widget? progress;
  final Color barColor;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OverflowBar(
        spacing: 8,
        overflowSpacing: 2,
        alignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            [
              if (prefix case final label?) ...[
                label,
                if (title.isNotEmpty) ' · ',
              ],
              title,
              if (reading.isNotEmpty) '  $reading',
            ].join(),
            style: ComposerMetricStyle.heading(theme),
          ),
          if (figures != null)
            Text(figures!, style: ComposerMetricStyle.value(theme)),
        ],
      ),
      const SizedBox(height: 8),
      progress ??
          ClipRRect(
            borderRadius: AppCornerRadius.linearProgress,
            child: LinearProgressIndicator(
              value: ratio ?? 0,
              minHeight: 4,
              color: barColor,
              backgroundColor: theme.dividerColor,
            ),
          ),
      const SizedBox(height: 10),
      child,
    ],
  );
}

class _CacheUsageDetails extends StatelessWidget {
  const _CacheUsageDetails({required this.theme, required this.usage});

  final AppTheme theme;
  final AiTokenUsage? usage;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final rows = <(String, int?, Color?)>[
      (l10n.aiCacheInputTokens, usage?.inputTokens, null),
      (l10n.aiCacheCachedTokens, usage?.cachedTokens, theme.basePrimary),
      (l10n.aiCacheUncachedTokens, usage?.uncachedTokens, theme.dividerColor),
      (l10n.aiCacheOutputTokens, usage?.outputTokens, null),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (usage?.cacheHitRatio == null)
          Text(
            l10n.aiCacheNotReportedHint,
            style: ComposerMetricStyle.value(theme),
          ),
        for (final (label, value, swatch) in rows)
          if (value case final count?)
            _MetricDetailRow(
              theme: theme,
              label: label,
              value: l10n.aiMetricTokenCount(count),
              swatch: swatch,
            ),
      ],
    );
  }
}

class _ContextUsageDetails extends StatelessWidget {
  const _ContextUsageDetails({required this.theme, required this.assistant});

  final AppTheme theme;
  final AiAssistantProvider assistant;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final lastCompaction = assistant.lastCompaction;
    final toolOutputTokens = assistant.estimatedToolOutputTokens;
    final attachmentTokens = assistant.estimatedAttachmentTokens;
    final roleplayTokens = assistant.estimatedRoleplayTokens;
    final streamedTokens = assistant.estimatedStreamedTokens;
    final totalUsedTokens = assistant.estimatedTotalContextTokens;
    final untilCompaction = math.max(
      0,
      assistant.contextCompactionThresholdTokens - totalUsedTokens,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _MetricDetailRow(
          theme: theme,
          label: l10n.aiContextBudgetUsage,
          value: l10n.aiMetricTokenCount(totalUsedTokens),
        ),
        _MetricDetailRow(
          theme: theme,
          label: zh ? '系统提示词' : 'System prompt',
          value: l10n.aiMetricTokenCount(assistant.estimatedSystemPromptTokens),
          swatch: UsageChartColors.coral,
        ),
        _MetricDetailRow(
          theme: theme,
          label: zh ? '工具定义' : 'Tool definitions',
          value: l10n.aiMetricTokenCount(
            assistant.estimatedToolDefinitionTokens,
          ),
          swatch: UsageChartColors.magenta,
        ),
        _MetricDetailRow(
          theme: theme,
          label: zh ? '对话消息' : 'Messages',
          value: l10n.aiMetricTokenCount(assistant.estimatedMessageTokens),
          swatch: UsageChartColors.green,
        ),
        if (toolOutputTokens > 0)
          _MetricDetailRow(
            theme: theme,
            label: zh ? '工具输出' : 'Tool outputs',
            value: l10n.aiMetricTokenCount(toolOutputTokens),
            swatch: UsageChartColors.orange,
          ),
        if (attachmentTokens > 0)
          _MetricDetailRow(
            theme: theme,
            label: zh ? '附件' : 'Attachments',
            value: l10n.aiMetricTokenCount(attachmentTokens),
            swatch: UsageChartColors.indigo,
          ),
        _MetricDetailRow(
          theme: theme,
          label: l10n.aiContextSummaryUsage,
          value: l10n.aiMetricTokenCount(assistant.estimatedSummaryTokens),
          swatch: UsageChartColors.blue,
        ),
        if (roleplayTokens > 0)
          _MetricDetailRow(
            theme: theme,
            label: zh ? '角色卡设定' : 'Roleplay prompt',
            value: l10n.aiMetricTokenCount(roleplayTokens),
            swatch: UsageChartColors.teal,
          ),
        if (streamedTokens > 0)
          _MetricDetailRow(
            theme: theme,
            label: zh ? '当前生成中' : 'Streaming output',
            value: l10n.aiMetricTokenCount(streamedTokens),
            swatch: UsageChartColors.amber,
          ),
        _MetricDetailRow(
          theme: theme,
          label: l10n.agentStorageContextBudget,
          value: l10n.aiMetricTokenCount(assistant.contextBudgetTokens),
        ),
        _MetricDetailRow(
          theme: theme,
          label: l10n.aiContextCompactionThreshold,
          value: l10n.aiMetricTokenCount(
            assistant.contextCompactionThresholdTokens,
          ),
        ),
        _MetricDetailRow(
          theme: theme,
          label: zh ? '距自动压缩还剩' : 'Until auto-compact',
          value: l10n.aiMetricTokenCount(untilCompaction),
        ),
        _MetricDetailRow(
          theme: theme,
          label: l10n.aiContextLastCompaction,
          value: lastCompaction == null
              ? l10n.aiContextNoCompaction
              : '${_compactTokenCount(lastCompaction.before)} → ${_compactTokenCount(lastCompaction.after)}',
        ),
      ],
    );
  }
}

class _ContextUsageProgressBar extends StatelessWidget {
  const _ContextUsageProgressBar({
    required this.theme,
    required this.totalRatio,
    required this.systemPromptRatio,
    required this.toolDefinitionRatio,
    required this.summaryRatio,
    required this.toolOutputRatio,
    required this.attachmentRatio,
    required this.roleplayRatio,
    required this.streamedRatio,
  });

  final AppTheme theme;
  final double totalRatio;
  final double systemPromptRatio;
  final double toolDefinitionRatio;
  final double summaryRatio;
  final double toolOutputRatio;
  final double attachmentRatio;
  final double roleplayRatio;
  final double streamedRatio;

  @override
  Widget build(BuildContext context) {
    final total = totalRatio.clamp(0.0, 1.0);
    double span(double prev, double ratio) => ratio <= 0
        ? prev
        : math.min(prev + math.max(ratio, 0.008), total);
    final systemPromptEnd = span(0, systemPromptRatio);
    final toolDefinitionEnd = span(systemPromptEnd, toolDefinitionRatio);
    final summaryEnd = math.min(toolDefinitionEnd + summaryRatio, total);
    final toolOutputEnd = math.min(summaryEnd + toolOutputRatio, total);
    final attachmentEnd = math.min(toolOutputEnd + attachmentRatio, total);
    final roleplayEnd = math.min(attachmentEnd + roleplayRatio, total);
    final streamedEnd = math.min(roleplayEnd + streamedRatio, total);
    return ClipRRect(
      borderRadius: AppCornerRadius.linearProgress,
      child: Stack(
        children: [
          LinearProgressIndicator(
            value: total,
            minHeight: 4,
            color: UsageChartColors.green,
            backgroundColor: theme.dividerColor,
          ),
          if (streamedRatio > 0)
            LinearProgressIndicator(
              value: streamedEnd,
              minHeight: 4,
              color: UsageChartColors.amber,
              backgroundColor: Colors.transparent,
            ),
          if (roleplayRatio > 0)
            LinearProgressIndicator(
              value: roleplayEnd,
              minHeight: 4,
              color: UsageChartColors.teal,
              backgroundColor: Colors.transparent,
            ),
          if (attachmentRatio > 0)
            LinearProgressIndicator(
              value: attachmentEnd,
              minHeight: 4,
              color: UsageChartColors.indigo,
              backgroundColor: Colors.transparent,
            ),
          if (toolOutputRatio > 0)
            LinearProgressIndicator(
              value: toolOutputEnd,
              minHeight: 4,
              color: UsageChartColors.orange,
              backgroundColor: Colors.transparent,
            ),
          if (summaryRatio > 0)
            LinearProgressIndicator(
              value: summaryEnd,
              minHeight: 4,
              color: UsageChartColors.blue,
              backgroundColor: Colors.transparent,
            ),
          if (toolDefinitionRatio > 0)
            LinearProgressIndicator(
              value: toolDefinitionEnd,
              minHeight: 4,
              color: UsageChartColors.magenta,
              backgroundColor: Colors.transparent,
            ),
          if (systemPromptRatio > 0)
            LinearProgressIndicator(
              value: systemPromptEnd,
              minHeight: 4,
              color: UsageChartColors.coral,
              backgroundColor: Colors.transparent,
            ),
        ],
      ),
    );
  }
}

class _MetricDetailRow extends StatelessWidget {
  const _MetricDetailRow({
    required this.theme,
    required this.label,
    required this.value,
    this.swatch,
  });

  final AppTheme theme;
  final String label;
  final String value;
  final Color? swatch;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: OverflowBar(
      spacing: 8,
      overflowSpacing: 2,
      alignment: MainAxisAlignment.spaceBetween,
      overflowAlignment: OverflowBarAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (swatch case final color?) ...[
              SizedBox.square(
                dimension: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Text(label, style: ComposerMetricStyle.label(theme)),
            ),
          ],
        ),
        Text(
          value,
          textAlign: TextAlign.end,
          style: ComposerMetricStyle.value(theme),
        ),
      ],
    ),
  );
}

Future<void> _compactContext(
  BuildContext context,
  AiAssistantProvider assistant,
) async {
  final l10n = context.l10n;
  final before = assistant.estimatedContextTokens;
  try {
    final outcome = await assistant.compactContext();
    if (!context.mounted) return;
    final message = switch (outcome) {
      AiContextCompactionOutcome.compacted => l10n.agentStorageCompactResult(
        before,
        assistant.estimatedContextTokens,
      ),
      AiContextCompactionOutcome.insufficientHistory =>
        l10n.agentStorageCompactTooShort,
      AiContextCompactionOutcome.unavailableModel =>
        l10n.agentStorageCompactUnavailable,
      AiContextCompactionOutcome.busy => l10n.aiContextCompactionBusy,
      AiContextCompactionOutcome.cancelled => l10n.agentStorageCompactCancelled,
      AiContextCompactionOutcome.unchanged => l10n.agentStorageCompactUnchanged,
    };
    showAppNotice(ScaffoldMessenger.of(context), message);
  } catch (_) {
    if (context.mounted) {
      showAppNotice(
        ScaffoldMessenger.of(context),
        l10n.agentStorageCompactFailed,
      );
    }
  }
}

/// 待发送队列与附件共用后层，编辑时将内容取回主输入框。
class _RunningProcessesStrip extends StatelessWidget {
  const _RunningProcessesStrip({
    required this.theme,
    required this.assistant,
    required this.processes,
    required this.bottomInset,
  });

  final AppTheme theme;
  final AiAssistantProvider assistant;
  final List<LocalRunningProcess> processes;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final surface = theme.assistantQueueSurfaceColor;
    final hover = theme.interactionHoverColor(surface);
    final radius = capsuleRadiusForHeight(30);
    return Padding(
      key: const ValueKey('ai-running-processes'),
      padding: EdgeInsets.only(top: 7, bottom: bottomInset),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 112),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 5),
              child: Text(
                zh
                    ? '后台运行中 (${processes.length})'
                    : 'Running in background (${processes.length})',
                key: const ValueKey('ai-running-processes-heading'),
                style: TextStyle(color: theme.textColorTertiary, fontSize: 11),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < processes.length; i++)
                      Padding(
                        key: ValueKey('ai-running-process-${processes[i].id}'),
                        padding: EdgeInsets.only(top: i == 0 ? 0 : 4),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: surface,
                            borderRadius: radius,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(10, 3, 4, 3),
                            child: Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: processes[i].stopped
                                        ? theme.textColorTertiary
                                        : theme.successColor,
                                  ),
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    processes[i].stopped
                                        ? (zh
                                              ? '${processes[i].label} · 正在停止'
                                              : '${processes[i].label} · Stopping')
                                        : processes[i].label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: theme.textColorPrimary,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                if (!processes[i].stopped)
                                  AppTooltip(
                                    message: zh ? '停止命令' : 'Stop command',
                                    child: TitleBarIconButton(
                                      key: ValueKey(
                                        'ai-running-process-stop-${processes[i].id}',
                                      ),
                                      theme: theme,
                                      isFocused: true,
                                      onPressed: () => unawaited(
                                        assistant.stopProcess(processes[i].id),
                                      ),
                                      icon: Symbols.stop_rounded,
                                      size: 24,
                                      iconSize: 15,
                                      surfaceColor: surface,
                                      backgroundColor: surface,
                                      hoverColor: hover,
                                      iconColor: theme.textColorSecondary,
                                    ),
                                  ),
                                AppTooltip(
                                  message: zh
                                      ? '在终端面板中查看'
                                      : 'View in terminal panel',
                                  child: TitleBarIconButton(
                                    key: ValueKey(
                                      'ai-running-process-open-${processes[i].id}',
                                    ),
                                    theme: theme,
                                    isFocused: true,
                                    onPressed: () => WorkspaceOpenTerminal(
                                      processes[i].id,
                                    ).dispatch(context),
                                    icon: Symbols.dock_to_left,
                                    size: 24,
                                    iconSize: 15,
                                    surfaceColor: surface,
                                    backgroundColor: surface,
                                    hoverColor: hover,
                                    iconColor: theme.textColorSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PendingGuidance extends StatefulWidget {
  const _PendingGuidance({
    this.bottomInset = 7,
    required this.theme,
    required this.assistant,
    required this.onEdit,
  });
  final double bottomInset;
  final ValueChanged<String> onEdit;
  final AppTheme theme;
  final AiAssistantProvider assistant;

  @override
  State<_PendingGuidance> createState() => _PendingGuidanceState();
}

class _PendingGuidanceState extends State<_PendingGuidance> {
  final _scroll = ScrollController();
  List<String> _dragIds = const [];

  void _reorder(int from, int to) {
    final ids = _dragIds;
    _dragIds = const [];
    final current = widget.assistant.pendingGuidance;
    // Never apply stale drag indices to a queue that changed during the drag.
    if (from == to || ids.length != current.length) return;
    for (var i = 0; i < ids.length; i++) {
      if (ids[i] != current[i].id) return;
    }
    widget.assistant.reorderPendingGuidance(ids[from], ids[to]);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final assistant = widget.assistant;
    final messages = assistant.pendingGuidance;
    final steering = assistant.pendingTurnSteerId;
    final canReorder = messages.where((m) => m.id != steering).length > 1;
    return Padding(
      key: const ValueKey('ai-pending-guidance'),
      padding: EdgeInsets.only(top: 7, bottom: widget.bottomInset),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 160),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 5),
              child: Text(
                '${context.l10n.aiGuidancePending} (${messages.length})',
                key: const ValueKey('ai-pending-guidance-heading'),
                style: TextStyle(color: theme.textColorTertiary, fontSize: 11),
              ),
            ),
            Flexible(
              child: AppScrollbar(
                controller: _scroll,
                crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset - 4,
                child: ReorderableList(
                  key: const ValueKey('ai-pending-guidance-scroll'),
                  controller: _scroll,
                  shrinkWrap: true,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  proxyDecorator: queueDragProxyFor(theme),
                      onReorderStart: (_) => _dragIds = [
                        for (final message in messages) message.id,
                      ],
                      onReorderItem: _reorder,
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final message = messages[index];
                        return Padding(
                          key: ValueKey(message.id),
                          padding: EdgeInsets.only(top: index == 0 ? 0 : 5),
                          child: _QueuedMessage(
                            dragIndex: canReorder && message.id != steering
                                ? index
                                : null,
                            message: message,
                            theme: theme,
                            assistant: assistant,
                            onEdit: widget.onEdit,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
      ),
    );
  }
}

class _QueuedMessage extends StatefulWidget {
  const _QueuedMessage({
    required this.dragIndex,
    required this.message,
    required this.theme,
    required this.assistant,
    required this.onEdit,
  });
  final ValueChanged<String> onEdit;
  final int? dragIndex;
  final AiMessage message;
  final AppTheme theme;
  final AiAssistantProvider assistant;

  @override
  State<_QueuedMessage> createState() => _QueuedMessageState();
}

class _QueuedMessageState extends State<_QueuedMessage> {
  static const _actionSize = 25.0;
  static const _padding = EdgeInsets.fromLTRB(10, 6, 5, 6);
  static const _messageStyle = TextStyle(fontSize: 13);
  Widget _button(
    String action,
    String label,
    IconData icon,
    VoidCallback? onPressed, {
    String? hint,
  }) {
    final theme = widget.theme;
    final background = theme.assistantQueueSurfaceColor;
    return AppTooltip(
      message: hint == null ? label : '$label\n$hint',
      child: Semantics(
        label: label,
        hint: hint,
        button: true,
        child: TitleBarIconButton(
          key: ValueKey('ai-$action-guidance-${widget.message.id}'),
          theme: theme,
          isFocused: true,
          icon: icon,
          size: _actionSize,
          iconSize: 15,
          backgroundColor: Colors.transparent,
          surfaceColor: background,
          hoverColor: theme.interactionHoverColor(background),
          onPressed: onPressed,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final assistant = widget.assistant;
    final waitingToSteer = assistant.pendingTurnSteerId == message.id;
    final theme = widget.theme;
    final l10n = context.l10n;
    final lineMetrics = TextPainter(
      text: TextSpan(
        style: DefaultTextStyle.of(context).style.merge(_messageStyle),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.maybeLocaleOf(context),
    );
    final radius = capsuleRadiusForHeight(
      math.max(_actionSize, lineMetrics.preferredLineHeight) +
          _padding.vertical,
    );
    lineMetrics.dispose();
    return Padding(
      padding: EdgeInsets.zero,
      child: DecoratedBox(
        key: ValueKey('ai-queued-message-surface-${message.id}'),
        decoration: BoxDecoration(
          color: theme.assistantQueueSurfaceColor,
          borderRadius: radius,
        ),
        child: Padding(
          padding: _padding,
          child: Row(
            children: [
              if (widget.dragIndex case final index?)
                SizedBox(
                  height: _actionSize,
                  child: QueueDragHandle(
                    key: ValueKey('ai-queue-drag-${message.id}'),
                    index: index,
                    theme: theme,
                  ),
                ),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (message.toolName == 'agent_message')
                            AgentMessageSource(message: message, theme: theme),
                          if (message.attachments.isNotEmpty)
                            Wrap(
                              spacing: 5,
                              runSpacing: 5,
                              children: [
                                for (final attachment in message.attachments)
                                  ImageClipboardMenu(
                                    bytes: attachment.bytes,
                                    theme: theme,
                                    child: ClipRRect(
                                      borderRadius: AppCornerRadius.chatThumbnail,
                                      child: Image.memory(
                                        attachment.bytes,
                                        width: 64,
                                        height: 64,
                                        fit: BoxFit.cover,
                                        errorBuilder: (context, error, stack) =>
                                            const SizedBox(width: 64, height: 64),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          if (message.attachments.isNotEmpty &&
                              message.content.isNotEmpty)
                            const SizedBox(height: 8),
                          if (message.content.isNotEmpty)
                            Text(
                              message.content,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: _messageStyle.copyWith(
                                color: theme.textColorPrimary,
                              ),
                            ),
                          if (waitingToSteer)
                            Semantics(
                              liveRegion: true,
                              child: Text(
                                l10n.aiGuidanceAwaitingBoundary,
                                style: TextStyle(
                                  color: theme.textColorSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (message.toolName != 'agent_message')
                      _button(
                        'independent',
                        l10n.aiIndependentTurn,
                        Symbols.bolt_rounded,
                        assistant.canGuideNow
                            ? () => assistant.promoteIndependent(message.id)
                            : null,
                        hint: l10n.aiIndependentTurnHint,
                      ),
                    _button(
                      'steer',
                      l10n.aiGuideTask,
                      Symbols.near_me_rounded,
                      assistant.canGuideNow
                          ? () => unawaited(assistant.steerPendingMessage(message.id))
                          : null,
                      hint: l10n.aiGuideNowHint,
                    ),
                    _button(
                      'edit',
                      l10n.aiEditQueuedMessage,
                      Symbols.edit_rounded,
                      assistant.canGuideNow ? () => widget.onEdit(message.id) : null,
                    ),
                    _button(
                      'remove',
                      l10n.aiRemoveGuidance,
                      Symbols.close_rounded,
                      assistant.canRemovePendingGuidance(message.id)
                          ? () => assistant.removePendingGuidance(message.id)
                          : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 附件在后层自动换行，超过两行后独立滚动，不挤压正文编辑区。
class _ComposerAttachments extends StatefulWidget {
  const _ComposerAttachments({
    this.topInset = 7,
    required this.attachments,
    required this.theme,
    required this.onAttachmentsChanged,
  });

  final double topInset;
  final List<AiImageAttachment> attachments;
  final AppTheme theme;
  final ValueChanged<List<AiImageAttachment>> onAttachmentsChanged;

  @override
  State<_ComposerAttachments> createState() => _ComposerAttachmentsState();
}

class _ComposerAttachmentsState extends State<_ComposerAttachments> {
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      const horizontalInset = 12.0;
      final width = math.max(0.0, constraints.maxWidth - horizontalInset * 2);
      // 最多十列；窄窗口按可读缩略图宽度减少列数。
      final columns = math.min(
        10,
        math.max(1, ((width + gap) / (48 + gap)).floor()),
      );
      final size = math.max(0.0, (width - gap * (columns - 1)) / columns);
      // 上下留白放在滚动区域外，滚动到中段时也不会消失。
      return Padding(
        padding: EdgeInsets.only(top: widget.topInset, bottom: 7),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: size * 2 + gap),
          child: AppScrollbar(
            scrollbarKey: const ValueKey('ai-attachments-scrollbar'),
            controller: _scroll,
            crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset - 4,
            child: SingleChildScrollView(
              key: const ValueKey('ai-attachments-scroll'),
              controller: _scroll,
              primary: false,
              // 左右对称留白，右侧滚动条也位于这段留白内。
              padding: const EdgeInsets.symmetric(
                horizontal: horizontalInset,
              ),
              child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (
                        var index = 0;
                        index < widget.attachments.length;
                        index++
                      )
                        _AttachmentThumbnail(
                          size: size,
                          attachment: widget.attachments[index],
                          theme: widget.theme,
                          onRemove: () {
                            final updated = [...widget.attachments]
                              ..removeAt(index);
                            widget.onAttachmentsChanged(updated);
                          },
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
    },
  );
}

class _AttachmentThumbnail extends StatefulWidget {
  const _AttachmentThumbnail({
    required this.attachment,
    required this.size,
    required this.theme,
    required this.onRemove,
  });

  final double size;
  final AiImageAttachment attachment;
  final AppTheme theme;
  final VoidCallback onRemove;

  @override
  State<_AttachmentThumbnail> createState() => _AttachmentThumbnailState();
}

class _AttachmentThumbnailState extends State<_AttachmentThumbnail> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ImageClipboardMenu(
            bytes: widget.attachment.bytes,
            theme: widget.theme,
            child: ClipRRect(
              borderRadius: AppCornerRadius.chatThumbnail,
              child: Image.memory(
                widget.attachment.bytes,
                width: widget.size,
                height: widget.size,
                fit: BoxFit.cover,
              ),
            ),
          ),
          Positioned(
            top: 3,
            right: 3,
            child: IgnorePointer(
              ignoring: !_hovered,
              child: AnimatedOpacity(
                opacity: _hovered ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                child: AppTooltip(
                  message: context.l10n.aiRemoveImage,
                  child: TitleBarIconButton(
                    key: const ValueKey('ai-remove-image-button'),
                    theme: widget.theme,
                    isFocused: true,
                    icon: Symbols.close_rounded,
                    size: 18,
                    iconSize: 12,
                    backgroundColor: widget.theme.primary,
                    hoverColor: widget.theme.secondaryTextHoverColor,
                    iconColor: widget.theme.textColorPrimary,
                    onPressed: widget.onRemove,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _AttachMenuButton extends StatefulWidget {
  const _AttachMenuButton({
    required this.theme,
    required this.size,
    required this.onPickFiles,
    required this.onPickFolders,
  });

  final AppTheme theme;
  final double size;
  final VoidCallback onPickFiles;
  final VoidCallback onPickFolders;

  @override
  State<_AttachMenuButton> createState() => _AttachMenuButtonState();
}

class _AttachMenuButtonState extends State<_AttachMenuButton> {
  final _menu = MenuController();
  var _openRevision = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = widget.theme;
    return RawMenuAnchor(
      controller: _menu,
      onOpen: () {
        if (mounted) setState(() => _openRevision++);
      },
      onClose: () {
        if (mounted) setState(() {});
      },
      overlayBuilder: (context, info) {
        const inset = 8.0;
        const menuWidth = 156.0;
        final size = info.overlaySize;
        final anchor = info.anchorRect;
        final width = math.min(menuWidth, math.max(0.0, size.width - inset * 2));
        final left = anchor.left
            .clamp(inset, math.max(inset, size.width - width - inset))
            .toDouble();
        final above = math.max(0.0, anchor.top - inset * 2);
        final below = math.max(0.0, size.height - anchor.bottom - inset * 2);
        final opensAbove = above >= 100 || above >= below;
        return Positioned(
          left: left,
          width: width,
          top: opensAbove ? null : anchor.bottom + inset,
          bottom: opensAbove ? size.height - anchor.top + inset : null,
          child: TapRegion(
            groupId: info.tapRegionGroupId,
            onTapOutside: (_) => _menu.close(),
            child: Focus(
              autofocus: true,
              onKeyEvent: (_, event) {
                if (event.logicalKey != LogicalKeyboardKey.escape) {
                  return KeyEventResult.ignored;
                }
                if (event is KeyDownEvent) _menu.close();
                return KeyEventResult.handled;
              },
              child: PopupMenuTransition(
                key: ValueKey(_openRevision),
                alignment: opensAbove
                    ? Alignment.bottomLeft
                    : Alignment.topLeft,
                child: RightClickMenuBuilder.buildMenuPanel(
                  key: const ValueKey('ai-attach-menu'),
                  theme: theme,
                  width: width,
                  menuItems: [
                    RightClickMenuItem(
                      key: const ValueKey('ai-attach-files-option'),
                      label: l10n.aiAttachFilesOption,
                      icon: Symbols.description_rounded,
                      onTap: () {
                        _menu.close();
                        widget.onPickFiles();
                      },
                    ),
                    RightClickMenuItem(
                      key: const ValueKey('ai-attach-folders-option'),
                      label: l10n.aiAttachFolderOption,
                      icon: Symbols.folder_open_rounded,
                      onTap: () {
                        _menu.close();
                        widget.onPickFolders();
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      builder: (context, controller, _) => AppTooltip(
        message: l10n.aiAttachFile,
        child: Semantics(
          label: l10n.aiAttachFile,
          button: true,
          expanded: controller.isOpen,
          child: MenuItemSurface(
            key: const ValueKey('ai-attach-file-button'),
            theme: theme,
            surfaceColor: theme.assistantQueueSurfaceColor,
            backgroundColor: theme.assistantQueueSurfaceColor,
            onPressed: () =>
                controller.isOpen ? controller.close() : controller.open(),
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: Center(
                child: Transform.rotate(
                  angle: math.pi / 4,
                  child: Icon(
                    Symbols.attach_file_rounded,
                    size: 16,
                    color: theme.textColorSecondary,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ComposerDropTarget extends StatefulWidget {
  const _ComposerDropTarget({
    required this.theme,
    required this.onDropImages,
    required this.onDropPaths,
    required this.child,
  });

  final AppTheme theme;
  final ValueChanged<List<AiImageAttachment>> onDropImages;
  final ValueChanged<List<String>> onDropPaths;
  final Widget child;

  @override
  State<_ComposerDropTarget> createState() => _ComposerDropTargetState();
}

class _ComposerDropTargetState extends State<_ComposerDropTarget> {
  StreamSubscription<List<String>>? _dropSubscription;
  StreamSubscription<({bool active, double x, double y})>? _hoverSubscription;
  bool _draggingOver = false;

  @override
  void initState() {
    super.initState();
    _dropSubscription = ImageClipboard.droppedFilesStream.listen(_handleDrop);
    _hoverSubscription = ImageClipboard.dragHoverStream.listen(_handleHover);
  }

  @override
  void dispose() {
    _dropSubscription?.cancel();
    _hoverSubscription?.cancel();
    super.dispose();
  }

  void _handleHover(({bool active, double x, double y}) event) {
    if (!mounted) return;
    var inside = false;
    if (event.active) {
      final box = context.findRenderObject() as RenderBox?;
      if (box != null && box.hasSize) {
        final dpr = MediaQuery.devicePixelRatioOf(context);
        final logical = Offset(event.x / dpr, event.y / dpr);
        final bounds = box.localToGlobal(Offset.zero) & box.size;
        inside = bounds.contains(logical);
      }
    }
    if (inside != _draggingOver) {
      setState(() => _draggingOver = inside);
    }
  }

  Future<void> _handleDrop(List<String> paths) async {
    final wasOver = _draggingOver;
    if (_draggingOver) setState(() => _draggingOver = false);
    if (!mounted || !wasOver || paths.isEmpty) return;
    try {
      final dropped = await ImageClipboard.readImagesAndPathsFromFilePaths(
        paths,
      );
      if (!mounted) return;
      if (dropped.images.isNotEmpty) {
        widget.onDropImages([
          for (final image in dropped.images)
            AiImageAttachment(
              name: image.name,
              bytes: image.bytes,
              mimeType: image.mimeType,
            ),
        ]);
      }
      if (dropped.paths.isNotEmpty) {
        widget.onDropPaths(dropped.paths);
      }
    } catch (error, stack) {
      developer.log(
        'Image drop failed',
        name: 'ImageClipboard',
        error: error,
        stackTrace: stack,
      );
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          context.l10n.aiPasteImageFailed,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    return DecoratedBox(
      key: const ValueKey('ai-composer-context-layer'),
      decoration: BoxDecoration(
        color: theme.assistantFrameColor,
        borderRadius: ChatComposer.outerRadius,
        border: _draggingOver ? Border.all(color: theme.basePrimary) : null,
        boxShadow: AppElevation.floating(theme),
      ),
      child: widget.child,
    );
  }
}
