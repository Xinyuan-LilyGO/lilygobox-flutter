import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/definition.dart';
import '../../../../generated/l10n/app_localizations.dart';
import '../../domain/models.dart';
import 'reasoning_effort_label.dart';

List<Widget> responseModelDetails(
  AppLocalizations l10n,
  AppTheme theme,
  AiMessage message,
) => [
  if (message.model != null)
    Text(
      l10n.aiResponseModel(message.model ?? ''),
      style: TextStyle(color: theme.textColorSecondary, fontSize: 12),
    ),
  if (message.reasoningEffort case final effort?)
    Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        l10n.aiResponseReasoningEffort(reasoningEffortLabel(l10n, effort)),
        key: ValueKey('ai-response-effort-${message.id}'),
        style: TextStyle(color: theme.textColorSecondary, fontSize: 12),
      ),
    ),
  if (message.processingSpeed case final speed?)
    Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        l10n.aiResponseProcessingSpeed(processingSpeedLabel(l10n, speed)),
        key: ValueKey('ai-response-speed-${message.id}'),
        style: TextStyle(color: theme.textColorSecondary, fontSize: 12),
      ),
    ),
];
