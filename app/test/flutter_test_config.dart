import 'dart:async';

import 'package:lexodle/analysis_worker.dart';
import 'package:lexodle/background.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexodle/changelog.dart';
import 'package:lexodle/download_keeper.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/precomputed.dart';
import 'package:lexodle/screen_awake.dart';
import 'package:lexodle/sounds.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/wiktionary.dart';
import 'package:lexodle/words.dart';

/// Runs before every test file. The game screens look their answers up and
/// analyse each guess while the game is played; in a test that would leave a
/// request or a timer pending when the test ends, so both are off unless a
/// test turns them on. The analysis also stays on the test's own thread, whose
/// clock is the only one a test can wait on.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  prefetchDefinitions = false;
  // a failed lookup made ahead of time is not tried again in a test
  Wiktionary.prefetchRetries = const [];
  // nothing is kept on the disk between tests (a test that wants the cache
  // puts one of its own)
  Wiktionary.store = null;
  analyseWhilePlaying = false;
  analyseOffMainThread = false;
  // and so do the word lists (a test of its own reads one off it)
  wordsOffMainThread = false;
  showWhatsNew = false;
  // nothing is published in a test
  precomputedClient = () => MockClient((_) async => http.Response('', 404));
  // no foreground service in a test
  DownloadKeeper.enabled = false;
  // and no permission prompt to answer it
  DownloadKeeper.askToNotify = () async => false;
  ScreenAwake.enabled = false;
  Sounds.enabled = false;
  // the boards' flips are over at once, unless a test turns them on
  Flips.instant = true;
  // a finished tile stays a picture of its strokes: an image comes in real time
  StillTiles.images = false;
  // a player who never chose gets the new look; the tests drive the old home
  // unless one turns the new look on itself
  AppState.newUiDefault = false;
  await testMain();
}
