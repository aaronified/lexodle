import 'package:flutter/material.dart';

import 'app_log.dart';
import 'main.dart';
import 'motion.dart';
import 'ui.dart';
import 'ui_kit.dart';

/// Opens a popup of the settings: a sheet at the foot of the screen, over the
/// page. Closing it returns to the page. A failure is logged and nothing opens.
Future<void> showSettingsPopup(
  BuildContext context,
  WidgetBuilder builder,
) async {
  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      // the hairline that tells the popup from the page under it, which on
      // true black is the same colour
      shape: RoundedRectangleBorder(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(radiusSheet),
        ),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      sheetAnimationStyle: sheetMotion(context),
      constraints: BoxConstraints(
        maxWidth: 480,
        maxHeight: MediaQuery.sizeOf(context).height * .86,
      ),
      // rebuilt on a change of a setting or of the language
      builder: (_) => FlatGroups(
        child: ListenableBuilder(
          listenable: appState,
          builder: (sheet, _) => builder(sheet),
        ),
      ),
    );
  } catch (e) {
    appLog.w('settings', 'popup failed ${e.runtimeType}');
  }
}

/// The frame of a settings popup: the app's sheet frame, with a close button of
/// its own key (the page under has one too).
class SettingsPopup extends StatelessWidget {
  const SettingsPopup({
    super.key,
    required this.title,
    required this.child,
    this.header,
  });
  final String title;
  final Widget child;
  final Widget? header;

  @override
  Widget build(BuildContext context) => SheetFrame(
    title: title,
    header: header,
    closeKey: const ValueKey('popup-close'),
    child: child,
  );
}
