import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'app_log.dart';
import 'google_account.dart';
import 'google_button.dart';
import 'l10n/tr.dart';
import 'main.dart';
import 'settings_popup.dart';
import 'stay_anonymous.dart';
import 'sync.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'update_section.dart';
import 'web_account_stub.dart'
    if (dart.library.js_interop) 'web_account_web.dart';
import 'wiki_links.dart';

/// The foot of the profile card: Google's button to sign in, or, once signed
/// in, how syncing is going. Nothing while signing in is not on offer.
class AccountLine extends StatefulWidget {
  const AccountLine({super.key, this.edge = true});

  /// A line over it, where it is the last part of a card.
  final bool edge;

  @override
  State<AccountLine> createState() => _AccountLineState();
}

class _AccountLineState extends State<AccountLine> {
  var _busy = false;

  Future<void> _pick() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final token = await GoogleAccount.current.pick();
      if (token != null) await _signIn(token);
    } catch (e) {
      appLog.w('account', 'sign-in failed: ${e.runtimeType}');
      if (mounted) showToast(context, tr.syncFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signIn(String token) async {
    final result = await appSync.signIn(token);
    if (!mounted) return;
    switch (result) {
      case SignInResult.done:
        break;
      case SignInResult.failed:
        showToast(context, tr.syncFailed);
      case SignInResult.askGames:
        // (closing the question is a no, and changes nothing)
        if (await _askGames(context)) {
          appSync.addGames();
        } else {
          await GoogleAccount.current.forget();
          await appSync.cancelSignIn();
        }
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: appSync,
    builder: (context, _) {
      final status = appSync.status;
      if (status == SyncStatus.signedOut || status == SyncStatus.signInAgain) {
        if (!GoogleAccount.offered) return const SizedBox.shrink();
        return _foot(
          context,
          _button(context, again: status != SyncStatus.signedOut),
        );
      }
      return _foot(context, Column(children: [_line(context, status), _stay]));
    },
  );

  /// The choice is a part of signing in, and stays where it was made.
  static const _stay = Padding(
    padding: EdgeInsets.only(bottom: 6),
    child: StayAnonymous(),
  );

  /// [child] under a hairline, as the last part of the card.
  Widget _foot(BuildContext context, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (widget.edge)
        Divider(
          height: 1,
          thickness: 1,
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
      child,
    ],
  );

  Widget _button(BuildContext context, {required bool again}) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final dim = TextStyle(
      fontSize: captionSize,
      height: 1.4,
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (again) ...[Text(tr.syncAgain), const SizedBox(height: 10)],
              kIsWeb
                  ? googleButton(
                      clientId: GoogleAccount.webClientId,
                      onPick: (token) => unawaited(_signIn(token)),
                      dark: dark,
                      lang: uiLocale.value.languageCode,
                    )
                  : GoogleButton(onTap: _busy ? null : _pick),
            ],
          ),
        ),
        _stay,
        if (!again)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr.syncPrivacy, style: dim),
                const WikiLink(WikiPage.privacy),
              ],
            ),
          ),
      ],
    );
  }

  Widget _line(BuildContext context, SyncStatus status) {
    final c = Theme.of(context).colorScheme;
    final fine = status == SyncStatus.synced || status == SyncStatus.syncing;
    return InkWell(
      key: const ValueKey('account-line'),
      onTap: () => status == SyncStatus.mustUpdate
          ? showMovingServers(context)
          : showAccount(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              // (under the middle of the avatar)
              SizedBox(
                width: 64,
                child: Icon(
                  fine ? Icons.check : Icons.sync,
                  size: 22,
                  color: fine ? c.secondary : c.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  accountStatus(DateTime.now()),
                  key: const ValueKey('account-status'),
                  style: const TextStyle(fontSize: 14, height: 1.4),
                ),
              ),
              Icon(Icons.chevron_right, size: 22, color: c.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// How syncing is going, in a line: "synced · just now".
String accountStatus(DateTime now) {
  switch (appSync.status) {
    case SyncStatus.syncing:
      return tr.syncSyncing;
    case SyncStatus.synced:
      final last = appSync.last;
      return last == null
          ? tr.syncSynced
          : '${tr.syncSynced} · ${_when(last, now)}';
    case SyncStatus.waiting:
      final n = appSync.waitingGames;
      return n == 0 ? tr.syncWaitingMore : tr.syncWaiting(tr.settingsGames(n));
    case SyncStatus.mustUpdate:
      return tr.syncMustUpdate;
    case SyncStatus.signedOut:
    case SyncStatus.signInAgain:
      return tr.syncAgain;
  }
}

/// "just now", the time of today, or the day.
String _when(DateTime at, DateTime now) {
  if (now.difference(at).inMinutes < 2) return tr.syncJustNow;
  String two(int v) => v.toString().padLeft(2, '0');
  return DateUtils.isSameDay(at, now)
      ? '${two(at.hour)}:${two(at.minute)}'
      : '${at.year}-${two(at.month)}-${two(at.day)}';
}

/// The words of a popup, with its buttons under them.
class _Ask extends StatelessWidget {
  const _Ask({
    required this.text,
    this.hint,
    this.choice,
    required this.buttons,
  });
  final String text;
  final String? hint;

  /// A choice to make before a button is pressed.
  final Widget? choice;
  final List<Widget> buttons;

  @override
  Widget build(BuildContext context) => FlatCard(
    children: [
      Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(text, style: const TextStyle(height: 1.45)),
            if (hint case final hint?) ...[
              const SizedBox(height: 12),
              Text(
                hint,
                style: TextStyle(
                  fontSize: captionSize,
                  height: 1.4,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (choice case final choice?) ...[
              const SizedBox(height: 8),
              choice,
            ],
            for (final b in buttons) ...[const SizedBox(height: 12), b],
          ],
        ),
      ),
    ],
  );
}

Widget _button(String key, String label, VoidCallback onTap) => OutlinedButton(
  key: ValueKey(key),
  onPressed: onTap,
  child: Text(label, textAlign: TextAlign.center),
);

Widget _main(String key, String label, VoidCallback onTap) => FilledButton(
  key: ValueKey(key),
  onPressed: onTap,
  child: Text(label, textAlign: TextAlign.center),
);

/// Whether the games on this device are the player's. On a yes, whether others
/// see the name is as the question showed it.
Future<bool> _askGames(BuildContext context) async {
  var add = false;
  // (the account's own choice needs no telling; one that is not known does)
  bool? named;
  var tell = true;
  final known = players.pickedNamed().then((on) {
    if (on == null || named != null) return;
    named = on;
    tell = false;
  });
  await showSettingsPopup(
    context,
    (sheet) => SettingsPopup(
      title: tr.syncAddTitle,
      child: _Ask(
        text: tr.syncAddBody(tr.settingsGames(appState.history.games.length)),
        hint: tr.syncAddHint,
        choice: FutureBuilder(
          future: known,
          builder: (context, _) => StatefulBuilder(
            builder: (context, redraw) => StayAnonymous(
              padding: EdgeInsets.zero,
              named: named ?? false,
              onNamed: (on) => redraw(() {
                named = on;
                tell = true;
              }),
            ),
          ),
        ),
        buttons: [
          _main('account-add', tr.syncAdd, () {
            add = true;
            Navigator.pop(sheet);
          }),
          _button(
            'account-not-mine',
            tr.syncNotMine,
            () => Navigator.pop(sheet),
          ),
        ],
      ),
    ),
  );
  if (add && tell) players.choose(named ?? false);
  return add;
}

/// The account: how syncing is going, signing out and deleting it.
Future<void> showAccount(BuildContext context) => showSettingsPopup(
  context,
  (_) => ListenableBuilder(
    listenable: appSync,
    builder: (sheet, _) {
      final c = Theme.of(sheet).colorScheme;
      return SettingsPopup(
        title: tr.syncAccount,
        child: FlatCard(
          children: [
            GroupedList(
              bare: true,
              rows: [
                GroupRow(
                  leading: LeadTile(
                    Icon(
                      appSync.status == SyncStatus.synced
                          ? Icons.check
                          : Icons.sync,
                      size: 22,
                      color: c.secondary,
                    ),
                  ),
                  title: Text(accountStatus(DateTime.now())),
                  subtitle: Text(appSync.email),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _button('account-sign-out', tr.syncSignOut, () {
                    Navigator.pop(sheet);
                    unawaited(_askSignOut(context));
                  }),
                  const SizedBox(height: 8),
                  TextButton(
                    key: const ValueKey('account-delete'),
                    style: TextButton.styleFrom(
                      foregroundColor: c.error,
                      minimumSize: const Size(0, 48),
                    ),
                    onPressed: () {
                      Navigator.pop(sheet);
                      unawaited(_askDelete(context));
                    },
                    child: Text(tr.syncDelete),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  ),
);

Future<void> _askSignOut(BuildContext context) {
  Future<void> go(BuildContext sheet, {required bool clear}) async {
    Navigator.pop(sheet);
    final done = await appSync.signOut(clear: clear);
    if (done) await GoogleAccount.current.forget();
    if (!context.mounted) return;
    showToast(context, done ? tr.syncSignedOut : tr.syncNotYet);
  }

  return showSettingsPopup(
    context,
    (sheet) => SettingsPopup(
      title: tr.syncOutTitle,
      child: _Ask(
        text: appSync.status == SyncStatus.synced
            ? tr.syncOutBody
            : tr.syncNotYet,
        buttons: [
          _main(
            'account-out-keep',
            tr.syncOutKeep,
            () => unawaited(go(sheet, clear: false)),
          ),
          _button(
            'account-out-clear',
            tr.syncOutClear,
            () => unawaited(go(sheet, clear: true)),
          ),
        ],
      ),
    ),
  );
}

Future<void> _askDelete(BuildContext context) =>
    showSettingsPopup(context, (sheet) {
      final c = Theme.of(sheet).colorScheme;
      return SettingsPopup(
        title: tr.syncDelTitle,
        child: _Ask(
          text: tr.syncDelBody,
          hint: tr.syncDelHint,
          buttons: [
            _button(
              'account-delete-keep',
              tr.syncDelKeep,
              () => Navigator.pop(sheet),
            ),
            FilledButton(
              key: const ValueKey('account-delete-yes'),
              style: FilledButton.styleFrom(
                backgroundColor: c.errorContainer,
                foregroundColor: c.onErrorContainer,
              ),
              onPressed: () async {
                Navigator.pop(sheet);
                final done = await appSync.deleteAccount();
                if (done) await GoogleAccount.current.forget();
                if (!context.mounted) return;
                showToast(context, done ? tr.syncDeleted : tr.syncDelFailed);
              },
              child: Text(tr.syncDelYes, textAlign: TextAlign.center),
            ),
          ],
        ),
      );
    });

/// Says that this version can sync no more, and how to update it.
Future<void> showMovingServers(BuildContext context) => showSettingsPopup(
  context,
  (sheet) => SettingsPopup(
    title: tr.syncMovingTitle,
    child: _Ask(
      text: tr.syncMovingBody,
      hint: tr.syncMovingHint,
      buttons: [
        if (kIsWeb)
          _main('account-reload', tr.syncReload, reloadPage)
        else if (updatesSupported)
          _main('account-update', tr.helpUpdateUpdate, () {
            Navigator.pop(sheet);
            unawaited(startUpdateFromToast());
          }),
        _button('account-later', tr.syncLater, () => Navigator.pop(sheet)),
      ],
    ),
  ),
);

/// Shows [showMovingServers] over the tabs, once a day, when it is so.
void offerServerUpdate() {
  try {
    final context = appNavigatorKey.currentContext;
    if (context == null || !appSync.mayJoin()) return;
    if (appSync.sayMustUpdate()) unawaited(showMovingServers(context));
  } catch (e) {
    appLog.w('account', 'could not offer the update: ${e.runtimeType}');
  }
}
