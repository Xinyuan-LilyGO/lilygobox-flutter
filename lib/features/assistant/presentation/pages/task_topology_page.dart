/*
 * @Description: 在可平移缩放的多层智能体树中组织主智能体和可见子智能体，并保留独立对话。
 */
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../app/navigation/provider.dart';
import '../../../../core/context_menu/right_click_menu.dart';
import '../../../../core/keyboard/shortcut_modifiers.dart';
import '../../../../core/l10n/language_provider.dart';
import '../../../../core/theme/app_corner_radius.dart';
import '../../../../core/theme/material_palette.dart';
import '../../../../core/theme/provider.dart';
import '../../../../core/widgets/action_button.dart';
import '../../../../core/widgets/app_notice.dart';
import '../../../../core/widgets/app_scroll_behavior.dart';
import '../../../../core/widgets/app_tooltip.dart';
import '../../../../core/widgets/card_shadow.dart';
import '../../../../core/widgets/confirmation_dialog.dart';
import '../../../../core/widgets/dialog_style.dart';
import '../../../../core/widgets/interaction_decoration.dart';
import '../../../../core/widgets/menu_item_surface.dart';
import '../../../../core/widgets/retained_page_stack.dart';
import '../../../../core/widgets/settings/compact_switch.dart';
import '../../../../core/widgets/settings/fields.dart';
import '../../../../core/widgets/settings/select.dart';
import '../../../../core/widgets/tilt_card.dart';
import '../../../../core/widgets/title_bar_icon_button.dart';
import '../../../../generated/l10n/app_localizations.dart';
import '../../../settings/presentation/widgets/content_layout.dart';
import '../../../speech/domain/speech_model.dart';
import '../../../speech/presentation/speech_chat_controls.dart';
import '../../../speech/presentation/speech_labels.dart';
import '../../../speech/presentation/speech_model_dialog.dart';
import '../../../speech/state/speech_provider.dart';
import '../../domain/models.dart' show AiModelSelection, AiResponseStatus;
import '../../domain/roleplay_card.dart';
import '../../domain/task_canvas_style.dart';
import '../../state/agent_workspace_provider.dart';
import '../../state/provider.dart';
import '../widgets/agent_direct_transfer.dart';
import '../widgets/agent_transfer_layer.dart';
import '../widgets/error_text.dart';
import '../widgets/image_generation_button.dart';
import '../widgets/model_selector.dart';
import '../widgets/permissions_button.dart';
import '../widgets/process_event_view.dart';
import '../widgets/roleplay_card_controls.dart';
import '../widgets/storage_content.dart';
import '../widgets/task_canvas_background.dart';
import '../widgets/task_navigation_scope.dart';
import '../widgets/task_topology_card.dart';
import '../widgets/task_topology_connection.dart';
import '../widgets/task_topology_connection_layer.dart';
import '../widgets/task_topology_layout.dart';
import '../widgets/task_topology_node_layer.dart';
import '../widgets/task_topology_overview_card.dart';
import '../widgets/task_topology_routes.dart';
import '../widgets/workspace_recovery.dart';
import 'page.dart';

const _nodeSize = Size(252, 144);
const _topologyHeaderTitleStyle = TextStyle(
  fontSize: 16,
  fontWeight: FontWeight.w600,
);
const _topologyHeaderTitlePadding = EdgeInsets.symmetric(
  horizontal: 12,
  vertical: 8,
);
const _sceneSize = Size(1060, 700);

class TaskTopologyPage extends StatefulWidget {
  const TaskTopologyPage({super.key});
  @override
  State<TaskTopologyPage> createState() => _TaskTopologyPageState();
}

class _TaskTopologyPageState extends State<TaskTopologyPage>
    with SingleTickerProviderStateMixin {
  static const _graphKey = 'topology-graph';
  static const _windowFocusChannel = OptionalMethodChannel(
    'lilygobox/window_focus',
  );
  final _transform = TransformationController();
  late final AnimationController _viewMotion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  )..addListener(_animateView);
  Matrix4Tween? _viewTween;
  Curve _viewCurve = Curves.easeOut;
  double? _wheelZoomTargetScale;
  int _wheelZoomDirection = 0;
  Offset? _wheelPanTarget;
  Offset _wheelPanDirection = Offset.zero;
  final _wheelPanAcceleration = WheelScrollAcceleration();

  void _animateView() {
    if (_viewTween case final tween?) {
      _transform.value = tween.transform(
        _viewCurve.transform(_viewMotion.value),
      );
    }
  }

  void _animateViewTo(Matrix4 target, Curve curve) {
    _viewTween = Matrix4Tween(begin: _transform.value.clone(), end: target);
    _viewCurve = curve;
    _viewMotion.forward(from: 0);
  }

  final _movedNodes = <String, Offset>{};
  final _nodeMenus = <String, RightClickMenuController>{};
  String? _openNodeMenuId;
  String? _overviewMenuId;
  int? _overviewMenuPointer;
  final _backgroundMenu = RightClickMenuController();
  final _canvasMenu = RightClickMenuController();
  final _canvasFocus = FocusNode(debugLabel: 'task topology canvas');
  final _sceneKey = GlobalKey();
  final _viewportKey = GlobalKey();
  final _selectedIds = <String>{};
  bool _multiSelect = false;
  final _frontOrder = <String>[];
  List<AiTaskCardCopy> _copiedCards = const [];
  Map<String, Offset> _copiedPositions = const {};
  String? _cardClipboardToken;
  Offset? _canvasPointer;
  Offset? _menuPointer;
  Offset? _importPlacement;
  bool _importCommitting = false;
  int _lastImportRevision = 0;
  bool _pastingCards = false;
  bool _connectingTasks = false;
  bool _disconnectingTasks = false;
  final _selectedEdges = <String>{};
  Set<String> _boxEdgeBase = {};
  String? _rightEdge;
  String? _connectingSource;
  Offset? _connectingStart;
  Offset? _connectingEnd;
  final _connectionPointer = ValueNotifier<Offset?>(null);
  int? _canvasPanPointer;
  int? _menuPanPointer;
  Offset? _menuPanDown;
  bool _menuPanStarted = false;
  bool _boxDragging = false;
  int? _secondaryPointer;
  Offset? _secondaryDown;
  int? _boxPointer;
  Offset? _boxStart;
  Rect? _boxRect;
  final _selectionRect = ValueNotifier<Rect?>(null);
  Set<String> _boxBase = {};
  Map<String, Offset> _dragStarts = {};
  final _dragPreview = TaskCanvasDragPreview();
  Rect _dragBounds = Rect.zero;
  double _dragEdgeMargin = 0;
  double _maxNodeSide() => _nodeSizes.values.fold<double>(
    0,
    (largest, size) => math.max(largest, size.longestSide),
  );
  Offset _dragDelta = Offset.zero;
  String? _dragAnchorId;
  Offset _dragPointer = Offset.zero;
  Offset _nodeGrabOffset = Offset.zero;
  String? _lastTapId;
  Duration? _lastTapTime;
  Offset? _lastTapPosition;
  Offset? _nodePointerDown;
  bool _nodePrimaryDown = false;
  bool _nodeDragged = false;
  String? _openId;
  String? _lastVoiceSessionId;
  final List<String?> _conversationHistory = [];
  final _editingRoleplay = <String>{};
  final _visitedChats = <String>{};
  AiWorkspaceProvider? _navigationWorkspace;
  bool _pageActive = true;
  Size _viewport = Size.zero;
  bool _fitOnLayout = false;
  static const _viewportPreference = 'ai.agentCanvasViewport.v1';
  bool _initializeViewport = true;
  bool _hasSavedViewport = false;
  Map<String, Offset> _positions = const {};
  Map<String, AiUnavailableAgent> _unavailable = const {};
  Set<String> _readOnlyEdges = const {};

  List<AiTaskConnection> _canvasConnections(AiWorkspaceProvider workspaces) =>
      _unavailable.isEmpty
      ? workspaces.connections
      : [...workspaces.connections, ...workspaces.unavailableConnections];
  final _nodePositions = <String, ValueNotifier<Offset>>{};
  final _sceneExtent = ValueNotifier(_sceneSize);
  final _sceneOrigin = ValueNotifier(Offset.zero);
  final _connectionGeometry = ValueNotifier(0);
  final _nodeIndex = TaskCanvasSpatialIndex();
  final _overviewPaint = TaskOverviewPaintCache();
  final _nodeGeometry = ValueNotifier(0);
  final Set<String> _restoredPositionIds = {};
  Map<String, Size> _nodeSizes = const {};
  Map<String, TaskTopologyConnection> _connectionRoutes = const {};
  final _incidentEdges = <String, List<AiTaskConnection>>{};
  final _edgeIndex = TaskCanvasSpatialIndex();
  final _edgeLayers = <String, int>{};
  List<AiTaskConnection> _routedConnections = const [];
  int _routedNodeRevision = -1;
  int _visibleRouteRevision = -1;
  Rect _edgeCoverage = Rect.zero;
  double _edgeCoverageScale = 0;
  Map<String, TaskTopologyConnection> _visibleRoutes = const {};
  Rect _backgroundCoverage = Rect.zero;
  final _backgroundPattern = TaskCanvasBackgroundPattern();
  double _backgroundScale = 0;
  List<(String, String, String)> _routedEdges = const [];

  final _undoEdits = <(_TopologyEditFrame, _TopologyEditFrame)>[];
  final _redoEdits = <(_TopologyEditFrame, _TopologyEditFrame)>[];
  AiWorkspaceProvider? _historyWorkspace;
  int _recycleRevision = 0;
  _TopologyEditFrame? _dragEdit;
  bool _restoringHistory = false;
  bool _controlHints = false;
  bool _shiftHints = false;
  bool _spaceHints = false;
  bool _ignoreStaleShift = false;
  Timer? _shiftReleaseCheck;

  _TopologyEditFrame _captureEdit(AiWorkspaceProvider workspaces) {
    _historyWorkspace = workspaces;
    final visible = workspaces.sessions;
    late final fallback = _layout(visible);
    return _TopologyEditFrame(
      workspaces.captureTopologyEdit(),
      {
        for (final id in _unavailable.keys)
          id: ?(_positions[id] ?? fallback[id]),
        for (final task in visible)
          task.id:
              _movedNodes[task.id] ??
              _positions[task.id] ??
              fallback[task.id] ??
              Offset.zero,
      },
      List.of(_frontOrder),
      Set.of(_selectedIds),
      Set.of(_selectedEdges),
      _transform.value.clone(),
      _sceneOrigin.value,
    );
  }

  void _releaseFrame(_TopologyEditFrame frame) =>
      _historyWorkspace?.releaseTopologyEdit(frame.snapshot);

  void _clearEdits(List<(_TopologyEditFrame, _TopologyEditFrame)> edits) {
    for (final (before, after) in edits) {
      _releaseFrame(before);
      _releaseFrame(after);
    }
    edits.clear();
  }

  void _finishEdit(AiWorkspaceProvider workspaces, _TopologyEditFrame before) {
    if (!mounted) {
      _releaseFrame(before);
      return;
    }
    final after = _captureEdit(workspaces);
    if (before.snapshot.matches(after.snapshot) &&
        mapEquals(before.positions, after.positions) &&
        listEquals(before.frontOrder, after.frontOrder) &&
        before.origin == after.origin) {
      _releaseFrame(before);
      _releaseFrame(after);
      return;
    }
    workspaces.updateCanvasPositions({
      for (final e in after.positions.entries) e.key: [e.value.dx, e.value.dy],
    }, origin: after.origin);
    _clearEdits(_redoEdits);
    _undoEdits.add((before, after));
    if (_undoEdits.length > 30) {
      final (oldBefore, oldAfter) = _undoEdits.removeAt(0);
      _releaseFrame(oldBefore);
      _releaseFrame(oldAfter);
    }
  }

  void _edit(AiWorkspaceProvider workspaces, VoidCallback action) {
    final before = _captureEdit(workspaces);
    try {
      action();
      _finishEdit(workspaces, before);
    } catch (_) {
      _releaseFrame(before);
      rethrow;
    }
  }

  Future<T> _editAsync<T>(
    AiWorkspaceProvider workspaces,
    Future<T> Function() action,
  ) async {
    final before = _captureEdit(workspaces);
    try {
      final result = await action();
      _finishEdit(workspaces, before);
      return result;
    } catch (_) {
      _releaseFrame(before);
      rethrow;
    }
  }

  Future<void> _historyStep(
    AiWorkspaceProvider workspaces, {
    required bool redo,
  }) async {
    if (_restoringHistory ||
        workspaces.recycleBusy ||
        _pastingCards ||
        _connectingTasks ||
        _disconnectingTasks ||
        _dragEdit != null) {
      return;
    }
    final source = redo ? _redoEdits : _undoEdits;
    final destination = redo ? _undoEdits : _redoEdits;
    if (source.isEmpty) return;
    _restoringHistory = true;
    final entry = source.last;
    final frame = redo ? entry.$2 : entry.$1;
    try {
      _closeCanvasMenus();
      _viewMotion.stop();
      await workspaces.restoreTopologyEdit(
        frame.snapshot,
        previous: (redo ? entry.$1 : entry.$2).snapshot,
      );
      if (!mounted) return;
      final positions = {
        for (final entry in _positions.entries)
          if (workspaces.find(entry.key) != null ||
              _unavailable.containsKey(entry.key))
            entry.key: entry.value,
        for (final entry in frame.positions.entries)
          if (workspaces.find(entry.key) != null ||
              _unavailable.containsKey(entry.key))
            entry.key: entry.value,
      };
      setState(() {
        _movedNodes
          ..clear()
          ..addAll(positions);
        _positions = positions;
        _frontOrder
          ..clear()
          ..addAll(frame.frontOrder);
        _selectedIds
          ..clear()
          ..addAll(
            frame.selectedIds.where(
              (id) =>
                  workspaces.find(id) != null || _unavailable.containsKey(id),
            ),
          );
        final edges = workspaces.connections.map((edge) => edge.id).toSet();
        _selectedEdges
          ..clear()
          ..addAll(frame.selectedEdges.where(edges.contains));
        _lastCount = positions.length;
        _lastTapId = null;
        _rightEdge = null;
        _sceneOrigin.value = frame.origin;
        _transform.value = frame.transform.clone();
      });
      workspaces.updateCanvasPositions({
        for (final entry in positions.entries)
          entry.key: [entry.value.dx, entry.value.dy],
      }, origin: frame.origin);
      workspaces.select(_selectedIds.lastOrNull);
      source.removeLast();
      destination.add(entry);
    } catch (error) {
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          aiErrorText(context.l10n, error),
        );
      }
    } finally {
      _restoringHistory = false;
    }
  }

  Size _size(String? id) => _nodeSizes[id] ?? _nodeSize;

  (String, bool, bool, bool) _nodeMeasureSignature(
    AiAgentWorkspace session,
    SpeechProvider? speech,
  ) {
    final bindings = session.assistant.speechBindings;
    final loading = speech != null && !speech.loaded;
    return (
      session.title,
      session.assistant.roleplayBinding != null,
      loading
          ? bindings.voice?.modelId != null
          : speech?.library.modelFor(.synthesis, bindings.voice?.modelId) !=
                null,
      loading
          ? bindings.recognitionId != null
          : speech?.library.modelFor(.recognition, bindings.recognitionId) !=
                null,
    );
  }

  final _measuredNodes = <String, ((String, bool, bool, bool), Size)>{};
  final _nodeCards = <String, (Object, Widget)>{};
  final _textHeights = <(String, TextStyle), double>{};
  Object? _measurementEnvironment;

  Map<String, Size> _measureNodes(Iterable<AiAgentWorkspace> sessions) {
    final scaler = MediaQuery.textScalerOf(context);
    final defaultStyle = DefaultTextStyle.of(context).style;
    final direction = Directionality.of(context);
    final locale = Localizations.maybeLocaleOf(context);
    final l10n = context.l10n;
    final speech = context.read<SpeechProvider?>();
    final environment = (scaler, defaultStyle, direction, locale, l10n);
    if (environment != _measurementEnvironment) {
      _measurementEnvironment = environment;
      _textHeights.clear();
      _measuredNodes.clear();
    }
    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: defaultStyle.merge(style)),
        textDirection: direction,
        textScaler: scaler,
        locale: locale,
      )..layout(maxWidth: _nodeSize.width - TaskCardStyle.padding.horizontal);
      final result = painter.height;
      painter.dispose();
      return result;
    }

    double sharedHeight(String text, TextStyle style) {
      final key = (text, style);
      if (_textHeights[key] case final cached?) return cached;
      if (_textHeights.length >= 512) _textHeights.clear();
      return _textHeights[key] = measure(text, style);
    }

    late final twoLines = sharedHeight('M\nM', TaskCardStyle.title);
    late final small = sharedHeight('M', const TextStyle(fontSize: 10));
    late final kind = sharedHeight('M', TaskCardStyle.kindTitle);
    late final status = sharedHeight('M', TaskCardStyle.status);
    late final roleRow = math.max(
      27.0,
      sharedHeight('M', const TextStyle(fontSize: 11)) + 8,
    );
    final minimum = _nodeSize.height * math.max(1, scaler.scale(13) / 13);
    final sizes = <String, Size>{};
    for (final session in sessions) {
      final signature = _nodeMeasureSignature(session, speech);
      final (:hasRole, :hasSynthesis, :hasRecognition) = (
        hasRole: signature.$2,
        hasSynthesis: signature.$3,
        hasRecognition: signature.$4,
      );
      final cached = _measuredNodes[session.id];
      if (cached != null && cached.$1 == signature) {
        sizes[session.id] = cached.$2;
        continue;
      }
      final title = sharedHeight(session.title, TaskCardStyle.title);
      final taskId = measure(
        l10n.aiAgentIdValue(session.id),
        const TextStyle(fontSize: 10),
      );
      final content =
          TaskCardStyle.padding.vertical +
          math.max(TaskCardStyle.kindIconSize, kind) +
          10 +
          title +
          small +
          taskId +
          4 +
          7 +
          math.max(TaskCardStyle.actionSize, status) +
          6;
      final extraRowsHeight =
          (hasRole ? roleRow + 6 : 0) +
          (hasSynthesis ? roleRow + 4 : 0) +
          (hasRecognition ? roleRow + 4 : 0);
      final size = Size(
        _nodeSize.width,
        math
                .max(minimum + math.max(0, title - twoLines), content)
                .ceilToDouble() +
            extraRowsHeight,
      );
      sizes[session.id] = size;
      _measuredNodes[session.id] = (signature, size);
    }
    return sizes;
  }

  int _lastCount = -1;

  @override
  void initState() {
    super.initState();
    _transform.addListener(_saveViewport);
  }

  static const _lazyOpenDelay = Duration(milliseconds: 80);
  Timer? _pendingOpenTimer;
  String? _pendingOpenId;
  int _pendingOpenToken = 0;

  @override
  void dispose() {
    _cancelPendingOpen();
    _shiftReleaseCheck?.cancel();
    _shiftReleaseCheck = null;
    _transform.removeListener(_saveViewport);
    if (_hasSavedViewport) {
      unawaited(_navigationWorkspace?.main.workspacePreferences.flush());
    }
    _clearEdits(_undoEdits);
    _clearEdits(_redoEdits);
    if (_dragEdit case final frame?) _releaseFrame(frame);
    if (_navigationWorkspace?.layoutCanvasGroup == _layoutCanvasGroup) {
      _navigationWorkspace?.layoutCanvasGroup = null;
    }
    _navigationWorkspace?.activeConversationId = null;
    for (final position in _nodePositions.values) {
      position.dispose();
    }
    _sceneExtent.dispose();
    _sceneOrigin.dispose();
    _overviewPaint.dispose();
    _connectionGeometry.dispose();
    _nodeGeometry.dispose();
    _dragPreview.dispose();
    _selectionRect.dispose();
    _connectionPointer.dispose();
    _canvasFocus.dispose();
    _viewMotion.dispose();
    _transform.dispose();
    super.dispose();
  }

  void _cancelPendingOpen() {
    _pendingOpenTimer?.cancel();
    _pendingOpenTimer = null;
    _pendingOpenId = null;
    _pendingOpenToken++;
  }

  void _activateConversation(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
  ) {
    if (_openId == session.id) return;
    _conversationHistory.add(_openId);
    workspaces.activeConversationId = session.id;
    workspaces.select(session.id);
    setState(() {
      _selectedIds
        ..clear()
        ..add(session.id);
      _openId = session.id;
      _lastVoiceSessionId = session.id;
      _visitedChats.add(session.id);
    });
  }

  void _open(AiWorkspaceProvider workspaces, AiAgentWorkspace session) {
    if (_openId == session.id) {
      _cancelPendingOpen();
      return;
    }
    if (session.conversationLoaded) {
      _cancelPendingOpen();
      _activateConversation(workspaces, session);
      return;
    }
    if (_pendingOpenId == session.id) return;
    _cancelPendingOpen();
    final token = _pendingOpenToken;
    _pendingOpenId = session.id;
    // 先等一小段时间再切页；短对话读完后可直接走一次整页渐变，
    // 避免先淡入空白壳子再因首次挂载消息而跳帧或二次渐变。
    void commit() {
      if (!mounted || token != _pendingOpenToken) return;
      _cancelPendingOpen();
      final current = workspaces.find(session.id);
      if (current == null || _openId == current.id) return;
      _activateConversation(workspaces, current);
    }

    _pendingOpenTimer = Timer(_lazyOpenDelay, commit);
    unawaited(
      workspaces.ensureConversationLoaded(session.id).whenComplete(commit),
    );
  }

  bool _openLinkedTask(AiWorkspaceProvider workspaces, String id) {
    final task = workspaces.find(id);
    if (task == null) {
      showAppNotice(
        ScaffoldMessenger.of(context),
        context.l10n.aiTaskLinkUnavailable,
      );
      return false;
    }
    _open(workspaces, task);
    return true;
  }

  void _backToConversation(AiWorkspaceProvider workspaces) {
    _cancelPendingOpen();
    String? target;
    while (_conversationHistory.isNotEmpty) {
      final previous = _conversationHistory.removeLast();
      if (previous == null || workspaces.find(previous) != null) {
        target = previous;
        break;
      }
    }
    workspaces.activeConversationId = target;
    if (target != null) workspaces.select(target);
    setState(() => _openId = target);
  }

  Future<void> _chooseRoleplayOpening(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
    AppTheme theme,
    AiRoleplayBinding binding,
  ) async {
    final assistant = session.assistant;
    bool current() =>
        mounted &&
        _openId == session.id &&
        identical(workspaces.find(session.id), session) &&
        identical(assistant.roleplayBinding, binding) &&
        assistant.canChooseRoleplayOpening;
    if (!current()) return;
    final chosen = await pickRoleplayOpening(
      context,
      theme,
      binding,
      hasConversationToRestart: () => assistant.hasConversationToRestart,
    );
    if (chosen == null || !current()) return;
    assistant.startRoleplayOpening(
      chosen.index,
      clearExisting: chosen.clearExisting,
    );
  }

  Future<void> _editRoleplaySettings(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
    AppTheme theme,
  ) async {
    final assistant = session.assistant;
    final previous = assistant.roleplayBinding;
    if (previous == null || !_editingRoleplay.add(session.id)) return;
    try {
      final updated = await showDialog<AiRoleplayBinding>(
        context: context,
        builder: (_) =>
            RoleplayCardOptionsDialog(binding: previous, theme: theme),
      );
      if (updated != null &&
          mounted &&
          identical(workspaces.find(session.id), session)) {
        assistant.updateRoleplayOptions(previous, updated);
      }
    } finally {
      _editingRoleplay.remove(session.id);
    }
  }

  Future<void> _editSynthesisSettings(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
    SpeechProvider speech,
    SpeechModel model,
    AppTheme theme,
  ) async {
    if (!_editingRoleplay.add(session.id)) return;
    try {
      final bindings = session.assistant.speechBindings;
      final current = bindings.voice?.voice ?? 0;
      final result = await showSpeechSynthesisSettingsDialog(
        context,
        theme: theme,
        model: model,
        currentVoice: current,
        initialAutoPlay: bindings.autoPlay,
      );
      if (result != null &&
          mounted &&
          identical(workspaces.find(session.id), session) &&
          !speech.busy &&
          speech.library.modelFor(.synthesis, model.id) != null &&
          session.assistant.speechBindings.voice?.modelId == model.id) {
        session.assistant.setSpeechBindings(
          session.assistant.speechBindings
              .withVoice((modelId: model.id, voice: result.voice))
              .withAutoPlay(result.autoPlay),
        );
        setState(() => _lastVoiceSessionId = session.id);
      }
    } finally {
      _editingRoleplay.remove(session.id);
    }
  }

  Future<void> _editRecognitionSettings(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
    SpeechProvider speech,
    SpeechModel model,
    AppTheme theme,
  ) async {
    if (!_editingRoleplay.add(session.id)) return;
    try {
      final bindings = session.assistant.speechBindings;
      final result = await showSpeechRecognitionSettingsDialog(
        context,
        theme: theme,
        model: model,
        initialContinuous: bindings.continuousRecognition,
        initialVoiceInterrupt: bindings.voiceInterrupt,
        initialWakeWords: bindings.wakeWords,
        initialIdleTimeoutSeconds: bindings.idleTimeoutSeconds,
      );
      if (result != null &&
          mounted &&
          identical(workspaces.find(session.id), session) &&
          !speech.busy &&
          speech.library.modelFor(.recognition, model.id) != null &&
          session.assistant.speechBindings.recognitionId == model.id) {
        session.assistant.setSpeechBindings(
          session.assistant.speechBindings
              .withContinuousRecognition(result.continuous)
              .withVoiceInterrupt(result.voiceInterrupt)
              .withWakeWords(result.wakeWords)
              .withIdleTimeoutSeconds(result.idleTimeoutSeconds),
        );
        setState(() => _lastVoiceSessionId = session.id);
      }
    } finally {
      _editingRoleplay.remove(session.id);
    }
  }

  bool get _canvasShortcutModifierPressed =>
      AppShortcutModifiers.instance.isPrimaryPressed;

  bool get _extendSelection =>
      _canvasShortcutModifierPressed || _canvasShiftPressed;

  bool get _canvasShiftPressed =>
      !_ignoreStaleShift && AppShortcutModifiers.instance.isShiftPressed;

  void _startMultiSelect(AiWorkspaceProvider workspaces, AiCanvasNode session) {
    _lastTapId = null;
    _viewMotion.stop();
    _canvasFocus.requestFocus();
    setState(() {
      if (!_multiSelect && !_selectedIds.contains(session.id)) {
        _selectedIds.clear();
      }
      _multiSelect = true;
      _selectedEdges.clear();
      _selectedIds.add(session.id);
    });
    workspaces.select(session.id);
  }

  void _selectNode(
    AiWorkspaceProvider workspaces,
    AiCanvasNode session, {
    bool contextMenu = false,
  }) {
    _canvasFocus.requestFocus();
    _viewMotion.stop();
    setState(() {
      if (contextMenu && _selectedIds.contains(session.id)) return;
      if (contextMenu || !_extendSelection) _selectedEdges.clear();
      if (_multiSelect && contextMenu) {
        _selectedIds.add(session.id);
      } else if (!contextMenu && (_multiSelect || _extendSelection)) {
        if (!_selectedIds.add(session.id)) _selectedIds.remove(session.id);
      } else {
        _selectedIds
          ..clear()
          ..add(session.id);
      }
    });
    workspaces.select(
      _selectedIds.contains(session.id) ? session.id : _selectedIds.lastOrNull,
    );
  }

  void _closeCanvasMenus() {
    for (final menu in _nodeMenus.values) {
      menu.close();
    }
    _canvasMenu.close();
    _backgroundMenu.close();
  }

  void _menuPointerEvent(PointerEvent event) {
    if (event is PointerScrollEvent &&
        AppShortcutModifiers.instance.isControlPressed) {
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        final scene = _scenePoint(event.position);
        final anchor = MatrixUtils.transformPoint(_transform.value, scene);
        _closeCanvasMenus();
        _zoomAt(
          math.exp(-event.scrollDelta.dy / 200),
          anchor,
          animate: true,
          accumulateWheel: true,
        );
      });
      return;
    }
    if (event is PointerDownEvent &&
        event.buttons & kSecondaryMouseButton != 0) {
      _closeCanvasMenus();
      _canvasFocus.requestFocus();
      _viewMotion.stop();
      _menuPanPointer = event.pointer;
      _menuPanDown = event.position;
      _menuPanStarted = false;
    } else if (event.pointer == _menuPanPointer) {
      if (event is PointerMoveEvent && _menuPanDown != null) {
        final fromDown = event.position - _menuPanDown!;
        if (!_menuPanStarted && fromDown.distance <= kTouchSlop) return;
        final delta = _menuPanStarted ? event.delta : fromDown;
        _menuPanStarted = true;
        _transform.value = _transform.value.clone()
          ..setEntry(0, 3, _transform.value.entry(0, 3) + delta.dx)
          ..setEntry(1, 3, _transform.value.entry(1, 3) + delta.dy);
      } else if (event is PointerUpEvent || event is PointerCancelEvent) {
        _menuPanPointer = null;
        _menuPanDown = null;
        _menuPanStarted = false;
      }
    }
  }

  void _clearSelection(AiWorkspaceProvider workspaces) {
    _canvasFocus.requestFocus();
    _lastTapId = null;
    _closeCanvasMenus();
    setState(() {
      _multiSelect = false;
      _selectedIds.clear();
      _selectedEdges.clear();
    });
    workspaces.select(null);
  }

  void _nodePointerUp(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
    PointerUpEvent event,
  ) {
    if (_multiSelect ||
        _extendSelection ||
        HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.space,
        )) {
      _lastTapId = null;
      return;
    }
    if (!_nodePrimaryDown ||
        _nodeDragged ||
        _nodePointerDown == null ||
        (event.position - _nodePointerDown!).distance > 8) {
      _lastTapId = null;
      return;
    }
    if (!_extendSelection &&
        _lastTapId == session.id &&
        _lastTapTime != null &&
        event.timeStamp - _lastTapTime! >= Duration.zero &&
        event.timeStamp - _lastTapTime! <= const Duration(milliseconds: 500) &&
        _lastTapPosition != null &&
        (event.position - _lastTapPosition!).distance < 18) {
      _lastTapId = null;
      _open(workspaces, session);
    } else {
      _lastTapId = session.id;
      _lastTapTime = event.timeStamp;
      _lastTapPosition = event.position;
    }
  }

  void _startNodeDrag(AiWorkspaceProvider workspaces, AiCanvasNode session) {
    _lastTapId = null;
    if (_canvasPanPointer != null) return;
    _nodeDragged = true;
    _canvasFocus.requestFocus();
    _viewMotion.stop();
    if (!_selectedIds.contains(session.id)) {
      setState(() {
        _selectedIds
          ..clear()
          ..add(session.id);
        _selectedEdges.clear();
      });
      workspaces.select(session.id);
    }
    _dragStarts = {
      for (final id in _selectedIds)
        if (_positions[id] != null) id: _positions[id]!,
    };
    _dragDelta = Offset.zero;
    _dragAnchorId = session.id;
    if (_positions.length > 64 && _dragStarts.length >= 32) {
      _dragPreview.starts = _dragStarts;
      _dragPreview.all = _dragStarts.length == _positions.length;
      _dragBounds = _dragStarts.keys
          .map((id) => _nodeIndex[id]!)
          .reduce((first, next) => first.expandToInclude(next));
      _dragEdgeMargin = _dragPreview.all ? 0 : _maxNodeSide();
    }
    _dragEdit = _captureEdit(workspaces);
    _transform.addListener(_syncDraggedNodes);
  }

  void _updateNodeDrag(
    AiWorkspaceProvider workspaces,
    AiCanvasNode session,
    Offset globalPosition,
  ) {
    if (_dragAnchorId == null) {
      final down = _nodePointerDown;
      if (!_nodePrimaryDown ||
          down == null ||
          (globalPosition - down).distance <= 8) {
        return;
      }
      _startNodeDrag(workspaces, session);
    }
    if (_dragAnchorId != session.id) return;
    final viewport =
        _viewportKey.currentContext!.findRenderObject()! as RenderBox;
    _dragPointer = viewport.globalToLocal(globalPosition);
    _syncDraggedNodes();
  }

  void _syncDraggedNodes() {
    final anchor = _dragStarts[_dragAnchorId];
    final workspaces = _navigationWorkspace;
    if (anchor == null || workspaces == null) return;
    final delta = _transform.toScene(_dragPointer) - anchor - _nodeGrabOffset;
    if ((delta - _dragDelta).distanceSquared < precisionErrorTolerance) return;
    _dragDelta = delta;
    if (_dragPreview.starts.isNotEmpty) {
      final bounds = _dragBounds.shift(delta);
      if (bounds.left < 24 || bounds.top < 24) {
        _commitDragPreview(workspaces, continueDrag: true);
      } else {
        final extent = _sceneExtent.value;
        _sceneExtent.value = Size(
          math.max(extent.width, bounds.right + 200),
          math.max(extent.height, bounds.bottom + 200),
        );
        _dragPreview.move(delta);
      }
      return;
    }
    var left = double.infinity;
    var top = double.infinity;
    for (final entry in _dragStarts.entries) {
      final next = entry.value + delta;
      _positions[entry.key] = _movedNodes[entry.key] = next;
      left = math.min(left, next.dx);
      top = math.min(top, next.dy);
    }
    // 卡片接近有限绘制区域边缘前重新设置坐标原点；按完整网格单元平移，
    // 保持背景稳定，再通过视图反向平移保持
    // 指针和卡片的位置。这只是坐标换算，不限制拖动范围。
    final shift = Offset(
      left < 24 ? ((240 - left) / 24).ceil() * 24.0 : 0,
      top < 24 ? ((240 - top) / 24).ceil() * 24.0 : 0,
    );
    if (shift != Offset.zero) {
      _dragStarts = {
        for (final entry in _dragStarts.entries) entry.key: entry.value + shift,
      };
      _positions = {
        for (final entry in _positions.entries) entry.key: entry.value + shift,
      };
      _movedNodes.addAll(_positions);
      _rebaseView(shift);
    }
    final moved = shift == Offset.zero ? _dragStarts.keys : null;
    _syncSceneGeometry(ids: moved);
    _updateConnectionRoutes(workspaces, movedIds: moved);
  }

  void _commitDragPreview(
    AiWorkspaceProvider workspaces, {
    bool continueDrag = false,
  }) {
    final bounds = _dragBounds.shift(_dragDelta);
    final shift = Offset(
      bounds.left < 24 ? ((240 - bounds.left) / 24).ceil() * 24.0 : 0,
      bounds.top < 24 ? ((240 - bounds.top) / 24).ceil() * 24.0 : 0,
    );
    for (final entry in _dragStarts.entries) {
      _positions[entry.key] = _movedNodes[entry.key] = entry.value + _dragDelta;
    }
    if (shift != Offset.zero) {
      _positions = {
        for (final entry in _positions.entries) entry.key: entry.value + shift,
      };
      _movedNodes.addAll(_positions);
    }
    if (continueDrag) {
      _dragStarts = {for (final id in _dragStarts.keys) id: _positions[id]!};
      _dragPreview.starts = _dragStarts;
      _dragBounds = bounds.shift(shift);
      _dragPreview.move(Offset.zero);
    } else {
      _dragPreview.reset();
    }
    _dragDelta = Offset.zero;
    if (shift != Offset.zero) _rebaseView(shift);
    _syncSceneGeometry();
    _updateConnectionRoutes(workspaces);
  }

  void _rebaseView(Offset shift) {
    _sceneOrigin.value += shift;
    Matrix4 rebased(Matrix4 matrix) =>
        matrix.clone()..translateByDouble(-shift.dx, -shift.dy, 0, 1);
    final tween = _viewTween;
    if (_viewMotion.isAnimating && tween != null) {
      tween.begin = rebased(tween.begin!);
      final target = tween.end = rebased(tween.end!);
      if (_wheelPanTarget != null) {
        _wheelPanTarget = Offset(target.entry(0, 3), target.entry(1, 3));
      }
    }
    _transform.value = rebased(_transform.value);
  }

  void _endNodeDrag(AiWorkspaceProvider workspaces, {bool recordEdit = true}) {
    final before = _dragEdit;
    if (before == null && _dragStarts.isEmpty) return;
    _transform.removeListener(_syncDraggedNodes);
    _dragAnchorId = null;
    if (_dragPreview.starts.isNotEmpty) _commitDragPreview(workspaces);
    _dragEdit = null;
    _dragStarts.clear();
    _dragDelta = Offset.zero;
    _nodePrimaryDown = false;
    _nodePointerDown = null;
    if (before == null) return;
    if (recordEdit) {
      _finishEdit(workspaces, before);
    } else {
      _releaseFrame(before);
    }
  }

  void _autoLayout(List<AiAgentWorkspace> sessions) {
    final workspaces = context.read<AiWorkspaceProvider>();
    _edit(workspaces, () {
      _viewMotion.stop();
      setState(() {
        _movedNodes.clear();
        workspaces.canvasPositions.clear();
        _sceneOrigin.value = Offset.zero;
        _positions = _layout(sessions, incremental: false);
      });
      _fit(animate: true);
    });
  }

  bool _layoutCanvasGroup(Set<String> ids) {
    final workspaces = _navigationWorkspace;
    if (!mounted ||
        workspaces == null ||
        _restoringHistory ||
        _dragEdit != null) {
      return false;
    }
    final sessions = workspaces.sessions.toList();
    final group = sessions
        .where((session) => ids.contains(session.id))
        .toList();
    if (group.isEmpty) return false;
    final sizes = _measureNodes(sessions);
    final current = {..._layout(sessions), ..._positions};
    final next = layoutTaskTopology(
      sessions: group,
      nodeSizes: sizes,
      connections: workspaces.connections,
    );
    final leader = group.firstWhere((session) => session.parentId == null);
    var offset = (current[leader.id] ?? next[leader.id]!) - next[leader.id]!;
    final bounds = next.entries
        .map((entry) => entry.value & sizes[entry.key]!)
        .reduce((first, second) => first.expandToInclude(second));
    final obstacles = [
      for (final session in sessions)
        if (!ids.contains(session.id))
          (current[session.id]! & sizes[session.id]!).inflate(40),
    ];
    while (true) {
      final overlaps = obstacles.where(bounds.shift(offset).overlaps);
      if (overlaps.isEmpty) break;
      final right = overlaps.map((rect) => rect.right).reduce(math.max);
      offset = Offset(right - bounds.left + 1, offset.dy);
    }
    _edit(workspaces, () {
      setState(() {
        _movedNodes.addAll(current);
        for (final entry in next.entries) {
          _movedNodes[entry.key] = entry.value + offset;
        }
        _positions = {
          for (final session in sessions) session.id: _movedNodes[session.id]!,
        };
      });
    });
    return true;
  }

  TaskTopologyConnection? _route(AiTaskConnection connection) =>
      _connectionRoutes[connection.id];

  void _syncSceneGeometry({Iterable<String>? ids}) {
    var changed = false;
    if (ids == null) {
      final removed = _nodeIndex.ids
          .where((id) => !_positions.containsKey(id))
          .toList();
      for (final id in removed) {
        _nodeIndex.remove(id);
        changed = true;
      }
    }
    var extent = ids == null ? _sceneSize : _sceneExtent.value;
    for (final id in ids ?? _positions.keys) {
      final position = _positions[id];
      if (position == null) continue;
      final rect = position & _size(id);
      if (_nodeIndex.update(id, rect)) changed = true;
      extent = Size(
        math.max(extent.width, rect.right + 200),
        math.max(extent.height, rect.bottom + 200),
      );
      final notifier = _nodePositions[id];
      if (notifier == null) {
        _nodePositions[id] = ValueNotifier(position);
      } else {
        notifier.value = position;
      }
    }
    _sceneExtent.value = extent;
    if (changed) _nodeGeometry.value++;
  }

  void _updateConnectionRoutes(
    AiWorkspaceProvider workspaces, {
    Iterable<String>? movedIds,
  }) {
    if (movedIds != null) {
      final affected = <String, AiTaskConnection>{
        for (final id in movedIds)
          for (final edge in _incidentEdges[id] ?? const <AiTaskConnection>[])
            edge.id: edge,
      };
      for (final edge in affected.values) {
        final route = TaskTopologyConnection.between(
          _nodeIndex[edge.fromId]!,
          _nodeIndex[edge.toId]!,
        );
        _connectionRoutes[edge.id] = route;
        _edgeIndex.update(
          edge.id,
          Rect.fromPoints(route.start, route.end).inflate(8),
        );
      }
      _routedNodeRevision = _nodeGeometry.value;
      if (affected.isNotEmpty) _connectionGeometry.value++;
      return;
    }
    final connections = _canvasConnections(workspaces);
    _readOnlyEdges = {
      if (_unavailable.isNotEmpty)
        for (final edge in connections)
          if (_unavailable.containsKey(edge.fromId) ||
              _unavailable.containsKey(edge.toId))
            edge.id,
    };
    final edges = [
      for (final edge in connections) (edge.id, edge.fromId, edge.toId),
    ];
    if (_routedNodeRevision == _nodeGeometry.value &&
        listEquals(edges, _routedEdges)) {
      return;
    }
    _routedNodeRevision = _nodeGeometry.value;
    _routedEdges = edges;
    _routedConnections = connections;
    _incidentEdges.clear();
    _edgeLayers.clear();
    for (final (index, edge) in connections.indexed) {
      _edgeLayers[edge.id] = index;
      (_incidentEdges[edge.fromId] ??= []).add(edge);
      (_incidentEdges[edge.toId] ??= []).add(edge);
    }
    _connectionRoutes = buildTaskTopologyRoutes(
      nodes: {for (final id in _positions.keys) id: _nodeIndex[id]!},
      connections: connections,
    );
    for (final id
        in _edgeIndex.ids
            .where((id) => !_connectionRoutes.containsKey(id))
            .toList()) {
      _edgeIndex.remove(id);
    }
    for (final entry in _connectionRoutes.entries) {
      _edgeIndex.update(
        entry.key,
        Rect.fromPoints(entry.value.start, entry.value.end).inflate(8),
      );
    }
    _connectionGeometry.value += 1;
  }

  Map<String, TaskTopologyConnection> _routesInView() {
    final scale = _transform.value.entry(0, 0).abs();
    var viewport = Rect.fromPoints(
      _transform.toScene(Offset.zero),
      _transform.toScene(_viewport.bottomRight(Offset.zero)),
    );
    final delta = _dragPreview.value;
    if (_dragPreview.all) {
      viewport = viewport.shift(-delta);
    } else if (delta != Offset.zero) {
      final coverage = viewport.inflate(96 / scale);
      _edgeCoverage = coverage;
      _visibleRouteRevision = -1;
      final search = coverage
          .expandToInclude(coverage.shift(-delta))
          .inflate(_dragEdgeMargin);
      final candidates = _edgeIndex.intersecting(search).toList()
        ..sort(
          (first, second) =>
              _edgeLayers[first]!.compareTo(_edgeLayers[second]!),
        );
      final routes = <String, TaskTopologyConnection>{};
      for (final id in candidates) {
        final edge = _routedConnections[_edgeLayers[id]!];
        final fromMoved = _dragPreview.starts.containsKey(edge.fromId);
        final toMoved = _dragPreview.starts.containsKey(edge.toId);
        final route = fromMoved || toMoved
            ? TaskTopologyConnection.between(
                _nodeIndex[edge.fromId]!.shift(fromMoved ? delta : Offset.zero),
                _nodeIndex[edge.toId]!.shift(toMoved ? delta : Offset.zero),
              )
            : _connectionRoutes[id]!;
        if (Rect.fromPoints(
          route.start,
          route.end,
        ).inflate(8).overlaps(coverage)) {
          routes[id] = route;
        }
      }
      return routes;
    }
    if (_connectionRoutes.length <= 64) return _connectionRoutes;
    if (_visibleRouteRevision != _connectionGeometry.value ||
        scale >= _edgeCoverageScale * 1.5 ||
        !_edgeCoverage.contains(viewport.topLeft) ||
        !_edgeCoverage.contains(viewport.bottomRight)) {
      _edgeCoverage = viewport.inflate(96 / scale);
      _edgeCoverageScale = scale;
      _visibleRouteRevision = _connectionGeometry.value;
      final ids = _edgeIndex.intersecting(_edgeCoverage).toList()
        ..sort(
          (first, second) =>
              _edgeLayers[first]!.compareTo(_edgeLayers[second]!),
        );
      _visibleRoutes = {for (final id in ids) id: _connectionRoutes[id]!};
    }
    return _visibleRoutes;
  }

  String? _edgeAt(Offset point) {
    final tolerance =
        8 /
        _transform.value
            .entry(0, 0)
            .abs()
            .clamp(taskCanvasMinScale, taskCanvasMaxScale);
    final area = Rect.fromCircle(center: point, radius: tolerance);
    String? front;
    for (final id in _edgeIndex.intersecting(area)) {
      if (_readOnlyEdges.contains(id)) continue;
      if ((front == null || _edgeLayers[id]! > _edgeLayers[front]!) &&
          _connectionRoutes[id]!.hitTest(point, tolerance: tolerance)) {
        front = id;
      }
    }
    return front;
  }

  void _backgroundTap(AiWorkspaceProvider workspaces, Offset point) {
    final edge = _edgeAt(point);
    if (edge == null) {
      if (!_extendSelection) _clearSelection(workspaces);
      return;
    }
    _canvasFocus.requestFocus();
    setState(() {
      if (_extendSelection) {
        if (!_selectedEdges.add(edge)) _selectedEdges.remove(edge);
      } else {
        _selectedIds.clear();
        _selectedEdges
          ..clear()
          ..add(edge);
      }
    });
    workspaces.select(_selectedIds.lastOrNull);
  }

  Future<void> _disconnectEdges(
    AiWorkspaceProvider workspaces,
    Iterable<String> ids,
  ) async {
    if (_disconnectingTasks) return;
    final targets = ids.toSet();
    if (!workspaces.connections.any((edge) => targets.contains(edge.id))) {
      return;
    }
    _disconnectingTasks = true;
    try {
      _movedNodes.addAll(_positions);
      _edit(workspaces, () => workspaces.disconnectConnections(targets));
      setState(() => _selectedEdges.clear());
    } catch (_) {
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          context.l10n.aiTopologyInvalidConnection,
        );
      }
    } finally {
      _disconnectingTasks = false;
    }
  }

  void _disconnectNodes(AiWorkspaceProvider workspaces, Set<String> ids) {
    _disconnectEdges(
      workspaces,
      workspaces.connections
          .where(
            (connection) =>
                ids.contains(connection.fromId) ||
                ids.contains(connection.toId),
          )
          .map((connection) => connection.id)
          .toList(),
    );
  }

  String? get _shortcutHints {
    final hints = [
      if (_controlHints) context.l10n.agentTopologyControlHints,
      if (_shiftHints) context.l10n.agentTopologyShiftHints,
      if (_spaceHints) context.l10n.agentTopologySpaceHints,
    ];
    return hints.isEmpty ? null : hints.join('  ·  ');
  }

  bool get _canvasOwnsKeyboard =>
      _openId == null && _canvasFocus.hasPrimaryFocus;

  void _watchShiftRelease(bool shift) {
    if (!shift || kIsWeb || defaultTargetPlatform != TargetPlatform.windows) {
      _shiftReleaseCheck?.cancel();
      _shiftReleaseCheck = null;
      return;
    }
    _shiftReleaseCheck ??= Timer(const Duration(milliseconds: 80), () async {
      final check = _shiftReleaseCheck;
      final pressed = await _windowFocusChannel.invokeMethod<bool>(
        'isPhysicalShiftDown',
      );
      if (check != _shiftReleaseCheck) return;
      _shiftReleaseCheck = null;
      if (pressed == null) return;
      _ignoreStaleShift = !pressed;
      _updateShortcutHints();
    });
  }

  void _updateShortcutHints() {
    final keyboard = HardwareKeyboard.instance;
    final active = _canvasOwnsKeyboard;
    final control = active && _canvasShortcutModifierPressed;
    final shift = active && _canvasShiftPressed;
    final space =
        active && keyboard.isLogicalKeyPressed(LogicalKeyboardKey.space);
    _watchShiftRelease(shift);
    if (_controlHints == control &&
        _shiftHints == shift &&
        _spaceHints == space) {
      return;
    }
    setState(() {
      _controlHints = control;
      _shiftHints = shift;
      _spaceHints = space;
    });
  }

  void _selectAll(AiWorkspaceProvider workspaces) {
    setState(() {
      _selectedEdges
        ..clear()
        ..addAll(workspaces.connections.map((connection) => connection.id));
      _selectedIds
        ..clear()
        ..addAll(workspaces.sessions.map((item) => item.id))
        ..addAll(_unavailable.keys);
    });
  }

  KeyEventResult _canvasKey(AiWorkspaceProvider workspaces, KeyEvent event) {
    if (event.logicalKey == LogicalKeyboardKey.shiftLeft ||
        event.logicalKey == LogicalKeyboardKey.shiftRight) {
      _watchShiftRelease(false);
      if (!event.synthesized || !HardwareKeyboard.instance.isShiftPressed) {
        _ignoreStaleShift = false;
      }
    }
    _updateShortcutHints();
    final shortcutModifier = _canvasShortcutModifierPressed;
    final shortcut =
        shortcutModifier &&
        {
          LogicalKeyboardKey.keyA,
          LogicalKeyboardKey.keyC,
          LogicalKeyboardKey.keyV,
          LogicalKeyboardKey.keyZ,
          LogicalKeyboardKey.keyY,
        }.contains(event.logicalKey);
    if (_openId == null &&
        event is KeyDownEvent &&
        (shortcut ||
            event.logicalKey == LogicalKeyboardKey.escape ||
            event.logicalKey == LogicalKeyboardKey.delete ||
            event.logicalKey == LogicalKeyboardKey.space)) {
      _closeCanvasMenus();
    }
    if (!_canvasOwnsKeyboard) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey == LogicalKeyboardKey.space) {
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (shortcutModifier && event.logicalKey == LogicalKeyboardKey.keyA) {
      _selectAll(workspaces);
      return KeyEventResult.handled;
    }
    if (shortcutModifier) {
      if (event.logicalKey == LogicalKeyboardKey.keyZ ||
          event.logicalKey == LogicalKeyboardKey.keyY) {
        if (event is KeyDownEvent) {
          _historyStep(
            workspaces,
            redo:
                event.logicalKey == LogicalKeyboardKey.keyY ||
                _canvasShiftPressed,
          );
        }
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyC) {
        if (event is KeyDownEvent) {
          _copySelectedCards(workspaces);
        }
        return KeyEventResult.handled;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyV) {
        if (event is KeyDownEvent) {
          _pasteSelectedCards(workspaces);
        }
        return KeyEventResult.handled;
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.delete) {
      if (_selectedIds.isNotEmpty) {
        _delete(
          workspaces,
          targets: Set.of(_selectedIds),
          edgeTargets: Set.of(_selectedEdges),
        );
      } else if (_selectedEdges.isNotEmpty) {
        _disconnectEdges(workspaces, Set.of(_selectedEdges));
      }
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      _clearSelection(workspaces);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _beginBox(Offset point) {
    _viewMotion.stop();
    _canvasFocus.requestFocus();
    _boxBase = _extendSelection ? Set.of(_selectedIds) : {};
    _boxEdgeBase = _extendSelection ? Set.of(_selectedEdges) : {};
    _boxDragging = false;
    _selectionRect.value = null;
    setState(() {
      _boxStart = point;
      _boxRect = null;
    });
  }

  void _updateBox(Offset point) {
    if (_boxStart == null) return;
    final distance =
        (point - _boxStart!).distance * _transform.value.entry(0, 0).abs();
    if (!_boxDragging && distance <= 4) return;
    _boxDragging = true;
    _boxRect = Rect.fromPoints(_boxStart!, point);
    _selectionRect.value = _boxRect;
  }

  void _endBox(AiWorkspaceProvider workspaces, {bool cancel = false}) {
    final start = _boxStart;
    final rect = _boxRect;
    final dragged = _boxDragging && rect != null;
    setState(() {
      if (!cancel && dragged) {
        _selectedIds
          ..clear()
          ..addAll(_boxBase)
          ..addAll(
            _positions.entries
                .where(
                  (entry) => (entry.value & _size(entry.key)).overlaps(rect),
                )
                .map((entry) => entry.key),
          );
      }
      if (!cancel && dragged) {
        _selectedEdges
          ..clear()
          ..addAll(_boxEdgeBase)
          ..addAll(
            workspaces.connections
                .where(
                  (connection) =>
                      _route(connection)?.intersectsRect(rect) ?? false,
                )
                .map((connection) => connection.id),
          );
      }
      _boxStart = null;
      _boxDragging = false;
      _boxRect = null;
      _boxBase = {};
      _boxEdgeBase = {};
    });
    _selectionRect.value = null;
    if (!cancel && dragged) {
      workspaces.select(_selectedIds.lastOrNull);
    } else if (!cancel && start != null) {
      // 空白处单击沿用框选的指针处理流程完成。
      // 不能依赖框选浮层重建后仍然存活的点击识别器。
      _backgroundTap(workspaces, start);
    }
  }

  Offset _scenePoint(Offset global) =>
      (_sceneKey.currentContext!.findRenderObject()! as RenderBox)
          .globalToLocal(global);

  void _finishConnection(AiWorkspaceProvider workspaces) {
    final source = _connectingSource;
    final end = _connectingEnd;
    setState(() {
      _connectingSource = null;
      _connectingStart = null;
      _connectingEnd = null;
      _connectionPointer.value = null;
    });
    if (source == null || end == null) return;
    final target = workspaces.sessions.reversed
        .where(
          (item) => ((_positions[item.id]! & _size(item.id))
              .inflate(18)
              .contains(end)),
        )
        .firstOrNull;
    if (target == null) return;
    _connectTasks(workspaces, source, target.id);
  }

  Future<void> _connectTasks(
    AiWorkspaceProvider workspaces,
    String fromId,
    String toId,
  ) async {
    if (_connectingTasks) return;
    _connectingTasks = true;
    try {
      _movedNodes.addAll(_positions);
      _edit(workspaces, () => workspaces.connectCanvasTasks(fromId, toId));
    } catch (_) {
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          context.l10n.aiTopologyInvalidConnection,
        );
      }
    } finally {
      _connectingTasks = false;
    }
  }

  Offset _portAnchor(Size size, String side) => switch (side) {
    'in' => Offset(1, size.height / 2),
    'out' => Offset(size.width - 1, size.height / 2),
    'top' => Offset(size.width / 2, 1),
    _ => Offset(size.width / 2, size.height - 1),
  };

  void _startConnection(String id, Offset at) {
    _viewMotion.stop();
    _canvasFocus.requestFocus();
    setState(() {
      _connectingSource = id;
      _connectingStart = _positions[id]! + at;
      _connectingEnd = _connectingStart;
      _connectionPointer.value = _connectingEnd;
    });
  }

  void _moveConnection(Offset globalPosition) {
    _connectingEnd = _scenePoint(globalPosition);
    _connectionPointer.value = _connectingEnd;
  }

  void _cancelConnection() => setState(() {
    _connectingSource = null;
    _connectingStart = null;
    _connectingEnd = null;
    _connectionPointer.value = null;
  });

  Widget _port(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
    AppTheme theme,
    String side, {
    required bool hovered,
  }) {
    final visible =
        hovered ||
        _selectedIds.contains(session.id) ||
        _connectingSource != null;
    final at = _portAnchor(_size(session.id), side);
    return Positioned(
      left: at.dx - 12,
      top: at.dy - 12,
      width: 24,
      height: 24,
      child: AppTooltip(
        message: context.l10n.aiTopologyConnectHint,
        child: GestureDetector(
          key: ValueKey('topology-port-$side-${session.id}'),
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onPanStart: (_) => _startConnection(session.id, at),
          onPanUpdate: (details) => _moveConnection(details.globalPosition),
          onPanEnd: (_) => _finishConnection(workspaces),
          onPanCancel: _cancelConnection,
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: TweenAnimationBuilder<double>(
              duration: const Duration(milliseconds: 150),
              tween: Tween(begin: visible ? 1 : .16, end: visible ? 1 : .16),
              builder: (context, opacity, child) => Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: theme.primary.withValues(
                      alpha: theme.primary.a * opacity,
                    ),
                    border: Border.all(
                      color: theme.basePrimary.withValues(
                        alpha: theme.basePrimary.a * opacity,
                      ),
                      width: 1.5,
                    ),
                  ),
                  child: const SizedBox(width: 9, height: 9),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  AiAgentWorkspace? _parentFor(AiWorkspaceProvider workspaces) {
    var selected = workspaces.selected;
    final seen = <String>{};
    while (selected != null && seen.add(selected.id)) {
      if (!selected.closed) {
        return selected;
      }
      selected = workspaces.find(selected.parentId);
    }
    return workspaces.sessions
        .where((item) => item.kind == AiWorkspaceKind.primary && !item.closed)
        .firstOrNull;
  }

  Future<void> _create(
    AiWorkspaceProvider workspaces, {
    AiAgentWorkspace? parent,
  }) async {
    final wasEmpty = _positions.isEmpty;
    await workspaces.main.initialized;
    if (!mounted) return;
    if (!workspaces.main.services.any(
      (service) =>
          workspaces.main.hasServiceKey(service.id) &&
          service.models.isNotEmpty,
    )) {
      final configure = await showAppConfirmation(
        context: context,
        theme: context.read<ThemeProvider>().themeData,
        actionKey: 'topology-model-service-required',
        title: context.l10n.aiCreateRequiresServiceTitle,
        description: context.l10n.aiCreateRequiresServiceDescription,
        confirmLabel: context.l10n.aiGoToModelSettings,
        constraints: const BoxConstraints(maxWidth: 420),
      );
      if (!mounted || !configure) return;
      context.read<AppNavigationProvider>().openAiSettings();
      return;
    }
    final id = await _editAsync(
      workspaces,
      () => showDialog<String>(
        context: context,
        builder: (_) =>
            _TopologyCreateDialog(workspaces: workspaces, parent: parent),
      ),
    );
    if (!mounted || id == null) return;
    final session = workspaces.find(id);
    if (session == null) return;
    _nodeSizes = _measureNodes(workspaces.sessions);
    if (parent == null) {
      final viewportCenter = _viewport.isEmpty
          ? _placementPoint()
          : _transform.toScene(_viewport.center(Offset.zero));
      final topLeft = viewportCenter - _size(session.id).center(Offset.zero);
      _movedNodes.addAll(_positions);
      setState(() {
        _placeNodes({session.id: Offset.zero}, topLeft);
        if (wasEmpty) {
          _sceneOrigin.value =
              _positions[session.id]! + _size(session.id).center(Offset.zero);
        }
      });
      workspaces.updateCanvasPositions({
        for (final entry in _positions.entries)
          entry.key: [entry.value.dx, entry.value.dy],
      }, origin: _sceneOrigin.value);
    }
    _open(workspaces, session);
  }

  Future<void> _delete(
    AiWorkspaceProvider workspaces, {
    AiCanvasNode? target,
    Set<String>? targets,
    Set<String>? edgeTargets,
  }) async {
    if (workspaces.recycleBusy || workspaces.restoreFailed) return;
    final ids =
        targets ??
        (target == null
            ? Set<String>.of(_selectedIds)
            : _selectedIds.contains(target.id)
            ? Set<String>.of(_selectedIds)
            : {target.id});
    if (ids.isEmpty) return;
    final edges = edgeTargets ?? Set<String>.of(_selectedEdges);
    if (ids.any(
      (id) => workspaces.find(id) == null && !_unavailable.containsKey(id),
    )) {
      return;
    }
    _endNodeDrag(workspaces);
    if (ids.any(_unavailable.containsKey)) {
      if (!workspaces.canRecycleUnavailable) return;
      // 将自动布局出来但尚未拖动过的位置一并留给回收站。
      workspaces.updateCanvasPositions({
        for (final entry in _positions.entries)
          entry.key: [entry.value.dx, entry.value.dy],
      }, origin: _sceneOrigin.value);
      try {
        await workspaces.recycleCanvasNodes(ids);
        if (!mounted) return;
        workspaces.disconnectConnections(edges);
      } catch (error) {
        if (mounted) {
          showAppNotice(
            ScaffoldMessenger.of(context),
            aiErrorText(context.l10n, error),
          );
        }
        return;
      }
    } else {
      _edit(workspaces, () {
        workspaces.removeMany(ids);
        workspaces.disconnectConnections(edges);
      });
    }
    setState(() {
      _selectedIds.removeAll(ids);
      if (_selectedIds.isEmpty) _multiSelect = false;
      _selectedEdges.clear();
    });
  }

  Future<void> _makeRoot(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
  ) async {
    if (!mounted || workspaces.find(session.id) != session) {
      return;
    }
    _movedNodes.addAll(_positions);
    _edit(workspaces, () => workspaces.promoteToRoot(session.id));
  }

  void _makeWorkflowMain(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
  ) {
    if (!mounted || !workspaces.canMakeWorkflowMain(session.id)) return;
    _movedNodes.addAll(_positions);
    _edit(workspaces, () => workspaces.makeWorkflowMain(session.id));
  }

  Iterable<AiAgentWorkspace> _parentCandidates(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
  ) => workspaces.sessions.where((candidate) {
    if (candidate.closed) {
      return false;
    }
    AiAgentWorkspace? ancestor = candidate;
    final seen = <String>{};
    while (ancestor != null && seen.add(ancestor.id)) {
      if (ancestor.id == session.id) return false;
      ancestor = workspaces.find(ancestor.parentId);
    }
    return true;
  });

  Future<void> _makeChild(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
  ) async {
    final candidates = _parentCandidates(workspaces, session).toList();
    if (candidates.isEmpty) return;
    var parentId = candidates.first.id;
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final theme = context.watch<ThemeProvider>().themeData;
          final l10n = context.l10n;
          return AppDialog(
            theme: theme,
            title: l10n.aiTopologyChooseParent,
            titleFontSize: 18,
            titleFontWeight: FontWeight.w500,
            constraints: const BoxConstraints(maxWidth: 480),
            content: SizedBox(
              width: 432,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.aiTopologyParentLabel,
                    style: AppDialogStyle.fieldTitleStyle(theme),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.aiTopologyChooseParentHelp,
                    style: AppDialogStyle.descriptionStyle(theme),
                  ),
                  const SizedBox(height: 8),
                  SettingSelect<String>(
                    key: const ValueKey('topology-parent-select'),
                    theme: theme,
                    surfaceColor: AppDialogStyle.backgroundColor(theme),
                    value: parentId,
                    items: [
                      for (final candidate in candidates)
                        DropdownMenuItem(
                          value: candidate.id,
                          child: Text(
                            '${candidate.id} · ${candidate.title}',
                            key: ValueKey(
                              'topology-parent-option-${candidate.id}',
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) setDialogState(() => parentId = value);
                    },
                  ),
                ],
              ),
            ),
            actions: [
              AppActionButton.dialog(
                theme: theme,
                label: l10n.settingsCancel,
                onPressed: () => Navigator.pop(dialogContext),
              ),
              AppActionButton.dialog(
                key: const ValueKey('topology-parent-confirm'),
                theme: theme,
                label: l10n.aiTopologyMakeChild,
                primary: true,
                onPressed: () => Navigator.pop(dialogContext, parentId),
              ),
            ],
          );
        },
      ),
    );
    if (selected == null || !mounted) return;
    try {
      _movedNodes.addAll(_positions);
      _edit(workspaces, () => workspaces.reparent(session.id, selected));
    } catch (_) {
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          context.l10n.aiTopologyInvalidConnection,
        );
      }
    }
  }

  Future<void> _showAgentModel(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
  ) => showDialog<void>(
    context: context,
    builder: (context) {
      final theme = context.watch<ThemeProvider>().themeData;
      final l10n = context.l10n;
      final zh = l10n.localeName.startsWith('zh');
      return AppDialog(
        theme: theme,
        title: zh ? '模型配置' : 'Model settings',
        titleFontWeight: FontWeight.w500,
        constraints: const BoxConstraints(maxWidth: 540),
        contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
        content: SizedBox(
          width: 540,
          child: SingleChildScrollView(
            primary: false,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ListenableBuilder(
              listenable: workspaces,
              builder: (context, _) {
                if (workspaces.find(session.id) != session || session.closed) {
                  return Text(l10n.aiTopologyClosed);
                }
                if (session.busy) return Text(l10n.aiServiceBusy);
                final dialogSurface = AppDialogStyle.backgroundColor(theme);
                final stackBelow = MediaQuery.textScalerOf(context).scale(360);
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      session.title,
                      style: AppDialogStyle.fieldTitleStyle(theme),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      l10n.aiAgentIdValue(session.id),
                      style: AppDialogStyle.descriptionStyle(theme),
                    ),
                    const SizedBox(height: 16),
                    SettingsField(
                      theme: theme,
                      title: zh ? '对话模型' : 'Chat model',
                      description: zh
                          ? '用于日常对话、思考与任务执行的主模型。'
                          : 'Main model used for chat, reasoning, and task execution.',
                      stackTrailingBelowWidth: stackBelow,
                      trailing: ModelSelector(
                        key: const ValueKey('topology-agent-model-select'),
                        theme: theme,
                        assistant: session.assistant,
                        fieldSurfaceColor: dialogSurface,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SettingsField(
                      theme: theme,
                      title: zh
                          ? '图片生成（可选）'
                          : 'Image generation (optional)',
                      description: zh
                          ? '需要画图时调用的模型；关闭后不会生成图片。'
                          : 'Model used when generating images; turn off to disable image output.',
                      stackTrailingBelowWidth: stackBelow,
                      trailing: ImageGenerationButton(
                        key: const ValueKey('topology-agent-image-gen-select'),
                        theme: theme,
                        assistant: session.assistant,
                        fieldSurfaceColor: dialogSurface,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
        actions: [
          AppActionButton.dialog(
            theme: theme,
            label: l10n.close,
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );
    },
  );

  Future<void> _rename(
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
  ) async {
    final naming = await showDialog<({bool firstAutoName, String? title})>(
      context: context,
      builder: (_) => _TopologyRenameDialog(
        title: session.title,
        firstAutoName: session.firstAutoName,
      ),
    );
    if (naming == null || !mounted) return;
    _edit(
      workspaces,
      () => workspaces.updateNaming(
        session.id,
        firstAutoName: naming.firstAutoName,
        title: naming.title,
      ),
    );
  }

  Offset _placementPoint() => _transform.toScene(
    _canvasPointer ?? Offset(_viewport.width / 2, _viewport.height / 2),
  );

  /// 整组平移，保留节点间的相对位置；负坐标通过调整原点保持可点击。
  void _placeNodes(Map<String, Offset> nodes, Offset anchor) {
    if (nodes.isEmpty) return;
    final origin = Offset(
      nodes.values.map((p) => p.dx).reduce(math.min),
      nodes.values.map((p) => p.dy).reduce(math.min),
    );
    for (final entry in nodes.entries) {
      _movedNodes[entry.key] = entry.value - origin + anchor;
    }
    _positions = {..._positions, ..._movedNodes};
    final left = _positions.values.map((p) => p.dx).reduce(math.min);
    final top = _positions.values.map((p) => p.dy).reduce(math.min);
    final shift = Offset(
      left < 24 ? ((240 - left) / 24).ceil() * 24.0 : 0,
      top < 24 ? ((240 - top) / 24).ceil() * 24.0 : 0,
    );
    if (shift != Offset.zero) {
      _positions = {
        for (final entry in _positions.entries) entry.key: entry.value + shift,
      };
      _movedNodes.addAll(_positions);
      _rebaseView(shift);
    }
  }

  Future<void> _importAtPointer(
    AiWorkspaceProvider workspaces,
    AppTheme theme,
  ) async {
    _importPlacement = _transform.toScene(
      _menuPointer ?? _canvasPointer ?? _viewport.center(Offset.zero),
    );
    final revision = workspaces.importRevision;
    try {
      await runDirectAgentTransfer(
        context,
        theme,
        '',
        'import-agents',
        onImportCommitting: (committing) {
          if (mounted && _importCommitting != committing) {
            setState(() => _importCommitting = committing);
          }
        },
      );
    } finally {
      if (workspaces.importRevision == revision) _importPlacement = null;
    }
  }

  String _copyTitle(String original) =>
      context.read<AiWorkspaceProvider>().nextCopyTitle(original);

  Future<void> _copySelectedCards(AiWorkspaceProvider workspaces) async {
    if (_selectedIds.any(_unavailable.containsKey)) return;
    final cards = workspaces.copyCards(_selectedIds);
    if (cards.isEmpty) return;
    final token =
        'lilygobox-task-cards:${DateTime.now().microsecondsSinceEpoch}';
    await Clipboard.setData(ClipboardData(text: token));
    if (!mounted) return;
    _copiedCards = cards;
    _copiedPositions = {
      for (final card in cards)
        card.sourceId: _positions[card.sourceId] ?? Offset.zero,
    };
    setState(() {
      _cardClipboardToken = token;
    });
  }

  Future<void> _pasteSelectedCards(
    AiWorkspaceProvider workspaces, {
    bool fromMenu = false,
  }) async {
    if (_pastingCards || _copiedCards.isEmpty) return;
    _pastingCards = true;
    final pointer =
        (fromMenu ? _menuPointer : null) ??
        _canvasPointer ??
        _viewport.center(Offset.zero);
    try {
      final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted ||
          (!fromMenu && !_canvasFocus.hasPrimaryFocus) ||
          _openId != null ||
          clipboard?.text != _cardClipboardToken) {
        return;
      }
      final cards = _copiedCards;
      final positions = _copiedPositions;
      final topLeft = Offset(
        positions.values.map((p) => p.dx).reduce(math.min),
        positions.values.map((p) => p.dy).reduce(math.min),
      );
      _movedNodes.addAll(_positions);
      final before = _captureEdit(workspaces);
      late final List<AiAgentWorkspace> copies;
      try {
        copies = await workspaces.pasteCards(
          cards,
          titleForCopy: _copyTitle,
          positionForCopy: (id) =>
              _transform.toScene(pointer) + (positions[id]! - topLeft),
        );
        if (!mounted) {
          _releaseFrame(before);
          return;
        }
        _canvasFocus.requestFocus();
        if (_lastCount == 0) _lastCount = workspaces.sessions.length;
        _movedNodes.addAll(_positions);
        setState(() {
          _placeNodes({
            for (var index = 0; index < copies.length; index++)
              copies[index].id: positions[cards[index].sourceId]!,
          }, _transform.toScene(pointer));
          _selectedIds
            ..clear()
            ..addAll(copies.map((copy) => copy.id));
          _selectedEdges.clear();
          _lastTapId = null;
        });
        workspaces.select(copies.lastOrNull?.id);
        _finishEdit(workspaces, before);
      } catch (_) {
        _releaseFrame(before);
        rethrow;
      }
    } catch (error) {
      if (mounted) {
        showAppNotice(
          ScaffoldMessenger.of(context),
          aiErrorText(context.l10n, error),
        );
      }
    } finally {
      _pastingCards = false;
    }
  }

  List<RightClickMenuItem> _nodeMenuItems(
    AiWorkspaceProvider workspaces,
    AiCanvasNode session,
    AppTheme theme,
    Set<String> connectedIds,
    ({bool hasStop, bool hasDisconnect}) selectedActions,
    VoidCallback closeMenu,
  ) {
    final l10n = context.l10n;
    final selected = _selectedIds.contains(session.id);
    final targetIds = selected ? _selectedIds : {session.id};
    final multipleTargets = targetIds.length > 1;
    final includesUnavailable = targetIds.any(_unavailable.containsKey);
    final bringToFront = multipleTargets
        ? null
        : RightClickMenuItem(
            key: const ValueKey('topology-context-bring-front'),
            label: l10n.aiTopologyBringToFront,
            icon: Symbols.flip_to_front_rounded,
            showDivider: includesUnavailable,
            onTap: () {
              closeMenu();
              _edit(
                workspaces,
                () => setState(() {
                  _frontOrder
                    ..remove(session.id)
                    ..add(session.id);
                }),
              );
            },
          );
    final multiItem = _multiSelect
        ? null
        : RightClickMenuItem(
            key: const ValueKey('topology-context-multi-select'),
            showDivider: true,
            label: Localizations.localeOf(context).languageCode == 'zh'
                ? '多选'
                : 'Multi-select',
            icon: Symbols.checklist_rounded,
            onTap: () {
              closeMenu();
              _startMultiSelect(workspaces, session);
            },
          );
    final deleteItem = RightClickMenuItem(
      key: const ValueKey('topology-context-delete'),
      label: multipleTargets
          ? l10n.aiTopologyDeleteSelected
          : l10n.aiTopologyDelete,
      icon: Symbols.delete_outline_rounded,
      isEnabled:
          !workspaces.restoreFailed &&
          !workspaces.recycleBusy &&
          (!includesUnavailable || workspaces.canRecycleUnavailable),
      onTap: () {
        closeMenu();
        _delete(workspaces, target: session);
      },
    );
    // 图层顺序不依赖会话内容，故障卡与普通卡共用单卡置顶操作。
    if (session is! AiAgentWorkspace || includesUnavailable) {
      final reloadItem =
          !multipleTargets &&
              session is AiUnavailableAgent &&
              !session.waitingForParent
          ? RightClickMenuItem(
              key: const ValueKey('topology-context-reload'),
              label: l10n.workspaceCardReload,
              icon: Symbols.refresh_rounded,
              isEnabled:
                  !session.retrying &&
                  !workspaces.restoreFailed &&
                  !workspaces.recycleBusy,
              onTap:
                  session.retrying ||
                      workspaces.restoreFailed ||
                      workspaces.recycleBusy
                  ? null
                  : () {
                      closeMenu();
                      unawaited(workspaces.retryUnavailableAgent(session.id));
                    },
            )
          : null;
      return [?reloadItem, ?bringToFront, ?multiItem, deleteItem];
    }
    final canMakeMain =
        session.kind != AiWorkspaceKind.primary &&
        workspaces.canMakeWorkflowMain(session.id);
    final hasStop = selected ? selectedActions.hasStop : session.busy;
    final hasDisconnect = selected
        ? selectedActions.hasDisconnect
        : connectedIds.contains(session.id);
    final connectTarget = targetIds.length == 2
        ? targetIds.where((id) => id != session.id).firstOrNull
        : null;
    final canConnect =
        connectTarget != null &&
        !workspaces.isConnected(session.id, connectTarget);
    final hasParentCandidate =
        !multipleTargets && _parentCandidates(workspaces, session).isNotEmpty;
    return [
      if (!multipleTargets)
        RightClickMenuItem(
          key: const ValueKey('topology-context-open'),
          label: l10n.aiTopologyOpen,
          icon: Symbols.chat_rounded,
          onTap: () {
            closeMenu();
            _open(workspaces, session);
          },
        ),
      if (!multipleTargets && !session.closed)
        RightClickMenuItem(
          key: const ValueKey('topology-context-model'),
          label: l10n.localeName.startsWith('zh') ? '模型配置' : 'Model settings',
          icon: Symbols.tune_rounded,
          isEnabled: !session.busy,
          onTap: session.busy
              ? null
              : () {
                  closeMenu();
                  _showAgentModel(workspaces, session);
                },
        ),
      RightClickMenuItem(
        key: const ValueKey('topology-context-duplicate'),
        label: multipleTargets
            ? l10n.aiTopologyCopyWorkflow
            : l10n.aiTopologyDuplicate,
        icon: Symbols.content_copy_rounded,
        onTap: () {
          closeMenu();
          _copySelectedCards(workspaces);
        },
      ),
      if (!multipleTargets)
        RightClickMenuItem(
          key: const ValueKey('topology-context-paste'),
          label: _copiedCards.length > 1
              ? l10n.aiTopologyPasteWorkflow
              : l10n.aiTopologyPasteAgent,
          icon: Symbols.content_paste_rounded,
          isEnabled: _copiedCards.isNotEmpty && !_pastingCards,
          onTap: _copiedCards.isEmpty || _pastingCards
              ? null
              : () {
                  closeMenu();
                  _pasteSelectedCards(workspaces, fromMenu: true);
                },
        ),
      if (!multipleTargets)
        RightClickMenuItem(
          key: const ValueKey('topology-context-copy-id'),
          label: l10n.aiTopologyCopyId,
          icon: Symbols.content_copy_rounded,
          onTap: () async {
            closeMenu();
            await Clipboard.setData(ClipboardData(text: session.id));
          },
        ),
      if (multipleTargets)
        RightClickMenuItem(
          key: const ValueKey('topology-context-export-workflow'),
          label: l10n.agentStorageExportWorkflow,
          icon: Symbols.archive,
          onTap: () {
            final exportIds = Set<String>.of(targetIds);
            closeMenu();
            showAgentStorage(
              context,
              theme,
              '',
              action: 'workflow',
              selectedIds: exportIds,
            );
          },
        )
      else
        RightClickMenuItem(
          key: const ValueKey('topology-context-storage'),
          label: l10n.agentStorageTitle,
          icon: Symbols.memory,
          children: [
            RightClickMenuItem(
              label: l10n.agentStorageManage,
              icon: Symbols.memory,
              onTap: () {
                closeMenu();
                showAgentStorage(context, theme, session.id);
              },
            ),
            RightClickMenuItem(
              key: const ValueKey('topology-context-manage-chat'),
              label: l10n.agentStorageManageContext,
              icon: Symbols.chat_rounded,
              onTap: () {
                closeMenu();
                showAgentContextStorage(context, theme, session.id);
              },
            ),
            RightClickMenuItem(
              label: l10n.agentStorageImportMemory,
              icon: Symbols.file_open,
              onTap: () {
                closeMenu();
                showAgentStorage(context, theme, session.id, action: 'import');
              },
            ),
            RightClickMenuItem(
              label: l10n.agentStorageExportMemory,
              icon: Symbols.file_save,
              onTap: () {
                closeMenu();
                showAgentStorage(context, theme, session.id, action: 'memory');
              },
            ),
            RightClickMenuItem(
              key: const ValueKey('topology-context-export-chat'),
              label: l10n.agentStorageExportChat,
              icon: Symbols.file_save,
              onTap: () {
                closeMenu();
                showAgentStorage(context, theme, session.id, action: 'chat');
              },
            ),
            RightClickMenuItem(
              label: l10n.agentStorageExportAgent,
              icon: Symbols.archive,
              onTap: () {
                closeMenu();
                showAgentStorage(context, theme, session.id, action: 'agent');
              },
            ),
          ],
        ),
      if (!multipleTargets)
        RightClickMenuItem(
          key: const ValueKey('topology-context-rename'),
          label: l10n.aiTopologyRename,
          icon: Symbols.edit_rounded,
          onTap: () {
            closeMenu();
            _rename(workspaces, session);
          },
        ),
      ?bringToFront,
      if (canConnect)
        RightClickMenuItem(
          key: const ValueKey('topology-context-connect'),
          label: l10n.aiTopologyConnectSelected,
          icon: Symbols.add_link_rounded,
          onTap: () {
            closeMenu();
            _connectTasks(workspaces, session.id, connectTarget);
          },
        ),
      if (!multipleTargets)
        RightClickMenuItem(
          key: const ValueKey('topology-context-workflow'),
          label: l10n.aiTopologyWorkflowActions,
          icon: Symbols.account_tree_rounded,
          showDivider: !hasStop && !hasDisconnect,
          children: [
            RightClickMenuItem(
              key: const ValueKey('topology-context-create'),
              label: l10n.aiTopologyCreateChild,
              icon: Symbols.account_tree_rounded,
              onTap: () {
                closeMenu();
                _create(workspaces, parent: session);
              },
            ),
            if (canMakeMain)
              RightClickMenuItem(
                key: const ValueKey('topology-context-make-workflow-main'),
                label: l10n.aiTopologyMakeWorkflowMain,
                icon: Symbols.hub_rounded,
                onTap: () {
                  closeMenu();
                  _makeWorkflowMain(workspaces, session);
                },
              ),
            if (session.kind != AiWorkspaceKind.primary)
              RightClickMenuItem(
                key: const ValueKey('topology-context-make-root'),
                label: l10n.aiTopologyMakeRoot,
                icon: Symbols.hub_rounded,
                onTap: () {
                  closeMenu();
                  _makeRoot(workspaces, session);
                },
              ),
            if (hasParentCandidate)
              RightClickMenuItem(
                key: const ValueKey('topology-context-make-child'),
                label: l10n.aiTopologyMakeChild,
                icon: Symbols.subdirectory_arrow_right_rounded,
                onTap: () {
                  closeMenu();
                  _makeChild(workspaces, session);
                },
              ),
          ],
        ),
      if (hasStop)
        RightClickMenuItem(
          key: const ValueKey('topology-context-stop'),
          showDivider: !hasDisconnect,
          label: _selectedIds.length > 1
              ? l10n.aiTopologyStopSelected
              : l10n.aiWorkspaceStopAction,
          icon: Symbols.stop_circle_rounded,
          onTap: () {
            closeMenu();
            for (final id in _selectedIds.toList()) {
              if (workspaces.find(id)?.busy ?? false) workspaces.stop(id);
            }
          },
        ),
      if (hasDisconnect)
        RightClickMenuItem(
          key: const ValueKey('topology-context-disconnect'),
          showDivider: true,
          label: _selectedIds.length > 1
              ? l10n.aiTopologyDisconnectSelected
              : l10n.aiTopologyDisconnect,
          icon: Symbols.link_off_rounded,
          onTap: () {
            closeMenu();
            _disconnectNodes(workspaces, Set.of(_selectedIds));
          },
        ),
      ?multiItem,
      deleteItem,
    ];
  }

  Widget _nodeContextMenu(
    AiWorkspaceProvider workspaces,
    AiCanvasNode session,
    AppTheme theme,
    Widget child,
    Set<String> connectedIds,
    ({bool hasStop, bool hasDisconnect}) selectedActions,
  ) => RightClickMenuBuilder.buildMenuAnchor(
    context: context,
    fitWidthToItems: true,
    fitHeightToWindow: true,
    onMenuPointerEvent: _menuPointerEvent,
    controller: _nodeMenus.putIfAbsent(
      session.id,
      RightClickMenuController.new,
    ),
    theme: theme,
    onSecondaryTap: () {
      _openNodeMenuId = session.id;
      _viewMotion.stop();
      _selectNode(workspaces, session, contextMenu: true);
    },
    menuItemsBuilder: () => _nodeMenuItems(
      workspaces,
      session,
      theme,
      connectedIds,
      selectedActions,
      () => _nodeMenus[session.id]?.close(),
    ),
    child: child,
  );

  Widget _backgroundControl(AppTheme theme, AiWorkspaceProvider workspaces) {
    final l10n = context.l10n;
    String label(AiTaskCanvasStyle style) => switch (style) {
      AiTaskCanvasStyle.dots => l10n.aiTopologyCanvasDots,
      AiTaskCanvasStyle.grid => l10n.aiTopologyCanvasGrid,
      AiTaskCanvasStyle.plain => l10n.aiTopologyCanvasPlain,
    };
    IconData icon(AiTaskCanvasStyle style) => switch (style) {
      AiTaskCanvasStyle.dots => Symbols.grain_rounded,
      AiTaskCanvasStyle.grid => Symbols.grid_on_rounded,
      AiTaskCanvasStyle.plain => Symbols.crop_square_rounded,
    };
    return RightClickMenuBuilder.buildMenuAnchor(
      context: context,
      onMenuPointerEvent: _menuPointerEvent,
      controller: _backgroundMenu,
      theme: theme,
      openAbove: true,
      onSecondaryTap: () {},
      menuItems: [
        for (final style in AiTaskCanvasStyle.values)
          RightClickMenuItem(
            key: ValueKey('topology-canvas-style-${style.name}'),
            label: label(style),
            icon: icon(style),
            isSelected: workspaces.canvasStyle == style,
            onTap: () {
              _backgroundMenu.close();
              workspaces.setCanvasStyle(style);
            },
          ),
      ],
      child: KeyedSubtree(
        key: const ValueKey('topology-canvas-background'),
        child: _viewButton(
          theme,
          l10n.aiTopologyCanvasBackground,
          icon(workspaces.canvasStyle),
          () {
            _backgroundMenu.close();
            final styles = AiTaskCanvasStyle.values;
            workspaces.setCanvasStyle(
              styles[(workspaces.canvasStyle.index + 1) % styles.length],
            );
          },
        ),
      ),
    );
  }

  List<Object> _layoutSignature = const [];
  Map<String, Offset> _automaticPositions = const {};
  String? _defaultOriginAnchorId;

  Map<String, Offset> _layout(
    List<AiAgentWorkspace> active, {
    bool incremental = true,
  }) {
    final workspace = context.read<AiWorkspaceProvider>();
    final sessions = _unavailable.isEmpty
        ? active
        : <AiCanvasNode>[...active, ..._unavailable.values];
    final placed = <String, Offset>{};
    var hasValidStoredPosition = false;
    for (final session in sessions) {
      final id = session.id;
      final stored = workspace.canvasPositions[id];
      if (stored != null &&
          stored.length >= 2 &&
          stored[0].isFinite &&
          stored[1].isFinite) {
        hasValidStoredPosition = true;
      }
      if (_restoredPositionIds.add(id)) {
        if (workspace.canvasPositions[id] case [final x, final y]
            when x.isFinite && y.isFinite) {
          _movedNodes.putIfAbsent(id, () => Offset(x, y));
        }
      }
      if (_movedNodes[id] case final position?) placed[id] = position;
    }
    if (placed.length == sessions.length) return placed;
    if (incremental &&
        _lastImportRevision == workspace.importRevision &&
        sessions.any(
          (session) =>
              session.parentId != null &&
              !placed.containsKey(session.id) &&
              !_positions.containsKey(session.id),
        )) {
      final anchors = {
        for (final session in sessions)
          session.id: ?(placed[session.id] ?? _positions[session.id]),
      };
      final additions = placeNewTaskChildren(
        sessions: sessions,
        anchors: anchors,
        sizeOf: _size,
      );
      if (additions.isNotEmpty) {
        placed
          ..addAll(anchors)
          ..addAll(additions);
        _movedNodes.addAll(placed);
        workspace.updateCanvasPositions({
          ...workspace.canvasPositions,
          for (final entry in placed.entries)
            entry.key: [entry.value.dx, entry.value.dy],
        }, origin: _sceneOrigin.value);
        if (placed.length == sessions.length) return placed;
      }
    }
    final connections = _canvasConnections(workspace);
    final signature = <Object>[
      for (final session in sessions)
        (session.id, session.parentId, session.kind, _size(session.id)),
      for (final edge in connections)
        (edge.id, edge.fromId, edge.toId, edge.isHierarchy),
    ];
    if (!listEquals(signature, _layoutSignature)) {
      _layoutSignature = signature;
      var automatic = layoutTaskTopology(
        sessions: sessions,
        nodeSizes: {
          for (final session in sessions) session.id: _size(session.id),
        },
        connections: connections,
      );
      // A new workspace has no persisted scene coordinates. Keep the first
      // primary card centered on the world origin, then lay out its children
      // relative to that anchor. Persisted positions always take precedence.
      if (!hasValidStoredPosition &&
          _movedNodes.isEmpty &&
          _automaticPositions.isEmpty &&
          automatic.isNotEmpty) {
        final anchor =
            sessions
                .where((session) => session.kind == AiWorkspaceKind.primary)
                .firstOrNull ??
            sessions.first;
        final anchorPosition = automatic[anchor.id];
        if (anchorPosition != null) {
          _defaultOriginAnchorId = anchor.id;
          final origin = anchorPosition + _size(anchor.id).center(Offset.zero);
          if (_sceneOrigin.value != origin) {
            _sceneOrigin.value = origin;
            workspace.updateCanvasPositions(
              workspace.canvasPositions,
              origin: origin,
            );
          }
        }
      }
      _automaticPositions = automatic;
    }
    if (_unavailable.isNotEmpty && placed.isNotEmpty) {
      // 缺少坐标的节点不能盖住有原始坐标的故障卡和卡内重试入口。
      final occupied = TaskCanvasSpatialIndex();
      for (final entry in placed.entries) {
        occupied.update(entry.key, entry.value & _size(entry.key));
      }
      for (final entry in _automaticPositions.entries) {
        if (placed.containsKey(entry.key)) continue;
        var bounds = entry.value & _size(entry.key);
        while (true) {
          final hits = occupied.intersecting(bounds.inflate(16));
          if (hits.isEmpty) break;
          final y = hits.map((id) => occupied[id]!.bottom).reduce(math.max);
          bounds = bounds.shift(Offset(0, y + 32 - bounds.top));
        }
        occupied.update(entry.key, bounds);
        placed[entry.key] = bounds.topLeft;
      }
      _movedNodes.addAll(placed);
      return placed;
    }
    return {..._automaticPositions, ...placed};
  }

  void _fit({bool animate = false, bool initial = false}) {
    if (_viewport.isEmpty) return;
    _wheelPanAcceleration.reset();
    _wheelZoomTargetScale = null;
    _wheelPanTarget = null;
    _viewMotion.stop();
    Rect bounds;
    if (_positions.isEmpty) {
      bounds = Offset.zero & _nodeSize;
      final origin = bounds.center;
      if (_sceneOrigin.value != origin) {
        _sceneOrigin.value = origin;
        final workspace = _navigationWorkspace;
        if (workspace != null && workspace.canvasOrigin != origin) {
          workspace.updateCanvasPositions(
            workspace.canvasPositions,
            origin: origin,
          );
        }
      }
    } else {
      bounds = _positions.entries
          .map((entry) => entry.value & _size(entry.key))
          .reduce((a, b) => a.expandToInclude(b));
    }
    // 仅自动适配故障画布时为双行工具栏和底部控件留出屏幕空间，不更改已保存的视口。
    final top = math.min(_viewport.height * .35, 136.0);
    final bottom = math.min(_viewport.height * .2, 64.0);
    final scale = math
        .min(
          _viewport.width / (bounds.width + 140),
          _unavailable.isEmpty
              ? _viewport.height / (bounds.height + 140)
              : (_viewport.height - top - bottom) / bounds.height,
        )
        .clamp(taskCanvasMinScale, 1.0);
    var center = bounds.center;
    if (_unavailable.isNotEmpty) {
      center -= Offset(0, (top - bottom) / (2 * scale));
    }
    if (initial && _positions.length == 1) {
      final anchorId = _defaultOriginAnchorId;
      final anchor = anchorId == null ? null : _positions[anchorId];
      if (anchor != null && anchorId != null) {
        center = anchor + _size(anchorId).center(Offset.zero);
      }
    }
    if (initial &&
        scale == taskCanvasMinScale &&
        _positions.isNotEmpty &&
        _nodeIndex
            .intersecting(
              Rect.fromCenter(
                center: center,
                width: _viewport.width / scale,
                height: _viewport.height / scale,
              ),
            )
            .isEmpty) {
      center = _nodeIndex[_positions.keys.first]!.center;
    }
    final target = _centerView(center, scale);
    if (!animate || MediaQuery.disableAnimationsOf(context)) {
      _transform.value = target;
      return;
    }
    _animateViewTo(target, Curves.easeInOut);
  }

  Matrix4 _centerView(Offset sceneCenter, double scale) {
    final translation = _viewport.center(Offset.zero) - sceneCenter * scale;
    return Matrix4.translationValues(translation.dx, translation.dy, 0) *
        Matrix4.diagonal3Values(scale, scale, 1);
  }

  void _saveViewport() {
    if (_initializeViewport || _fitOnLayout || _viewport.isEmpty) {
      return;
    }
    final matrix = _transform.value;
    final scale = matrix.entry(0, 0);
    if (!scale.isFinite || scale <= 0) return;
    final translation = Offset(matrix.entry(0, 3), matrix.entry(1, 3));
    final center =
        (_viewport.center(Offset.zero) - translation) / scale -
        _sceneOrigin.value;
    if (!center.isFinite) return;
    _hasSavedViewport = true;
    _navigationWorkspace!.main.workspacePreferences.setValue(
      _viewportPreference,
      jsonEncode([scale, center.dx, center.dy]),
      notify: false,
    );
  }

  bool _restoreViewport(AiWorkspaceProvider workspaces) {
    final saved = workspaces.main.workspacePreferences.stringValue(
      _viewportPreference,
      '',
    );
    if (saved.isEmpty) return false;
    try {
      if (jsonDecode(saved) case [final num zoom, final num x, final num y]) {
        if (!zoom.isFinite || zoom <= 0) return false;
        final scale = zoom.toDouble().clamp(
          taskCanvasMinScale,
          taskCanvasMaxScale,
        );
        final center = Offset(x.toDouble(), y.toDouble()) + _sceneOrigin.value;
        if (!(center * scale).isFinite) return false;
        _transform.value = _centerView(center, scale);
        return true;
      }
    } on FormatException {
      return false;
    }
    return false;
  }

  void _zoom(double factor) => _zoomAt(
    factor,
    Offset(_viewport.width / 2, _viewport.height / 2),
    animate: true,
  );

  void _zoomAt(
    double factor,
    Offset center, {
    bool animate = false,
    bool accumulateWheel = false,
  }) {
    if (_viewport.isEmpty || factor == 1) return;
    _wheelPanAcceleration.reset();
    final currentScale = _transform.value.entry(0, 0).abs();
    final direction = factor.compareTo(1);
    final baseScale =
        accumulateWheel &&
            _viewMotion.isAnimating &&
            _wheelZoomDirection == direction
        ? _wheelZoomTargetScale ?? currentScale
        : currentScale;
    final scale = (baseScale * factor).clamp(
      taskCanvasMinScale,
      taskCanvasMaxScale,
    );
    _viewMotion.stop();
    _wheelPanTarget = null;
    _wheelZoomTargetScale = accumulateWheel ? scale : null;
    _wheelZoomDirection = direction;
    final scene = _transform.toScene(center);
    final target =
        Matrix4.translationValues(
          center.dx - scene.dx * scale,
          center.dy - scene.dy * scale,
          0,
        ) *
        Matrix4.diagonal3Values(scale, scale, 1);
    if (animate && !MediaQuery.disableAnimationsOf(context)) {
      _animateViewTo(
        target,
        accumulateWheel ? Curves.easeOut : Curves.easeInOut,
      );
    } else {
      _transform.value = target;
    }
  }

  void _panByWheel(Offset delta) {
    if (_viewport.isEmpty || delta == Offset.zero) return;
    final current = Offset(
      _transform.value.entry(0, 3),
      _transform.value.entry(1, 3),
    );
    final sameDirection =
        delta.dx * _wheelPanDirection.dx + delta.dy * _wheelPanDirection.dy > 0;
    final base = _viewMotion.isAnimating && sameDirection
        ? _wheelPanTarget ?? current
        : current;
    final destination = base + delta;
    _viewMotion.stop();
    _wheelZoomTargetScale = null;
    _wheelPanTarget = destination;
    _wheelPanDirection = delta;
    final target = _transform.value.clone()
      ..setEntry(0, 3, destination.dx)
      ..setEntry(1, 3, destination.dy);
    if (MediaQuery.disableAnimationsOf(context)) {
      _transform.value = target;
    } else {
      _animateViewTo(target, Curves.easeOut);
    }
  }

  Widget _canvasLoading(AppTheme theme, String label, {double? progress}) {
    final percentage = progress == null ? null : '${(progress * 100).floor()}%';
    return SizedBox(
      width: 200,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(color: theme.textColorSecondary, fontSize: 13),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: AppCornerRadius.linearProgress,
            child: LinearProgressIndicator(
              key: const ValueKey('topology-loading-progress'),
              value: progress,
              minHeight: 4,
              backgroundColor: theme.dividerColor,
              color: theme.basePrimary,
              semanticsLabel: label,
              semanticsValue: percentage,
            ),
          ),
          if (percentage != null) ...[
            const SizedBox(height: 8),
            Text(
              percentage,
              key: const ValueKey('topology-loading-percentage'),
              style: TextStyle(fontSize: 12, color: theme.textColorSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget? _prepareColdCanvas(List<AiAgentWorkspace> sessions, AppTheme theme) {
    if (sessions.length - math.max(0, _lastCount) < 512) return null;
    _measureNodes(const []);
    final speech = context.read<SpeechProvider?>();
    final pending = [
      for (final session in sessions)
        if (_measuredNodes[session.id]?.$1 !=
            _nodeMeasureSignature(session, speech))
          session,
    ];
    if (pending.isEmpty) return null;

    var next = 0;
    return StatefulBuilder(
      key: ObjectKey(pending),
      builder: (loadingContext, refresh) {
        if (TickerMode.valuesOf(loadingContext).enabled) {
          final budget = Stopwatch()..start();
          Iterable<AiAgentWorkspace> batch() sync* {
            final end = math.min(next + 256, pending.length);
            while (next < end) {
              yield pending[next++];
              if (budget.elapsedMicroseconds >= 4000) break;
            }
          }

          _measureNodes(batch());
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!loadingContext.mounted) return;
            if (next == pending.length) {
              setState(() {});
            } else {
              refresh(() {});
            }
          });
        }
        final measuredCount = sessions.length - pending.length + next;
        return ColoredBox(
          color: theme.secondary,
          child: Center(
            child: _canvasLoading(
              theme,
              loadingContext.l10n.aiTopologyLoading,
              progress: measuredCount / sessions.length,
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().themeData;
    final workspaces = context.watch<AiWorkspaceProvider>();
    if (workspaces.pendingRecycleRestore != null) {
      return _workspacePages(
        theme,
        workspaces,
        Center(
          child: _canvasLoading(theme, context.l10n.agentRecycleRestoring),
        ),
      );
    }
    if (_importCommitting && workspaces.sessions.isEmpty) {
      return ColoredBox(
        color: theme.secondary,
        child: Center(
          child: _canvasLoading(
            theme,
            context.l10n.agentStorageTransferCommitting,
          ),
        ),
      );
    }
    if ((workspaces.isRestoring || workspaces.restoreFailed) &&
        workspaces.sessions.isEmpty) {
      return ColoredBox(
        color: theme.secondary,
        child: Center(
          child: workspaces.isRestoring
              ? ValueListenableBuilder<double?>(
                  valueListenable: workspaces.restoreProgress,
                  builder: (context, progress, _) => _canvasLoading(
                    theme,
                    progress == null
                        ? context.l10n.aiTopologyLoading
                        : context.l10n.aiTopologyRestoring,
                    progress: progress,
                  ),
                )
              : const WorkspaceRestoreError(),
        ),
      );
    }
    if (_recycleRevision != workspaces.recycleRevision) {
      _recycleRevision = workspaces.recycleRevision;
      _clearEdits(_undoEdits);
      _clearEdits(_redoEdits);
    }
    if (!identical(_navigationWorkspace, workspaces)) {
      if (_navigationWorkspace?.layoutCanvasGroup == _layoutCanvasGroup) {
        _navigationWorkspace?.layoutCanvasGroup = null;
      }
      _navigationWorkspace?.activeConversationId = null;
      _navigationWorkspace = workspaces;
      _initializeViewport = true;
      _hasSavedViewport = false;
      _sceneOrigin.value = workspaces.canvasOrigin;
      _lastCount = -1;
      _layoutSignature = const [];
      _automaticPositions = const {};
      _defaultOriginAnchorId = null;
      workspaces.layoutCanvasGroup = _layoutCanvasGroup;
    }
    final sessions = workspaces.sessions;
    if (_prepareColdCanvas(sessions, theme) case final loading?) {
      return _workspacePages(theme, workspaces, loading);
    }
    final sessionIds = sessions.map((session) => session.id).toSet();
    // 从故障卡切换回正常卡时，沿用全部节点的屏幕位置，不触发重新排版。
    if (_unavailable.keys.any(sessionIds.contains)) {
      _movedNodes.addAll(_positions);
    }
    _unavailable = workspaces.unavailableAgents;
    bool missing(String id) =>
        !sessionIds.contains(id) && !_unavailable.containsKey(id);
    final dragInterrupted = _dragStarts.keys.any(missing);
    if (dragInterrupted) _endNodeDrag(workspaces, recordEdit: false);
    if (_dragPreview.all &&
        _dragStarts.length != sessions.length + _unavailable.length) {
      _dragPreview.all = false;
      _dragPreview.partial.value = _dragPreview.value;
    }
    _measuredNodes.removeWhere((id, _) => !sessionIds.contains(id));
    _nodeCards.removeWhere((id, _) => !sessionIds.contains(id));
    _nodePositions.removeWhere((id, position) {
      if (sessionIds.contains(id) || _unavailable.containsKey(id)) return false;
      position.dispose();
      return true;
    });
    _selectedIds.removeWhere(missing);
    if (sessionIds.isEmpty && _unavailable.isEmpty) _multiSelect = false;
    final connectionIds = workspaces.connections
        .map((connection) => connection.id)
        .toSet();
    _selectedEdges.removeWhere((id) => !connectionIds.contains(id));
    final visibleSessions = sessions.toList();
    final sizes = _measureNodes(visibleSessions);
    if (_unavailable.isNotEmpty) {
      final scale = math.max(
        1.0,
        MediaQuery.textScalerOf(context).scale(13) / 13,
      );
      for (final id in _unavailable.keys) {
        sizes[id] = Size(_nodeSize.width, _nodeSize.height * scale);
      }
    }
    if (_nodeSizes.entries.any(
      (entry) =>
          sizes.containsKey(entry.key) && sizes[entry.key] != entry.value,
    )) {
      // 重命名只在原位置调整卡片尺寸，重新排列仍由用户明确触发。
      _movedNodes.addAll(_positions);
    }
    _nodeSizes = sizes;
    if (_dragPreview.starts.isNotEmpty && !_dragPreview.all) {
      _dragEdgeMargin = _maxNodeSide();
    }
    _positions = _layout(visibleSessions);
    final imported = _lastImportRevision != workspaces.importRevision;
    if (imported) {
      _lastImportRevision = workspaces.importRevision;
      final nodes = {
        for (final id in workspaces.importedAgentIds) id: ?_positions[id],
      };
      if (nodes.isNotEmpty) {
        _movedNodes.addAll(_positions);
        _placeNodes(nodes, _importPlacement ?? _placementPoint());
        _importPlacement = null;
        _selectedIds
          ..clear()
          ..addAll(nodes.keys);
        _selectedEdges.clear();
        final positions = {
          for (final entry in _positions.entries)
            entry.key: [entry.value.dx, entry.value.dy],
        };
        final origin = _sceneOrigin.value;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            workspaces.updateCanvasPositions(positions, origin: origin);
          }
        });
      }
    }
    _syncSceneGeometry();
    _updateConnectionRoutes(workspaces);
    if (dragInterrupted) {
      final positions = {
        for (final entry in _positions.entries)
          entry.key: [entry.value.dx, entry.value.dy],
      };
      final origin = _sceneOrigin.value;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          workspaces.updateCanvasPositions(positions, origin: origin);
        }
      });
    }
    if (_positions.length != _lastCount) {
      final firstTasks = _lastCount <= 0 && _positions.isNotEmpty;
      _lastCount = _positions.length;
      if (_positions.isEmpty ||
          (firstTasks && !imported && !_pastingCards && !_hasSavedViewport)) {
        _fitOnLayout = true;
      }
    }
    if (_openId != null && workspaces.find(_openId) == null) _openId = null;
    _visitedChats.removeWhere((id) => !sessionIds.contains(id));
    return _workspacePages(theme, workspaces, _graph(theme, workspaces));
  }

  bool _hasSpeechEnabled(AiAgentWorkspace session) {
    final assistant = session.assistant;
    return (assistant.speechRecognitionId != null &&
            assistant.speechRecognitionHardwareId != null) ||
        (assistant.speechVoice != null &&
            assistant.speechSynthesisHardwareId != null);
  }

  Set<String> _resolveVoiceSessionIds(AiWorkspaceProvider workspaces) {
    final active = <String>{
      for (final session in workspaces.sessions)
        if (_hasSpeechEnabled(session)) session.id,
    };
    if (active.isEmpty) {
      _lastVoiceSessionId = null;
    } else if (_openId case final openId? when active.contains(openId)) {
      _lastVoiceSessionId = openId;
    } else if (_lastVoiceSessionId == null ||
        !active.contains(_lastVoiceSessionId)) {
      _lastVoiceSessionId = active.first;
    }
    return active;
  }

  Widget _workspacePages(
    AppTheme theme,
    AiWorkspaceProvider workspaces,
    Widget graph,
  ) {
    final voiceSessionIds = _resolveVoiceSessionIds(workspaces);
    _visitedChats.addAll(voiceSessionIds);
    // 网格只画点线，画布底色也必须跟着画布淡入，才能逐渐覆盖旧聊天。
    final canvas = ColoredBox(color: theme.secondary, child: graph);
    final content = ColoredBox(
      color: theme.secondary,
      child: RetainedPageStack(
        activeKey: _openId ?? _graphKey,
        eagerKeys: voiceSessionIds,
        pages: {
          _graphKey: !_importCommitting
              ? canvas
              : Stack(
                  children: [
                    AbsorbPointer(absorbing: true, child: canvas),
                    Positioned.fill(
                      child: ColoredBox(
                        color: theme.secondary,
                        child: Center(
                          child: _canvasLoading(
                            theme,
                            context.l10n.agentStorageTransferCommitting,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
          for (final id in _visitedChats)
            if (workspaces.find(id) case final session?)
              session.id: ChangeNotifierProvider<AiAssistantProvider>.value(
                // 主智能体移除或节点提升会改变 IndexedStack 的索引，按会话身份保留草稿。
                key: GlobalObjectKey(session.assistant),
                value: session.assistant,
                child: TaskNavigationScope(
                  openTask: (id) => _openLinkedTask(workspaces, id),
                  child: _TopologyConversation(
                    key: ValueKey('topology-chat-${session.id}'),
                    session: session,
                    speechActive: voiceSessionIds.contains(session.id),
                    onRename: () => _rename(workspaces, session),
                    onChooseOpening: (binding) => _chooseRoleplayOpening(
                      workspaces,
                      session,
                      theme,
                      binding,
                    ),
                    onBack: () => _backToConversation(workspaces),
                  ),
                ),
              ),
        },
      ),
    );
    return AppTooltipScope(
      child: Builder(
        builder: (context) {
          _pageActive =
              TickerMode.valuesOf(context).enabled &&
              (ModalRoute.isCurrentOf(context) ?? true);
          workspaces.activeConversationId = _pageActive ? _openId : null;
          if (_pageActive && workspaces.pendingOpenConversationId != null) {
            final targetId = workspaces.takePendingOpenConversation();
            final target = targetId == null ? null : workspaces.find(targetId);
            if (target != null && _openId != target.id) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && workspaces.find(target.id) != null) {
                  _open(workspaces, target);
                }
              });
            }
          }
          return content;
        },
      ),
    );
  }

  Rect _backgroundInView() {
    final scale = _transform.value.entry(0, 0).abs();
    final viewport = Rect.fromPoints(
      _transform.toScene(Offset.zero),
      _transform.toScene(_viewport.bottomRight(Offset.zero)),
    );
    if (_backgroundScale != scale ||
        !_backgroundCoverage.contains(viewport.topLeft) ||
        !_backgroundCoverage.contains(viewport.bottomRight)) {
      _backgroundScale = scale;
      _backgroundCoverage = viewport.inflate(96 / scale);
    }
    return _backgroundCoverage;
  }

  Widget _sceneBackground(AppTheme theme, AiWorkspaceProvider workspaces) {
    final selected = Set.of(_selectedEdges);
    return ListenableBuilder(
      listenable: Listenable.merge([
        _transform,
        workspaces.transfers,
        _connectionGeometry,
        _dragPreview,
      ]),
      builder: (context, _) => Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: CustomPaint(
              painter: _TopologyBackgroundPainter(
                pattern: _backgroundPattern,
                canvasStyle: workspaces.canvasStyle,
                scale: _transform.value.entry(0, 0).abs(),
                backgroundBounds: _backgroundInView(),
                gridColor: theme.textColorTertiary.withValues(alpha: .28),
              ),
            ),
          ),
          Transform.translate(
            offset: _dragPreview.all ? _dragPreview.value : Offset.zero,
            child: TaskTopologyConnectionLayer(
              routes: _routesInView(),
              bounds: _connectionRoutes.length > 64 ? _edgeCoverage : null,
              revision: _connectionGeometry.value,
              scale: _transform.value.entry(0, 0).abs(),
              lineColor: theme.textColorTertiary.withValues(alpha: .48),
              accentColor: theme.basePrimary,
              selectedEdges: selected,
              activeEdges: {
                if (workspaces.transfers.value.isNotEmpty)
                  for (final edge in _routedConnections)
                    if (workspaces.transfers.value.any(
                      (item) =>
                          (item.fromId == edge.fromId &&
                              item.toId == edge.toId) ||
                          (item.fromId == edge.toId &&
                              item.toId == edge.fromId),
                    ))
                      edge.id,
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _canvasInteractions(
    AppTheme theme,
    AiWorkspaceProvider workspaces,
    Widget child,
    Set<String> connectedIds,
    ({bool hasStop, bool hasDisconnect}) selectedActions,
  ) {
    final l10n = context.l10n;
    final sessions = workspaces.sessions.toList();
    RightClickMenuItem action(
      String key,
      String label,
      IconData icon,
      VoidCallback callback, {
      bool divider = false,
    }) => RightClickMenuItem(
      key: ValueKey(key),
      label: label,
      icon: icon,
      showDivider: divider,
      onTap: () {
        _canvasMenu.close();
        callback();
      },
    );
    return RightClickMenuBuilder.buildMenuAnchor(
      context: context,
      onMenuPointerEvent: _menuPointerEvent,
      controller: _canvasMenu,
      fitWidthToItems: _overviewMenuId != null,
      fitHeightToWindow: true,
      theme: theme,
      onSecondaryTap: () {
        if (workspaces.find(_overviewMenuId) case final session?) {
          _viewMotion.stop();
          _selectNode(workspaces, session, contextMenu: true);
        } else if (_rightEdge == null) {
          _clearSelection(workspaces);
        } else {
          _canvasFocus.requestFocus();
          for (final menu in _nodeMenus.values) {
            menu.close();
          }
          setState(() {
            if (!_selectedEdges.contains(_rightEdge)) {
              _selectedIds.clear();
              _selectedEdges
                ..clear()
                ..add(_rightEdge!);
            }
          });
          workspaces.select(null);
        }
      },
      menuItemsBuilder: () => switch (workspaces.find(_overviewMenuId)) {
        final session? => _nodeMenuItems(
          workspaces,
          session,
          theme,
          connectedIds,
          selectedActions,
          _canvasMenu.close,
        ),
        null => [
          if (_rightEdge != null)
            action(
              'topology-edge-disconnect',
              l10n.aiTopologyDisconnect,
              Symbols.link_off_rounded,
              () {
                if (_selectedEdges.isNotEmpty) {
                  _disconnectEdges(workspaces, Set.of(_selectedEdges));
                }
              },
            )
          else ...[
            RightClickMenuItem(
              key: const ValueKey('topology-canvas-paste'),
              label: _copiedCards.length > 1
                  ? l10n.aiTopologyPasteWorkflow
                  : l10n.aiTopologyPasteAgent,
              icon: Symbols.content_paste_rounded,
              isEnabled: _copiedCards.isNotEmpty && !_pastingCards,
              onTap: _copiedCards.isEmpty || _pastingCards
                  ? null
                  : () {
                      _canvasMenu.close();
                      _pasteSelectedCards(workspaces, fromMenu: true);
                    },
            ),
            action(
              'topology-canvas-import-agents',
              l10n.agentStorageImportAgents,
              Symbols.file_open_rounded,
              () => _importAtPointer(workspaces, theme),
              divider: sessions.isEmpty && _unavailable.isEmpty,
            ),
            if (sessions.isNotEmpty || _unavailable.isNotEmpty)
              action(
                'topology-canvas-select-all',
                l10n.cardSelectAll,
                Symbols.select_all,
                () => _selectAll(workspaces),
                divider: true,
              ),
            action(
              'topology-canvas-zoom-out',
              l10n.aiTopologyZoomOut,
              Symbols.remove_rounded,
              () => _zoom(1 / 1.2),
            ),
            action(
              'topology-canvas-zoom-in',
              l10n.aiTopologyZoomIn,
              Symbols.add_rounded,
              () => _zoom(1.2),
              divider: true,
            ),
            for (final style in AiTaskCanvasStyle.values)
              RightClickMenuItem(
                key: ValueKey('topology-canvas-background-${style.name}'),
                label: switch (style) {
                  AiTaskCanvasStyle.dots => l10n.aiTopologyCanvasDots,
                  AiTaskCanvasStyle.grid => l10n.aiTopologyCanvasGrid,
                  AiTaskCanvasStyle.plain => l10n.aiTopologyCanvasPlain,
                },
                icon: switch (style) {
                  AiTaskCanvasStyle.dots => Symbols.grain_rounded,
                  AiTaskCanvasStyle.grid => Symbols.grid_on_rounded,
                  AiTaskCanvasStyle.plain => Symbols.crop_square_rounded,
                },
                isSelected: workspaces.canvasStyle == style,
                showDivider: style == AiTaskCanvasStyle.values.last,
                onTap: () {
                  _canvasMenu.close();
                  workspaces.setCanvasStyle(style);
                },
              ),
            action(
              'topology-canvas-auto-layout',
              l10n.aiTopologyAutoLayout,
              Symbols.grid_view_rounded,
              () => _autoLayout(sessions),
            ),
            action(
              'topology-canvas-reset',
              l10n.aiTopologyReset,
              Symbols.fit_screen_rounded,
              () {
                _fit(animate: true);
                setState(() {});
              },
            ),
          ],
        ],
      },
      child: Listener(
        key: _viewportKey,
        onPointerHover: (event) => _canvasPointer = event.localPosition,
        onPointerSignal: (event) {
          if (event is PointerScrollEvent) {
            GestureBinding.instance.pointerSignalResolver.register(event, (_) {
              _closeCanvasMenus();
              if (AppShortcutModifiers.instance.isControlPressed) {
                _zoomAt(
                  math.exp(-event.scrollDelta.dy / 200),
                  event.localPosition,
                  animate: true,
                  accumulateWheel: true,
                );
              } else {
                _panByWheel(
                  _wheelPanAcceleration.apply(
                    _canvasShiftPressed
                        ? Offset(
                            -event.scrollDelta.dy - event.scrollDelta.dx,
                            0,
                          )
                        : -event.scrollDelta,
                    event.timeStamp,
                    continuing:
                        event.kind == PointerDeviceKind.mouse &&
                        _viewMotion.isAnimating &&
                        _wheelPanTarget != null,
                  ),
                );
              }
            });
          }
        },
        onPointerDown: (event) {
          _wheelPanAcceleration.reset();
          _canvasPointer = event.localPosition;
          if (event.buttons & kSecondaryMouseButton != 0) {
            if (_overviewMenuPointer != event.pointer) _overviewMenuId = null;
            _menuPointer = event.localPosition;
          }
          _closeCanvasMenus();
          _canvasFocus.requestFocus();
          _viewMotion.stop();
          final pan =
              event.buttons & kMiddleMouseButton != 0 ||
              (event.buttons & kPrimaryMouseButton != 0 &&
                  HardwareKeyboard.instance.isLogicalKeyPressed(
                    LogicalKeyboardKey.space,
                  ));
          if (pan) {
            _canvasPanPointer = event.pointer;
            return;
          }
          final point = _transform.toScene(event.localPosition);
          final onNode = _nodeIndex.containsPoint(point);
          if (event.buttons & kSecondaryMouseButton != 0) {
            _secondaryPointer = event.pointer;
            _secondaryDown = event.localPosition;
            setState(() {
              _rightEdge = onNode ? null : _edgeAt(point);
            });
            if (onNode && _overviewMenuId == null) {
              _canvasMenu.disable();
            } else {
              _canvasMenu.enable();
            }
          } else if (event.buttons & kPrimaryMouseButton != 0 && !onNode) {
            _boxPointer = event.pointer;
            _beginBox(point);
          }
        },
        onPointerMove: (event) {
          _canvasPointer = event.localPosition;
          var delta = event.localDelta;
          if (_secondaryPointer == event.pointer &&
              _canvasPanPointer != event.pointer &&
              _secondaryDown != null) {
            final fromDown = event.localPosition - _secondaryDown!;
            if (fromDown.distance > kTouchSlop) {
              _closeCanvasMenus();
              _canvasPanPointer = event.pointer;
              delta = fromDown;
            }
          }
          if (_canvasPanPointer == event.pointer) {
            final matrix = _transform.value.clone();
            matrix.setEntry(0, 3, matrix.entry(0, 3) + delta.dx);
            matrix.setEntry(1, 3, matrix.entry(1, 3) + delta.dy);
            _transform.value = matrix;
          } else if (_boxPointer == event.pointer && _boxStart != null) {
            _updateBox(_transform.toScene(event.localPosition));
          }
        },
        onPointerUp: (event) {
          if (_secondaryPointer == event.pointer) {
            _secondaryPointer = null;
            _secondaryDown = null;
          }
          if (_canvasPanPointer == event.pointer) _canvasPanPointer = null;
          if (_boxPointer == event.pointer) {
            _boxPointer = null;
            _endBox(workspaces);
          }
        },
        onPointerCancel: (event) {
          if (_secondaryPointer == event.pointer) {
            _secondaryPointer = null;
            _secondaryDown = null;
          }
          if (_canvasPanPointer == event.pointer) _canvasPanPointer = null;
          if (_boxPointer == event.pointer) {
            _boxPointer = null;
            _endBox(workspaces, cancel: true);
          }
        },
        child: Listener(
          key: const ValueKey('topology-background'),
          behavior: HitTestBehavior.opaque,
          child: child,
        ),
      ),
    );
  }

  Widget _nodeView(
    AppTheme theme,
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
    Set<String> connectedIds,
    ({bool hasStop, bool hasDisconnect}) selectedActions, {
    bool overview = false,
  }) {
    if (overview) {
      final kind = _kind(context.l10n, session.kind);
      final status = _taskStatus(context, session).label;
      final model = session.assistant.selectedService?.name;
      final summary = '$kind · $status';
      return _nodeSurface(
        workspaces,
        session,
        overview: true,
        child: TaskTopologyOverviewCard(
          key: ValueKey('topology-node-${session.id}'),
          title: session.title,
          summary: summary,
          modelLabel: context.l10n.aiAgentModelServiceValue(
            model == null ? session.model : '$model · ${session.model}',
          ),
          idLabel: context.l10n.aiAgentIdValue(session.id),
          selected: _selectedIds.contains(session.id),
          showPorts:
              _selectedIds.contains(session.id) || _connectingSource != null,
          indicator: _taskLampColor(context, theme, session),
          onOpen: () => _open(workspaces, session),
          onSelect: () => _selectNode(workspaces, session),
          theme: theme,
          cache: _overviewPaint,
        ),
      );
    }
    return _nodeContextMenu(
      workspaces,
      session,
      theme,
      _TaskNodeHover(
        builder: (hovered) => Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: _nodeSurface(
                workspaces,
                session,
                child: _nodeCard(theme, workspaces, session),
              ),
            ),
            for (final side in ['in', 'out', 'top', 'bottom'])
              _port(workspaces, session, theme, side, hovered: hovered),
          ],
        ),
      ),
      connectedIds,
      selectedActions,
    );
  }

  Widget _nodeSurface(
    AiWorkspaceProvider workspaces,
    AiCanvasNode session, {
    required Widget child,
    bool overview = false,
  }) => Listener(
    onPointerDown: (event) {
      _nodePointerDown = event.position;
      _nodeGrabOffset = event.localPosition;
      _nodeDragged = false;
      _nodePrimaryDown = event.buttons & kPrimaryMouseButton != 0;
      if (overview && event.buttons & kSecondaryMouseButton != 0) {
        _overviewMenuId = session.id;
        _overviewMenuPointer = event.pointer;
      }
    },
    onPointerCancel: (_) {
      _nodePrimaryDown = false;
      _nodePointerDown = null;
      _lastTapId = null;
    },
    onPointerUp: (event) {
      if (session is AiAgentWorkspace) {
        _nodePointerUp(workspaces, session, event);
      } else {
        _lastTapId = null;
      }
    },
    child: GestureDetector(
      excludeFromSemantics: overview,
      behavior: HitTestBehavior.opaque,
      dragStartBehavior: DragStartBehavior.down,
      onLongPress: () => _startMultiSelect(workspaces, session),
      onTap: () {
        if (!HardwareKeyboard.instance.isLogicalKeyPressed(
          LogicalKeyboardKey.space,
        )) {
          final size = _size(session.id);
          if (!_multiSelect &&
              overview &&
              session is AiAgentWorkspace &&
              Rect.fromLTWH(
                size.width - 38,
                size.height - 38,
                32,
                32,
              ).contains(_nodeGrabOffset)) {
            _open(workspaces, session);
            return;
          }
          _selectNode(workspaces, session);
        }
      },
      onPanDown: (_) => _viewMotion.stop(),
      onPanStart: (details) {
        if (overview) {
          final size = _size(session.id);
          for (final side in ['in', 'out', 'top', 'bottom']) {
            final at = _portAnchor(size, side);
            if (Rect.fromCenter(
              center: at,
              width: 24,
              height: 24,
            ).contains(_nodeGrabOffset)) {
              _nodeDragged = true;
              _startConnection(session.id, at);
              return;
            }
          }
        }
        _updateNodeDrag(workspaces, session, details.globalPosition);
      },
      onPanUpdate: (details) => overview && _connectingSource == session.id
          ? _moveConnection(details.globalPosition)
          : _updateNodeDrag(workspaces, session, details.globalPosition),
      onPanEnd: (_) => overview && _connectingSource == session.id
          ? _finishConnection(workspaces)
          : _endNodeDrag(workspaces),
      onPanCancel: () => overview && _connectingSource == session.id
          ? _cancelConnection()
          : _endNodeDrag(workspaces),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: IgnorePointer(ignoring: _multiSelect, child: child),
      ),
    ),
  );

  Widget _nodeCard(
    AppTheme theme,
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace session,
  ) {
    final selected = _selectedIds.contains(session.id);
    final speech = context.watch<SpeechProvider?>();
    final bindings = session.assistant.speechBindings;
    final speechLoading = speech != null && !speech.loaded;
    final synthesisModel = speech?.library.modelFor(
      .synthesis,
      bindings.voice?.modelId,
    );
    final recognitionModel = speech?.library.modelFor(
      .recognition,
      bindings.recognitionId,
    );
    final showSynthesis =
        synthesisModel != null ||
        (speechLoading && bindings.voice?.modelId != null);
    final showRecognition =
        recognitionModel != null ||
        (speechLoading && bindings.recognitionId != null);
    final isPlaying = speech?.isAgentPlaying(session.assistant) ?? false;
    final captureState = speech?.agentCaptureState(session.assistant);
    final voiceActive = _hasSpeechEnabled(session) || captureState != null;
    final signature = (
      session,
      session.title,
      session.kind,
      session.assistant.roleplayBinding,
      bindings,
      session.assistant.speechContinuousPaused,
      session.assistant.speechWakeActive,
      voiceActive,
      speechLoading,
      synthesisModel,
      recognitionModel,
      isPlaying,
      captureState,
      session.model,
      session.serviceId,
      session.assistant.selectedService?.name,
      session.status,
      session.busy,
      session.needsAttention,
      session.unreadTurnResult,
      _taskStatus(context, session),
      selected,
      theme,
    );
    final cached = _nodeCards[session.id];
    if (cached != null && cached.$1 == signature) return cached.$2;
    final card = RepaintBoundary(
      child: _TaskNode(
        session: session,
        selected: selected,
        showSynthesis: showSynthesis,
        showRecognition: showRecognition,
        synthesisModel: synthesisModel,
        recognitionModel: recognitionModel,
        isPlaying: isPlaying,
        voiceActive: voiceActive,
        captureState: captureState,
        speech: speech,
        workspaces: workspaces,
        onOpen: () => _open(workspaces, session),
        onRoleplayPointerUp: (_) => _nodePrimaryDown = false,
        onRoleplaySettings: () =>
            unawaited(_editRoleplaySettings(workspaces, session, theme)),
        onChooseOpening: (binding) =>
            _chooseRoleplayOpening(workspaces, session, theme, binding),
        onSynthesisSettings: speech == null || synthesisModel == null
            ? null
            : () => unawaited(
                _editSynthesisSettings(
                  workspaces,
                  session,
                  speech,
                  synthesisModel,
                  theme,
                ),
              ),
        onRecognitionSettings: speech == null || recognitionModel == null
            ? null
            : () => unawaited(
                _editRecognitionSettings(
                  workspaces,
                  session,
                  speech,
                  recognitionModel,
                  theme,
                ),
              ),
        theme: theme,
      ),
    );
    _nodeCards[session.id] = (signature, card);
    return card;
  }

  Widget _graph(AppTheme theme, AiWorkspaceProvider workspaces) {
    final l10n = context.l10n;
    final parent =
        _selectedIds.length == 1 &&
            !_unavailable.containsKey(_selectedIds.single)
        ? _parentFor(workspaces)
        : null;
    final sessions = workspaces.sessions;
    final connectedIds = {
      for (final connection in workspaces.connections) ...[
        connection.fromId,
        connection.toId,
      ],
    };
    final selectedActions = (
      hasStop: _selectedIds.any((id) => workspaces.find(id)?.busy ?? false),
      hasDisconnect: _selectedIds.any(connectedIds.contains),
    );
    final nodeCount = sessions.length + _unavailable.length;
    final layers = {
      for (final (index, id) in _unavailable.keys.indexed)
        id: index - _unavailable.length,
      for (final (index, session) in sessions.indexed) session.id: index,
      for (final (index, id) in _frontOrder.indexed)
        id: sessions.length + index,
    };
    Widget positionedNode(String id, {bool overview = false}) {
      final notifier = _nodePositions[id]!;
      final session = workspaces.find(id);
      Widget buildNode() {
        if (session != null) {
          return _nodeView(
            theme,
            workspaces,
            session,
            connectedIds,
            selectedActions,
            overview: overview,
          );
        }
        final card = _unavailable[id]!;
        final selected = _selectedIds.contains(id);
        return _nodeContextMenu(
          workspaces,
          card,
          theme,
          _nodeSurface(
            workspaces,
            card,
            child: Semantics(
              selected: selected,
              child: UnavailableAgentCard(
                card: card,
                selected: selected,
                kind: _kind(l10n, card.kind),
                icon: _kindIcon(card.kind),
                onRetry: workspaces.restoreFailed || workspaces.recycleBusy
                    ? null
                    : () => workspaces.retryUnavailableAgent(id),
              ),
            ),
          ),
          connectedIds,
          selectedActions,
        );
      }

      final response = session?.latestProcessMessage;
      final liveCountdown =
          response != null && aiMessageShowsModelRetry(response);
      return ListenableBuilder(
        key: ValueKey('topology-position-listener-$id'),
        listenable: Listenable.merge([notifier, _dragPreview.partial]),
        builder: (context, child) {
          final position =
              notifier.value +
              (_dragPreview.starts.containsKey(id)
                  ? _dragPreview.partial.value
                  : Offset.zero);
          return Positioned(
            key: ValueKey('topology-position-$id'),
            left: position.dx,
            top: position.dy,
            width: _size(id).width,
            height: _size(id).height,
            child: child!,
          );
        },
        child: IgnorePointer(
          ignoring: _boxStart != null,
          child: session != null && liveCountdown
              ? ListenableBuilder(
                  listenable: session.assistant,
                  builder: (_, _) => buildNode(),
                )
              : buildNode(),
        ),
      );
    }

    return Focus(
      focusNode: _canvasFocus,
      onFocusChange: (_) => _updateShortcutHints(),
      onKeyEvent: (_, event) => _canvasKey(workspaces, event),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                if (!constraints.biggest.isEmpty &&
                    _viewport != constraints.biggest) {
                  _viewport = constraints.biggest;
                  if (!_initializeViewport && _hasSavedViewport) {
                    _saveViewport();
                  } else if (_positions.isEmpty) {
                    _fitOnLayout = true;
                  }
                }
                if ((_initializeViewport || _fitOnLayout) &&
                    !constraints.biggest.isEmpty) {
                  if (_initializeViewport && _restoreViewport(workspaces)) {
                    _hasSavedViewport = true;
                  } else {
                    _fit(initial: true);
                  }
                  _initializeViewport = false;
                  _fitOnLayout = false;
                  if (!_hasSavedViewport && _positions.isNotEmpty) {
                    _saveViewport();
                  }
                }
                return Stack(
                  children: [
                    Positioned.fill(
                      child: IgnorePointer(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: TaskCanvasAxesPainter(
                              transform: _transform,
                              color: theme.textColorSecondary,
                              sceneOrigin: _sceneOrigin,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: _canvasInteractions(
                        theme,
                        workspaces,
                        ClipRect(
                          child: InteractiveViewer(
                            key: const ValueKey('task-topology-canvas'),
                            transformationController: _transform,
                            panEnabled: false,
                            // 滚轮缩放统一由画布监听器处理一次，
                            // 即使画布尚未获得焦点，也必须按住 Ctrl。
                            scaleEnabled: false,
                            constrained: false,
                            boundaryMargin: const EdgeInsets.all(
                              double.infinity,
                            ),
                            minScale: taskCanvasMinScale,
                            maxScale: taskCanvasMaxScale,
                            child: Semantics(
                              container: true,
                              child: ValueListenableBuilder<Size>(
                                valueListenable: _sceneExtent,
                                builder: (context, size, child) =>
                                    SizedBox.fromSize(
                                      key: _sceneKey,
                                      size: size,
                                      child: child,
                                    ),
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Positioned.fill(
                                      child: _sceneBackground(
                                        theme,
                                        workspaces,
                                      ),
                                    ),
                                    Positioned.fill(
                                      child: ListenableBuilder(
                                        listenable: Listenable.merge([
                                          _connectionGeometry,
                                          _dragPreview,
                                          workspaces.transfers,
                                        ]),
                                        builder: (context, _) =>
                                            Transform.translate(
                                              offset: _dragPreview.all
                                                  ? _dragPreview.value
                                                  : Offset.zero,
                                              child: AgentTransferLayer(
                                                transfers: workspaces.transfers,
                                                connections: _routedConnections,
                                                routes:
                                                    _dragPreview
                                                                .partial
                                                                .value !=
                                                            Offset.zero &&
                                                        workspaces
                                                            .transfers
                                                            .value
                                                            .isNotEmpty
                                                    ? _routesInView()
                                                    : _connectionRoutes,
                                                transform: _transform,
                                                color: theme.basePrimary,
                                              ),
                                            ),
                                      ),
                                    ),
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: RepaintBoundary(
                                          child: CustomPaint(
                                            key: const ValueKey(
                                              'topology-connection-preview',
                                            ),
                                            painter: _ConnectionPreviewPainter(
                                              start: _connectingStart,
                                              pointer: _connectionPointer,
                                              transform: _transform,
                                              color: theme.basePrimary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    if (_positions.isEmpty)
                                      Positioned(
                                        left: 0,
                                        top: 0,
                                        width: _nodeSize.width,
                                        child: IgnorePointer(
                                          ignoring: _boxStart != null,
                                          child: _CreatePrimaryTile(
                                            theme: theme,
                                            onPressed: () =>
                                                _create(workspaces),
                                          ),
                                        ),
                                      ),
                                    if (nodeCount > 64)
                                      Positioned.fill(
                                        child: TaskTopologyNodeLayer(
                                          index: _nodeIndex,
                                          geometry: _nodeGeometry,
                                          drag: _dragPreview,
                                          viewport: _viewport,
                                          transform: _transform,
                                          layers: layers,
                                          pinnedIds: () sync* {
                                            if (_dragAnchorId case final id?) {
                                              yield id;
                                            }
                                            if (_connectingSource
                                                case final id?) {
                                              yield id;
                                            }
                                            if (_openNodeMenuId case final id?
                                                when _nodeMenus[id]?.isOpen ==
                                                    true) {
                                              yield id;
                                            }
                                          },
                                          nodeBuilder: positionedNode,
                                          overviewNodeBuilder: (id) =>
                                              positionedNode(
                                                id,
                                                overview: true,
                                              ),
                                        ),
                                      ),
                                    if (nodeCount <= 64)
                                      for (final id
                                          in [
                                            ..._unavailable.keys,
                                            for (final session in sessions)
                                              session.id,
                                          ]..sort(
                                            (a, b) => layers[a]!.compareTo(
                                              layers[b]!,
                                            ),
                                          ))
                                        positionedNode(id),
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        child: RepaintBoundary(
                                          child: ValueListenableBuilder<Rect?>(
                                            valueListenable: _selectionRect,
                                            builder: (context, rect, _) => Stack(
                                              clipBehavior: Clip.none,
                                              children: [
                                                if (rect != null)
                                                  Positioned.fromRect(
                                                    rect: rect,
                                                    child: IgnorePointer(
                                                      child: DecoratedBox(
                                                        key: const ValueKey(
                                                          'topology-selection-overlay',
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color: theme
                                                              .basePrimary
                                                              .withValues(
                                                                alpha: .08,
                                                              ),
                                                          border: Border.all(
                                                            color: theme
                                                                .basePrimary
                                                                .withValues(
                                                                  alpha: .8,
                                                                ),
                                                            width:
                                                                1 /
                                                                _transform.value
                                                                    .entry(0, 0)
                                                                    .abs()
                                                                    .clamp(
                                                                      taskCanvasMinScale,
                                                                      taskCanvasMaxScale,
                                                                    ),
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
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        connectedIds,
                        selectedActions,
                      ),
                    ),
                    Positioned(
                      top: 16,
                      left: 16,
                      right: 16,
                      child: _graphHeader(theme, workspaces, parent),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 8,
                      child: CardShadow(
                        theme: theme,
                        level: AppElevationLevel.floating,
                        borderRadius: AppCornerRadius.canvasViewToolbar,
                        child: Material(
                          key: const ValueKey('topology-view-toolbar'),
                          color: theme.primary,
                          borderRadius: AppCornerRadius.canvasViewToolbar,
                          child: Padding(
                            padding: const EdgeInsets.all(
                              AppCornerRadius.canvasViewToolbarInset,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _viewButton(
                                  theme,
                                  l10n.aiTopologyZoomOut,
                                  Symbols.remove_rounded,
                                  () => _zoom(1 / 1.2),
                                ),
                                const SizedBox(width: 4),
                                _CanvasZoomPercentage(
                                  transform: _transform,
                                  theme: theme,
                                  onZoom: _zoom,
                                ),
                                const SizedBox(width: 4),
                                _viewButton(
                                  theme,
                                  l10n.aiTopologyZoomIn,
                                  Symbols.add_rounded,
                                  () => _zoom(1.2),
                                ),
                                const SizedBox(width: 4),
                                _backgroundControl(theme, workspaces),
                                const SizedBox(width: 4),
                                KeyedSubtree(
                                  key: const ValueKey('topology-auto-layout'),
                                  child: _viewButton(
                                    theme,
                                    l10n.aiTopologyAutoLayout,
                                    Symbols.grid_view_rounded,
                                    () => _autoLayout(sessions),
                                    iconFill: 0,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                _viewButton(
                                  theme,
                                  l10n.aiTopologyReset,
                                  Symbols.fit_screen_rounded,
                                  () {
                                    _fit(animate: true);
                                    setState(() {});
                                  },
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_shortcutHints case final hint?)
                      Positioned(
                        left: 16,
                        right: 300,
                        bottom: 8,
                        child: IgnorePointer(
                          child: Align(
                            alignment: Alignment.bottomLeft,
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              child: Builder(
                                key: const ValueKey('topology-shortcut-hints'),
                                builder: (context) {
                                  final hintStyle = DefaultTextStyle.of(context)
                                      .style
                                      .merge(
                                        TextStyle(
                                          fontSize: 11,
                                          color: theme.textColorPrimary,
                                        ),
                                      );
                                  final painter = TextPainter(
                                    text: TextSpan(
                                      text: hint,
                                      style: hintStyle,
                                    ),
                                    textDirection: Directionality.of(context),
                                    textScaler: MediaQuery.textScalerOf(
                                      context,
                                    ),
                                    maxLines: 1,
                                  )..layout();
                                  final hintRadius = capsuleRadiusForHeight(
                                    painter.height + 12,
                                  );
                                  painter.dispose();
                                  return Material(
                                    color: theme.primary.withValues(alpha: .92),
                                    borderRadius: hintRadius,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      child: Text(hint, style: hintStyle),
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _graphHeader(
    AppTheme theme,
    AiWorkspaceProvider workspaces,
    AiAgentWorkspace? parent,
  ) {
    final l10n = context.l10n;
    double textWidth(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final zh = Localizations.localeOf(context).languageCode == 'zh';
    final exitLabel = zh ? '退出多选' : 'Exit selection';
    final deleteLabel = _selectedIds.length > 1
        ? l10n.aiTopologyDeleteSelected
        : l10n.aiTopologyDelete;
    final labels = [
      if (_multiSelect) ...[
        exitLabel,
        l10n.cardSelectAll,
      ] else ...[
        l10n.aiTopologyCreatePrimary,
        l10n.aiTopologyCreateChild,
      ],
      if (_multiSelect || _selectedIds.isNotEmpty) deleteLabel,
    ];
    final toolbarWidth = labels.fold<double>(
      12 + (labels.length - 1) * 4,
      (width, label) =>
          width + textWidth(label, const TextStyle(fontSize: 12)) + 49,
    );
    final titleWidth =
        textWidth(l10n.aiTopologyTitle, _topologyHeaderTitleStyle) + 48;
    final showStatus = workspaces.restoreFailed || workspaces.saveDelayed;
    final title = IgnorePointer(
      ignoring: !showStatus,
      child: CardShadow(
        theme: theme,
        level: AppElevationLevel.floating,
        borderRadius: AppCornerRadius.full,
        child: DecoratedBox(
          key: const ValueKey('topology-canvas-title'),
          decoration: BoxDecoration(
            color: theme.primary,
            borderRadius: AppCornerRadius.full,
          ),
          child: Padding(
            padding: _topologyHeaderTitlePadding,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (showStatus)
                  const WorkspaceSaveStatus()
                else
                  Icon(
                    Symbols.blur_on,
                    size: 18,
                    fill: 0,
                    color: theme.textColorPrimary,
                  ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l10n.aiTopologyTitle,
                    style: _topologyHeaderTitleStyle.copyWith(
                      color: theme.textColorPrimary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    Widget action(
      Key key,
      String label,
      IconData icon,
      VoidCallback? onPressed,
    ) => Semantics(
      button: true,
      enabled: onPressed != null,
      child: MenuItemSurface(
        key: key,
        theme: theme,
        onPressed: onPressed,
        disableWhenSelected: false,
        backgroundColor: Colors.transparent,
        surfaceColor: theme.primary,
        hoverColor: theme.interactionHoverColor(theme.primary),
        selectedColor: theme.basePrimary,
        selectedHoverColor: theme.baseTertiary,
        foregroundColor: onPressed != null
            ? theme.textColorSecondary
            : theme.textColorTertiary,
        hoverForegroundColor: theme.textColorPrimary,
        borderRadius: AppCornerRadius.full,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 17, fill: 0, grade: 200, weight: 300),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: onPressed != null
                        ? FontWeight.w400
                        : FontWeight.w300,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final toolbarSurface = CardShadow(
      theme: theme,
      level: AppElevationLevel.floating,
      borderRadius: AppCornerRadius.full,
      child: Material(
        key: const ValueKey('topology-action-toolbar'),
        color: theme.primary,
        borderRadius: AppCornerRadius.full,
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Wrap(
            alignment: WrapAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              if (_multiSelect) ...[
                action(
                  const ValueKey('topology-exit-selection'),
                  exitLabel,
                  Symbols.close_rounded,
                  () => _clearSelection(workspaces),
                ),
                action(
                  const ValueKey('topology-select-cards'),
                  l10n.cardSelectAll,
                  Symbols.select_all_rounded,
                  () => setState(() {
                    _selectedIds.addAll(_positions.keys);
                  }),
                ),
              ] else ...[
                action(
                  const ValueKey('topology-new-primary'),
                  l10n.aiTopologyCreatePrimary,
                  Symbols.hub_rounded,
                  () => _create(workspaces),
                ),
                action(
                  const ValueKey('topology-new-child'),
                  l10n.aiTopologyCreateChild,
                  Symbols.account_tree_rounded,
                  parent == null
                      ? null
                      : () => _create(workspaces, parent: parent),
                ),
              ],
              if (_multiSelect || _selectedIds.isNotEmpty)
                action(
                  const ValueKey('topology-delete'),
                  deleteLabel,
                  Symbols.delete_outline_rounded,
                  _selectedIds.isEmpty ||
                          workspaces.restoreFailed ||
                          workspaces.recycleBusy ||
                          (_selectedIds.any(_unavailable.containsKey) &&
                              !workspaces.canRecycleUnavailable)
                      ? null
                      : () => _delete(workspaces),
                ),
            ],
          ),
        ),
      ),
    );
    final toolbar = MediaQuery.disableAnimationsOf(context)
        ? toolbarSurface
        : AnimatedSize(
            clipBehavior: Clip.none,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: toolbarSurface,
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        // 工具栏相对画布独立居中，不受标题宽度影响。
        // 窗口或字号变化时允许换到第二行，避免重叠。
        if (constraints.maxWidth < titleWidth * 2 + toolbarWidth + 32) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(alignment: Alignment.centerLeft, child: title),
              const SizedBox(height: 12),
              Center(child: toolbar),
            ],
          );
        }
        return Stack(
          alignment: Alignment.center,
          children: [
            Align(alignment: Alignment.centerLeft, child: title),
            Center(child: toolbar),
          ],
        );
      },
    );
  }

  Widget _viewButton(
    AppTheme theme,
    String label,
    IconData icon,
    VoidCallback onPressed, {
    double iconFill = 0,
  }) => AppTooltip(
    message: label,
    child: Semantics(
      label: label,
      button: true,
      child: MenuItemSurface(
        theme: theme,
        onPressed: onPressed,
        backgroundColor: Colors.transparent,
        surfaceColor: theme.primary,
        hoverColor: theme.interactionHoverColor(theme.primary),
        selectedColor: theme.basePrimary,
        selectedHoverColor: theme.baseTertiary,
        foregroundColor: theme.textColorSecondary,
        hoverForegroundColor: theme.textColorPrimary,
        borderRadius: AppCornerRadius.canvasViewControl,
        child: SizedBox.square(
          dimension: AppCornerRadius.canvasViewControlHeight,
          child: Center(child: Icon(icon, size: 17, fill: iconFill)),
        ),
      ),
    ),
  );
}

class _TaskNodeHover extends StatefulWidget {
  const _TaskNodeHover({required this.builder});

  final Widget Function(bool hovered) builder;

  @override
  State<_TaskNodeHover> createState() => _TaskNodeHoverState();
}

class _TaskNodeHoverState extends State<_TaskNodeHover> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _hovered = true),
    onExit: (_) => setState(() => _hovered = false),
    child: RepaintBoundary(child: widget.builder(_hovered)),
  );
}

/// 局部编辑器独立监听视口动画，避免重建整个拓扑。
class _CanvasZoomPercentage extends StatefulWidget {
  const _CanvasZoomPercentage({
    required this.transform,
    required this.theme,
    required this.onZoom,
  });
  final TransformationController transform;
  final AppTheme theme;
  final ValueChanged<double> onZoom;

  @override
  State<_CanvasZoomPercentage> createState() => _CanvasZoomPercentageState();
}

class _CanvasZoomPercentageState extends State<_CanvasZoomPercentage> {
  final _text = TextEditingController();
  final _focus = FocusNode(debugLabel: 'canvas zoom percentage');
  bool _skipBlurCommit = false;

  @override
  void initState() {
    super.initState();
    widget.transform.addListener(_sync);
    _focus.addListener(_focusChanged);
    _sync();
  }

  @override
  void didUpdateWidget(covariant _CanvasZoomPercentage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.transform != widget.transform) {
      oldWidget.transform.removeListener(_sync);
      widget.transform.addListener(_sync);
      _sync();
    }
  }

  void _sync() {
    if (!_focus.hasFocus) {
      final percent = widget.transform.value.entry(0, 0).abs() * 100;
      final value = percent < 10
          ? percent.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')
          : percent.round().toString();
      if (_text.text != value) _text.text = value;
    }
  }

  void _focusChanged() {
    if (mounted) setState(() {});
    if (_focus.hasFocus) {
      _text.selection = TextSelection(
        baseOffset: 0,
        extentOffset: _text.text.length,
      );
    } else {
      if (!_skipBlurCommit) _commit();
      _skipBlurCommit = false;
      _sync();
    }
  }

  void _commit() {
    final percent = double.tryParse(_text.text.replaceAll(',', '.'));
    if (percent == null || !percent.isFinite) return;
    final currentScale = widget.transform.value.entry(0, 0).abs();
    final scale = (percent / 100).clamp(taskCanvasMinScale, taskCanvasMaxScale);
    widget.onZoom(scale / currentScale);
  }

  void _finish({bool cancel = false}) {
    if (!cancel) _commit();
    _skipBlurCommit = true;
    _focus.unfocus();
    _sync();
  }

  @override
  void dispose() {
    widget.transform.removeListener(_sync);
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AppTooltip(
    message: context.l10n.agentTopologyZoomPercentage,
    child: Semantics(
      label: context.l10n.agentTopologyZoomPercentage,
      child: SizedBox(
        width: 58,
        height: AppCornerRadius.canvasViewControlHeight,
        child: Focus(
          onKeyEvent: (_, event) {
            if (event.logicalKey == LogicalKeyboardKey.escape) {
              if (event is KeyDownEvent) _finish(cancel: true);
              return KeyEventResult.handled;
            }
            return KeyEventResult.ignored;
          },
          child: InteractionDecoration(
            key: const ValueKey('topology-zoom-field-frame'),
            palette: widget.theme,
            decoration: BoxDecoration(
              borderRadius: AppCornerRadius.canvasViewControl,
              border: Border.all(
                color: _focus.hasFocus
                    ? widget.theme.basePrimary
                    : Colors.transparent,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: SizedBox(
                      height: MediaQuery.textScalerOf(context).scale(12) * 1.2,
                      child: TextField(
                        key: const ValueKey('topology-zoom-percentage'),
                        controller: _text,
                        focusNode: _focus,
                        textAlign: TextAlign.center,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        ],
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.2,
                          color: widget.theme.textColorSecondary,
                        ),
                        cursorHeight: 14,
                        cursorColor: widget.theme.basePrimary,
                        decoration: null,
                        onSubmitted: (_) => _finish(),
                        onTapOutside: (_) => _focus.unfocus(),
                      ),
                    ),
                  ),
                  Text(
                    '%',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      color: widget.theme.textColorSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _TopologyEditFrame {
  const _TopologyEditFrame(
    this.snapshot,
    this.positions,
    this.frontOrder,
    this.selectedIds,
    this.selectedEdges,
    this.transform,
    this.origin,
  );
  final AiTopologyEditSnapshot snapshot;
  final Map<String, Offset> positions;
  final List<String> frontOrder;
  final Set<String> selectedIds;
  final Set<String> selectedEdges;
  final Matrix4 transform;
  final Offset origin;
}

/// 会话顶部名称限高两行，超出后独立滚动。
class _TaskTitleScroll extends StatefulWidget {
  const _TaskTitleScroll({
    super.key,
    required this.title,
    required this.theme,
    required this.onRename,
  });
  final String title;
  final AppTheme theme;
  final VoidCallback onRename;

  @override
  State<_TaskTitleScroll> createState() => _TaskTitleScrollState();
}

class _TaskTitleScrollState extends State<_TaskTitleScroll> {
  final _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant _TaskTitleScroll oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title && _scroll.hasClients) {
      _scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = widget.theme;
    final hoverColor = theme.secondaryTextHoverColor;
    final titleStyle = _topologyHeaderTitleStyle.copyWith(
      color: theme.textColorPrimary,
    );
    return AppTooltip(
      message: context.l10n.aiTopologyRename,
      child: Semantics(
        button: true,
        child: MenuItemSurface(
          theme: theme,
          onPressed: widget.onRename,
          backgroundColor: hoverColor.withValues(alpha: 0),
          surfaceColor: theme.primary,
          hoverColor: hoverColor,
          borderRadius: AppCornerRadius.full,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final style = DefaultTextStyle.of(context).style
                    .merge(titleStyle);
                TextPainter measure(
                  String text, {
                  double maxWidth = double.infinity,
                }) => TextPainter(
                  text: TextSpan(text: text, style: style),
                  textDirection: Directionality.of(context),
                  textScaler: MediaQuery.textScalerOf(context),
                  locale: Localizations.maybeLocaleOf(context),
                )..layout(maxWidth: maxWidth);
                final lines = measure('M\nM');
                final height = lines.height.ceilToDouble();
                lines.dispose();
                final content = measure(
                  widget.title,
                  maxWidth: constraints.maxWidth,
                );
                final width = math.min(constraints.maxWidth, content.width);
                content.dispose();
                return ConstrainedBox(
                  constraints: BoxConstraints.tightFor(width: width)
                      .copyWith(maxHeight: height),
                  child: AppScrollbar(
                    controller: _scroll,
                    crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
                    mainAxisMargin: AppScrollBehavior.scrollbarEdgeInset,
                    thumbVisibility: false,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      primary: false,
                      child: Text(widget.title, style: titleStyle),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskNode extends StatelessWidget {
  const _TaskNode({
    required this.session,
    required this.selected,
    required this.onOpen,
    required this.onRoleplayPointerUp,
    required this.onRoleplaySettings,
    required this.theme,
    this.showSynthesis = false,
    this.showRecognition = false,
    this.synthesisModel,
    this.recognitionModel,
    this.isPlaying = false,
    this.voiceActive = false,
    this.captureState,
    this.speech,
    this.workspaces,
    this.onChooseOpening,
    this.onSynthesisSettings,
    this.onRecognitionSettings,
  });
  final AiAgentWorkspace session;
  final bool selected;
  final VoidCallback onOpen;
  final PointerUpEventListener onRoleplayPointerUp;
  final VoidCallback onRoleplaySettings;
  final AppTheme theme;
  final bool showSynthesis;
  final bool showRecognition;
  final SpeechModel? synthesisModel;
  final SpeechModel? recognitionModel;
  final bool isPlaying;
  final bool voiceActive;
  final ({bool continuous, bool standby, SpeechCapturePhase phase})?
  captureState;
  final SpeechProvider? speech;
  final AiWorkspaceProvider? workspaces;
  final Future<void> Function(AiRoleplayBinding)? onChooseOpening;
  final VoidCallback? onSynthesisSettings;
  final VoidCallback? onRecognitionSettings;

  Widget _bindingRow({
    required Key key,
    required String tooltip,
    required Widget leading,
    required String label,
    Color? labelColor,
    required VoidCallback? onPressed,
  }) => AppTooltip(
    message: tooltip,
    child: Listener(
      onPointerUp: onRoleplayPointerUp,
      child: MenuItemSurface(
        key: key,
        theme: theme,
        onPressed: onPressed,
        borderRadius: AppCornerRadius.actionButton,
        backgroundColor: theme
            .buttonColorsForSurface(theme.primary)
            .hover
            .withValues(alpha: 0),
        surfaceColor: theme.primary,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    color: labelColor ?? theme.textColorSecondary,
                  ),
                ),
              ),
              Icon(
                Symbols.chevron_right_rounded,
                size: 14,
                color: theme.iconColor,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final status = _taskStatus(context, session);
    final lampColor = _taskLampColor(context, theme, session);
    final response = session.latestProcessMessage;
    final failed =
        status.icon == Symbols.error_outline_rounded ||
        (status.icon == Symbols.error_rounded && session.status == 'failed');
    final interrupted =
        response?.interrupted == true &&
        !session.closed &&
        session.status != 'unavailable' &&
        !session.assistant.stopRequested;
    final statusColor = interrupted
        ? theme.warningColor
        : failed || (response != null && aiMessageShowsModelRetry(response))
        ? Theme.of(context).colorScheme.error
        : theme.textColorSecondary;
    final serviceName =
        session.assistant.selectedService?.name ??
        session.assistant.services
            .where((service) => service.id == session.serviceId)
            .firstOrNull
            ?.name;
    final modelLabel = serviceName == null
        ? session.model
        : '$serviceName · ${session.model}';
    final kind = _kind(l10n, session.kind);
    return Semantics(
      button: true,
      selected: selected,
      label: '${session.title}, $kind, ${status.label}',
      child: TaskCardStyle.frame(
        context,
        key: ValueKey('topology-node-${session.id}'),
        theme: theme,
        selected: selected,
        child: CardShadow(
          theme: theme,
          borderRadius: AppCornerRadius.mediumCard,
          child: Material(
            color: theme.primary,
            borderRadius: AppCornerRadius.mediumCard,
            child: Padding(
              padding: TaskCardStyle.padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _kindIcon(session.kind),
                        fill: 0,
                        size: TaskCardStyle.kindIconSize,
                        color: theme.textColorTertiary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          kind,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TaskCardStyle.kindTitle.copyWith(
                            color: theme.textColorTertiary,
                          ),
                        ),
                      ),
                      if (lampColor != null) ...[
                        const SizedBox(width: 8),
                        AppTooltip(
                          message:
                              session.unreadTurnResult == AiResponseStatus.stopped
                              ? l10n.aiTopologyRunInterrupted
                              : status.label,
                          child: DecoratedBox(
                            key: ValueKey('topology-status-lamp-${session.id}'),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: lampColor,
                            ),
                            child: const SizedBox(width: 8, height: 8),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    session.title,
                    key: ValueKey('topology-title-${session.id}'),
                    style: TaskCardStyle.title.copyWith(
                      color: theme.textColorPrimary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    l10n.aiAgentModelServiceValue(modelLabel),
                    key: ValueKey('topology-model-label-${session.id}'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: theme.textColorTertiary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.aiAgentIdValue(session.id),
                    key: ValueKey('topology-task-id-${session.id}'),
                    style: TextStyle(
                      fontSize: 10,
                      color: theme.textColorTertiary,
                    ),
                  ),
                  const SizedBox(height: 7),
                  TaskCardStatusRow(
                    theme: theme,
                    icon: status.icon,
                    fill: status.fill,
                    label: status.label,
                    color: statusColor,
                    action: (
                      key: ValueKey('topology-open-${session.id}'),
                      tooltip: l10n.aiTopologyOpen,
                      icon: Symbols.arrow_outward_rounded,
                      onPressed: onOpen,
                    ),
                  ),
                  if (session.assistant.roleplayBinding?.card
                      case final card?) ...[
                    const SizedBox(height: 6),
                    if (onChooseOpening != null)
                      RoleplayMenuButton(
                        key: ValueKey('topology-roleplay-menu-${session.id}'),
                        theme: theme,
                        assistant: session.assistant,
                        compact: false,
                        onChooseOpening: onChooseOpening!,
                        triggerBuilder: (context, toggle) => _bindingRow(
                          key: ValueKey('topology-roleplay-${session.id}'),
                          tooltip:
                              '${l10n.aiRoleplayCardSettings} · ${card.name}',
                          leading: RoleplayAvatar(
                            card: card,
                            theme: theme,
                            size: 19,
                          ),
                          label: card.name,
                          onPressed: toggle,
                        ),
                      )
                    else
                      _bindingRow(
                        key: ValueKey('topology-roleplay-${session.id}'),
                        tooltip:
                            '${l10n.aiRoleplayCardSettings} · ${card.name}',
                        leading: RoleplayAvatar(
                          card: card,
                          theme: theme,
                          size: 19,
                        ),
                        label: card.name,
                        onPressed: onRoleplaySettings,
                      ),
                  ],
                  if (showSynthesis) ...[
                    const SizedBox(height: 4),
                    Builder(
                      builder: (_) {
                        final bindings = session.assistant.speechBindings;
                        final enabled =
                            bindings.enabledFor(.synthesis) &&
                            bindings.synthesisHardwareId != null;
                        final playing = enabled && isPlaying;
                        final status = !enabled
                            ? l10n.speechPausedChip
                            : playing
                            ? l10n.speechPlaying
                            : null;
                        Widget buildRow(VoidCallback? onPressed) => _bindingRow(
                          key: ValueKey(
                            'topology-speech-synthesis-${session.id}',
                          ),
                          tooltip: synthesisModel == null
                              ? speechKindLabel(l10n, .synthesis)
                              : status == null
                              ? '${l10n.speechSynthesisSettings} · ${synthesisModel!.name}'
                              : '${l10n.speechSynthesisSettings} · ${synthesisModel!.name} · $status',
                          leading: SpeechModelIcon(
                            theme: theme,
                            kind: .synthesis,
                            size: 19,
                            backgroundColor: playing
                                ? theme.basePrimary
                                : theme.secondary,
                            icon: playing
                                ? Symbols.brand_awareness_rounded
                                : Symbols.volume_up_rounded,
                            iconColor: !enabled
                                ? theme.textColorTertiary
                                : playing
                                ? theme.materialColors.onPrimary
                                : theme.textColorPrimary,
                          ),
                          label:
                              synthesisModel?.name ??
                              speechKindLabel(l10n, .synthesis),
                          labelColor: enabled
                              ? theme.textColorSecondary
                              : theme.textColorTertiary,
                          onPressed: onPressed,
                        );
                        if (speech == null) {
                          return buildRow(onSynthesisSettings);
                        }
                        return SpeechChatControls(
                          key: ValueKey(
                            'topology-speech-synthesis-menu-${session.id}',
                          ),
                          theme: theme,
                          speech: speech!,
                          bindings: bindings,
                          onChanged: session.assistant.setSpeechBindings,
                          compact: false,
                          kinds: const [.synthesis],
                          hardwareOwnersFor: workspaces == null
                              ? null
                              : (kind) => workspaces!.speechHardwareOwners(
                                  kind,
                                  excludeSessionId: session.id,
                                ),
                          onTakeOverHardware: workspaces == null
                              ? null
                              : (kind, deviceId) =>
                                    workspaces!.releaseSpeechHardware(
                                      kind,
                                      deviceId,
                                      exceptSessionId: session.id,
                                    ),
                          triggerBuilder: (context, toggle, _) =>
                              buildRow(toggle),
                        );
                      },
                    ),
                  ],
                  if (showRecognition) ...[
                    const SizedBox(height: 4),
                    Builder(
                      builder: (_) {
                        final bindings = session.assistant.speechBindings;
                        final enabled =
                            bindings.enabledFor(.recognition) &&
                            bindings.recognitionHardwareId != null;
                        final continuous =
                            enabled && bindings.continuousRecognition;
                        final paused = session.assistant.speechContinuousPaused;
                        final wakeActive = session.assistant.speechWakeActive;
                        final hasWakeWords = bindings.wakeWords.isNotEmpty;
                        final manualCapturing =
                            enabled && !continuous && captureState != null;
                        final activeContinuous =
                            voiceActive && continuous && !paused;
                        final standby =
                            activeContinuous && hasWakeWords && !wakeActive;
                        final direct =
                            (activeContinuous && !standby) || manualCapturing;
                        final status = !enabled || (continuous && paused)
                            ? l10n.speechPausedChip
                            : standby
                            ? l10n.speechStandbyChip
                            : direct
                            ? l10n.speechListeningChip
                            : null;
                        final bg = standby
                            ? theme.basePrimary
                            : direct
                            ? theme.materialColors.error
                            : theme.secondary;
                        final fg = !enabled
                            ? theme.textColorTertiary
                            : standby
                            ? theme.materialColors.onPrimary
                            : direct
                            ? theme.materialColors.onError
                            : theme.textColorPrimary;
                        Widget buildRow(VoidCallback? onPressed) => _bindingRow(
                          key: ValueKey(
                            'topology-speech-recognition-${session.id}',
                          ),
                          tooltip: recognitionModel == null
                              ? speechKindLabel(l10n, .recognition)
                              : status == null
                              ? '${l10n.speechRecognitionSettings} · ${recognitionModel!.name}'
                              : '${l10n.speechRecognitionSettings} · ${recognitionModel!.name} · $status',
                          leading: SpeechModelIcon(
                            theme: theme,
                            kind: .recognition,
                            size: 19,
                            backgroundColor: bg,
                            icon: standby || direct
                                ? Symbols.graphic_eq_rounded
                                : Symbols.mic_rounded,
                            iconColor: fg,
                          ),
                          label:
                              recognitionModel?.name ??
                              speechKindLabel(l10n, .recognition),
                          labelColor: enabled
                              ? theme.textColorSecondary
                              : theme.textColorTertiary,
                          onPressed: onPressed,
                        );
                        if (speech == null) {
                          return buildRow(onRecognitionSettings);
                        }
                        return SpeechChatControls(
                          key: ValueKey(
                            'topology-speech-recognition-menu-${session.id}',
                          ),
                          theme: theme,
                          speech: speech!,
                          bindings: bindings,
                          onChanged: session.assistant.setSpeechBindings,
                          compact: false,
                          kinds: const [.recognition],
                          hardwareOwnersFor: workspaces == null
                              ? null
                              : (kind) => workspaces!.speechHardwareOwners(
                                  kind,
                                  excludeSessionId: session.id,
                                ),
                          onTakeOverHardware: workspaces == null
                              ? null
                              : (kind, deviceId) =>
                                    workspaces!.releaseSpeechHardware(
                                      kind,
                                      deviceId,
                                      exceptSessionId: session.id,
                                    ),
                          triggerBuilder: (context, toggle, _) =>
                              buildRow(toggle),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _kind(AppLocalizations l10n, AiWorkspaceKind kind) => switch (kind) {
  AiWorkspaceKind.primary => l10n.aiTopologyPrimary,
  AiWorkspaceKind.permanent => l10n.aiTopologyPermanent,
};

IconData _kindIcon(AiWorkspaceKind kind) => switch (kind) {
  AiWorkspaceKind.primary => Symbols.hub_rounded,
  AiWorkspaceKind.permanent => Symbols.account_tree_rounded,
};

Color? _taskLampColor(
  BuildContext context,
  AppTheme theme,
  AiAgentWorkspace session,
) {
  if (session.closed) return null;
  if (session.needsAttention) return theme.warningColor;
  if (session.busy) return MaterialPalette.terminalIndicatorGreen;
  return switch (session.unreadTurnResult) {
    AiResponseStatus.failed => Theme.of(context).colorScheme.error,
    AiResponseStatus.completed => theme.basePrimary,
    AiResponseStatus.stopped => theme.warningColor,
    _ => null,
  };
}

({String label, IconData icon, double fill}) _taskStatus(
  BuildContext context,
  AiAgentWorkspace session,
) {
  final l10n = context.l10n;
  if (session.closed) {
    return (
      label: l10n.aiTopologyClosed,
      icon: Symbols.task_alt_rounded,
      fill: 0,
    );
  }
  if (session.status == 'unavailable') {
    return (label: l10n.aiSelectModel, icon: Symbols.error_rounded, fill: 0);
  }
  final response = session.latestProcessMessage;
  if (session.assistant.stopRequested ||
      (session.status == 'stopped' &&
          response?.role != 'compaction' &&
          response?.interrupted != true)) {
    return (
      label: l10n.aiWorkspaceStopped,
      icon: Symbols.stop_circle_rounded,
      fill: 0,
    );
  }
  if (response != null) {
    final summary = aiMessageProcessSummary(context, response);
    if (summary != null) {
      return (label: summary.label, icon: summary.icon, fill: summary.fill);
    }
  }
  if (session.assistant.pendingApproval != null) {
    return (
      label: l10n.aiWorkspaceNeedsApproval,
      icon: Symbols.safety_check_rounded,
      fill: 0,
    );
  }
  if (session.assistant.pendingUserInput != null) {
    return (
      label: l10n.aiWorkspaceNeedsAnswer,
      icon: Symbols.help_rounded,
      fill: 0,
    );
  }
  if (session.busy) {
    return (
      label: l10n.aiWorkspaceRunning,
      icon: Symbols.progress_activity_rounded,
      fill: 0,
    );
  }
  if (session.status == 'failed') {
    return (
      label: l10n.aiWorkspaceFailed,
      icon: Symbols.error_rounded,
      fill: 0,
    );
  }
  return session.assistant.messages.isEmpty
      ? (
          label: l10n.aiWorkspaceIdle,
          icon: Symbols.chat_bubble_rounded,
          fill: 0,
        )
      : (
          label: l10n.aiWorkspaceCompleted,
          icon: Symbols.check_circle_rounded,
          fill: 0,
        );
}

class _CreatePrimaryTile extends StatelessWidget {
  const _CreatePrimaryTile({required this.theme, required this.onPressed});
  final AppTheme theme;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 124),
    child: TiltCard(
      child: CardShadow(
        theme: theme,
        borderRadius: AppCornerRadius.mediumCard,
        child: MenuItemSurface(
          key: const ValueKey('topology-empty-create'),
          theme: theme,
          backgroundColor: theme.primary,
          hoverColor: theme.primary,
          borderRadius: AppCornerRadius.mediumCard,
          onPressed: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  Symbols.add_rounded,
                  size: 24,
                  color: theme.textColorSecondary,
                ),
                const SizedBox(height: 12),
                Text(
                  context.l10n.aiTopologyCreatePrimary,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: theme.textColorPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.l10n.aiTopologyEmptyHelp,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.4,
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
}

class _ConnectionPreviewPainter extends CustomPainter {
  _ConnectionPreviewPainter({
    required this.start,
    required this.pointer,
    required this.transform,
    required this.color,
  }) : super(repaint: Listenable.merge([pointer, transform]));
  final Offset? start;
  final ValueNotifier<Offset?> pointer;
  final TransformationController transform;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final end = pointer.value;
    if (start == null || end == null) return;
    canvas.drawPath(
      TaskTopologyConnection.preview(start!, end).path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth =
            2 /
            transform.value
                .entry(0, 0)
                .abs()
                .clamp(taskCanvasMinScale, taskCanvasMaxScale),
    );
  }

  @override
  bool shouldRepaint(_ConnectionPreviewPainter oldDelegate) =>
      start != oldDelegate.start ||
      color != oldDelegate.color ||
      pointer != oldDelegate.pointer ||
      transform != oldDelegate.transform;
}

class _TopologyBackgroundPainter extends CustomPainter {
  const _TopologyBackgroundPainter({
    required this.pattern,
    required this.gridColor,
    required this.canvasStyle,
    required this.scale,
    required this.backgroundBounds,
  });
  final Rect backgroundBounds;
  final TaskCanvasBackgroundPattern pattern;
  final AiTaskCanvasStyle canvasStyle;
  final double scale;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    pattern.paint(
      canvas,
      backgroundBounds,
      style: canvasStyle,
      color: gridColor,
      scale: scale,
    );
  }

  @override
  bool shouldRepaint(_TopologyBackgroundPainter oldDelegate) =>
      oldDelegate.gridColor != gridColor ||
      oldDelegate.canvasStyle != canvasStyle ||
      oldDelegate.backgroundBounds != backgroundBounds ||
      oldDelegate.scale != scale;
}

class _TopologyConversation extends StatelessWidget {
  const _TopologyConversation({
    super.key,
    required this.session,
    required this.speechActive,
    required this.onBack,
    required this.onRename,
    required this.onChooseOpening,
  });
  final AiAgentWorkspace session;
  final bool speechActive;
  final VoidCallback onBack;
  final VoidCallback onRename;
  final Future<void> Function(AiRoleplayBinding) onChooseOpening;

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().themeData;
    final l10n = context.l10n;
    final conversationLoaded = context.select(
      (AiWorkspaceProvider? workspaces) =>
          workspaces?.find(session.id)?.conversationLoaded ??
          session.conversationLoaded,
    );
    if (!conversationLoaded) {
      final workspaces = context.read<AiWorkspaceProvider?>();
      if (workspaces != null) {
        scheduleMicrotask(
          () => workspaces.ensureConversationLoaded(session.id),
        );
      }
    }
    final speech = context.read<SpeechProvider?>();
    final bindings = context.select(
      (AiAssistantProvider assistant) => assistant.speechBindings,
    );
    final agentInfo = Column(
      key: ValueKey('topology-conversation-info-${session.id}'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _kindIcon(session.kind),
              fill: 0,
              size: TaskCardStyle.kindIconSize,
              color: theme.textColorTertiary,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                _kind(l10n, session.kind),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TaskCardStyle.kindTitle.copyWith(
                  color: theme.textColorTertiary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 3),
        Text(
          l10n.aiAgentIdValue(session.id),
          key: ValueKey('topology-conversation-task-id-${session.id}'),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.end,
          style: TextStyle(fontSize: 10, color: theme.textColorTertiary),
        ),
      ],
    );
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const backSize = 28.0;
          const titleGap = 10.0;
          const menuGap = 4.0;
          final available = math.max(
            0.0,
            constraints.maxWidth - backSize - titleGap * 2,
          );
          final width = math.min(
            available,
            math.max(
              speech == null ? 100.0 : 176.0,
              available * (speech == null ? .4 : .68),
            ),
          );
          final compact = width < (speech == null ? 232 : 320);
          final speechWidth = speech == null
              ? 0.0
              : compact
              ? 80.0
              : math.min(
                  444.0,
                  math.max(0.0, width - menuGap - math.min(220.0, width / 3)),
                );
          final remainingWidth =
              width - (speech == null ? 0 : speechWidth + menuGap);
          final roleWidth = (remainingWidth / 2).clamp(38.0, 220.0);
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              AppTooltip(
                message: l10n.back,
                child: Semantics(
                  label: l10n.back,
                  button: true,
                  child: TitleBarIconButton(
                    key: const ValueKey('topology-back'),
                    theme: theme,
                    backgroundColor: Colors.transparent,
                    surfaceColor: theme.primary,
                    hoverColor: theme.primary,
                    isFocused: true,
                    icon: Symbols.arrow_back_rounded,
                    size: backSize,
                    iconSize: 18,
                    onPressed: onBack,
                  ),
                ),
              ),
              const SizedBox(width: titleGap),
              const WorkspaceSaveStatus(),
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: _TaskTitleScroll(
                    key: ValueKey(
                      'topology-conversation-title-scroll-${session.id}',
                    ),
                    title: session.title,
                    theme: theme,
                    onRename: onRename,
                  ),
                ),
              ),
              const SizedBox(width: titleGap),
              SizedBox(
                width: width,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (speech != null) ...[
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: speechWidth),
                        child: SpeechChatControls(
                          key: ValueKey(session.id),
                          theme: theme,
                          speech: speech,
                          bindings: bindings,
                          onChanged: session.assistant.setSpeechBindings,
                          compact: compact,
                          hardwareOwnersFor: (kind) =>
                              context.select<
                                AiWorkspaceProvider?,
                                Map<
                                  String,
                                  ({String id, String title, bool busy})
                                >
                              >(
                                (w) =>
                                    w?.speechHardwareOwners(
                                      kind,
                                      excludeSessionId: session.id,
                                    ) ??
                                    const {},
                              ),
                          onTakeOverHardware: (kind, deviceId) =>
                              context
                                  .read<AiWorkspaceProvider?>()
                                  ?.releaseSpeechHardware(
                                    kind,
                                    deviceId,
                                    exceptSessionId: session.id,
                                  ) ??
                              true,
                        ),
                      ),
                      const SizedBox(width: menuGap),
                    ],
                    ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: roleWidth),
                      child: RoleplayMenuButton(
                        theme: theme,
                        assistant: session.assistant,
                        // Expanded: 38 for icon/padding, 22 for gaps/arrow, 24 for text.
                        compact: compact || roleWidth < 84,
                        onChooseOpening: onChooseOpening,
                      ),
                    ),
                    const SizedBox(width: titleGap),
                    Flexible(child: agentInfo),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
    return AssistantPage(
      header: header,
      speechActive: speechActive,
      loadingMessages: conversationLoaded
          ? null
          : _ConversationLoading(label: l10n.aiTopologyLoading, theme: theme),
      // _open 已为未加载会话预留 80ms，总计仍约 120ms 后再显示进度提示。
      loadingDelay: const Duration(milliseconds: 40),
      initialDraft:
          !conversationLoaded ||
              !session.assistant.messages.every(
                (message) => message.isRoleplayOpening,
              )
          ? ''
          : session.task,
      onManageContext: () =>
          showAgentContextStorage(context, theme, session.id),
      onManageMemory: () => showAgentStorage(context, theme, session.id),
    );
  }
}

class _ConversationLoading extends StatelessWidget {
  const _ConversationLoading({required this.label, required this.theme});

  final String label;
  final AppTheme theme;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(color: theme.textColorSecondary, fontSize: 13),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: 180,
            child: ClipRRect(
              borderRadius: AppCornerRadius.linearProgress,
              child: LinearProgressIndicator(
                minHeight: 4,
                backgroundColor: theme.dividerColor,
                color: theme.basePrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TopologyCreateDialog extends StatefulWidget {
  const _TopologyCreateDialog({required this.workspaces, this.parent});
  final AiWorkspaceProvider workspaces;
  final AiAgentWorkspace? parent;
  @override
  State<_TopologyCreateDialog> createState() => _TopologyCreateDialogState();
}

class _TopologyCreateDialogState extends State<_TopologyCreateDialog> {
  final _title = TextEditingController();
  final _task = TextEditingController();
  bool _firstAutoName = true;
  late final TextEditingController _contextBudget;
  late final TextEditingController _contextPercent;
  late final TextEditingController _compactionBudget;
  late final TextEditingController _compactionPercent;
  bool _invalidCompactionBudget = false;
  bool _invalidCompactionPercent = false;
  bool _invalidBudget = false;
  bool _invalidPercent = false;
  final _scroll = ScrollController();
  bool _working = false;
  bool _missing = false;
  Object? _error;
  String _model = '';
  AiRoleplayBinding? _roleplay;
  int? _roleplayOpening;
  SpeechBindings _speechBindings = emptySpeechBindings;
  late final AiAssistantProvider _draft;

  bool get _requiresTask => widget.parent != null && _roleplay == null;
  bool get _modelsReady {
    if (_model.isEmpty || !_draft.creationModelsAvailable) return false;
    final choice = (jsonDecode(_model) as List).cast<String>();
    return choice.length == 2 &&
        choice[0] == _draft.selectedService?.id &&
        choice[1] == _draft.selectedModel;
  }

  bool get _canCreate =>
      !_working &&
      _modelsReady &&
      (_firstAutoName || _title.text.trim().isNotEmpty);

  @override
  void initState() {
    super.initState();
    final inherited = widget.parent?.assistant ?? widget.workspaces.main;
    _draft = inherited.forkForWorkspace();
    _contextBudget = TextEditingController(
      text: inherited.contextBudgetTokens.toString(),
    );
    _contextPercent = TextEditingController(
      text: inherited.contextCompactionPercent.toString(),
    );
    _compactionBudget = TextEditingController(
      text: inherited.compactionModelContextWindowTokens.toString(),
    );
    _compactionPercent = TextEditingController(
      text: inherited.compactionModelContextPercent.toString(),
    );
    _draft.addListener(_draftChanged);
  }

  void _draftChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _draft.removeListener(_draftChanged);
    _draft.dispose();
    _title.dispose();
    _task.dispose();
    _contextBudget.dispose();
    _contextPercent.dispose();
    _compactionBudget.dispose();
    _compactionPercent.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_canCreate) return;
    final budget = int.tryParse(_contextBudget.text.trim());
    final percent = int.tryParse(_contextPercent.text.trim());
    final compactionBudget = int.tryParse(_compactionBudget.text.trim());
    final compactionPercent = int.tryParse(_compactionPercent.text.trim());
    setState(() {
      _invalidBudget = budget == null || budget <= 0;
      _invalidPercent = percent == null || percent < 1 || percent > 100;
      _invalidCompactionBudget =
          !_draft.compactionFollowsChat &&
          (compactionBudget == null || compactionBudget <= 0);
      _invalidCompactionPercent =
          !_draft.compactionFollowsChat &&
          (compactionPercent == null ||
              compactionPercent < 1 ||
              compactionPercent > 100);
    });
    if (_invalidBudget ||
        _invalidPercent ||
        _invalidCompactionBudget ||
        _invalidCompactionPercent) {
      return;
    }
    final task = _task.text.trim();
    if (_requiresTask && task.isEmpty) {
      setState(() => _missing = true);
      return;
    }
    setState(() {
      _working = true;
      _missing = false;
      _error = null;
    });
    try {
      final choice = _model.isEmpty
          ? null
          : (jsonDecode(_model) as List).cast<String>();
      final title = _firstAutoName ? '' : _title.text.trim();
      final session = widget.parent == null
          ? await widget.workspaces.createPrimary(
              title: title,
              task: task,
              firstAutoName: _firstAutoName,
              serviceId: choice?[0],
              model: choice?[1],
              permissions: _draft.permissions,
              reasoningEffort: _draft.reasoningEffort,
              processingSpeed: _draft.processingSpeed,
              contextBudgetTokens: budget,
              contextCompactionPercent: percent,
              auxiliaryModels: _draft.auxiliaryModels,
              approvalFollowsChat: _draft.approvalFollowsChat,
              memoryFollowsChat: _draft.memoryFollowsChat,
              compactionFollowsChat: _draft.compactionFollowsChat,
              imageGenerationConfig: _draft.imageGenerationConfig,
              compactionModelContextWindowTokens:
                  compactionBudget != null && compactionBudget > 0
                  ? compactionBudget
                  : _draft.compactionModelContextWindowTokens,
              compactionModelContextPercent:
                  compactionPercent != null &&
                      compactionPercent >= 1 &&
                      compactionPercent <= 100
                  ? compactionPercent
                  : _draft.compactionModelContextPercent,
              useMemory: _draft.useMemory,
              autoSaveMemory: _draft.autoSaveMemory,
              roleplay: _roleplay,
              roleplayOpening: _roleplayOpening,
              speechBindings: _speechBindings,
            )
          : await widget.workspaces.create(
              title: title,
              task: task,
              firstAutoName: _firstAutoName,
              serviceId: choice?[0],
              model: choice?[1],
              permissions: _draft.permissions,
              reasoningEffort: _draft.reasoningEffort,
              processingSpeed: _draft.processingSpeed,
              contextBudgetTokens: budget,
              contextCompactionPercent: percent,
              auxiliaryModels: _draft.auxiliaryModels,
              approvalFollowsChat: _draft.approvalFollowsChat,
              memoryFollowsChat: _draft.memoryFollowsChat,
              compactionFollowsChat: _draft.compactionFollowsChat,
              imageGenerationConfig: _draft.imageGenerationConfig,
              compactionModelContextWindowTokens:
                  compactionBudget != null && compactionBudget > 0
                  ? compactionBudget
                  : _draft.compactionModelContextWindowTokens,
              compactionModelContextPercent:
                  compactionPercent != null &&
                      compactionPercent >= 1 &&
                      compactionPercent <= 100
                  ? compactionPercent
                  : _draft.compactionModelContextPercent,
              useMemory: _draft.useMemory,
              autoSaveMemory: _draft.autoSaveMemory,
              roleplay: _roleplay,
              roleplayOpening: _roleplayOpening,
              speechBindings: _speechBindings,
              parentId: widget.parent!.id,
            );
      if (mounted) {
        Navigator.pop(context, session.id);
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _working = false;
          _error = error;
        });
      }
    }
  }

  void _setRoleplay(AiRoleplayBinding? binding) => setState(() {
    if (!identical(_roleplay, binding)) _roleplayOpening = null;
    _roleplay = binding;
    _missing = false;
  });

  Future<void> _editRoleplaySettings(
    AppTheme theme,
    AiRoleplayBinding binding,
  ) async {
    final updated = await showDialog<AiRoleplayBinding>(
      context: context,
      builder: (_) => RoleplayCardOptionsDialog(binding: binding, theme: theme),
    );
    if (mounted && updated != null && identical(_roleplay, binding)) {
      setState(() => _roleplay = updated);
    }
  }

  Future<void> _chooseOpening(AppTheme theme, AiRoleplayBinding binding) async {
    final selected = await pickRoleplayOpening(
      context,
      theme,
      binding,
      hasConversationToRestart: () => false,
      forCreation: true,
      selectedOpening: _roleplayOpening,
      onClearSelection: _roleplayOpening == null
          ? null
          : () => setState(() => _roleplayOpening = null),
    );
    if (mounted && selected != null && identical(_roleplay, binding)) {
      setState(() => _roleplayOpening = selected.index);
    }
  }

  List<Widget> _roleplayFields(AppTheme theme) {
    final l10n = context.l10n;
    final binding = _roleplay;
    final enabled = !_working;
    return [
      SettingsField(
        theme: theme,
        title: l10n.aiRoleplayTemplateOptional,
        description: l10n.aiRoleplayTemplateHelp,
        trailing: Flexible(
          child: RoleplayTemplateMenu(
            key: const ValueKey('topology-roleplay-template'),
            theme: theme,
            binding: binding,
            templates: widget.workspaces.roleplayTemplates,
            onSelected: enabled ? _setRoleplay : null,
            onSettings: (binding) =>
                unawaited(_editRoleplaySettings(theme, binding)),
          ),
        ),
      ),
      if (binding != null && binding.sourceCard.openings.isNotEmpty) ...[
        const SizedBox(height: 16),
        SettingsField(
          theme: theme,
          title: l10n.aiRoleplayOpeningOptional,
          description: l10n.aiRoleplayOpeningHelp,
          trailing: Flexible(
            child: RoleplayFieldButton(
              key: const ValueKey('topology-roleplay-opening'),
              theme: theme,
              label: _roleplayOpening == null
                  ? l10n.aiRoleplayManualOpening
                  : l10n.aiRoleplayOpeningNumber(_roleplayOpening! + 1),
              icon: Icon(
                _roleplayOpening == null
                    ? Symbols.edit_note_rounded
                    : Symbols.auto_stories_rounded,
                fill: 0,
              ),
              onPressed: enabled ? () => _chooseOpening(theme, binding) : null,
            ),
          ),
        ),
      ],
    ];
  }

  List<Widget> _speechFields(AppTheme theme) {
    final speech = context.read<SpeechProvider?>();
    if (speech == null) return const [];
    final l10n = context.l10n;
    final enabled = !_working;
    final workspaces = context.read<AiWorkspaceProvider>();
    return [
      const SizedBox(height: 16),
      SettingsField(
        theme: theme,
        title: l10n.speechSynthesisOptional,
        description: l10n.speechSynthesisHelp,
        trailing: Flexible(
          child: IgnorePointer(
            ignoring: !enabled,
            child: ExcludeFocus(
              excluding: !enabled,
              child: SpeechChatControls(
                key: const ValueKey('topology-speech-synthesis'),
                theme: theme,
                speech: speech,
                bindings: _speechBindings,
                onChanged: (bindings) =>
                    setState(() => _speechBindings = bindings),
                compact: false,
                kinds: const [.synthesis],
                fieldStyle: true,
                hardwareOwnersFor: workspaces.speechHardwareOwners,
                onTakeOverHardware: workspaces.releaseSpeechHardware,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      SettingsField(
        theme: theme,
        title: l10n.speechRecognitionOptional,
        description: l10n.speechRecognitionHelp,
        trailing: Flexible(
          child: IgnorePointer(
            ignoring: !enabled,
            child: ExcludeFocus(
              excluding: !enabled,
              child: SpeechChatControls(
                key: const ValueKey('topology-speech-recognition'),
                theme: theme,
                speech: speech,
                bindings: _speechBindings,
                onChanged: (bindings) =>
                    setState(() => _speechBindings = bindings),
                compact: false,
                kinds: const [.recognition],
                fieldStyle: true,
                hardwareOwnersFor: workspaces.speechHardwareOwners,
                onTakeOverHardware: workspaces.releaseSpeechHardware,
              ),
            ),
          ),
        ),
      ),
    ];
  }

  Widget _contextUnit(AppTheme theme, String unit) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Center(
      widthFactor: 1,
      child: Text(
        unit,
        style: TextStyle(fontSize: 12, color: theme.textColorTertiary),
      ),
    ),
  );

  Widget _followField(
    AppTheme theme,
    String title,
    String key,
    bool value,
    ValueChanged<bool> onChanged, {
    bool enabled = true,
  }) => SettingsField(
    theme: theme,
    title: title,
    description: context.l10n.aiAuxiliaryFollowMain,
    trailing: Semantics(
      label: context.l10n.aiAuxiliaryFollowMain,
      child: CompactSettingSwitch(
        controlKey: ValueKey(key),
        theme: theme,
        surface: AppDialogStyle.backgroundColor(theme),
        value: value,
        onChanged: _working || !enabled ? null : onChanged,
      ),
    ),
  );

  Widget _auxiliaryField(
    AppTheme theme,
    String title,
    String key,
    AiModelSelection? selection,
    ValueChanged<AiModelSelection> onSelected, {
    bool enabled = true,
  }) => SettingsField(
    theme: theme,
    title: title,
    description: selection == null
        ? context.l10n.aiAuxiliarySelectRequired
        : '',
    trailing: Flexible(
      child: ExcludeFocus(
        excluding: !enabled,
        child: IgnorePointer(
          ignoring: _working || !enabled,
          child: Opacity(
            opacity: enabled ? 1 : .5,
            child: ModelSelector(
              key: ValueKey(key),
              theme: theme,
              assistant: _draft,
              auxiliarySelection: selection,
              auxiliaryFollowsChat: false,
              fieldSurfaceColor: AppDialogStyle.backgroundColor(theme),
              onAuxiliarySelected: onSelected,
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().themeData;
    final l10n = context.l10n;
    final title = widget.parent == null
        ? l10n.aiTopologyCreatePrimary
        : l10n.aiTopologyCreateChild;
    return AppDialog(
      theme: theme,
      title: title,
      titleFontSize: 18,
      titleFontWeight: FontWeight.w500,
      constraints: const BoxConstraints(maxWidth: 540),
      contentPadding: const EdgeInsets.fromLTRB(0, 20, 0, 24),
      content: SizedBox(
        width: 540,
        child: ScrollbarTheme(
          data: ScrollbarTheme.of(context)
              .copyWith(crossAxisMargin: AppScrollBehavior.scrollbarEdgeInset),
          child: SingleChildScrollView(
            controller: _scroll,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.parent == null
                      ? l10n.aiTopologyNewPrimaryHelp
                      : l10n.aiTopologyNewChildHelp,
                  style: AppDialogStyle.descriptionStyle(theme),
                ),
                const SizedBox(height: 16),
                _TopologyFirstAutoNameField(
                  controlKey: const ValueKey('topology-create-first-auto-name'),
                  theme: theme,
                  value: _firstAutoName,
                  onChanged: _working
                      ? null
                      : (value) => setState(() => _firstAutoName = value),
                ),
                const SizedBox(height: 16),
                if (!_firstAutoName) ...[
                  Text(
                    l10n.aiWorkspaceTaskTitle,
                    style: AppDialogStyle.fieldTitleStyle(theme),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    l10n.aiTopologyRenameHelp,
                    style: AppDialogStyle.descriptionStyle(theme),
                  ),
                  const SizedBox(height: 8),
                  SettingControlledTextField(
                    key: const ValueKey('topology-title-input'),
                    theme: theme,
                    controller: _title,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 200,
                    autofocus: true,
                    enabled: !_working,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 16),
                ],
                SettingsField(
                  theme: theme,
                  title: l10n.localeName.startsWith('zh')
                      ? '对话模型'
                      : 'Chat model',
                  description: l10n.localeName.startsWith('zh')
                      ? '用于日常对话、思考与任务执行的主模型。'
                      : 'Main model used for chat, reasoning, and task execution.',
                  trailing: Flexible(
                    child: IgnorePointer(
                      ignoring: _working,
                      child: ExcludeFocus(
                        excluding: _working,
                        child: ModelSelector(
                          key: const ValueKey('topology-model-select'),
                          theme: theme,
                          assistant: _draft,
                          fieldSurfaceColor: AppDialogStyle.backgroundColor(
                            theme,
                          ),
                          selectedServiceId: _model.isEmpty
                              ? null
                              : (jsonDecode(_model) as List)[0] as String,
                          selectedModel: _model.isEmpty
                              ? null
                              : (jsonDecode(_model) as List)[1] as String,
                          onSelected: (serviceId, model) {
                            setState(
                              () => _model = jsonEncode([serviceId, model]),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SettingsField(
                  theme: theme,
                  title: l10n.localeName.startsWith('zh')
                      ? '图片生成（可选）'
                      : 'Image generation (optional)',
                  description: l10n.localeName.startsWith('zh')
                      ? '需要画图时调用的模型；关闭后不会生成图片。'
                      : 'Model used when generating images; turn off to disable image output.',
                  trailing: Flexible(
                    child: IgnorePointer(
                      ignoring: _working,
                      child: ExcludeFocus(
                        excluding: _working,
                        child: ImageGenerationButton(
                          key: const ValueKey('topology-image-gen-select'),
                          theme: theme,
                          assistant: _draft,
                          fieldSurfaceColor: AppDialogStyle.backgroundColor(
                            theme,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SettingsField(
                  theme: theme,
                  title: l10n.aiPermissions,
                  description: l10n.aiTopologyPermissionsHelp,
                  trailing: IgnorePointer(
                    ignoring: _working,
                    child: ExcludeFocus(
                      excluding: _working,
                      child: ListenableBuilder(
                        listenable: _draft,
                        builder: (context, _) => AssistantPermissionsButton(
                          theme: theme,
                          assistant: _draft,
                          fieldSurfaceColor: AppDialogStyle.backgroundColor(
                            theme,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ..._roleplayFields(theme),
                ..._speechFields(theme),
                const SizedBox(height: 16),
                SettingsField(
                  theme: theme,
                  title: l10n.agentStorageMemoryEnabled,
                  description: l10n.agentStorageMemoryHint,
                  trailing: IgnorePointer(
                    ignoring: _working,
                    child: ExcludeFocus(
                      excluding: _working,
                      child: Semantics(
                        label: l10n.agentStorageMemoryEnabled,
                        child: CompactSettingSwitch(
                          controlKey: const ValueKey(
                            'topology-use-memory-switch',
                          ),
                          theme: theme,
                          surface: AppDialogStyle.backgroundColor(theme),
                          value: _draft.useMemory,
                          onChanged: (value) =>
                              setState(() => _draft.useMemory = value),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SettingsField(
                  theme: theme,
                  title: l10n.agentStorageAutoMemoryTitle,
                  description: l10n.agentStorageAutoMemoryHint,
                  trailing: IgnorePointer(
                    ignoring: _working,
                    child: ExcludeFocus(
                      excluding: _working,
                      child: Semantics(
                        label: l10n.agentStorageAutoMemoryTitle,
                        child: CompactSettingSwitch(
                          controlKey: const ValueKey(
                            'topology-auto-memory-switch',
                          ),
                          theme: theme,
                          surface: AppDialogStyle.backgroundColor(theme),
                          value: _draft.autoSaveMemory,
                          onChanged: (value) =>
                              setState(() => _draft.autoSaveMemory = value),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                _followField(
                  theme,
                  l10n.aiMemoryFollowChat,
                  'topology-memory-follow-switch',
                  _draft.memoryFollowsChat,
                  (value) => setState(() => _draft.memoryFollowsChat = value),
                  enabled: _draft.autoSaveMemory,
                ),
                if (!_draft.memoryFollowsChat) ...[
                  const SizedBox(height: 12),
                  _auxiliaryField(
                    theme,
                    l10n.agentStorageMemoryModel,
                    'topology-memory-model',
                    _draft.auxiliaryModels.memory,
                    _draft.selectMemoryModel,
                    enabled: _draft.autoSaveMemory,
                  ),
                ],
                const SizedBox(height: 16),
                SettingsField(
                  theme: theme,
                  title: l10n.agentStorageChatContextTitle,
                  description: l10n.agentStorageChatContextDescription,
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: SettingsField(
                        theme: theme,
                        title: l10n.agentStorageContextBudget,
                        description: '',
                        child: SettingControlledTextField(
                          key: const ValueKey('topology-context-budget'),
                          theme: theme,
                          controller: _contextBudget,
                          enabled: !_working,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          suffixIcon: _contextUnit(theme, 'token'),
                          onChanged: (_) =>
                              setState(() => _invalidBudget = false),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: SettingsField(
                        theme: theme,
                        title: l10n.agentStorageContextPercent,
                        description: '',
                        child: SettingControlledTextField(
                          key: const ValueKey('topology-context-percent'),
                          theme: theme,
                          controller: _contextPercent,
                          enabled: !_working,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          suffixIcon: _contextUnit(theme, '%'),
                          onChanged: (_) =>
                              setState(() => _invalidPercent = false),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  l10n.agentStorageContextTriggerTokens(
                    math.max(
                      1,
                      (int.tryParse(_contextBudget.text) ?? 0) *
                          (int.tryParse(_contextPercent.text) ?? 0) ~/
                          100,
                    ),
                  ),
                  style: AppDialogStyle.descriptionStyle(theme),
                ),
                const SizedBox(height: 4),
                Text(
                  l10n.agentStorageContextHint,
                  style: AppDialogStyle.descriptionStyle(theme),
                ),
                const SizedBox(height: 16),
                _followField(
                  theme,
                  l10n.aiCompactionFollowChat,
                  'topology-compaction-follow-switch',
                  _draft.compactionFollowsChat,
                  (value) =>
                      setState(() => _draft.compactionFollowsChat = value),
                ),
                if (!_draft.compactionFollowsChat) ...[
                  const SizedBox(height: 12),
                  _auxiliaryField(
                    theme,
                    l10n.agentStorageCompactionModel,
                    'topology-compaction-model',
                    _draft.auxiliaryModels.compaction,
                    _draft.selectCompactionModel,
                  ),
                  const SizedBox(height: 16),
                  SettingsField(
                    theme: theme,
                    title: l10n.agentStorageCompactionContextTitle,
                    description: l10n.agentStorageCompactionContextDescription,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: SettingsField(
                          theme: theme,
                          title: l10n.agentStorageCompactionSize,
                          description: '',
                          child: SettingControlledTextField(
                            key: const ValueKey(
                              'topology-compaction-context-budget',
                            ),
                            theme: theme,
                            controller: _compactionBudget,
                            enabled: !_working,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            suffixIcon: _contextUnit(theme, 'token'),
                            onChanged: (_) => setState(
                              () => _invalidCompactionBudget = false,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: SettingsField(
                          theme: theme,
                          title: l10n.agentStorageCompactionPercent,
                          description: '',
                          child: SettingControlledTextField(
                            key: const ValueKey(
                              'topology-compaction-context-percent',
                            ),
                            theme: theme,
                            controller: _compactionPercent,
                            enabled: !_working,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            suffixIcon: _contextUnit(theme, '%'),
                            onChanged: (_) => setState(
                              () => _invalidCompactionPercent = false,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (_invalidCompactionBudget)
                    Text(
                      l10n.agentStorageContextInvalid,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.materialColors.error,
                      ),
                    ),
                  if (_invalidCompactionPercent)
                    Text(
                      l10n.agentStorageContextPercentInvalid,
                      style: TextStyle(
                        fontSize: 11,
                        color: theme.materialColors.error,
                      ),
                    ),
                ],
                if (_invalidBudget) ...[
                  const SizedBox(height: 4),
                  Text(
                    l10n.agentStorageContextInvalid,
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.materialColors.error,
                    ),
                  ),
                ],
                if (_invalidPercent) ...[
                  const SizedBox(height: 4),
                  Text(
                    l10n.agentStorageContextPercentInvalid,
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.materialColors.error,
                    ),
                  ),
                ],
                if ((int.tryParse(_contextPercent.text) ?? 0) >= 95) ...[
                  const SizedBox(height: 4),
                  Text(
                    l10n.agentStorageContextPercentWarning,
                    style: AppDialogStyle.descriptionStyle(theme),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  _requiresTask
                      ? l10n.aiWorkspaceTaskPrompt
                      : l10n.aiRoleplayOptionalTask,
                  style: AppDialogStyle.fieldTitleStyle(theme),
                ),
                const SizedBox(height: 4),
                Text(
                  _requiresTask
                      ? l10n.aiTopologyTaskHelp
                      : l10n.aiRoleplayOptionalTaskHelp,
                  style: AppDialogStyle.descriptionStyle(theme),
                ),
                const SizedBox(height: 8),
                SettingControlledTextField(
                  key: const ValueKey('topology-task-input'),
                  theme: theme,
                  controller: _task,
                  minLines: 4,
                  maxLines: 8,
                  enabled: !_working,
                ),
                if (!_modelsReady) ...[
                  const SizedBox(height: 12),
                  Text(
                    l10n.aiTopologyModelsRequired,
                    key: const ValueKey('topology-models-required'),
                    style: AppDialogStyle.descriptionStyle(theme),
                  ),
                ],
                if (_missing || _error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _missing
                        ? l10n.aiTopologyTaskContentRequired
                        : aiErrorText(l10n, _error!),
                    style: TextStyle(
                      fontSize: 11,
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        AppActionButton.dialog(
          theme: theme,
          label: l10n.settingsCancel,
          onPressed: _working ? null : () => Navigator.pop(context),
        ),
        AppActionButton.dialog(
          key: const ValueKey('topology-create-confirm'),
          theme: theme,
          label: title,
          primary: true,
          onPressed: _canCreate ? _save : null,
        ),
      ],
    );
  }
}

class _TopologyFirstAutoNameField extends StatelessWidget {
  const _TopologyFirstAutoNameField({
    required this.controlKey,
    required this.theme,
    required this.value,
    required this.onChanged,
  });

  final Key controlKey;
  final AppTheme theme;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return SettingsField(
      theme: theme,
      title: l10n.aiTopologyFirstAutoName,
      description: l10n.aiTopologyFirstAutoNameHelp,
      trailing: Semantics(
        label: l10n.aiTopologyFirstAutoName,
        child: CompactSettingSwitch(
          controlKey: controlKey,
          theme: theme,
          surface: AppDialogStyle.backgroundColor(theme),
          value: value,
          onChanged: onChanged,
        ),
      ),
    );
  }
}

class _TopologyRenameDialog extends StatefulWidget {
  const _TopologyRenameDialog({
    required this.title,
    required this.firstAutoName,
  });
  final String title;
  final bool firstAutoName;

  @override
  State<_TopologyRenameDialog> createState() => _TopologyRenameDialogState();
}

class _TopologyRenameDialogState extends State<_TopologyRenameDialog> {
  late final _title = TextEditingController(text: widget.title);
  late bool _firstAutoName = widget.firstAutoName;

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeProvider>().themeData;
    final l10n = context.l10n;
    return AppDialog(
      theme: theme,
      title: l10n.aiTopologyRename,
      titleFontSize: 18,
      titleFontWeight: FontWeight.w500,
      constraints: const BoxConstraints(maxWidth: 480),
      content: SizedBox(
        width: 432,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopologyFirstAutoNameField(
              controlKey: const ValueKey('topology-rename-first-auto-name'),
              theme: theme,
              value: _firstAutoName,
              onChanged: (value) => setState(() => _firstAutoName = value),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.aiWorkspaceTaskTitle,
              style: AppDialogStyle.fieldTitleStyle(theme),
            ),
            const SizedBox(height: 4),
            Text(
              l10n.aiTopologyRenameHelp,
              style: AppDialogStyle.descriptionStyle(theme),
            ),
            const SizedBox(height: 8),
            SettingControlledTextField(
              key: const ValueKey('topology-rename-input'),
              theme: theme,
              controller: _title,
              minLines: 1,
              maxLines: 4,
              autofocus: true,
              maxLength: 200,
              onChanged: (_) => setState(() {}),
            ),
          ],
        ),
      ),
      actions: [
        AppActionButton.dialog(
          theme: theme,
          label: l10n.settingsCancel,
          onPressed: () => Navigator.pop(context),
        ),
        AppActionButton.dialog(
          key: const ValueKey('topology-rename-confirm'),
          theme: theme,
          label: l10n.aiTopologyRename,
          primary: true,
          onPressed: _title.text.trim().isEmpty
              ? null
              : () => Navigator.pop(context, (
                  firstAutoName: _firstAutoName,
                  title: _title.text.trim() == widget.title.trim()
                      ? null
                      : _title.text.trim(),
                )),
        ),
      ],
    );
  }
}
