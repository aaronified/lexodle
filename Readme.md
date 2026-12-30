<p align="center">
  <img src="app/assets/logo.svg" alt="lexodle logo: three tiles climbing from grey to yellow to green" width="112">
</p>

<h1 align="center">Lexodle</h1>

<p align="center">
  A word game that shows you how well you played.<br>
  19 languages, a daily word, four boards at once, and a score for every guess.
</p>

<p align="center">
  <strong>No accessibility or gameplay feature will ever be behind a paywall. And there will never be any ads.</strong><br>
  The GitHub version is free, customisation included. Only the Play Store app will charge, once, to unlock customisation.
</p>

<p align="center">
  <a href="https://github.com/aaronified/lexodle/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/aaronified/lexodle?sort=semver&label=release&color=blue"></a>
  <a href="https://github.com/aaronified/lexodle/releases/latest"><img alt="Android APK" src="https://img.shields.io/badge/Android-APK-3DDC84?logo=android&logoColor=white"></a>
  <a href="https://github.com/aaronified/lexodle/releases"><img alt="APK downloads" src="https://img.shields.io/github/downloads/aaronified/lexodle/total?label=APK%20downloads&color=3DDC84"></a>
  <a href="https://aaronified.github.io/lexodle/"><img alt="Live demo" src="https://img.shields.io/badge/demo-in%20your%20browser-blue?logo=googlechrome&logoColor=white"></a>
  <img alt="Platforms" src="https://img.shields.io/badge/platforms-Android%20%C2%B7%20Web-lightgrey">
  <a href="https://flutter.dev"><img alt="Built with Flutter" src="https://img.shields.io/badge/built%20with-Flutter-02569B?logo=flutter&logoColor=white"></a>
  <a href="LICENSE"><img alt="License" src="https://img.shields.io/github/license/aaronified/lexodle?color=blue"></a>
</p>

<p align="center">
  <a href="https://github.com/aaronified/lexodle/actions/workflows/pages.yml"><img alt="Demo build" src="https://img.shields.io/github/actions/workflow/status/aaronified/lexodle/pages.yml?label=demo%20build"></a>
  <a href="https://github.com/aaronified/lexodle/actions/workflows/release.yml"><img alt="APK build" src="https://img.shields.io/github/actions/workflow/status/aaronified/lexodle/release.yml?label=APK%20build"></a>
</p>

<p align="center">
  <a href="https://aaronified.github.io/lexodle/"><strong>Try the demo</strong></a> ·
  <a href="https://github.com/aaronified/lexodle/releases/latest"><strong>Get the Android APK</strong></a> ·
  <a href="https://github.com/aaronified/lexodle/wiki">Wiki</a> ·
  <a href="docs/paper">The maths</a>
</p>

<p align="center">
  <img src="docs/screenshots/hero.png" alt="Three phones: a quartet in French with one board solved, a classic daily in play, and the today tab" width="100%">
</p>

---

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/today.png" alt="The today tab: four chosen dailies, each with its mode icon in a square (yellow in progress, green solved, a red icon missed), its state and streak, and one free play button above the tab bar" width="230"></td>
    <td align="center"><img src="docs/screenshots/you.png" alt="The you tab: a profile card and the settings button, the classic streak card with a week of fires, and rows for achievements with the lex balance, friends, mode settings, history, language, solver and diy" width="230"></td>
    <td align="center"><img src="docs/screenshots/words.png" alt="The words tab: saved and collected counts, a list of saved words with notes, and a trophy banner with a bar towards the next trophy" width="230"></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/game.png" alt="A daily in play, with a blank pencilled into the third tile of the next guess, the timer pill and the hint pill above the keyboard" width="230"></td>
    <td align="center"><img src="docs/screenshots/quartet.png" alt="A quartet with one board solved: four boards sharing every guess, split keys on the keyboard where the solved board's played letters turn grey and untried letters stay plain, and the timer pill" width="230"></td>
    <td align="center"><img src="docs/screenshots/hints.png" alt="A game with the hint tray open: three hold-to-buy hint rows with their free-hint prices and a link back to the keyboard" width="230"></td>
  </tr>
</table>


<details>
<summary>More screens</summary>

<table>
  <tr>
    <td align="center"><img src="docs/screenshots/learn-tab.png" alt="The learn tab: the mode slider with its caption (5 letters), how to play, then the training rows: how to master, the opening and guess the best" width="230"></td>
    <td align="center"><img src="docs/screenshots/learn-guide.png" alt="A strategy guide of learn: how to play classic well" width="230"></td>
    <td align="center"><img src="docs/screenshots/history.png" alt="The history: overall numbers, the chart with its three chips in a row, the week it points at, and the playstyle row" width="230"></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/screenshots/achievements.png" alt="The achievements page with the lex pill, recent medals and the list" width="230"></td>
    <td align="center"><img src="docs/screenshots/learn.png" alt="Learn mode: the answer shown and the words that still fit" width="230"></td>
    <td align="center"><img src="docs/screenshots/solver.png" alt="The solver: a guess with its colours, the words left and the next guess" width="230"></td>
  </tr>
</table>

</details>

## What it does

<table>
  <tr>
    <td width="60%">
      <h3>📅 A daily word, in every language</h3>
      Everyone gets the same word on the same date, with no server picking it. Each language has
      its own streak and calendar (back through the months; a tap on a day opens it: as it ended if played, as practice if missed), and the day is checked against the hosting server's clock so
      the device date cannot be wound forward.
      <a href="https://github.com/aaronified/lexodle/wiki/Daily-word">How it works</a>.
    </td>
    <td width="40%"><img src="docs/screenshots/features/game.png" width="100%" alt="A daily in play, with a blank pencilled into the third tile"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%"><img src="docs/screenshots/features/quartet.png" width="100%" alt="A quartet with one board solved: four boards sharing every guess, and on the keyboard the solved board's played letters grey"></td>
    <td width="60%">
      <h3>🔢 Four words at once</h3>
      A quartet plays one guess on four boards, each key split in four. A relay race plays the
      boards one after the other, each starting with every earlier guess applied. Pick the word
      length (4 to 8), the tries and how common the answers are.
      <a href="https://github.com/aaronified/lexodle/wiki/How-to-play">The rules</a>.
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="60%">
      <h3>💡 Lex and hints</h3>
      Lex is the currency of hints. Open the hint tray in any game but mastermind and hold a row to buy a hint: rule
      a letter out, name a letter that is in the word, or place one. A free hint goes first, and
      a hint, once bought, cannot be undone. A game with a hint in it pays no lex, and your streak stays safe. A game played with a hint wears a bulb in the history. Medals
      on achievements pay lex (at least bronze 1, silver 2, gold 3, platinum 5, and more for a level that is rarely reached, up to 20; streaks pay 5, 15, 20 and 25; blind and quartet pay double, relay one and a half), and the chip on the
      achievements page opens what you have earned in total. The balance holds 250 lex; streak lex that
      does not fit is paid as the streak goes on. Classic, lockdown, geography, quartet,
      relay, blind and equations have hints; mastermind does not.
    </td>
    <td width="20%"><img src="docs/screenshots/hints.png" width="100%" alt="The hint tray: a lamp on each of three rows, rule one out, a letter that is in, a letter in its place"></td>
    <td width="20%"><img src="docs/screenshots/lex-dropdown.png" width="100%" alt="The achievements header with the lex chip, opened to the total earned and what each medal pays"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%"><img src="docs/screenshots/words.png" width="100%" alt="My words: the saved list with a note on one word, and the banner counting towards the next trophy"></td>
    <td width="60%">
      <h3>📖 My words</h3>
      The words tab keeps two lists: the words you chose to save, each with a note of your own and a
      copy of its Wiktionary entry that opens offline, and every word you have won, collected like
      trophies. Filter by language, search, sort, and watch the banner count towards the next trophy.
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="60%">
      <h3>🌱 A first game that teaches</h3>
      A new player starts in a guided game, not a lesson: no step counter, one quiet line under the
      board only when it applies, and a hint to try. The tabs open as you play: learn at game 4
      (only a how to play for each open mode until game 24), words after nine games. The rest
      opens one thing at a time too: quartet at game 4, lockdown at 7, relay race at 12, blind at 14,
      equations at 16, mastermind at 19, geography at 22. It can be replayed from the you tab.
    </td>
    <td width="40%"><img src="docs/screenshots/first-game.png" width="100%" alt="The first game mid-play: two coloured guesses, a third being typed, and the coloured keyboard"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%"><img src="docs/screenshots/reminders.png" width="100%" alt="The reminders page: a switch, the dailies it reminds about, two nudge times with their weekdays, and a sample message"></td>
    <td width="60%">
      <h3>⏰ Reminders</h3>
      On the phone app, a nudge when a daily you chose is still waiting (up to two a day, on the
      weekdays you pick), and optionally one notification when the dailies open. It is in the
      settings, and each language has its own reminders. The messages never carry a word.
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%"><img src="docs/screenshots/choose-dailies.png" width="100%" alt="The choose your dailies sheet: the sort tabs, then one row per mode with its icon, its streak and a switch"></td>
    <td width="60%">
      <h3>📅 Your dailies, your choice</h3>
      Every mode has a daily of its own, with its own streak. The choose dailies sheet (from today)
      has a switch for each mode, and a handle to put them in your own order: the ones you add are on today and in your reminders, and a daily
      you drop keeps its streak. Today has one button, free play, and swiping it changes the mode.
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="60%">
      <h3>⚙ Settings</h3>
      One button, top right of every tab and secondary page. The language card, appearance (light,
      dark, black or system theme, high contrast, text size, colour-blind tiles for four kinds of colour
      vision), play (vibrate, sound, reminders, squish past rows), app and data (backup, updates, faster
      openings, the log) and about.
      Each opens at its step of the slow introduction.
    </td>
    <td width="40%"><img src="docs/screenshots/settings.png" width="100%" alt="The settings page: a language card above hairline cards for appearance, play, app and data, and about"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="60%">
      <h3>🎛 Mode settings</h3>
      Free play is yours to change for every mode: the word length and tries, how common the answers
      are, the helper, and each mode's own settings such as hearts. The daily never changes, so it
      is the same for everyone.
    </td>
    <td width="40%"><img src="docs/screenshots/mode-settings.png" width="100%" alt="The mode settings page on one screen: the mode slider, the grid of word lengths and tries with the selected cell ringed, and compact word draw and helper sliders"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="60%">
      <h3>🔒 Lockdown</h3>
      One word and six tries, with hearts: 10, 7, 5, 3 or 1. A letter in the right place locks
      and stays locked, and a word that is not in the list costs a heart, which breaks with a
      rumble and a crack. The last three hearts throb. It has a daily of its own.
      <a href="https://github.com/aaronified/lexodle/wiki/How-to-play">The rules</a>.
    </td>
    <td width="40%"><img src="docs/screenshots/lockdown.png" width="100%" alt="A lockdown game: two letters locked in the next guess, three hearts left and two lost"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%"><img src="docs/screenshots/themed.png" width="100%" alt="A themed game in English: places, each guess with an info dot"></td>
    <td width="60%">
      <h3>🌍 Themed: geography</h3>
      Place names in English only: countries, cities, rivers, mountains, lakes and bays, in their short
      and long forms (<code>indus</code> and Indus River). Only places are valid guesses, the answer is
      drawn by how well known a place is (or from every place), and every guess has an info dot with
      what it is and a link to Wikipedia. At the end of a game the answer shows its Wikipedia extract, a photo and a map with the place marked. More themes are on the way.
      <a href="https://github.com/aaronified/lexodle/wiki/How-to-play">The rules</a>.
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="60%">
      <h3>🔍 Blind</h3>
      A guess shows only how many letters are right and in place, and how many are right elsewhere,
      in every language. Tap a letter of a guess to pencil a colour on it and keep track of what you
      have worked out. The game colours, with a dot, the tiles that the counts settle by themselves, a plain tile carries a dot (grey, wrong place or right place) when its letter is coloured elsewhere, and a red dot marks colours that cannot be true together (a letter grey in one guess and in the wrong place in another, say). Learn mode goes further, colouring every tile the counts force and saying why. Ten tries by default.
      <a href="https://github.com/aaronified/lexodle/wiki/How-to-play">The rules</a> and
      <a href="https://github.com/aaronified/lexodle/wiki/Blind-colouring">the colouring</a>.
    </td>
    <td width="40%"><img src="docs/screenshots/blind.png" width="100%" alt="A blind game in Indonesian: the counts as big as the tiles, colours pencilled on a guess, and a guess with no letter in the word (0 · 0) whose tiles the counts settled, each with a white dot"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%">
      <h3>🔗 Share a puzzle</h3>
      Send any game as a link: the puzzle alone, with its word hashed so the link does not give it away,
      or with your guesses, which opens already played. The link button is in every game and beside every
      past game in the history. Whoever opens a link plays it as practice, and the Android app opens
      these links itself.
    </td>
    <td width="30%"><img src="docs/screenshots/features/share.png" width="100%" alt="The link button of a game, with its two choices, over the result and the word's meaning from Wiktionary"></td>
    <td width="30%"><img src="docs/screenshots/history.png" width="100%" alt="The history: a link button beside each past game"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%"><img src="docs/screenshots/features/languages.png" width="100%" alt="The list of the 17 languages, each with its flag"></td>
    <td width="60%">
      <h3>🌐 Nineteen languages</h3>
      English, Spanish, French, German, Italian, Portuguese, Dutch, Polish, Swedish, Danish,
      Norwegian, Turkish, Romanian, Czech, Indonesian, Hungarian, Catalan, Russian and Ukrainian, each with its own
      word list, keyboard letters, daily, streak and achievements. The app itself speaks all nineteen
      too.
      <a href="https://github.com/aaronified/lexodle/wiki/Languages">The languages</a>.
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="60%">
      <h3>🎯 Every guess is analysed</h3>
      <b>Skill</b> says how many bits the guess was expected to gain, <b>luck</b> how the answer fell,
      and <b>risk</b> how far you leaned on a rare big gain. The review steps
      through your game against the best picks at each point.
      <a href="https://github.com/aaronified/lexodle/wiki/Skill-luck-and-risk">What the numbers mean</a>.
    </td>
    <td width="40%"><img src="docs/screenshots/review.png" width="100%" alt="The review of a game: skill, luck and words left per guess"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%"><img src="docs/screenshots/history.png" width="100%" alt="The overall numbers, a line chart of skill, luck and risk over 50 weeks, and the playstyle card under it"></td>
    <td width="60%">
      <h3>📈 A history that explains your play</h3>
      Your games are kept (up to 10,000), each with its time and a chart over the last 50 days, weeks or months of skill,
      luck and risk, and your playstyle card under it. Practice games (made puzzles and links) are listed as not scored and left out of the averages.
      <a href="https://github.com/aaronified/lexodle/wiki/History-and-playstyles">History</a>.
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="60%">
      <h3>🎭 Six playstyles</h3>
      From analyst to gambler: an early habit (maximiser, eliminator or gambler) and an end habit
      (prober or closer), read from how each guess scored. It moves as you play, and each language, and each single-board mode, has its own.
      <a href="https://github.com/aaronified/lexodle/wiki/History-and-playstyles#playstyles">The six</a>.
    </td>
    <td width="40%"><img src="docs/screenshots/features/playstyle.png" width="100%" alt="The playstyle card: a maverick, its habits, and the six styles, those not yet held behind a dim lock"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%"><img src="docs/screenshots/features/learn.png" width="100%" alt="Learn mode: the answer shown, a guess graded against the best picks, and the words that still fit"></td>
    <td width="60%">
      <h3>🎓 Learn mode</h3>
      The answer is shown. Find the guess that cuts the words left the most; each guess is graded
      against the best, with the reason, and a hint and undo are there when you are stuck. Learn
      more besides: how to master (a game with a hidden word, with every number to hand), the opening (the best first guess, then the best second guess for each colour
      it can show), choose the best of four words in a position, closing (the endgame: which guess
      wins in time), and three words (find a set to play first that tells the answers apart best).
      Learn is always at 5 letters (8 tiles for the equations); progress is kept per language.
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="60%">
      <h3>🧩 A solver for games played elsewhere</h3>
      Type the guesses, tap the colours the other game showed, and get the words left and the next
      guess, with five alternatives and a plot of how each splits the words. It handles every mode, the quartet and the relay race included.
      <a href="https://github.com/aaronified/lexodle/wiki/Solver-and-learn-mode">Solver and learn mode</a>.
    </td>
    <td width="40%"><img src="docs/screenshots/features/solver.png" width="100%" alt="The solver: a guess entered with its colours, the words left, and the recommended next guess"></td>
  </tr>
</table>

<table>
  <tr>
    <td width="40%"><img src="docs/screenshots/features/achievements.png" width="100%" alt="Achievements in English with the lex chip: tiered medals, each with its flag and a bar to the next level"></td>
    <td width="60%">
      <h3>🏅 Achievements, by language</h3>
      206 achievements (809 levels; the one-time ones have a single level) (bronze to platinum), each earned in a language and wearing its flag, with an all-languages
      view and a tower of babel for completing every language; the ones that count
      languages wear theirs. Playstyle, streak and history are kept per language too.
      <a href="https://github.com/aaronified/lexodle/wiki/Languages">Languages</a> ·
      <a href="https://github.com/aaronified/lexodle/wiki/Achievements">Achievements</a>.
    </td>
  </tr>
</table>

<table>
  <tr>
    <td width="100%">
      <h3>➗ Equations and 🎯 Mastermind</h3>
      <b>Equations</b>: find the true equation, whose tiles are digits and signs, with fewer tries than a word
      (7, 5, 4 or 3). <b>Mastermind</b>: the word dodges you, with no limit on guesses in free play (the daily allows six); each guess is scored against
      the words still possible. Both are opened by playing, as the other modes are, and both have a daily. Every mode has its own daily, streak and calendar.
    </td>
  </tr>
</table>

**And also:** sounds, and a win that hops the winning row and throws confetti, a timer in every game, shown in the history, one settings button on every tab, an in-app update check for the Android app, a UPI donation button, blanks you can pencil in, a backup file for everything, system, light, dark and black themes, and nothing
fetched to draw, except a geography answer's photo: fonts, flags and icons are in the app
([offline and privacy](https://github.com/aaronified/lexodle/wiki/Offline-and-privacy)).

## Run it

```
cd app
flutter pub get
flutter test
flutter run -d chrome
```

`flutter build apk` also works; a version tag (`v0.1.0`) makes the [release workflow](.github/workflows/release.yml) build and attach the APK. The [wiki](https://github.com/aaronified/lexodle/wiki) has the file map,
how the [word lists](https://github.com/aaronified/lexodle/wiki/Word-lists) are built, the screenshots and the
deploy ([developing](https://github.com/aaronified/lexodle/wiki/Developing)); the
[paper](docs/paper) has the maths of skill, luck and risk in bits, with its simulations.

## Credits

Words from [wordfreq](https://github.com/rspeer/wordfreq) filtered with Hunspell dictionaries;
meanings, pronunciation, origins and synonyms from the [Wiktionary](https://www.wiktionary.org) of each language (CC BY-SA 4.0; saved copies too) and pronunciation recordings from Wikimedia Commons under their own licences; place names from [GeoNames](https://www.geonames.org/) (CC BY 4.0); Libron, JetBrains Mono
and the other fonts to choose from (SIL OFL 1.1); [Tabler](https://tabler.io/icons)
icons; some sounds from [button-sounds](https://github.com/joshwcomeau/button-sounds) (MIT, Josh Comeau); [Twemoji](https://github.com/jdecked/twemoji) flags; the phone frames of the screenshots are made with [appscreen](https://github.com/yuzu-hub/appscreen) (MIT) and its 3D model of the Samsung Galaxy S25 Ultra by [mistJS](https://sketchfab.com/mistjs) on Sketchfab (CC BY 4.0). Licences are in
[the wiki](https://github.com/aaronified/lexodle/wiki/Word-lists#credits-and-licences) and the code is under [LICENSE](LICENSE).
