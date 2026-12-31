// On Android each sound is loaded once and held on players of its own. The
// platform here behaves as the plugin's Android side does: players given the
// same sound share what the first of them loaded, and one given it while it is
// still being loaded is never told which sound it is.

import 'dart:async';

// ignore: depend_on_referenced_packages
import 'package:audioplayers_platform_interface/audioplayers_platform_interface.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/sounds.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Platform extends AudioplayersPlatformInterface {
  final events = <String, StreamController<AudioEvent>>{};

  /// The sound each url was loaded as, once it is in memory.
  final loaded = <String, int>{};
  final _loading = <String, Completer<void>>{};
  final soundOf = <String, String?>{};

  /// The players asked to play: true for one that is heard.
  final played = <(String?, bool)>[];
  final _url = <String, String>{};
  var failing = false;

  void _prepared(String id) => events[id]!.add(
    const AudioEvent(eventType: AudioEventType.prepared, isPrepared: true),
  );

  @override
  Future<void> create(String playerId) async {
    events[playerId] = StreamController<AudioEvent>.broadcast();
  }

  @override
  Stream<AudioEvent> getEventStream(String playerId) =>
      events[playerId]!.stream;

  @override
  Future<void> setSourceUrl(
    String playerId,
    String url, {
    bool? isLocal,
    String? mimeType,
  }) async {
    if (failing) throw StateError('no sound');
    _url[playerId] = url;
    if (loaded.containsKey(url)) {
      soundOf[playerId] = url;
      scheduleMicrotask(() => _prepared(playerId));
    } else if (_loading[url] case final first?) {
      // the plugin's fault: it waits, but is never told the sound
      soundOf[playerId] = null;
      unawaited(first.future.then((_) => _prepared(playerId)));
    } else {
      final first = _loading[url] = Completer<void>();
      soundOf[playerId] = url;
      Timer(const Duration(milliseconds: 20), () {
        loaded[url] = loaded.length;
        _prepared(playerId);
        first.complete();
      });
    }
  }

  @override
  Future<void> resume(String playerId) async =>
      played.add((_url[playerId], soundOf[playerId] != null));

  @override
  Future<void> stop(String playerId) async {}
  @override
  Future<void> release(String playerId) async {}
  @override
  Future<void> dispose(String playerId) async {
    events.remove(playerId);
  }

  @override
  Future<void> setReleaseMode(String playerId, ReleaseMode mode) async {}
  @override
  Future<void> setPlayerMode(String playerId, PlayerMode mode) async {}
  @override
  Future<void> setVolume(String playerId, double volume) async {}
  @override
  Future<void> setAudioContext(String playerId, AudioContext context) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Global extends GlobalAudioplayersPlatformInterface {
  @override
  Future<void> init() async {}
  @override
  Stream<GlobalAudioEvent> getGlobalEventStream() => const Stream.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Cache extends AudioCache {
  @override
  Future<String> loadPath(String fileName) async => '/$fileName';
}

void main() {
  late _Platform platform;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await appState.load();
    platform = _Platform();
    AudioplayersPlatformInterface.instance = platform;
    GlobalAudioplayersPlatformInterface.instance = _Global();
    AudioCache.instance = _Cache();
    Sounds.enabled = true;
  });

  tearDown(() => Sounds.enabled = false);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  testWidgets('every player of a held sound is heard', (tester) async {
    unawaited(Sounds.hold(['tile1', 'tile2', 'tile3']));
    await settle(tester);
    for (var i = 0; i < 6; i++) {
      Sounds.won();
      await tester.pump();
    }
    await settle(tester);
    expect(platform.played.length, 6);
    expect(platform.played.where((p) => !p.$2), isEmpty);
    Sounds.release();
    await settle(tester);
  });

  testWidgets('a sound asked for again while it loads is heard each time', (
    tester,
  ) async {
    for (var i = 0; i < 3; i++) {
      Sounds.crack();
    }
    await settle(tester);
    expect(platform.played.length, 3);
    expect(platform.played.where((p) => !p.$2), isEmpty);
    Sounds.release();
    await settle(tester);
  });

  testWidgets('a sound that could not be loaded is tried again', (
    tester,
  ) async {
    platform.failing = true;
    Sounds.hint();
    // (the plugin says so only when its wait for the sound runs out)
    await tester.pump(AudioPlayer.preparationTimeout);
    await settle(tester);
    expect(platform.played, isEmpty);
    platform.failing = false;
    Sounds.hint();
    await settle(tester);
    expect(platform.played, [('/sounds/hint.wav', true)]);
    expect(tester.takeException(), isNull);
    Sounds.release();
    await settle(tester);
  });
}
