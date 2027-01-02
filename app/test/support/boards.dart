/// The leaderboards of today, 7 and 30 days as the server gives them together
/// (`GET /v1/board`): one of today and one of more days, whose rows have their
/// `player` (and `style`) in them.
Map<String, Object?> boards(
  Map<String, Object?>? today,
  Map<String, Object?> days,
) {
  final players = <Object?>[];
  Map<String, Object?>? told(Map<String, Object?>? board) => board == null
      ? null
      : {
          ...board,
          'rows': [
            for (final Map<String, Object?> r in board['rows'] as List)
              () {
                players.add({'player': r['player'], 'style': ?r['style']});
                return {...r, 'who': players.length - 1}
                  ..remove('player')
                  ..remove('style');
              }(),
          ],
        };
  final boards = {'1': told(today), '7': told(days), '30': told(days)};
  return {'players': players, 'boards': boards};
}
