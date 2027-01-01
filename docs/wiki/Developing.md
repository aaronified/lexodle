# Developing

The app is in [`app/`](https://github.com/aaronified/lexodle/tree/main/app) (Flutter, Material 3).

```
cd app
flutter pub get
flutter test
flutter run -d chrome
```

`flutter build apk` also works; the `android/` platform is scaffolded (`compileSdk` 37, Java 17;
`app/android/app/build.gradle.kts`). The app is always the four-tab look (today, words, learn and you); there is no switch for an older look.

Packages (`app/pubspec.yaml`): audioplayers (pronunciation and sounds), confetti, file_picker (backups),
flutter_local_notifications, flutter_timezone and timezone (reminders), flutter_svg, html
(Wiktionary pages), http, image_picker (the optional profile photo), ota_update (self-update),
path_provider, share_plus (the system share menu), shared_preferences (storage) and url_launcher.

## File map

| Path | What it is |
| ---- | ---------- |
| `app/lib/logic.dart` | Guess scoring, eligible-word filter, skill, luck and risk in bits, the recommenders, weighted word pick |
| `app/lib/solver.dart`, `multi_solver.dart` | The solver (one board, of words or of equations, and the quartet / relay race) |
| `app/lib/learn_home.dart`, `maths_page.dart`, `spot_lie.dart`, `master_game.dart` | The learn tab: the maths screen, spot the lie and how to master |
| `app/lib/multi_analysis.dart`, `modes.dart` | The maths and the state of duo, the quartet and the relay race |
| `app/lib/rescue.dart`, `given_rows.dart` | Rescue: picking the 3 given words, and drawing them on a board |
| `app/lib/liar.dart`, `liar_page.dart`, `liar_mark.dart` | Liar: the lies, the game and the mark of a tile |
| `app/lib/blitz.dart`, `blitz_page.dart` | Blitz: the clock, the chain and the score, and the run |
| `app/lib/given_rows.dart` | The panel behind the rows a game opens with, such as the last word in blitz |
| `app/lib/row_game.dart` | What the screens of liar and blitz (and their lessons) share: the rows, the typing, the page |
| `app/lib/keyboard.dart`, `guess_input.dart` | The on-screen keyboard and the row a guess is typed into |
| `app/lib/words.dart`, `difficulty.dart` | The per-language word lists, and the difficulty grid |
| `app/lib/daily.dart`, `clock.dart`, `daily_streak.dart` | The daily word, the trusted clock, and the streak card |
| `app/lib/history.dart`, `replay.dart`, `history_page.dart` | The history tables (saved a month at a time), rebuilding a game from them, and the page |
| `app/lib/analysis.dart`, `period_chart.dart` | Adding games up, overall and by week and month, the expected guesses, and the line chart |
| `app/lib/playstyle.dart`, `style_chip.dart` | The six playstyles and how a player is placed in one |
| `app/lib/store.dart`, `achievements_catalogue.dart`, `backup.dart` | Settings, the per-language state; the achievement definitions (a part of `store.dart`); the backup file |
| `app/lib/merge.dart` | The rules for joining what two devices of one player hold, for sync: one fixed ID per finished game, and the joined history, dailies, counts and lex |
| `app/lib/sync.dart`, `app/web/server.json` | Sync for players who sign in: when games and progress are sent and fetched, and the page on the site that says where the server is |
| `app/lib/stay_anonymous.dart` | The one choice of whether others see the name, wherever it is made |
| `app/lib/players.dart`, `players_ui.dart` | The other players: what the server says of friends, leaderboards and versus, results sent to it, and the pages that show it |
| `app/lib/stats.dart`, `stats_ui.dart` | The combined numbers of friends and of everyone: what the server says of them, the playstyles and achievements sent for them, and their tables, bars and charts |
| `app/lib/other_players.dart` | Who a game page shows beside you: friends, whoever sent the link, the players of a versus, everyone |
| `app/lib/versus_table.dart` | The end of a versus: everyone in a list, and the boards of one of them at a time in place of yours |
| `app/lib/versus_game.dart`, `versus_gate.dart`, `live_socket*.dart` | A versus: its words, its page, and the line of a live one, which opens again when lost |
| `app/lib/account.dart`, `google_button.dart`, `google_account.dart`, `web_account_web.dart` | Signing in with Google: the foot of the profile card and its popups, the account picker on Android, and Google's own button on the web |
| `server/` | The server for accounts and sync, a Cloudflare Worker with a D1 database, and its own README |
| `app/lib/achievements_page.dart`, `language_picker.dart` | The achievements page and the flag picker |
| `app/web/about.html`, `privacy.html`, `pages.css` | The site's plain pages about the game and privacy, which Google's sign-in links to |
| `app/assets/words/` | Generated word lists, one file per language; `undrawn/` has the words of each that are guesses and never the answer |
| `app/lib/wiktionary.dart`, `wikt/` | The Wiktionary client, the editions table (one parser per language edition) and the audio links; `word_cache.dart` keeps the entries found on the device for 7 days |
| `app/lib/reminders.dart`, `reminders_page.dart` | Reminders, as local notifications (Android) |
| `app/lib/profile.dart`, `profile_sheet.dart` | The player's name, avatar and optional photo (the photo is not backed up) |
| `app/lib/saved_words.dart`, `word_page.dart`, `words_page.dart` | The personal dictionary: saved words with a copy of their entry |
| `app/lib/lex.dart`, `collection.dart` | The lex balance and the collected words |
| `app/lib/precomputed*.dart`, `opening_disk.dart` | The published openings, and the cache of openings kept on the device |
| `app/lib/update_check.dart`, `update_section.dart`, `auto_backup.dart`, `app_log.dart` | The update check and install, the automatic backups, the log |
| `app/lib/today_page.dart`, `friend_banner.dart`, `you_page.dart`, `first_run/` | The tabs, the banner for friend requests, the settings button, and the first-run flow |
| `app/lib/blind_logic.dart`, `blind_obvious.dart`, `blind_solver.dart` | The blind game's colour rules (what the counts settle, the red dots), its obvious colourings, and the blind guess the solver reasons with |
| `app/lib/master_game.dart`, `master_page.dart`, `guess_page.dart`, `guess_quiz.dart` | How to master (learn): its game and kinds of game, and guess the best (the quiz) |
| `app/lib/solver_hub.dart`, `solver_exclusions.dart`, `split_plot.dart` | The solver page of each mode, the answers it must not know, and the plot of how a guess splits the words |
| `app/lib/own_letters.dart` | The letters each language has beyond a to z, and the words made of them |
| `app/lib/plain_spellings.dart` | The plain spelling each language plays for a borrowed word (`cafe` for `café` in German), and the day it starts |
| `app/lib/packs.dart`, `after_dark_words.dart` | The word packs a game takes its guesses and answers from, and the words of the one for adults (generated by `tools/build_packs.py`) |
| `app/lib/custom_mode.dart`, `custom_words.dart`, `custom_game.dart`, `custom_game_page.dart`, `custom_page.dart` | Custom modes: the rules and what clashes, the words, the engine, the game, and where one is put together |
| `app/lib/retired_words.dart`, `retired_abbreviations.dart`, `swear_words.dart`, `name_words.dart` | The words no daily answers, the abbreviations that are no guesses, the swear words that are neither (these two are generated), and the names that are guesses and never answers |
| `app/lib/root_meaning.dart` | The root word a form stands for, read from its meaning (English only) |
| `app/lib/place_info_view.dart`, `place_map.dart` | The end-of-game place info from English Wikipedia, and the offline locator map |
| `app/lib/tonal.dart`, `ui_kit.dart`, `motion.dart`, `flip_reveal.dart` | The tonal colour ramps, the shared widgets of the look, the animation times, and the tile flips |
| `app/lib/page_column.dart` | The one width of the app: every page, sheet and dialog is in a column at most 480 wide in the middle of the window. `AppPageRoute` and `PageSheetRoute` put a page in it, so a new screen needs nothing; `test/page_column_test.dart` fails for one that is wider |
| `app/lib/page_sheet.dart`, `sheet_language.dart`, `language_switch.dart`, `language_sheet.dart` | The sheets that rise from the bottom, the language the sheet shows, and making a language the one in use |
| `app/lib/celebration.dart`, `confetti.dart`, `sounds.dart` | What the end of a game does (the hop, the confetti, the medal toast), and the sounds |
| `app/assets/sounds/` | The sounds, with their sources and licence (`SOURCES.md`) |
| `app/lib/share_text.dart` | Opens the system share menu (share_plus), e.g. for a made puzzle's link |
| `app/tools/` | Generators for the word lists, themes, geography, equations and icons, the abbreviation lists (`wikt_abbreviations.py` and `build_retired_abbreviations.py`, which write `app/lib/retired_abbreviations.dart`), the swear words (`swears.py`, which writes `app/lib/swear_words.dart`), the words that are guesses and never answers (`build_undrawn.py`, with `keep_words.py`), the glyph check, the donate-QR maker, the sound maker (`synth_sounds.py`), and `live_check.dart` (a live Wiktionary check) |
| `docs/paper/` | The maths of skill, luck and risk in bits, with the simulations |
| `docs/wiki/` | These pages |
| `docs/screenshots/` | The pictures in the README |

`app/tools/live_check.dart` calls the real Wiktionary APIs of several editions (`dart run tools/live_check.dart`); the
unit tests use saved responses and need no network.

## Screenshots

The pictures in the README are taken from the real screens, rendered at phone size in a dark theme
with the app's own fonts and seeded state (a veteran: every tab and mode open, a streak, a playstyle,
many games, and each game's timer reading 1:23), so they can be taken again whenever the interface changes. It is a test that only
runs when asked:

```
cd app
LEXODLE_SCREENSHOTS=1 flutter test test/screenshots_test.dart      # PowerShell: $env:LEXODLE_SCREENSHOTS = 1
```

It writes one raw phone-screen capture per screen to `docs/screenshots/*.png`. Android's status bar (the time 9:30, a
notification dot, wifi, signal, battery) and its gesture handle are drawn on every screen by
`test/support/system_bars.dart`, since appscreen adds neither; the test sets the view's padding to the room they take
(`systemBarTop`, 36, and `systemBarBottom`, 24, logical pixels), so the app lays itself out between them as on a phone.
Their ink is light on a dark page (`dark: false` gives dark ink for the cream light theme). Each capture is then put in a phone
frame with [appscreen](https://github.com/yuzu-hub/appscreen) (MIT; the 3D Samsung Galaxy S25 Ultra model is by
mistJS, CC BY 4.0): serve its folder on port 8765, then run `docs/screenshots/frame/frame.js` (Playwright) on the
captures, `trim.py` on its output, and `hero.py` for `hero.png`. The scripts say how in their first lines.

A test draws every glyph as a box unless it is given the app's
fonts, so the harness loads them from files in the repository (`test/support/fonts.dart`). It reads
nothing from the Flutter SDK, the system or the network, and any test can use it.

## Deploy

The `Deploy web app to GitHub Pages` workflow tests, builds and publishes `app/` on every push to
`main` that touches `app/` or the workflow. It needs Settings → Pages → Source set to *GitHub
Actions*. You can also run it by hand from the Actions tab. The `wiki` workflow publishes
`docs/wiki` to this wiki.

The **CI** workflow (every pull request and push to `main`, or by hand) runs `dart analyze lib
--no-fatal-warnings`, `flutter test` and the paper's `check_tex.py`. CI, the Pages and the Release workflows pin
Flutter 3.47.9 (`FLUTTER_VERSION` in `ci.yml`, `flutter-version` in `pages.yml` and `release.yml`); keep them equal.
The Android and precompute workflows use the newest stable. The Android workflow builds a
debug APK on pull requests and on pushes to `main` that touch `app/`. It and the release build are for
ARM only (`--target-platform android-arm,android-arm64`), and the Gradle file then leaves out the
plugins' x86 libraries too; a local `flutter run` on an x86_64 emulator is not affected. Native
libraries are compressed in the APK (`useLegacyPackaging`), which makes the download smaller. Pages, the release build and the Android debug build take `DAILY_SALT` from
a repository secret.

## Protecting main: the release deploy key

The release workflow pushes one commit to `main` (the version it records after a release). A
ruleset that requires pull requests would refuse it, and the workflow's own token cannot be made a
bypass actor on a personal repository. So that push uses a deploy key, the repository secret
`RELEASE_DEPLOY_KEY`. The tag is still pushed with the Actions token, which no rule on `main`
touches. With no secret set the workflow warns and pushes with the token, which works only while
`main` is unprotected.

Set it up once (PowerShell, in a temporary folder):

```powershell
ssh-keygen -t ed25519 -N '""' -C "lexodle release workflow" -f lexodle-release-key
gh api -X POST repos/aaronified/lexodle/keys -f title="release workflow" -f key="$(Get-Content lexodle-release-key.pub -Raw)" -F read_only=false
Get-Content lexodle-release-key -Raw | gh secret set RELEASE_DEPLOY_KEY --repo aaronified/lexodle
Remove-Item lexodle-release-key, lexodle-release-key.pub
```

Then, in Settings → Rules → Rulesets, make a ruleset for `main` that requires a pull request and
forbids force-push and deletion, and add **Deploy keys** to its bypass list. Create it switched
off, run one release to check the key works (the run's log should not show the "not set" warning),
then switch it on. To undo, delete the key under Settings → Deploy keys.

The push by key starts the workflows that listen to `main` (CI, Pages, Android, and the wiki if
`docs/wiki` changed), as any push there does. The release workflow itself listens to tags, so it does not start again.

## The experiments

The paper's simulations are the Python scripts in `docs/paper/experiments/` (see
`docs/paper/README.md`). Their results are in `docs/paper/experiments/results`, where the paper
reads them. Check the TeX with `python docs/paper/check_tex.py` (the CI `paper` job does).

## The release build does not shrink code

The release build keeps the Android code shrinker (R8) off (`android/app/build.gradle.kts`). With it
on, the release APK lost a method of the `shared_preferences` plugin (`getAll`): every save and
load failed with a `NoSuchMethodError`, which the app swallowed, so no progress survived a restart
(updates and force-stops both looked like data loss). Debug builds do not shrink, so it only showed
in the release APK. `test/release_config_test.dart` fails if the shrinker is turned back on. To turn
it on again, first show with a release build that progress is saved and read after a force-stop.

## The log

Settings has a **log** row, which opens a sheet. The app writes its own steps to a log kept in its private storage
(`files/logs`, apart from the backups, which are pruned by age): each start, what the load found
(keys, games, played, rows skipped), every save that failed or could not be tried because storage
was not available, backups, restores, update checks and installs, recorded games (mode, length,
won or lost; never words or guesses), and errors. A line is `time level tag: message`, level `I`
(happened), `W` (could be wrong) or `E` (failed).

One run holds the newest 4,000 lines. At the next start it moves to a history of the newest 300,000
characters. **view this run** shows the last lines; **export run** and **export all**
save a text file to Downloads (`lexodle-log-run-…txt`, `lexodle-log-all-…txt`; on the web, a
browser download) to send with a problem report. A failed save is counted and shown in the sheet's summary line.

## Precomputed openings

The opening of a game scores every word of a list against every other, which takes seconds on a
phone and about a minute on the web (no worker thread there). The **precompute** workflow
(Actions > precompute > Run workflow, by hand only) works them out ahead for every language and
length, for the three answer weightings (curve, equal, frequency), blind and not; for the equations
(equal weights); and for the places (curve and equal); with the app's own scoring (`app/lib/logic.dart`) and the word lists as they are
at that commit. Its input `lists` limits a run to some languages (or `equations`, `places`); the
lists left out keep their published files. A list that is redone is replaced whole; tick `keep` to
leave its older openings published too, after a change that applies the day it ships, as phones that
have not updated and the reviews of earlier days still ask for them. A later run without it drops them.

It publishes to the **`precomputed`** branch, replaced whole by every run so the history does not
keep tens of megabytes of old copies:

- `openings/<key>.bin`: the gain and risk of every first guess, in the app's own cache format and
  under the key the app looks it up by (a hash of the words, the guesses and the weights, so a
  changed word list simply misses and is worked out on the device). A change of the gain or risk
  maths changes the number the files start with (`_openingMagic`): the published ones are then
  misses too, until the workflow is run again.
- `trees/<key>.json`: the best first guess and the best second guesses after each of the 12
  likeliest replies to it, each as `[word, skill, words left on average, 1 if it could be the answer]`.
- `manifest.json`: every file with its list, length, draw, size, and the total per list.

Luck is not precomputed: it depends on the answer, so it is worked out on the device.

How the app uses them: **on the web** the analysis fetches `openings/<key>.bin` from
`raw.githubusercontent.com/<owner>/<repo>/precomputed/` before scoring when the words times the guesses
reach 4,000,000 (`openingCells` in `app/lib/logic.dart`; 2,000 words against themselves), which
is a minute of work there otherwise, and the opening page fetches the tree. A miss (offline, a changed
list, nothing published) just works it out. **On a phone** settings has a **faster openings** sheet:
it reads `manifest.json`, shows what the language in use, the equations, the places and every list take
(for example "english · download 3.4 MB"), and downloads the ones chosen to the app's own files
(`files/lexodle-precomputed` on Android). The analysis finds them where it would have kept its own
openings, and they are never trimmed with the ten kept last; **remove** deletes them. To run it by
hand: `flutter test tool/precompute_test.dart --timeout none` in `app` (the environment variables
`PRECOMPUTE_OUT`, `PRECOMPUTE_LANGS` and `PRECOMPUTE_LENGTHS` are in the file's header).

### The opening that ships with the app

The openings of the 8-tile equations are slow to score on a device, so two are bundled as
`app/assets/openings/<key>.bin` and read on the phone and the web without a download
(`app/lib/bundled_opening.dart`): the list from 1 January 2027, 18,566 guesses against each other, and
the one of 29 to 31 December 2026, 67,346 (about two minutes on four cores), which games of those days
are still reviewed by. The name is the content key, so after a change to a list, its file is not found
and the opening is scored; `test/bundled_opening_test.dart` then fails. It also fails after a change of
`_openingMagic`. To make the file of the list as it is now again, in `app`:

```sh
PRECOMPUTE_LANGS=equations PRECOMPUTE_LENGTHS=8 flutter test tool/precompute_test.dart --timeout none
rm assets/openings/18566_*.bin
cp build/precomputed/openings/18566_*.bin assets/openings/
```

Change the `18566` to the list's new size. Until 1 January 2027 (IST) the run writes the older list's
file too.
