import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

import 'app_log.dart';
import 'download_keeper.dart';
import 'main.dart';
import 'precomputed.dart';
import 'precomputed_local.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// "12 MB", "340 KB": a size as a person reads it.
String sizeText(int bytes) => bytes >= 1024 * 1024
    ? '${(bytes / 1024 / 1024).toStringAsFixed(bytes >= 10 * 1024 * 1024 ? 0 : 1)} MB'
    : '${(bytes / 1024).ceil()} KB';

/// The download of openings under way, and how the last one went. It is apart
/// from the page, so closing the page stops nothing, and opening it again shows
/// where the download is.
class OpeningDownloads extends ChangeNotifier {
  static OpeningDownloads shared = OpeningDownloads();

  /// The lists being downloaded, or null.
  List<String>? busy;

  /// The share of it done, 0 to 1.
  double done = 0;

  /// What to say under the rows, in the interface's language when shown.
  String Function()? note;

  Future<void> start(PrecomputedManifest manifest, List<String> lists) async {
    if (busy != null) return;
    busy = lists;
    done = 0;
    // a file that did not come last time is asked for again
    forgetPrecomputed();
    note = null;
    notifyListeners();
    var ok = false;
    try {
      // the service keeps the download going when the player leaves the app
      ok = await DownloadKeeper.run(
        tr.restDownloadingOpenings,
        () => PrecomputedLocal.download(
          manifest,
          lists,
          onProgress: (d) {
            DownloadKeeper.progress(d);
            done = d;
            notifyListeners();
          },
        ),
      );
    } catch (e) {
      appLog.w('precomputed', 'the download stopped: ${e.runtimeType}');
    }
    busy = null;
    note = () => ok ? tr.restDownloaded : tr.restDownloadFailed;
    notifyListeners();
  }

  void remove() {
    if (busy != null) return;
    PrecomputedLocal.remove();
    note = () => tr.restRemoved;
    notifyListeners();
  }
}

/// The settings section for the precomputed openings: the first guess of every
/// list, scored ahead, so a game and the learn pages do not wait for it. They
/// are downloaded from the repository, for the lists the player chooses, with
/// the size shown first.
class PrecomputedSection extends StatefulWidget {
  const PrecomputedSection({super.key});

  @override
  State<PrecomputedSection> createState() => _PrecomputedSectionState();
}

class _PrecomputedSectionState extends State<PrecomputedSection> {
  PrecomputedManifest? _manifest;
  bool _checked = false;
  String _language = '';
  final _downloads = OpeningDownloads.shared;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final langs = await WordBank.languages();
    final m = await fetchPrecomputedManifest();
    if (!mounted) return;
    final mine = langs.where((l) => l.code == appState.lang);
    setState(() {
      _manifest = m;
      _checked = true;
      _language = mine.isEmpty ? appState.lang : mine.first.name.toLowerCase();
    });
  }

  Widget _row(
    String key,
    String label,
    List<String> lists,
    Map<String, String> have,
  ) {
    final m = _manifest!;
    final bytes = lists.fold<int>(0, (t, l) => t + (m.lists[l] ?? 0));
    if (bytes == 0) return const SizedBox.shrink();
    final done = lists.every((l) => have[l] == m.generated || m.of(l).isEmpty);
    final busy = _downloads.busy;
    final working = listEquals(busy, lists);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          key: ValueKey('precomputed-$key'),
          onPressed: busy != null || done
              ? null
              : () => _downloads.start(m, lists),
          child: Text(
            working
                ? '$label · ${(100 * _downloads.done).round()}%'
                : done
                ? tr.restHave(label, sizeText(bytes))
                : tr.restDownload(label, sizeText(bytes)),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _downloads,
    builder: (context, _) => _body(context),
  );

  Widget _body(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = TextStyle(fontSize: 13, height: 1.4, color: c.onSurfaceVariant);
    final m = _manifest;
    final onDisk = PrecomputedLocal.size();
    final have = PrecomputedLocal.downloaded();
    final note = _downloads.note;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr.restOpeningsIntro, style: dim),
        const SizedBox(height: 8),
        if (!_checked)
          Text(tr.restChecking, style: dim)
        else if (m == null)
          Text(
            tr.restNothingToDownload,
            key: const ValueKey('precomputed-none'),
            style: dim,
          )
        else ...[
          _row('mine', _language, [appState.lang], have),
          _row('equations', tr.restEquations, const ['equations'], have),
          _row('places', tr.restPlaces, const ['places'], have),
          _row('all', tr.restEveryList, m.lists.keys.toList(), have),
        ],
        if (note != null)
          Text(note(), key: const ValueKey('precomputed-note'), style: dim),
        if (onDisk > 0) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(tr.restOnDevice(sizeText(onDisk)), style: dim),
              ),
              TextButton(
                key: const ValueKey('precomputed-remove'),
                onPressed: _downloads.busy != null ? null : _downloads.remove,
                child: Text(tr.restRemove),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
