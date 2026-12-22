import 'package:flutter/material.dart';

import 'app_log.dart';
import 'routes.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart' show topBarShadow;
import 'l10n/tr.dart';

/// Opens the settings page, once: while it is the page on top, another tap on
/// a settings button does nothing, instead of stacking another one over it.
Future<void> openSettings(BuildContext context) async {
  try {
    final navigator = Navigator.of(context);
    Route<dynamic>? top;
    // (a predicate that says yes at once pops nothing: it only shows the top)
    navigator.popUntil((r) {
      top = r;
      return true;
    });
    if (top?.settings.name == Routes.settings) return;
    await navigator.pushNamed(Routes.settings);
  } catch (e) {
    appLog.w('settings', 'could not open: ${e.runtimeType}');
  }
}

/// The settings button, top right of every tab and secondary page (the game
/// screens and the tutorials have their own corner buttons).
class SettingsButton extends StatelessWidget {
  const SettingsButton({super.key, this.floating = false});

  /// The cog of the top bar: a round tonal button floating on shadows.
  final bool floating;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final button = IconButton(
      key: const ValueKey('settings-button'),
      tooltip: tr.sharedSettings,
      icon: TablerIcon('settings', size: 24, color: c.onSurface),
      onPressed: () => openSettings(context),
    );
    if (!floating) return button;
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        color: tonesOf(context).s1,
        shape: BoxShape.circle,
        boxShadow: topBarShadow(context),
      ),
      child: button,
    );
  }
}
