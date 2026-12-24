import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show TapGestureRecognizer;
import 'package:flutter/material.dart';

import 'apk_install.dart';
import 'auto_backup.dart';
import 'download_keeper.dart';
import 'main.dart';
import 'ui.dart' show toastDuration, captionSize;
import 'ui_kit.dart';
import 'update_check.dart';
import 'app_log.dart';
import 'wiki_links.dart';
import 'l10n/tr.dart';

/// Whether this build can update itself: an installed Android app (the web page
/// is always the latest, and nothing else installs an APK).
bool get updatesSupported =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Looks for a newer version as the app opens, each time, unless the player has
/// switched the check off. What it finds is kept, so the settings say so without
/// asking again. Returns the newer version it found, or null (up to date, no
/// answer, switched off, or nothing that can be installed).
Future<String?> checkForUpdateAtLaunch({
  ReleaseCheck? check,
  bool? supported,
}) async {
  if (!(supported ?? updatesSupported) || !appState.autoUpdateCheck) {
    return null;
  }
  final r = await (check ?? GitHubReleaseCheck()).check();
  switch (r) {
    case UpdateAvailable(release: final found):
      appLog.i('update', 'launch check: ${found.version} is available');
      appState.noteUpdateCheck(latest: found.version);
      return found.version;
    case UpToDate():
      appLog.i('update', 'launch check: up to date');
      appState.noteUpdateCheck(latest: null);
    case CheckFailed(why: final why):
      appLog.w('update', 'launch check failed: ${why.name}');
  }
  return null;
}

/// The toast that says a newer version is out, with the way to get it: an
/// underlined link that starts the download.
void showUpdateToast(String version, {ScaffoldMessengerState? messenger}) {
  final m = messenger ?? appMessengerKey.currentState;
  if (m == null) return;
  m
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        key: const ValueKey('update-toast'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 10),
        showCloseIcon: true,
        content: _UpdateToast(version, onLink: startUpdateFromToast),
      ),
    );
}

class _UpdateToast extends StatefulWidget {
  const _UpdateToast(this.version, {required this.onLink});
  final String version;
  final VoidCallback onLink;

  @override
  State<_UpdateToast> createState() => _UpdateToastState();
}

class _UpdateToastState extends State<_UpdateToast> {
  late final TapGestureRecognizer _tap = TapGestureRecognizer()
    ..onTap = widget.onLink;

  @override
  void dispose() {
    _tap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // the link is where the language puts it in the sentence
    const mark = '\u0001';
    final parts = tr.helpUpdateToast(widget.version, mark).split(mark);
    return Text.rich(
      TextSpan(
        children: [
          for (final (i, part) in parts.indexed) ...[
            if (i > 0)
              TextSpan(
                text: tr.helpUpdateLink,
                recognizer: _tap,
                style: const TextStyle(
                  decoration: TextDecoration.underline,
                  fontWeight: FontWeight.bold,
                ),
              ),
            if (part.isNotEmpty) TextSpan(text: part),
          ],
        ],
      ),
      key: const ValueKey('update-toast-text'),
    );
  }
}

/// What the link of the toast does: saves a backup (as the settings do), then
/// downloads and hands the update to Android's installer. It says in a toast
/// how that went when it did not.
Future<void> startUpdateFromToast({ScaffoldMessengerState? messenger}) async {
  final m = messenger ?? appMessengerKey.currentState;
  void say(String text) => m
    ?..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: toastDuration(text),
        content: Text(text),
      ),
    );
  final c = UpdateController.shared;
  if (c.step == UpdateStep.downloading) return;
  say(tr.helpUpdateSavingThenDownloading);
  final r = await AutoBackup.run(
    appState,
    downloads: appState.downloadsBackup,
    label: 'update',
  );
  if (!r.any) {
    say(tr.helpUpdateNoBackupToast);
    return;
  }
  await c.update();
  final failure = c.installFailure;
  if (failure != null) say(_installMessage(failure));
}

/// Where an update stands.
enum UpdateStep {
  idle,
  checking,
  upToDate,
  available,
  downloading,
  installing,

  /// The download is kept and not installed (the player closed Android's
  /// installer): update opens the installer on it again, with no download.
  downloaded,
}

/// Checks GitHub for a newer release, and downloads and installs it. Pure
/// enough to test: the check and the installer are given.
class UpdateController extends ChangeNotifier {
  /// The one the toast at launch and the settings share, so the download the
  /// toast starts shows in the settings.
  static final shared = UpdateController();

  UpdateController({
    ReleaseCheck? check,
    ApkInstaller? installer,
    this.redownloadWait = const Duration(seconds: 2),
  }) : _check = check ?? GitHubReleaseCheck(),
       _installer = installer ?? platformInstaller();

  /// The wait before a dropped download starts again; doubled the second time.
  final Duration redownloadWait;

  final ReleaseCheck _check;
  final ApkInstaller _installer;

  UpdateStep step = UpdateStep.idle;
  ReleaseInfo? release;
  CheckFailure? checkFailure;
  InstallFailure? installFailure;

  /// How much of the download is done, 0 to 100.
  int percent = 0;

  /// Looks for a newer version. A check that reached GitHub is remembered (so
  /// an automatic one waits a day); one that could not is not.
  Future<void> checkNow() async {
    if (step == UpdateStep.checking || step == UpdateStep.downloading) return;
    step = UpdateStep.checking;
    checkFailure = null;
    installFailure = null;
    notifyListeners();
    final r = await _check.check();
    switch (r) {
      case UpdateAvailable(release: final found):
        appLog.i('update', 'check: ${found.version} is available');
        release = found;
        step = UpdateStep.available;
        appState.noteUpdateCheck(latest: found.version);
      case UpToDate():
        appLog.i('update', 'check: up to date');
        release = null;
        step = UpdateStep.upToDate;
        appState.noteUpdateCheck(latest: null);
      case CheckFailed(why: final why):
        appLog.w('update', 'check failed: ${why.name}');
        checkFailure = why;
        step = release == null ? UpdateStep.idle : UpdateStep.available;
        // only a check that got an answer counts (a failed one is tried again)
        if (why == CheckFailure.badReply || why == CheckFailure.rateLimited) {
          appState.noteUpdateCheck(latest: release?.version);
        }
    }
    notifyListeners();
  }

  /// The finished download of this launch: its version and size, which a later
  /// press is checked against before the file is used again.
  ({String version, int size})? _downloaded;

  /// Checks again (for the newest version and its checksum), then installs: from
  /// the download already kept when it is the whole file of that version, else
  /// by downloading it. A download is never made twice.
  Future<void> update() async {
    // (while Android's installer is thought to be open, a press opens it
    // again: it may have been closed with no word of it reaching the app)
    if (step == UpdateStep.downloading) return;
    await checkNow();
    final r = release;
    if (step != UpdateStep.available || r == null) return;
    installFailure = null;
    if (await _keptChecksOut(r)) {
      appLog.i('update', '${r.version} is already downloaded: no second one');
      step = UpdateStep.installing;
      notifyListeners();
      await _follow(_installer.installFile(r.apkName), r);
      return;
    }
    appLog.i('update', 'download of ${r.version} starts');
    step = UpdateStep.downloading;
    percent = 0;
    notifyListeners();
    // the service keeps the download going when the player leaves the app; a
    // download whose connection drops starts again, twice, a few seconds later
    await DownloadKeeper.run(tr.helpUpdateDownloadingNotice, () async {
      for (var attempt = 1; ; attempt++) {
        await _follow(
          _installer.install(r.apkUrl, fileName: r.apkName, sha256: r.sha256),
          r,
        );
        if (installFailure != InstallFailure.download ||
            attempt >= 3 ||
            _disposed) {
          return;
        }
        appLog.w('update', 'download dropped: try $attempt of 3');
        await Future<void>.delayed(redownloadWait * attempt);
        if (_disposed) return;
        installFailure = null;
        step = UpdateStep.downloading;
        percent = 0;
        notifyListeners();
      }
    });
  }

  /// Whether the file kept as [r]'s APK is the whole download of that version:
  /// its SHA-256 is the one GitHub gave, or with no digest it is the size of the
  /// download this launch finished.
  Future<bool> _keptChecksOut(ReleaseInfo r) async {
    final k = await _installer.kept(r.apkName);
    if (k == null || k.size <= 0) return false;
    final want = r.sha256;
    if (want != null) return k.sha256 == want;
    final d = _downloaded;
    return d != null && d.version == r.version && d.size == k.size;
  }

  /// Follows [events] of an install of [r] into the step.
  Future<void> _follow(Stream<InstallEvent> events, ReleaseInfo r) async {
    await for (final e in events) {
      if (_disposed) return;
      if (e.failure != null) {
        appLog.w('update', 'install did not go through: ${e.failure!.name}');
        installFailure = e.failure == InstallFailure.cancelled
            ? null
            : e.failure;
        step = UpdateStep.available;
      } else if (e.installing) {
        appLog.i('update', 'handed to the installer');
        step = UpdateStep.installing;
        final k = await _installer.kept(r.apkName);
        if (k != null) _downloaded = (version: r.version, size: k.size);
      } else {
        percent = e.percent ?? percent;
        DownloadKeeper.progress(percent / 100);
      }
      if (!_disposed) notifyListeners();
    }
  }

  /// The player is back in the app. If Android's installer was open on the
  /// download and the app is still here, it was closed without installing: the
  /// update is [UpdateStep.downloaded], and installing it needs no download.
  void appResumed() {
    if (step != UpdateStep.installing) return;
    step = UpdateStep.downloaded;
    notifyListeners();
  }

  Future<void> cancel() async {
    if (step != UpdateStep.downloading) return;
    await _installer.cancel();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

String _checkMessage(CheckFailure f) => switch (f) {
  CheckFailure.offline => tr.helpUpdateOffline,
  CheckFailure.rateLimited => tr.helpUpdateRateLimited,
  CheckFailure.badReply => tr.helpUpdateBadReply,
};

String _installMessage(InstallFailure f) => switch (f) {
  InstallFailure.notAllowed => tr.helpUpdateNotAllowed,
  InstallFailure.download => tr.helpUpdateDownloadFailed,
  InstallFailure.checksum => tr.helpUpdateDamaged,
  InstallFailure.install => tr.helpUpdateInstallFailed,
  InstallFailure.internal => tr.helpUpdateInternal,
  InstallFailure.cancelled => '',
};

/// The update row of the settings: the version, a button to check, and when a
/// newer one is found, a button to download and install it. A switch makes the
/// app check by itself, once a day at most; it is off until chosen, since each
/// check is a request to GitHub.
class UpdateSection extends StatefulWidget {
  const UpdateSection({super.key, this.controller});

  /// Given by a test; the app makes its own.
  final UpdateController? controller;

  @override
  State<UpdateSection> createState() => _UpdateSectionState();
}

class _UpdateSectionState extends State<UpdateSection>
    with WidgetsBindingObserver {
  late final UpdateController _c = widget.controller ?? UpdateController.shared;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // the player is in the app, so an installer left open is closed (it may
    // have been closed while this page was not there to hear of it)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _c.appResumed();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _c.appResumed();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The note under the buttons about the backup made before the update, said
  /// when shown so that it follows the language.
  String Function()? _backupNote;
  bool _backupFailed = false;

  /// Whether the next press goes ahead although no backup could be saved (set
  /// once one has failed, so the player is told first and decides).
  bool _goAhead = false;

  /// Before it installs, saves a backup of everything by itself: in the app's
  /// own storage, and in Downloads too unless that is turned off. An update
  /// keeps what is saved in the app, but a copy outside it is what is left if
  /// anything goes wrong with the install. If no copy could be saved, nothing is
  /// installed until the player presses again.
  Future<void> _backupThenUpdate() async {
    setState(() {
      _backupNote = () => tr.helpUpdateSavingFirst;
      _backupFailed = false;
    });
    final r = await AutoBackup.run(
      appState,
      downloads: appState.downloadsBackup,
      label: 'update',
    );
    if (!mounted) {
      // closing the page is not a cancel: the update goes on once saved
      if (r.any || _goAhead) await _c.update();
      return;
    }
    if (!r.any && !_goAhead) {
      setState(() {
        _backupFailed = true;
        _goAhead = true;
        _backupNote = () => tr.helpUpdateNoBackup;
      });
      return;
    }
    setState(() {
      _backupFailed = false;
      _goAhead = false;
      _backupNote = r.any
          ? () => r.internal && r.downloads
                ? tr.helpUpdateSavedBoth(r.name)
                : r.downloads
                ? tr.helpUpdateSavedDownloads(r.name)
                : tr.helpUpdateSavedApp(r.name)
          : null;
    });
    await _c.update();
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = TextStyle(fontSize: 13, color: c.onSurfaceVariant);
    return ListenableBuilder(
      listenable: Listenable.merge([_c, appState]),
      builder: (context, _) {
        final r = _c.release;
        final newer =
            r?.version ??
            (isNewer(appState.latestRelease ?? '', appVersion)
                ? appState.latestRelease
                : null);
        final busy =
            _c.step == UpdateStep.checking || _c.step == UpdateStep.downloading;
        final message = _c.installFailure != null
            ? _installMessage(_c.installFailure!)
            : _c.checkFailure != null
            ? _checkMessage(_c.checkFailure!)
            : switch (_c.step) {
                UpdateStep.checking => tr.helpUpdateChecking,
                UpdateStep.upToDate => tr.helpUpdateUpToDate,
                UpdateStep.downloading => tr.helpUpdateDownloading(_c.percent),
                UpdateStep.installing => tr.helpUpdateInstalling,
                UpdateStep.downloaded => tr.helpUpdateDownloaded,
                _ when newer != null => tr.helpUpdateAvailable(newer),
                _ => '',
              };
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr.helpUpdateVersion(appVersion),
              key: const ValueKey('app-version'),
            ),
            const SizedBox(height: 4),
            Text(tr.helpUpdateCheckNew, style: dim),
            const WikiLink(WikiPage.updatesAndSupport),
            if (message.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                message,
                key: const ValueKey('update-message'),
                style: _c.installFailure != null || _c.checkFailure != null
                    ? TextStyle(color: c.error, fontSize: captionSize)
                    : dim,
              ),
            ],
            if (_backupNote != null) ...[
              const SizedBox(height: 6),
              Text(
                _backupNote!(),
                key: const ValueKey('update-backup-note'),
                style: _backupFailed
                    ? TextStyle(color: c.error, fontSize: captionSize)
                    : dim,
              ),
            ],
            if (_c.step == UpdateStep.downloading) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: _c.percent / 100),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _c.step == UpdateStep.downloading
                      ? OutlinedButton(
                          key: const ValueKey('update-cancel'),
                          onPressed: _c.cancel,
                          child: Text(tr.helpUpdateCancel),
                        )
                      : OutlinedButton(
                          key: const ValueKey('update-check'),
                          onPressed: busy ? null : _c.checkNow,
                          child: Text(tr.helpUpdateCheck),
                        ),
                ),
                if (newer != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('update-install'),
                      // a download already made needs no second backup
                      onPressed: busy
                          ? null
                          : _c.step == UpdateStep.downloaded ||
                                _c.step == UpdateStep.installing
                          ? _c.update
                          : _backupThenUpdate,
                      child: Text(
                        _c.step == UpdateStep.installing
                            ? tr.helpUpdateInstallAgain
                            : _c.step == UpdateStep.downloaded
                            ? tr.helpUpdateInstall
                            : _c.installFailure != null
                            ? tr.helpUpdateTryAgain
                            : tr.helpUpdateUpdate,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            GroupedList(
              bare: true,
              rows: [
                GroupRow(
                  title: Text(tr.helpUpdateDownloads),
                  subtitle: OneLine(tr.helpUpdateDownloadsHint),
                  trailing: Switch(
                    key: const ValueKey('update-downloads-backup'),
                    value: appState.downloadsBackup,
                    onChanged: appState.setDownloadsBackup,
                  ),
                ),
                GroupRow(
                  title: Text(tr.helpUpdateAuto),
                  subtitle: OneLine(tr.helpUpdateAutoHint),
                  trailing: Switch(
                    key: const ValueKey('update-auto'),
                    value: appState.autoUpdateCheck,
                    onChanged: appState.setAutoUpdateCheck,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}
