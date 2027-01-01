import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// What the server keeps for one account.
class Kept {
  int seq = 0, rev = 0;
  final games = <String, (int, Object)>{};
  Object? progress;
}

/// Lexodle's server in memory, with the answers of server/src/index.js.
class FakeServer {
  final accounts = <String, Kept>{};
  final sessions = <String, String>{};
  final asked = <String>[];
  String oldest = '0.0.0';

  /// How long the apps keep what it answered, in minutes by name, when the
  /// page says so (`fresh` in server.json).
  Map<String, int>? fresh;
  bool offline = false, tooOld = false;

  /// The connection goes right after the next signing in.
  bool offlineAfterSignIn = false;

  /// Takes the next progress but loses the answer to it.
  bool losesAnswer = false;

  /// What it answers about the other players, by its route; one that throws a
  /// status and a code refuses (see players_test.dart).
  final others = <String, Object Function(Map<String, dynamic> body)>{};

  /// What the next request of a route waits for before it is answered.
  final waits = <String, Future<void>>{};

  http.Client client() => MockClient((q) async {
    if (offline) throw http.ClientException('no connection');
    if (q.url.path.endsWith('server.json')) {
      return _reply({
        'server': 'https://sync.example',
        'oldest': oldest,
        'fresh': ?fresh,
      });
    }
    asked.add('${q.method} ${q.url.path}');
    if (waits.remove('${q.method} ${q.url.path}') case final wait?) await wait;
    if (q.url.path == '/v1/signin') {
      final token = jsonDecode(q.body)['idToken'] as String;
      final who =
          jsonDecode(utf8.decode(base64Url.decode(token.split('.')[1])))['sub']
              as String;
      final created = !accounts.containsKey(who);
      accounts.putIfAbsent(who, Kept.new);
      final t = 'session${sessions.length}';
      sessions[t] = who;
      if (offlineAfterSignIn) {
        offline = true;
        offlineAfterSignIn = false;
      }
      return _reply({'token': t, 'created': created});
    }
    final bearer = q.headers['authorization']?.substring(7);
    final a = accounts[sessions[bearer]];
    if (a == null) return _reply({'error': 'signed_out'}, 401);
    if (tooOld) return _reply({'error': 'update_needed'}, 426);
    if (others['${q.method} ${q.url.path}'] case final answer?) {
      try {
        return _reply(
          answer(
            q.body.isEmpty
                ? q.url.queryParameters
                : jsonDecode(q.body) as Map<String, dynamic>,
          ),
        );
      } on (int, String) catch (e) {
        return _reply({'error': e.$2}, e.$1);
      }
    }
    switch ('${q.method} ${q.url.path}') {
      case 'POST /v1/signout':
        sessions.remove(bearer);
        return _reply({});
      case 'DELETE /v1/account':
        accounts.remove(sessions[bearer]);
        return _reply({});
      case 'GET /v1/games':
        final after = int.parse(q.url.queryParameters['after']!);
        final all = [
          for (final g in a.games.entries)
            if (g.value.$1 > after) g,
        ]..sort((x, y) => x.value.$1.compareTo(y.value.$1));
        final page = all.take(2).toList(); // (small, so that there are more)
        return _reply({
          'games': [
            for (final g in page) {'id': g.key, 'body': g.value.$2},
          ],
          'next': page.isEmpty ? after : page.last.value.$1,
          'more': all.length > page.length,
        });
      case 'POST /v1/games':
        for (final g in jsonDecode(q.body)['games'] as List) {
          a.games[g['id'] as String] = (++a.seq, g['body'] as Object);
        }
        return _reply({});
      case 'GET /v1/progress':
        return _reply({'rev': a.rev, 'progress': a.progress});
      case 'PUT /v1/progress':
        if (int.parse(q.url.queryParameters['rev']!) != a.rev) {
          return _reply({'error': 'changed'}, 409);
        }
        a
          ..rev += 1
          ..progress = jsonDecode(q.body);
        if (losesAnswer) {
          losesAnswer = false;
          throw http.ClientException('gone');
        }
        return _reply({'rev': a.rev});
    }
    return _reply({'error': 'not_found'}, 404);
  });

  http.Response _reply(Object j, [int status = 200]) =>
      http.Response.bytes(utf8.encode(jsonEncode(j)), status);
}

String idToken(String who) =>
    'a.${base64Url.encode(utf8.encode(jsonEncode({'sub': who, 'email': '$who@example.com'})))}.c';
