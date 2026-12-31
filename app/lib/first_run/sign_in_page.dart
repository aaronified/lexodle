import 'dart:async';

import 'package:flutter/material.dart';

import '../account.dart';
import '../app_log.dart';
import '../l10n/tr.dart';
import '../main.dart' show appSync, players;
import '../settings_language.dart';
import '../settings_popup.dart';
import '../sync.dart';
import '../ui.dart';
import '../words.dart';
import 'first_run_foot.dart';
import 'first_run_state.dart';

/// The page the first launch opens with: sign in, with the choice to stay
/// anonymous, or go on without. While the games of someone who plays elsewhere
/// are on their way it says so; nothing here waits for a connection.
class SignInPage extends StatefulWidget {
  const SignInPage({
    super.key,
    required this.onNew,
    required this.onSkip,
    required this.onStart,
  });

  final VoidCallback onNew;
  final VoidCallback onSkip;
  final VoidCallback onStart;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  List<Language> _langs = WordBank.loadedLanguages ?? const [];
  var _left = false, _waiting = false;

  @override
  void initState() {
    super.initState();
    appSync.addListener(_look);
    unawaited(_load());
  }

  @override
  void dispose() {
    appSync.removeListener(_look);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final ls = await WordBank.languages();
      if (mounted) setState(() => _langs = ls);
    } catch (e) {
      appLog.w('first-run', 'languages not loaded ${e.runtimeType}');
    }
  }

  void _look() {
    if (_left || !mounted || !players.signedIn) return;
    if (appSync.isNew) {
      _leave(widget.onNew, tr.firstrunSignedIn);
    } else if (!_waiting) {
      setState(() => _waiting = true);
      awaitGames();
    } else if (appSync.status == SyncStatus.synced && appSync.fetching == 0) {
      // an account nothing was played with
      appSync.onJoined = null;
      _leave(widget.onNew, tr.firstrunSignedIn);
    }
  }

  void _leave(VoidCallback go, String said) {
    _left = true;
    final messenger = ScaffoldMessenger.of(context);
    go();
    // (longer than most: it is said once, while the next page comes in)
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        toastBar(messenger, Text(said), const Duration(seconds: 5)),
      );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appSync,
    builder: (context, _) {
      final theme = Theme.of(context);
      final c = theme.colorScheme;
      return Scaffold(
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  pageMargin,
                  16,
                  pageMargin,
                  16,
                ),
                children: [
                  if (!_waiting) Center(child: _language(context, c)),
                  const SizedBox(height: 16),
                  Text(
                    'lexodle',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tr.firstrunTagline,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      color: c.onSurface.withValues(alpha: dimAlpha),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Material(
                    color: c.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(radiusContainer),
                    clipBehavior: Clip.antiAlias,
                    child: _waiting ? _wait(c) : _offer(),
                  ),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: FirstRunFoot(
          children: [
            OutlinedButton(
              key: ValueKey(_waiting ? 'sign-in-start' : 'sign-in-skip'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              onPressed: _waiting
                  ? widget.onStart
                  : () => _leave(widget.onSkip, tr.firstrunSignInLater),
              child: Text(
                _waiting ? tr.firstrunStartNow : tr.firstrunSkipSignIn,
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      );
    },
  );

  Widget _offer() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr.firstrunKeepGames,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(tr.firstrunPlayedBefore, style: const TextStyle(height: 1.45)),
          ],
        ),
      ),
      const AccountLine(edge: false),
    ],
  );

  Widget _wait(ColorScheme c) {
    final n = appSync.fetching;
    return Padding(
      key: const ValueKey('sign-in-wait'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 40),
      child: Column(
        children: [
          const CircularProgressIndicator(),
          const SizedBox(height: 16),
          Text(
            tr.firstrunGettingGames,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          if (n > 0) ...[
            const SizedBox(height: 6),
            Text(
              tr.settingsGames(n),
              style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  /// The app's language, which is the phone's until another is picked here.
  Widget _language(BuildContext context, ColorScheme c) {
    final code = uiLocale.value.languageCode;
    final own = _langs.where((l) => l.code == code);
    return Material(
      color: c.surfaceContainerHighest,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('sign-in-language'),
        onTap: () => showSettingsPopup(context, (_) => const LanguagePopup()),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (own.isNotEmpty) ...[
                  FlagBadge(own.first.flag, size: 20),
                  const SizedBox(width: 10),
                ],
                Flexible(
                  child: Text(
                    uiLangNames[code] ?? code,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.expand_more, size: 20, color: c.onSurfaceVariant),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
