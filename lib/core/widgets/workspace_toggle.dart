import 'package:material_ui/material_ui.dart';

/// Only the visible conversation owns the window's workspace button.
class WorkspaceToggle
    extends ValueNotifier<({bool open, VoidCallback toggle})?> {
  WorkspaceToggle() : super(null);
}
