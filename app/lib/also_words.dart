/// Words that can be guessed and are never the answer: of a language, a people or
/// a faith, which the dictionaries write with a capital, so the lists left them
/// out. They are in no pool, so no daily, opening or score changes with them.
library;

const _english = '''
african arab arabic asian aztec british celtic chilean chinese cuban
czech english finnish gaelic german gothic greek hebrew hindu inca
indian iranian iraqi irish israeli italian japanese kenyan korean
kurdish latin malay maori mayan mexican muslim nepali nordic norse
omani persian peruvian qatari russian saudi scottish slavic somali
spanish swedish swiss syrian tamil thai tibetan turkish uzbek yemeni
zulu
''';

/// The words accepted on top of the list of the language [code].
Set<String> alsoAccepted(String code) =>
    code == 'en' ? _english.trim().split(RegExp(r'\s+')).toSet() : const {};
