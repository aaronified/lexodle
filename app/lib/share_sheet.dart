import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'main.dart';
import 'motion.dart';
import 'profile.dart';
import 'share_link.dart';
import 'share_text.dart';
import 'ui.dart';
import 'l10n/tr.dart';

/// Opens the sheet that shares a finished game (#284): the name from the
/// profile (editable, and it can be left out), a preview of exactly what is
/// sent, then copy or the phone's share menu. The link carries the game, the
/// sender and the [guesses], hidden; the text has no squares.
Future<void> showShareSheet(
  BuildContext context, {
  required ShareResult result,
  required String link,
  required List<String> guesses,
  List<String> colours = const [],
}) async {
  try {
    await showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: sheetMotion(context),
      isScrollControlled: true,
      showDragHandle: false,
      builder: (_) => _ShareSheet(
        result: result,
        link: link,
        guesses: guesses,
        colours: colours,
      ),
    );
  } catch (e) {
    appLog.w('share', 'sheet failed ${e.runtimeType}');
  }
}

/// The name a share starts with: the profile's, or none while it is still
/// the default.
String shareNameOf(Profile p) => p.name == 'player' ? '' : p.name.trim();

class _ShareSheet extends StatefulWidget {
  const _ShareSheet({
    required this.result,
    required this.link,
    required this.guesses,
    required this.colours,
  });
  final ShareResult result;
  final String link;
  final List<String> guesses;
  final List<String> colours;

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  late final _name = TextEditingController(text: shareNameOf(appState.profile));
  bool _withName = true;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  String get _sentName => _withName ? _name.text.trim() : '';

  /// The link with the sender on it.
  String get _link {
    String id;
    try {
      id = appState.senderId;
    } catch (e) {
      appLog.w('share', 'no sender id: ${e.runtimeType}');
      return widget.link;
    }
    return linkWithSender(
      widget.link,
      LinkSender(
        name: _sentName,
        id: id,
        colour: appState.profile.bg,
        guesses: widget.guesses,
        colours: widget.colours,
        hinted: [
          for (final (i, t) in widget.result.tries.indexed)
            if (t.hinted) i,
        ],
      ),
    );
  }

  String get _text => widget.result.text(name: _sentName, link: _link);

  /// A name typed here becomes the profile's name, as it would be on the you
  /// page.
  void _keepName() {
    try {
      final n = _name.text.trim();
      final p = appState.profile;
      if (!_withName || n.isEmpty || n == p.name) return;
      appState.setProfile(
        Profile(name: n, icon: p.icon, bg: p.bg, photo: p.photo),
      );
    } catch (e) {
      appLog.w('share', 'could not keep the name: ${e.runtimeType}');
    }
  }

  Future<void> _copy() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    _keepName();
    try {
      await Clipboard.setData(ClipboardData(text: _text));
      if (navigator.mounted) navigator.pop();
      showToastOn(messenger, tr.gameCopied);
    } catch (e) {
      appLog.w('share', 'could not copy: ${e.runtimeType}');
      showToastOn(messenger, tr.homeCouldNotCopy);
    }
  }

  Future<void> _send() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    _keepName();
    final text = _text;
    final ok = await shareText(text);
    try {
      if (!ok) {
        showToastOn(messenger, tr.gameNoShareMenu);
      } else if (navigator.mounted) {
        navigator.pop();
      }
    } catch (e) {
      appLog.w('share', 'after the share menu: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 8, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      tr.gameShareYourGame,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: tr.gameClose,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 8, 19, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('share-name'),
                    controller: _name,
                    enabled: _withName,
                    maxLength: profileNameMax,
                    decoration: InputDecoration(
                      labelText: tr.homeNameField,
                      hintText: tr.homeNameOptional,
                      // the label floats at three quarters of its size
                      floatingLabelStyle: const TextStyle(
                        fontSize: captionSize / .75,
                      ),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                  SwitchListTile(
                    key: const ValueKey('share-with-name'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(tr.homeAddName),
                    value: _withName,
                    onChanged: (v) => setState(() => _withName = v),
                  ),
                  const SizedBox(height: 4),
                  Caption(tr.homeWhatIsSent),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: c.surfaceContainer,
                      border: Border.all(color: c.surfaceContainerHighest),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _text,
                      key: const ValueKey('share-preview'),
                      style: const TextStyle(
                        fontSize: captionSize,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // long labels take a second line
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        key: const ValueKey('share-copy'),
                        onPressed: _copy,
                        child: Text(tr.gameCopy),
                      ),
                      FilledButton(
                        key: const ValueKey('share-send'),
                        onPressed: _send,
                        child: Text(tr.gameShare),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
