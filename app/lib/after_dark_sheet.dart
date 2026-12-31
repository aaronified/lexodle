import 'dart:async';

import 'package:flutter/material.dart';

import 'after_dark.dart';
import 'app_log.dart';
import 'google_account.dart';
import 'l10n/tr.dart';
import 'main.dart';
import 'players_ui.dart' show askSignIn;
import 'settings_popup.dart';
import 'ui.dart';
import 'ui_kit.dart';

/// Switches after dark [on] or off. Switching it on needs a signed-in player,
/// and a yes from Google that they are 18 or over: what is asked is said first,
/// and Google is asked only once the player goes on.
Future<void> switchAfterDark(BuildContext context, {required bool on}) async {
  try {
    if (!on) return await afterDark.switchOff();
    if (!await askSignIn(context, title: tr.darkSignIn)) return;
    if (await afterDark.known()) {
      if (context.mounted) showToast(context, tr.darkOn);
      return;
    }
    if (!context.mounted) return;
    // (the page may open Google's window only at once on a tap)
    unawaited(
      GoogleAccount.current.readyForAge().catchError((Object e) {
        appLog.w('dark', 'Google is not there: ${e.runtimeType}');
      }),
    );
    await showSettingsPopup(
      context,
      (_) => SettingsPopup(title: tr.darkName, child: const _Check()),
    );
  } catch (e) {
    appLog.w('dark', 'could not switch it: ${e.runtimeType}');
    if (context.mounted) showToast(context, tr.darkFailed);
  }
}

class _Check extends StatefulWidget {
  const _Check();

  @override
  State<_Check> createState() => _CheckState();
}

class _CheckState extends State<_Check> {
  var _busy = false;

  /// Why it stayed off, once Google was asked.
  String? _why;

  Future<void> _ask() async {
    setState(() => _busy = true);
    DarkAsked asked;
    try {
      final token = await GoogleAccount.current.ageToken(
        appSync.account,
        appSync.email,
      );
      asked = token == null
          ? DarkAsked.notShared
          : await afterDark.check(token);
    } catch (e) {
      appLog.w('dark', 'could not ask Google: ${e.runtimeType}');
      asked = DarkAsked.failed;
    }
    if (!mounted) return;
    if (asked == DarkAsked.on) {
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      return showToastOn(messenger, tr.darkOn);
    }
    setState(() {
      _busy = false;
      _why = switch (asked) {
        DarkAsked.notAdult => tr.darkNotAdult,
        DarkAsked.notShared => tr.darkNotShared,
        DarkAsked.otherAccount => tr.darkOtherAccount,
        _ => tr.darkFailed,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return FlatCard(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _why ?? tr.darkAsk,
                key: const ValueKey('dark-text'),
                style: const TextStyle(height: 1.45),
              ),
              const SizedBox(height: 12),
              Text(
                tr.darkHint,
                style: TextStyle(
                  fontSize: captionSize,
                  height: 1.4,
                  color: c.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(
                key: const ValueKey('dark-check'),
                onPressed: _busy ? null : _ask,
                child: Text(tr.darkCheck, textAlign: TextAlign.center),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                key: const ValueKey('dark-later'),
                onPressed: () => Navigator.pop(context),
                child: Text(tr.syncLater, textAlign: TextAlign.center),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
