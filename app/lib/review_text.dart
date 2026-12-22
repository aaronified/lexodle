import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'daily.dart';
import 'l10n/tr.dart';
import 'modes.dart';
import 'wiki_links.dart';

/// The short explanations of the review screens, shared by the single-game and
/// the quartet / relay review so that both read alike. Each is one line; the
/// wiki has the rest, one small link away.

/// How the review screens open a wiki page. Tests set this to catch the page;
/// null means the real launcher.
Future<bool> Function(Uri uri)? wikiOpener;

/// A "learn more" link to [page] for under an explanation.
Widget reviewLink(WikiPage page, {String? label}) => Align(
  alignment: Alignment.centerLeft,
  child: WikiLink(
    page,
    label: label,
    open: (u) => (wikiOpener ?? (x) => launchUrl(x))(u),
  ),
);

/// The name of a measure ('skill', 'luck', 'risk' or 'bits') as it is shown;
/// the id itself stays what colours and keys go by.
String measureName(String which) => switch (which) {
  'skill' => tr.gameSkill,
  'luck' => tr.gameLuck,
  'risk' => tr.gameRisk,
  _ => tr.reviewBits,
};

/// What the words of [mode] are, for a sentence that picks its wording by it.
String thingKind(GameMode mode) => switch (mode) {
  GameMode.equations => 'equations',
  GameMode.themed => 'places',
  _ => 'words',
};

/// Luck as a signed whole number, with a real minus sign: +40, −25, 0.
String signedLuck(double v) {
  final r = v.round();
  return r == 0 ? '0' : (r > 0 ? '+$r' : '−${-r}');
}

/// skill: the guess's expected gain against the best guess's (100).
String skillLine(double skill) => tr.reviewLineSkillN(skill.round());

/// luck: the sign says whether the clues were kinder or harsher than usual.
String luckLine(double luck) {
  final r = luck.round();
  return r == 0
      ? tr.reviewLineLuck0
      : r > 0
      ? tr.reviewLineLuckMore(signedLuck(luck))
      : tr.reviewLineLuckLess(signedLuck(luck));
}

/// risk: how far the guess leaned on a rare big gain.
String riskLine(double? risk) => risk == null
    ? tr.reviewLineRiskNone
    : risk.round() == 0
    ? tr.reviewLineRisk0
    : tr.reviewLineRiskN(risk.round());

/// bits: what the clues gave, against what was expected.
String bitsLine(double gain, double expected) =>
    tr.reviewLineBits(gain.toStringAsFixed(2), expected.toStringAsFixed(2));

String get bitsHelp => tr.reviewBitsHelp;

/// What the table columns mean, in one line each.
List<String> get tableHelp => [
  tr.reviewTableSkill,
  tr.reviewTableLuck,
  tr.reviewTableRisk,
];

/// The last try: nothing is left to learn.
String get lastTryLine => tr.reviewLastTry;

/// How the answer of a game was drawn, which is also the chances the scores
/// weigh the possible words by: the curve (a daily from [dailyCurveFrom], or the
/// setting), the old daily (the 3,000 commonest words, each as likely), every
/// word equally, or by frequency.
enum DrawKind {
  curve,
  oldDaily,
  equal,
  frequency,

  /// The themed wordle: the best known places on a curve, or every place.
  placesCurve,
  placesEqual,

  /// The geography daily from [dailyKnownFrom]: the curve, the well-known
  /// places counted several times over.
  placesKnown,

  /// A made wordle: a word a friend chose, not drawn.
  chosen,

  /// The equations: every equation of the length, equally likely.
  equations,

  /// The mastermind: no word is drawn, each reply is as one of the words still
  /// possible would give.
  dodging,
}

/// The [DrawKind] of a game drawn under [draw]; a daily ([daily] is its date)
/// has its own rule.
DrawKind drawKindOf(
  Draw draw, {
  String daily = '',
  GameMode? mode,
  bool chosen = false,
}) => chosen
    ? DrawKind.chosen
    : mode == GameMode.mastermind
    ? DrawKind.dodging
    : mode == GameMode.equations
    ? DrawKind.equations
    : mode == GameMode.themed
    ? (draw == Draw.equal
          ? DrawKind.placesEqual
          : daily.compareTo(dailyKnownFrom) >= 0
          ? DrawKind.placesKnown
          : DrawKind.placesCurve)
    : daily.isNotEmpty
    ? (dailyUsesCurve(daily) ? DrawKind.curve : DrawKind.oldDaily)
    : switch (draw) {
        Draw.sigmoid => DrawKind.curve,
        Draw.equal => DrawKind.equal,
        Draw.frequency => DrawKind.frequency,
      };

String _thousands(int n) => n.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]},',
);

/// The chances in a few words.
String drawPhrase(DrawKind kind) => switch (kind) {
  DrawKind.curve => tr.reviewDrawCurve,
  DrawKind.oldDaily => tr.reviewDrawOldDaily(_thousands(dailyAnswers)),
  DrawKind.equal => tr.reviewDrawEqual,
  DrawKind.frequency => tr.reviewDrawFrequency,
  DrawKind.placesCurve => tr.reviewDrawPlacesCurve,
  DrawKind.placesKnown => tr.reviewDrawPlacesKnown(dailyKnownTimes),
  DrawKind.placesEqual => tr.reviewDrawPlacesEqual,
  DrawKind.chosen => tr.reviewDrawChosen,
  DrawKind.equations => tr.reviewDrawEquations,
  DrawKind.dodging => tr.reviewDrawDodging,
};

/// The sentence for the skill section: the chances it is worked out under.
String skillDrawLine(DrawKind kind, {bool daily = false}) =>
    tr.reviewSkillDraw(daily ? 'yes' : 'no', drawPhrase(kind));

/// The sentence for the luck section: the same chances.
String luckDrawLine(DrawKind kind, {bool daily = false}) =>
    tr.reviewLuckDraw(daily ? 'yes' : 'no', drawPhrase(kind));

/// For the skill section of a blind game: what its outcomes are.
String get blindLine => tr.reviewBlind;
