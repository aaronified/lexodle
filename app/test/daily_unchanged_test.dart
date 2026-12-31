import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/equations.dart';
import 'package:lexodle/geography.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/words.dart';

/// The dailies of the modes there were before duo, liar and blitz, as the
/// version before them drew them (without the build's salt): adding a mode must
/// not move a word of any of them.
const before = {
  'en|classic|2026-10-20': 'knees',
  'en|classic|2026-10-30': 'hobby',
  'en|classic|2026-11-15': 'swans',
  'en|classic|2026-12-30': 'crawl',
  'en|quartet|2026-10-20': 'spurs ankle width booby',
  'en|quartet|2026-10-30': 'stoop femme radar bully',
  'en|quartet|2026-11-15': 'oaths rifle novel crows',
  'en|quartet|2026-12-30': 'adobe might dived natal',
  'en|relay|2026-10-20': 'notch greed quill mamma',
  'en|relay|2026-10-30': 'bleep soggy vivid fauna',
  'en|relay|2026-11-15': 'shiny frame goofy awoke',
  'en|relay|2026-12-30': 'fists equal usual weird',
  'en|lockdown|2026-10-20': 'knees',
  'en|lockdown|2026-10-30': 'curly',
  'en|lockdown|2026-11-15': 'began',
  'en|lockdown|2026-12-30': 'truth',
  'en|themed|2026-10-20': 'zambo',
  'en|themed|2026-10-30': 'quito',
  'en|themed|2026-11-15': 'otaku',
  'en|themed|2026-12-30': 'baron',
  'en|blind|2026-10-20': 'knees',
  'en|blind|2026-10-30': 'punch',
  'en|blind|2026-11-15': 'towns',
  'en|blind|2026-12-30': 'pearl',
  'en|equations|2026-10-20': '16-2*7=2',
  'en|equations|2026-10-30': '594/6=99',
  'en|equations|2026-11-15': '288/6=48',
  'en|equations|2026-12-30': '9*9-0=81',
  'en|mastermind|2026-10-20': '22122',
  'en|mastermind|2026-10-30': '21122',
  'en|mastermind|2026-11-15': '02222',
  'en|mastermind|2026-12-30': '12222',
  'fr|classic|2026-10-20': 'quasi',
  'fr|classic|2026-10-30': 'naine',
  'fr|classic|2026-11-15': 'bâtit',
  'fr|classic|2026-12-30': 'vécut',
  'fr|quartet|2026-10-20': 'vomit large pêché bœufs',
  'fr|quartet|2026-10-30': 'sitôt rayon jugez blâmé',
  'fr|quartet|2026-11-15': 'fixée nuire passa sonde',
  'fr|quartet|2026-12-30': 'orgue pèche laits trait',
  'fr|relay|2026-10-20': 'perdu halal cocon visés',
  'fr|relay|2026-10-30': 'étude kappa vizir cocos',
  'fr|relay|2026-11-15': 'flore baver meufs build',
  'fr|relay|2026-12-30': 'collé glass tubes haché',
  'fr|lockdown|2026-10-20': 'quasi',
  'fr|lockdown|2026-10-30': 'vichy',
  'fr|lockdown|2026-11-15': 'recul',
  'fr|lockdown|2026-12-30': 'voici',
  'fr|blind|2026-10-20': 'quasi',
  'fr|blind|2026-10-30': 'tunes',
  'fr|blind|2026-11-15': 'salle',
  'fr|blind|2026-12-30': 'copte',
  'fr|equations|2026-10-20': '16-2*7=2',
  'fr|equations|2026-10-30': '594/6=99',
  'fr|equations|2026-11-15': '288/6=48',
  'fr|equations|2026-12-30': '9*9-0=81',
  'fr|mastermind|2026-10-20': '02220',
  'fr|mastermind|2026-10-30': '02222',
  'fr|mastermind|2026-11-15': '22221',
  'fr|mastermind|2026-12-30': '22120',
  'pl|classic|2026-10-20': 'morze',
  'pl|classic|2026-10-30': 'oddam',
  'pl|classic|2026-11-15': 'taśmę',
  'pl|classic|2026-12-30': 'bodaj',
  'pl|quartet|2026-10-20': 'pizzy kotku cechę mądrą',
  'pl|quartet|2026-10-30': 'mężem ataki chudy płoną',
  'pl|quartet|2026-11-15': 'ściga hours jasna ustaw',
  'pl|quartet|2026-12-30': 'iskry łóżka hotel badań',
  'pl|relay|2026-10-20': 'mason czuje wśród pętli',
  'pl|relay|2026-10-30': 'górne fotki palca służą',
  'pl|relay|2026-11-15': 'barwę tronu życzą złota',
  'pl|relay|2026-12-30': 'mangi czyjś starć wyspy',
  'pl|lockdown|2026-10-20': 'morze',
  'pl|lockdown|2026-10-30': 'obłęd',
  'pl|lockdown|2026-11-15': 'kocie',
  'pl|lockdown|2026-12-30': 'pytań',
  'pl|blind|2026-10-20': 'morze',
  'pl|blind|2026-10-30': 'uczta',
  'pl|blind|2026-11-15': 'mango',
  'pl|blind|2026-12-30': 'laska',
  'pl|equations|2026-10-20': '16-2*7=2',
  'pl|equations|2026-10-30': '594/6=99',
  'pl|equations|2026-11-15': '288/6=48',
  'pl|equations|2026-12-30': '9*9-0=81',
  'pl|mastermind|2026-10-20': '20222',
  'pl|mastermind|2026-10-30': '22222',
  'pl|mastermind|2026-11-15': '22122',
  'pl|mastermind|2026-12-30': '22202',
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the dailies of the older modes are what they were', () async {
    final langs = await WordBank.languages();
    final banks = <String, WordBank>{};
    for (final MapEntry(key: name, value: words) in before.entries) {
      final [code, modeName, date] = name.split('|');
      final mode = GameMode.standard.byName(modeName);
      final kind = switch (mode) {
        GameMode.equations => 'equations',
        GameMode.themed => 'places',
        _ => 'words',
      };
      final lang = langs.firstWhere((l) => l.code == code);
      final bank = banks['$code $kind'] ??= await switch (kind) {
        'equations' => Equations.load(lang),
        'places' => Geography.load(lang),
        _ => WordBank.load(lang),
      };
      final now = mode.multi
          ? DailyMulti.of(bank, mode, date)!.answers.join(' ')
          : mode == GameMode.mastermind
          ? mastermindDailyReply(
              bank.on(date).answers(5),
              bank.on(date).answers(5).first,
              code,
              date,
              0,
            ).map((Mark m) => m.index).join()
          : Daily.of(bank, date, mode)!.answer;
      expect(now, words, reason: name);
    }
  });

  test('duo, liar and blitz have words of their own', () async {
    final lang = (await WordBank.languages()).firstWhere((l) => l.code == 'en');
    final bank = await WordBank.load(lang);
    const date = '2027-01-10';
    final duo = DailyMulti.of(bank, GameMode.duo, date)!;
    expect(duo.answers.toSet(), hasLength(2));
    expect(duo.tries, 7);
    expect(DailyMulti.of(bank, GameMode.duo, date)!.answers, duo.answers);
    final liar = Daily.of(bank, date, GameMode.liar)!;
    expect(liar.answer, hasLength(5));
    expect(liar.answer, isNot(Daily.of(bank, date)!.answer));
    final run = DailyBlitz.of(bank, date)!.words(40);
    expect(run.toSet(), hasLength(40));
    expect(DailyBlitz.of(bank, date)!.words(40), run);
    for (var i = 1; i < run.length; i++) {
      expect(sharesLetter(run[i - 1], run[i]), isTrue, reason: '$i');
    }
    expect(DailyBlitz.of(bank, '2027-01-11')!.words(5), isNot(run.take(5)));
  });
}
