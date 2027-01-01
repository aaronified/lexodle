// The strings without placeholders are read from a table per language
// (lib/l10n/tables, written by tools/merge_arb.dart) instead of from
// gen-l10n's getters. Every one of them, in every language, must be the text
// gen-l10n gives for the same key, and the strings with placeholders must be
// gen-l10n's own.
import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/l10n/app_localizations.dart';
import 'package:lexodle/l10n/gen/app_messages.dart';
import 'package:lexodle/l10n/tr.dart';

import '../tools/merge_arb.dart';
import 'support/l10n_plain.dart';

void main() {
  test('every language has a table', () {
    expect(uiLangNames.keys.toSet(), arbLangs.toSet());
    expect(
      AppLocalizations.supportedLocales.map((l) => l.languageCode).toSet(),
      arbLangs.toSet(),
    );
  });

  for (final lang in arbLangs) {
    test('$lang: every plain string is the text gen-l10n gives', () {
      final locale = Locale(lang);
      final now = plainNow(lookupAppLocalizations(locale));
      final gen = plainGen(lookupAppMessages(locale));
      expect(now, hasLength(plainKeys.length));
      expect(gen, hasLength(plainKeys.length));
      for (var i = 0; i < plainKeys.length; i++) {
        expect(now[i], gen[i], reason: '$lang ${plainKeys[i]}');
      }
      expect(lookupAppLocalizations(locale).localeName, lang);
    });

    test('$lang: the plain keys are all the keys without placeholders', () {
      final arb = jsonDecode(
        File('$mergedDir/app_$lang.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      final en = jsonDecode(
        File('$mergedDir/app_en.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      final plain = [
        for (final k in en.keys)
          if (!k.startsWith('@') &&
              (en['@$k'] as Map?)?['placeholders'] == null &&
              !(en[k] as String).contains('{'))
            k,
      ];
      expect(plainKeys, plain);
      // and the table is the arb file's text, unchanged
      final now = plainNow(lookupAppLocalizations(Locale(lang)));
      for (var i = 0; i < plainKeys.length; i++) {
        expect(now[i], arb[plainKeys[i]], reason: '$lang ${plainKeys[i]}');
      }
    });
  }

  test('a string with placeholders is gen-l10n\'s own, plural included', () {
    for (final lang in arbLangs) {
      final t = lookupAppLocalizations(Locale(lang));
      final m = lookupAppMessages(Locale(lang));
      for (final n in [0, 1, 2, 5, 21]) {
        expect(t.achWinsDesc(n), m.achWinsDesc(n), reason: '$lang $n');
      }
    }
  });

  test('a language without strings throws, as before', () {
    expect(
      () => lookupAppLocalizations(const Locale('xx')),
      throwsFlutterError,
    );
    expect(AppLocalizations.delegate.isSupported(const Locale('xx')), isFalse);
    expect(AppLocalizations.delegate.isSupported(const Locale('uk')), isTrue);
  });
}
