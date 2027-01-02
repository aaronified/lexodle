# Changelog

Each point is a summary line (shown in the app after an update, lowercase, under
80 characters), then indented details (shown here only). The release workflow
takes the `Unreleased` section for the release notes and the app, then renames
it to the version.

## Unreleased

- everyone now sees your name and picture; with no name you are a ghost
  "Stay anonymous" is gone. A name is still optional.
- flicks keep going and slow down: swipers, sheet handles and the end
  screen; touch to stop them
- revealing a squished quartet row takes far less drawing with tile styles
- tile styles take far less drawing while full-size tiles turn
- leaderboards keep you and all friends; results and counts go missing less
- leaderboards of today, 7 and 30 days load together, in one request

## 0.20.2

- duo splits only the letters a board has tried
  A letter not tried yet is a normal key. Once a board has marked it, it splits in two: the left half
  is board 1, the right half board 2. The help and the lesson say so.
- leaderboards, friends and the today tab ask the server far less often
  What the server answered is kept on the device and not asked for again while it is new: today's
  leaderboard for 10 minutes, those of 7 and 30 days for an hour, the today tab's counts and the friends
  for 15 minutes, achievements, playstyles and trends of everyone for 6 hours. Opening a page again, going
  back to a tab or starting the app again asks nothing meanwhile. Today's leaderboard is not asked for
  before the daily is finished. Your own result, a change of your name and a new friend still show at
  once, and versus games are as before. Coming back to the app no longer fetches everything each time.
  The times can be changed from `server.json` on the site. The server reads only the games of the day
  when a game comes in, and works out what everyone adds up to once in a while (after its next deploy).
- 16 learn achievements no lesson can earn are retired; earned ones stay
- duo and quartet no longer lag while the colours are revealed
  The ring round the letter of a split key was blurred again, nine times a letter, at every frame.
  It is now drawn once and kept, and a turning tile is no longer built at each frame. They look and
  move as before.

## 0.20.1

- typing, opening a game and starting the app are a little quicker
- the android app is a smaller download, and is built for arm devices only
  The APK no longer has x86_64 code, and its native libraries are compressed.
- the tools and libraries behind the app are brought up to date
  Flutter 3.50.4, newer packages and Android build tools, and newer versions of the GitHub Actions.
- the cursor, locks and red edges follow the shape of your tile style
  A round, heart or star tile had a rounded square round it. The edge is now made from the tile's own
  drawing, full or squished, and so is the mark of a lie. Plain tiles look as before.

## 0.20.0

- a new learn tab, with the maths behind the game and spot the lie
  Learn shows how to play for every open mode, one screen on bits, skill, luck and risk worked out
  on a real position of your language, and material for classic, blind and liar. Spot the lie is new:
  mark the lie of every row, on boards of 3 to 6 rows that have one answer to reason out. The guides
  and drills of the other modes are gone, with practise a word, choose the best, closing, three
  words, read the clue and the styles lesson. How to master and guess the best now count for the
  learn achievements of classic and blind; the 12 of mastermind are retired (earned ones and their
  lex stay).

- new ways to open tile styles and textures; what you have stays yours
  Textures open early and styles later, many from duo, liar, blitz and rescue. A style or
  texture you had opened or chosen stays open. The 63 learn achievements that only the removed
  drills fed are gone (quartet, relay race, lockdown, equations and geography learn, the learning
  streak, languages learnt and full lesson); lex they paid stays.

- no two tiles of one colour are made quite alike
  Every tile style but split flap and scratch card now differs visibly from tile to tile, in the
  finished face and in the way it arrives: origami has four folds, lamps burn and jars fill in
  their own ways, stars sparkle differently, and so on. Colours, letters and marks are as before.
- custom modes: make your own, to play alone or in a versus
  Three slots under you. Each has a length, the word packs to guess and to find, how the word is
  drawn, and rules on top of one another: two words, four or a relay race, lockdown, liar, blind,
  a word that changes, rescue, and a time limit, a time trial or blitz. A rule that cannot go with
  another says why. A custom game is in no statistics, streak or achievement, and has no hints.
  Friends on an older version see that a custom versus needs a newer one.

- new mode, rescue: a word to find after 3 given ones, with no limit
  A rescue is a classic word that opens with 3 random words already played. Between them they colour
  3 different letters at most. The given words are not your guesses. It opens at game 10, has a
  lesson, achievements and duels, and a daily from 5 January 2027.

- blitz: the board no longer runs under the line about the clock
  The board now ends above it. On a phone too short for all six rows at full size the tiles are a
  little smaller, and on a very small one the board scrolls, the row being typed in view.
- liar: the keys follow the board, and marks that clash show red
  Every row colours the keys, marked or not; a letter the rows disagree on has a key split in two,
  grey on the left and the colour on the right. Two marked rows that cannot both be right get a red
  dot, which never says which of them lies. At the end the lies you caught have a solid edge.
- in blitz, each word starts with the last letter of the one before
  The last word also opens the board as its first row, coloured as a guess would be, and you
  have five guesses after it (six at the first word of a run). It adds no time and is no guess
  of yours. A solved word now adds 18 seconds, down to 4 (it was 25, down to 5), as a word takes
  fewer guesses to find. Free play has it at once, the daily from 5 January. A run you left half
  played, and the runs in your history, stay as they were.
- smoother tile reveals, in every style and texture
  A turning tile now draws most of its new face ahead of time, the analysis of a guess and the
  look-ups wait until the row has turned, the app asks an Android screen for its highest refresh
  rate, and on Android the sounds are held in memory. A game left, or started again, before its
  guesses are analysed is now kept in the history and the statistics; before, it could be lost.

- latin, greek and words like them can be guessed
  Words of a language, a people or a faith that are written with a capital were
  missing from the English list. They can be guessed, and are never the answer.

- every answer is now a word a dictionary has
  From 5 January 2027 misspellings (untill), chat (bruh, sheesh) and words of other languages are
  never the word to find: not in a daily, free play, a versus, a blitz, a mastermind, the learn
  modes, the first game or the lessons. You can still guess them. An answer has to be in a spelling
  dictionary of its language, or be one of about 1,650 words kept by hand that everyone knows and
  the dictionaries miss (gameplay, podcast, pingüino). English loses the most, Russian and
  Ukrainian nothing. A daily changes only on a day that would have had one, but the mastermind
  daily gives other answers in the languages that lose many. Names are out of the first game and
  the lessons too.
- a word you have guessed is refused in liar and learn too
  Liar, its lesson and the games of learn took the same guess again. Now they say "already
  guessed", and it costs nothing, as everywhere else.
- screen readers can open the words on the shelves
  A word on a shelf, collected or saved, was read out as a button but a screen reader could not
  press it. Now it pulls the word out, as a tap does.

## 0.19.1

- once your versus is over, look through everyone's boards
  The end of a versus lists all who played, best first, each with their boards in small: the
  first four and you, and the rest on a tap. Tap one, swipe or use the arrows, and their
  boards stand in place of yours, one player at a time, so it works for ten in a quartet as
  for two in a classic. A button in each line opens the analysis of that player's game, the
  same one as for yours (liar has none). In a live versus you can watch the other go on once
  you are done, letters and all. Until your own game is over, their letters never reach your
  device. For the letters while they still play, both of you need this version.

- the today tab tells you when someone wants to be your friend
  A small banner above your dailies says who, or how many when several ask. Tap it to accept or
  say no in friends. Close it or swipe it away and the request stays in friends; only a new one
  brings a banner back. It shows when you open the app or come back to it, if you are signed in
  and friends are unlocked. Before, a request was only a count on the you tab.

- the first launch asks you to sign in, or to skip it
  If you already play on another device, you land on the today tab with your games, streaks,
  lex, name and icon, with no lessons, in the language you played last. Theme, other settings
  and saved words stay on the other device. New players go on to the language, the theme and
  the first game as before. Skipping says that you can sign in later on the you tab, and is
  not asked again; it works with no connection too.

- a new device keeps the name and icon you gave on another
  Signing in on a device with no name used to send an empty one, which took your name off the
  leaderboards. It now takes the name and icon your account has.

- choose whether to stay anonymous right where you sign in
  "stay anonymous" is right below the sign-in button, and in the question on this device's
  games. It is on until you turn it off, and a choice you made on another device stands
  unless you change it here. With no name you are anonymous too; adding one is optional, and
  the name is the one you give in the app, never Google's. It replaces "show my name on
  leaderboards" in your name and avatar, where it keeps what you had set.

- the leaderboard lets you go anonymous again
  The choice is there when your name shows too. Either way you can close it; it says where to
  find it later: in the you tab, under your name.

- duo has a keyboard of its own, every key in two halves
  Every letter key, tried or not, is two halves with a gap between them: board 1 on the left,
  board 2 on the right, with a bigger letter over them. A letter that is out on
  both boards is one grey key. Once you solve a board its half goes, and the keys are whole
  again for the board that is left. The same in duo's lesson. The quartet's keys stay as they
  were.

- swear words and adult words are out, in every language
  6,303 more words are no longer accepted, drawn, suggested or counted as possible: swear
  words, slurs and sexual words with all their forms, in all 19 languages, and 47 places
  in geography named like one. The list had the words themselves but let forms through
  (plurals, verb forms, compounds). Ordinary words with a second meaning stay. Dailies keep
  their words, except on a day that would have had one of these. Games you already played
  still open as they were. Synonyms under a word leave them out too.

- names of people, places and brands are no longer answers
  From 1 January 2027 a word that is only a name (hamburg, federico, whatsapp) is never the word
  to find: not in a daily, free play, a versus, a blitz, a mastermind or the learn modes. You
  can still guess them. 5,023 words over the languages, picked by hand. A word that is an
  ordinary word too stays (rose, lily, turkey). A daily changes only on a day that would have
  had a name, and geography keeps its places.

- no more equations that multiply or divide by 0
  0×8270=0 is true whatever the other digits are, so there was nothing to work out. From
  1 January 2027 (India) no equation has a 0 next to × or ÷, not as the answer, not as a
  guess, and not inside a longer sum (5+0×83=5). A 0 may still be added, taken away or be
  the result (0+3×4=12, 8−2×4=0). That leaves 206 equations of 6 tiles, 7,595 of 7 and
  18,566 of 8 (476, 11,857 and 67,346 before). The game says so when you type one, and the
  rule is in the mode's introduction and in how to play. Earlier dailies, games and links
  keep their equations.

- the boards scroll and turn over smoothly in every tile style
  A tile in a style or texture was drawn stroke by stroke again at every frame that moved it,
  so a quartet scrolled with up to 240 of them being redrawn. Now a finished tile is drawn
  once and kept as a picture, and nothing about it is worked out again until its letter,
  colour, size or style changes. A letter you type or a row that turns over no longer sets up
  the rest of the boards again either. It helps most in quartet, relay and duo, and every
  other board uses it too. The pictures have a limit, and all but the latest few are let go
  when you leave the boards. Every style and texture looks and moves as it did.

- squished rows keep your tile style or texture
  A squished row was the same flat strip whichever style was on. Each of the 28 styles and
  11 textures now has its own strip, as thin as before and with the letter as big: the
  outline and the two ends carry the style, and the middle stays plain behind the letter.
  Letters keep a contrast of at least 4.5 to 1 in every theme, high contrast and colour
  vision setting. In a quartet of long words there is room for the outline and the material
  only. The colour vision bar and ring no longer touch a wide letter there. Plain tiles
  look as they did.

- on a wide screen everything lines up in one column
  In a browser, on a tablet and on a phone turned sideways, the tab bar, the title bars, the
  sheets and the whole diy page ran from edge to edge while the rest stayed as wide as a
  phone. Every page, bar, sheet, dialog and toast is now in the same column, 480 wide, in the
  middle of the window. Quartet, duo and relay boards were 560 wide there and are 480 too. A
  phone held upright looks as it did.

- saved words go on shelves too, with the filters of the collected ones
  The button beside the sort turns the saved list into shelves, a month to a shelf by the day
  you saved each word, with the same filter by mode as the collected tab. A word is under the
  mode that won it, or the one that missed it when you never won it. A tap pulls a word out
  with all the list shows: its meaning, pronunciation, your note, the language and the day.
  The list itself is as it was; its count now follows the language you pick.

## 0.19.0

- sign in with google to keep your games on every device
  A button on the you tab, in the profile card. Your games, dailies, streaks, achievements,
  playstyles, learn log, collected words and lex are then the same on every device: each
  game goes up as it ends, and comes down when you open the app elsewhere. A daily finished
  on two devices counts once, by the first finish, and one solved on another device opens
  here as it ended. Games already on both are joined, none counted twice. It is a choice:
  without it the app works as before and sends nothing. The server keeps your games and a
  number from Google to recognise you, never your email address, name or photo. Settings and
  saved words stay on the device. You can sign out, clear a shared phone, or delete the
  account and all it holds. When a version gets too old for the server, the app says so once
  a day and offers the update; you can still play.

- friends, versus and leaderboards, once you sign in
  Three rows on the you tab. Friends: add them with a link, by name or by the player ID
  everyone gets, and see each one's day and streak. Once you both finished a daily you see
  how theirs went, a hint they used too. Versus: the same word for all of you, fewest tries
  wins, ties count, no hints. Take up to 7 days with up to 10 players, or play one friend
  live for 5 minutes and watch the colours of their rows come in, never the letters. The
  clock runs on if you close the app, and a lost connection comes back by itself. Blitz and
  mastermind have no versus, and liar no live one. Leaderboards: every language and mode,
  today, 7 days or 30. Your name shows there only if you turn it on; until then you are "a
  player", and still counted.

- the end of a daily shows how friends and everyone did
  "How you compare" now has your place among your friends and among everyone who finished
  the daily, with everyone's numbers as ticks on each line and no names. Friends' boards
  open from the strip under the bar, as those of a shared game do. Signed out, one line
  offers to sign in.

- friends' and everyone's numbers all over the app
  Once you sign in, each daily on the today tab says how many friends finished it and what
  share of today's players did. The end of a daily and the leaderboards add it up: a bar for
  each number of tries, and the averages of your friends and of everyone beside yours. The
  history draws your skill, luck or risk with theirs, by days, weeks or months. The
  playstyle page says who else plays your way, and each level of an achievement how many
  have it. Everyone means who played at least once that day, or in those days. The numbers
  are always combined: an average needs 5 players, or 2 friends, and before you finish a
  daily you see only how many did, not how it went.

- tap a player on a leaderboard to see their playstyle
  Their style, average skill, luck and risk, and their habits, with buttons to add them or
  play a versus. Someone who hides their name stays "a player", with a playstyle and nothing
  that says who they are. A friend's page has their playstyle too.

- russian and ukrainian, words and interface, in cyrillic
  107,600 Russian and 99,364 Ukrainian words of 4 to 8 letters, each language with its own
  ЙЦУКЕН keyboard, dailies, streaks and achievements. In Russian ё counts as е: type
  either. Definitions come from the English Wiktionary for now. The app can be read in
  both languages too. They are drawn in Fira Sans, as Libron has no Cyrillic.

- three new modes: duo, liar and blitz, each with its own daily
  Duo (opens at game 8): two words at once, every guess on both boards, with one try more
  than classic (7 in the daily). Each key is split in two halves, one a board. Liar (game
  15): every row but the winning one shows exactly one false colour. Tap the tile you
  suspect and give it its true colour; the keyboard takes its colours only from the rows
  you marked, the same guess always tells the same lie, and there is no limit on guesses.
  Every lie is told at the end. Blitz (game 20): 90 seconds, word after word, each sharing
  a letter with the one before. A guess that shows something new adds 6 s and a solved
  word 25 s, less with each word solved (1 s and 5 s at the least). A word missed after six
  guesses goes by. The clock waits while tiles turn and while the app is out of sight.
  Each mode has a daily (the same for everyone, blitz one run a day), a streak, a lesson,
  a how to play, its achievements, and its place in today, the history, reminders and the
  backup. The dailies of the older modes are the same words as before. A day of every
  daily solved asks for the new three from 5 January 2027 on; days before that stay.
  Liar and blitz give no skill or luck, and have no hints. Diy has none of the three yet.

- no two tiles look quite alike
  Stitches, dots, ink, seals, folds and grain fall a little differently on each tile,
  and each takes its own cut of its texture. A tile keeps its look when a game is
  reopened. The split flap draws the same parts on every tile.

- a font without all of a language's letters is no longer offered for it
  Libron is used there instead (Fira Sans for Cyrillic), and your choice stays for other languages. The
  font setting says which languages a font lacks. Atkinson Hyperlegible Next is
  off for English, French, Polish and Catalan. Fira Sans and Nunito now carry
  Cyrillic, and Fira Sans Greek.

- borrowed words are played plain: shonen in french, cafe in german
  From 4 January 2027, 141 borrowed words whose accent their language does not have
  come back by their plain spelling, in 13 languages. They had been out of play since
  14 December, as no key types them. Each language's own accents stay, and earlier
  dailies, reviews and replays do not change.

## 0.18.8

- tile styles, textures and letter fonts, unlocked by achievements
  Settings, tiles (under appearance): 28 designs, 11 textures for the plain tile and 7 fonts,
  each design with its own motion and sound. Each design and texture opens with one
  achievement; plain and the fonts are free. In blind, taking a colour off now turns
  the tile and sounds too.

- Libron is the app's font now, with six others to choose in settings
  A chosen font is the whole app's: tiles, keyboard and text. JetBrains Mono is
  one of the choices and draws whatever a font lacks. A choice already made is kept.

- a tile you just unlocked is offered at the end of the game
  "use it" puts it on; otherwise the panel says how far the next one is.

- blind: a tap now colours grey first, then yellow, then green
  Grey is the commonest colour, so it is one tap away. A further tap clears the
  tile.

- the end of a game praises you, gives the word first, and one plain line
  A line under the header praises a win by the tries it took, and takes a loss
  gently. The word, its sound and first meaning stand above the numbers, with
  "more about this word" for the whole entry. Skill, luck and risk are one plain
  line now; a tap opens them, and it stays open next time. Quartet and relay
  list their words above the numbers too.

- word shelves, month stamps, and today's words when you finish
  Words, collected: a button by the sort turns the grid into shelves of spines,
  newest month first, with a mode filter; a tap pulls a word out with its
  meaning. On the you tab, the month shows a stamp for each day, with a legend
  under it. Once every daily is done, a card on top of the today screen lists
  today's words, and a tap on one shows its meaning.

- a streak broken by missed days can be reignited for 100 lex
  Opening a daily after 1 to 3 missed days asks first; cancel, close, back or a tap outside turns it
  down until a streak fails again. Reigniting keeps the count and marks the missed days skipped in
  the streak week and month. Each daily streak (mode and language) is its own. Not offered below
  100 lex, or for a daily played and lost.

## 0.18.7

- wins hop and throw confetti, and the game has sounds
  Tiles click as they turn. A win hops the winning row and throws confetti from both sides, with
  the end panel 0.65 s later (a tap brings it at once). A quartet or relay board
  solved bursts, an achievement pops a toast, and losing, a refused word and a
  hint have their own sounds. The one sound switch turns sounds off, the phone's
  reduced motion setting turns the hop and confetti off.

- Wiktionary lookups are turned away less often
  The app now tells Wikimedia where to reach its makers, as their User-Agent
  policy asks. Clients that do not are limited harder.

- streak lex that does not fit is paid as the streak goes on
  When the balance is full (250 lex), what a daily or win streak level could not
  pay is kept, and paid by the next games that raise that streak, in full or in
  part. It is lost when the streak breaks, and replaced when the same achievement
  pays again. A hinted game pays none of it. It shows as "carried over" with the
  game's medals, and is kept in backups.

## 0.18.6

- equations can use 0 as a number, from 29 december (india time)
  `15+0=15` and `5*0*9=0` are equations now; only a leading zero (`05`, `00`) is not
  allowed. The lists grow from 206, 6371 and 17356 to 476, 11857 and 67346
  equations at 6, 7 and 8 tiles. Days before 29 December 2026 (IST) keep the old
  lists, so past dailies, reviews and replays do not change. The opening of the
  new 8-tile list ships with the app, so the first guess is scored without the wait.

- Quartet and relay race answers have their meanings ready sooner
  A solved board's entry is fetched at once, and a finished game opened again
  fetches all four. Answers go ahead of the words only looked up in case, and a
  Wiktionary rate limit is retried instead of being shown as no entry.

- A quartet or relay scrolls on only after the guess has flipped
  The view waits for the tiles to turn and a moment more before it moves to
  the next row. Typing right away moves it at once.

## 0.18.5

- Large text no longer breaks words or overlaps in German and Hungarian
  Difficulty grids, stepper captions and stat strips reflow instead of breaking
  a word. The puzzle maker's choosers stack and its title takes two lines. The
  dailies sort and the words tabs wrap instead of shrinking or being cut off.

- Screens line up: every tab starts at one height, with the same side margins
  The words tab and the learn tab's first days no longer start lower than the
  others. Sheets and popups share one head, handle and dialog, and none runs
  under the status bar. Dialog buttons show their fill again. Lessons and word
  pages have the same top bar, and the update notice is the app's own toast.
  In long languages the history heading and the streak's labels stay readable.

## 0.18.4

- A quartet no longer scrolls down to the lower boards after a guess
  Where the typed rows do not all fit, the view stays on the upper boards.

- A download of openings goes on when its sheet is closed
  Opening the sheet again shows how far it is. An update also goes on when the
  sheet is closed while its backup is being saved.

- A download now asks to show its progress notification
  Android hides it until notifications are allowed, which was only asked for
  when reminders were turned on.

- The about page says what the app is and why it was made
  Its languages, the lessons and drills of each mode with a link to the learn
  tab, one guess with its maths, and links to the wiki and the paper. The whole
  page scrolls as one and the licence search stays at the top.

## 0.18.3

- A shadow shows where a page scrolls further, above or below

- Settings is redesigned: one page of cards, a language card on top
  The chips at the top are gone. Language, squish, backup, updates, openings,
  log and support open as sheets over the settings, and closing one returns
  there. Every row subtitle is one line.

- Theme is light, dark, black or system
  Black replaces the true black switch, in settings and on the first launch.

- Colour-blind tiles have palettes for four kinds of colour vision
  Deutan and protan (blue and amber), tritan (teal and pink-red) and no colour
  (greys). Swipe between them in settings.

- One language for app and puzzles, or one for each
  A switch in the language sheet links or separates them.

- Squish past rows works in every mode, with a switch for each
  Before, it was one switch for quartet and relay race. In blind, guessed rows
  stay full while the game is on.

- Pinch a board to squish its past rows, spread to open them
  On a computer, Ctrl and the scroll wheel.

- High contrast now strengthens the colours in dark and black too

## 0.18.2

- Risk ignores gains a hair from expected, so a best guess is less often risky
  A gain within 0.05 bits of the expected one counts as neither less nor more.
  Saved games are worked out again with the new rule.

- Equations: the last try counts reorderings that would win too
  Skill, luck and the solver's last pick now use the chance of the guess and all
  its reorderings.

- History averages skip guesses made with one word left in all one-board modes

- Review: the blind gain plot groups replies by the two counts, as the scores do

- Review: a miss with one word left shows skill 0, not 100

- Mastermind that keeps the most words: the review no longer shows luck
  Its replies have no chance in them.

- Learn: best bets for luck are the likeliest to beat their average reply

- A shared puzzle is scored by the same draw as the sender's game
  Links made before this count every word as equally likely.

- Help text on risk 0 and the odds of places now matches what the app does

## 0.18.1

- The app speaks 13 more languages
  Italian, Portuguese, Dutch, Polish, Swedish, Danish, Norwegian, Turkish,
  Romanian, Czech, Indonesian, Hungarian and Catalan, chosen in settings or
  from the phone. Spanish, French and German wording is corrected too.

- History shows a medal's lex as an outline chip, not "paid today"
  A game opened again, its review and the recent medals show the diamond and
  number without fill: nothing is being paid there.

- Review: the bits gained chart explains itself
  The sum is on short lines that no longer wrap, and a key above the chart
  says what each mark and line means.

- A friend's shared game has its own review
  Its button and page are named for the friend, and speak of their guesses
  by name. Nothing of it is saved: no medals, lex, stats or history.

## 0.18.0

- Keyboard: once every letter of the word is found, all the others grey
  Blind games now add up the letters their counts settle, a letter a hint
  told counts too, and so do two greens of one letter.

- A medal that paid nothing shows what it is worth, and why
  The end of a game says how much lex it had already paid today, or that the
  balance is full, instead of only "paid today".

- Quartet: a key is fully grey once no open board has the letter
  A solved board that never tried the letter left a quarter of the key blank.

- The app now speaks español, français and deutsch
  It follows the phone's language, or pick one under app language in the
  settings, apart from the language of the words (#282).

- A shared blind game shows your colours
  When your guesses are in the link, the colours you gave them go too.

- Narrow screens with large text: the title and hint pill are no longer cut
  The header's share button drops its word where the title would not fit. Two
  one-time achievements are renamed: home stretch and rotten luck.

- The solver's greyed language choice is readable
  In geography and equations its words are a solid grey instead of faded.

- What's new now lists the changes in the web app too
  The web build wrote no list, so the row said none came with it. The pages workflow now writes it from CHANGELOG.md as a release does; just after a release it shows that version's points. On the web the sheet is titled "what's new", as the web app can be ahead of the last version (#273).

- Colour-blind: the trend lines differ in style, not only colour
  With the setting on, the trend chart in history draws skill solid, luck dashed and risk dotted, and the legend shows each style beside its name. Lone and picked points are a circle, a square and a diamond; the other points are left off so the style stays clear. Nothing changes with the setting off (#340).

- Mode settings: the note names the modes that share a setting
  The line said "same in other modes: length, tries". It now says which: the length in all word modes, the tries in classic, quartet, relay race and geography, the shared letters in quartet and relay race. Only open modes are named. In quartet and relay race the difficulty grid is a little shorter, so the page still fits a 360 by 640 phone (#330).

- Quartet: the rules explain the "hint" label on a board
  A board number reads "1 · hint": the board a hint would be for. The quartet rules now say so, and that a tap on another number moves it. Relay has no such label, its hints are for the word in play (#314).

- Relay: the rules say old guesses can solve a later word
  Each word opens with every earlier guess played on it, so it can show as solved in an earlier try than the word before. The relay rules and the lesson now say so (#280).

- How to play: hints, lex, the timer and streaks
  The page covered only the colours, the blanks and locks, and the maths. A short section now says when hints open and how to buy one, what lex is, when the timer runs and what a daily streak counts (#303).

- Words on switched-off controls are easier to read
  Sliders that are off, the greyed helper and the caption of a board that waits faded their words with everything else. The words now take a solid grey with at least 3 to 1 contrast in dark and light, and the rest stays faded (#307).

- Geography lesson: the info dot is as easy to tap as in a game
  The lesson drew a small dot that was its own touch area. It now has the game's dot and its 48 wide area, the height of the row (#319).

- Sort pills, stepper arrows and the toast close are easier to tap
  The achievements sort pills, the narrow arrows of the small steppers and the × of a toast now each take 48 by 48 to tap, and look as before (#341).

- The geography daily favours well-known places from 15 January
  For dailies dated 2027-01-15 or later, a well-known place is four times as likely as another read about as much, so an obscure one comes up less often. Earlier dailies keep their places, and free play is unchanged (#318).

- Each achievement has one name everywhere: its own and the medal
  A card could say "first light silver" while the list of levels called silver "regular", and other screens used further names. Every screen now uses the achievement's name with the medal. A card marks the medal of the level it asks for next as "next:", the list of levels shows the medals, and "a to z" sorts by these names (#267, #266).

- Game titles now say "5 letters · 6 tries"
  The bare "5" was unclear. Equations say tiles. Where the bar is narrow, the title takes two lines rather than being cut off (#299).

- The game header: the rules button is an icon, so the date fits
  The rules button said "rules" beside its icon and pushed the date and tries of the title into a cut-off space. It is now the icon alone, still 48 dp to tap and named "rules" for a screen reader (#426).

- Achievements: a medal filter shows that medal's level on each card
  With a medal chosen, a card showed the next level. It now shows the highest level earned of that medal, with its medal, its requirement and the day it was earned (#419).

- Finishing the tour says more modes open as you play
  Someone who finishes the first-run tour now gets the same "more opens as you play" card on today as someone who skips it, so the modes that open later are not a surprise (#415).

- True black stays on when the theme follows the system
  True black is now a setting of its own, used whenever the app is dark, including under "system". The switch works for dark and system, is off limits only under light, and keeps its value when the theme changes (#406).

- Lockdown: a word already refused costs no heart again
  Entering a word the game has refused takes nothing for the rest of that game, and the line still says it is not in the word list. It holds after leaving and resuming, and in the lockdown lesson. A new game starts afresh (#400).

- Once you finish a game sent by link, you can open each sender's board
  The "sent by" strip becomes a switch: "you" and each sender. A tap on a name plays their game back from the guesses in their link, with their result and scores; "you" or back returns. Nothing of theirs is saved or counted. Before you finish, a tap says their boards open later.

- A shared game you have played opens as you finished it
  Opening its link again showed the review. It now shows the finished game with its end sheet, so how you compare and the senders' boards are there. Nothing is scored or saved again.

- A board marks on which try each sender of a game finished
  In a game sent to you by link, a small circle with the sender's initial sits beside the row of the try they finished on (in a quartet or relay race, between the two boards), with a red ring when they did not solve it. Two on a row overlap or become a count. A tap says who and on which try.

- A game sent to you by link shows how you compare with its senders
  Under the scores of a finished game, a line each for tries, skill, luck and risk (no risk for a quartet or relay race) places you and everyone who sent you the game, with your rank. Pills pick who to compare with. Before skill, luck and risk are open, only the tries are shown. A link now also says which tries came after a hint.

- How to master: the keyboard stays on screen as the guesses grow
  The keyboard scrolled away with the guesses, so after a few it was off the screen. It now stays under the guesses, and after each guess the row being typed scrolls into view (#422).

- Choose your dailies: the four sort names fit one row on a small phone
  At 360 wide the sort control cut "my order" to "my orde". The segments take less padding, and a label too wide for its segment now shrinks to fit rather than fade (#427).

- Large text: the enter key stays whole, and the slider grows with it
  At a larger text size the enter key read "ente/r" and the create key of diy "crea/te", and the floating bar of the today page cut "free play" in half. A key label now shrinks to fit its key, and the compact slider bar is at least 48 high and grows with the text size (#408).

- Equations: the mode says tiles, digits and signs, not letters or words
  The equations mode said "need 6 letters", "the word was" and "a letter that is in the word" in its messages, hints and review. It now says tiles, equation, digit or sign. The classic mode is unchanged.

- Game: the board follows the row being typed
  On a phone the last rows could sit under the tries left, the tips and the hint pill, so a guess was typed almost blind. After a guess, a letter or a change in those lines the board now scrolls just enough to show the row, in every mode, the quartet, the relay race and the first game too. Scrolling by hand still works.

- Game: the way back to the keyboard stays on screen with the hints open
  The hint tray was taller than its room on a phone, and "back to the keyboard" was below the screen. The hints now scroll and the link stays at the foot.

- Share: a game is shared only once its scores are worked out
  Shared right after the last guess, the text could carry half-worked-out skill and no risk. Share now says the skill is still being worked out until it is ready.

- Restore preview: achievements are counted in levels, as the file holds them
  The preview of a backup said "achievements" in two ways: the file counted each achievement once, and the save counted the levels of the current language only. Both now count levels over the whole save, every language, so an achievement earned twice is two ("2 levels", "1 level") (#418).

- Mode settings: a quartet and a relay race say the tries they add
  The summary of their tries under the grid now shows the extra tries ("+3 tries" for a quartet, "+4 tries" for a relay race), as the game adds them. Classic shows none (#416).

- Settings: a disabled switch is faded, not like an off one
  The "true black" switch is greyed out unless the theme is dark, and it looked like any switch that is off. Its track and knob are faded now, in both themes (#405).

- diy: the copy and share labels of "your link" stay on one line
  On a phone 360 wide the two buttons of the dialog broke their words as "cop/y" and "sha/re". The labels now keep one line and shrink a little when they must (#409).

- diy: the word being typed scrolls above the keyboard
  On a quartet or a relay race the fourth word could be typed in behind the keyboard. Tapping a word, and each letter typed or erased, now scrolls the word being typed into view above the keyboard. Which word is typed in still changes as it did (#410).

- Links the app cannot open now say why
  A shared link that could not be opened landed on home or the maker with no word about it. It now shows a note once: "that link could not be opened", or "that puzzle is not out yet" for a daily that is not out yet. A page opened from inside the app says nothing (#429).

- Solver: a word has one "left" figure, on its chip and on its card
  The card under the chips averaged over equally likely words, while the chips weigh each word by how often the game picks it, so the same guess read two ways (rates: 252.2 on the chip, 291.0 on the card). Cards and chips now use the weighted figure, in the classic, blind and quartet or relay solvers, with one or two tries left too. Which guesses are recommended, and their order, stay as they were (#421).

- Today: the status of a daily is no longer cut off or split
  On a tile the hint bulb and the streak flame sit on their own line under the state, which now has the card's full width. In the list the state line keeps the bulb and flame together, and the progress reads "2 of 6 tries" (was "tries used"), so it no longer breaks into three lines at 360 wide (#404).

- Today: a missed daily says "streak ended" only when a streak ended
  "streak ended" showed on every missed daily, even one with no streak before it. It now shows only when yesterday's daily of that mode was solved; otherwise a missed daily says just "missed" (#411).

- Today: the count says "solved today", not "done today"
  "1 of 4 dailies solved today" counts only the dailies solved, as before; a missed one is not counted (#403).

- Gateway: "you · learn" and "how to play classic" no longer run together
  On the gateway screen the two parts sat in a row with no space between them. They now sit across the full width, and wrap onto two lines when the phone is too narrow (#428).

- You: how to play classic shows from the first game
  The row "how to play classic" in you was held back until one game was counted, but the screen after the tutorial already tells you to open you and tap it. It now shows with no game played; the learn tab still takes it over once a second mode opens (#414).

- Modes offer: a mode's description wraps to two lines
  The rows of the modes offer cut the descriptions off after one line ("right places lock · b..."). A description now wraps to a second line, and each row is at least its height, with a little padding, so a longer one grows the row (#413).

- First game: skip tutorial no longer says you won
  Skipping the tutorial is not a win any more: the next screen no longer says "you won your first game". The hint line counts the free hints you have left, so it no longer says the first is free once it is used (#412).

- A word saved without its entry no longer says a copy is kept
  Its page and its collected caption say that no meaning was kept yet. The footnote about a copy of the Wiktionary entry only shows when an entry is kept.

- Saved words: removing a word that has a note asks first
  The bookmark used to remove a saved word at once, note and all. Now a word with a note of yours asks "remove it" or "keep it" first; a word without a note is removed at once, as before.

- Achievements: the header says win streak and best run
  The streak and the best in the strip at the top of the achievements count consecutive wins, not the daily streak, so they are named so.

- Achievements: words no longer break in the middle at large text
  At large and huge text a name could print as "firs / t / ligh / t": the count and date now go under the card, the medal under the name where there is no room, and a long word is drawn a little smaller. The log's column headings are as wide as their words, so "times" is whole on every screen.

- Game: the bookmark stays at the right while a word's meaning loads
  While the end sheet was still asking Wiktionary (or had no entry, or could not reach it) the bookmark beside the answer sat in the middle of the row, and jumped to the right when the entry came.

- Game: long press a key to see what the board says of its letter
  In every mode, the quartet, the relay race and the equations too: "wrong place: guess 1, place 4", "not in the word: guess 2", or that it was not guessed yet; a quartet says it board by board. It tells nothing the board does not: no words that fit and no odds. In a blind game it also says how the app worked a colour out from your counts ("guess 2 scored 0 and 0, so none of its letters is in the word"), apart from the tiles you marked yourself. The tip of the gesture shows as an extra once a key has a colour, and a screen reader has it as the long press action of the key (#281).

- Colour-blind tiles: the marks are now on every coloured square, small ones too
  With the setting on, the bar (right place) and the ring (wrong place) are also on the squished strips of a quartet and a relay race (beside the letter, or under a smaller one when the word is long), on each part of a quartet's four-part keys, on the fills of the keys that show a letter's chances, on the counts of a blind game, on the squares of the hints, and on the small squares and legend chips of learn, help and settings. On small tiles the mark is smaller and the letter sits a little higher, so they no longer touch. A fill of a few pixels, for a chance of a few percent, has no room for a mark. Nothing changes with the setting off (#340).

- Game: once a game is over, the top bar says "share" where "rules" was
  The button has an icon and the word, as the rules do, and opens the same sheet as the share of the end sheet, which stays. Both do not fit a phone 360 wide, so the rules give way when the end sheet comes up, in every mode, the quartet and the relay race too. A game with nothing to share (an equation or a mastermind of free play, someone else's game played back) keeps the rules (#300).

- Quartet and relay race: the one-line tips for the hidden gestures, too
  The tip under the tries left of a game of one word now shows under a quartet and a relay race as well: double tap a tile, double tap a right place, swipe the row, drag the space key, hold a hint. It is the same schedule, so a gesture used or a tip put away in one mode rests in all of them (#281).

- The smallest text is now 13 everywhere: captions, notes, charts and tables
  About 190 places still used 9 to 12 (headings of tables, notes under a setting, the labels of the charts, the weekday letters of a streak, the letters of the strips of a quartet). They all take one size now, and a test fails when a smaller one is written. To make room, the review's table and charts, the difficulty grid and the mode settings are set a little closer; the mode settings still fit a 360 by 640 phone without scrolling. On the home page a long line under a mode no longer makes the mode's name small. Letters that are a share of a tiny tile, and text that shrinks to fit its box, can still be smaller (#342).

- Shared games count: a random game or a made puzzle from a link is scored
  A game opened from a link, in every mode, was played for nothing unless it was a daily. A random game someone shared and a puzzle someone made now count in the statistics, the achievements and the lex like any other free game, once on a phone: opened again, or when it was played there already, the link shows how it went. Left half played it comes back as it was; lost to its hearts or its time, or left right after the last guess, it is over and counts once. That it counted is kept with the game's identity, also in a backup, so restoring a backup or losing old history does not let it count again. A puzzle you made yourself is still not scored on your own phone, nor is an old kind of link that shows someone's guesses. Links to equations now open, and a mastermind from a link has no limit of tries, as in free play.

- A shared daily of an earlier day now counts, like any free game
  A link to an earlier day's daily, in every mode, was played for nothing; it now counts in the statistics, the achievements and the lex like any other free game. It is still not that day's daily: no streak, no daily record and no day in the daily log. It is in the history once, keeps its place when left half played, and the link opens how it went when it was played here already.

- Quartet and relay race: double tap the green hints to lock them
  A double tap on a board's strip of green hints puts its letters, and the greens found on that board, in their places in the row being typed and locks them, as in a game of one word. A screen reader has it as the action "lock greens" on the hint.

- Help, lessons and tips say "right place", not the colour of the tile
  With colour-blind tiles the right place is blue, so text that called it green was wrong. The help and its legend, the lessons, the tips, the toasts of a lock ("locked the letters in place"), the lockdown line, the playstyle rules, the reasons of learn mode and the screen reader's action on a hint now say what the tile means, "right place" or "wrong place", whether the setting is on or off. Text about a colour that is a colour everywhere (the lines of a chart) is as before.

- Light theme: a darker yellow for the wrong place, easier to see on cream
  The yellow of tiles and keys, and of what takes its colour (the hint bulb, a daily in progress, the logo's middle tile), went from #C2A028 to #A38510 on the light grounds: 3.20:1 against the cream page (was 2.27:1) and 3.55:1 on the white of high contrast (was 2.51:1), with its dark letter at 5.53:1. The number of lex on its green pill keeps the lighter yellow. The dark and black themes are unchanged.

- Screen readers: each guess, each key and the title are read in words
  A row of a board is one sentence ("guess 1, after: a right place, f not in, t wrong place, e not in, r not in"), the row being typed says its letters, blanks and cursor, a key says what is known of it ("e, not in the word"), delete and blank are named, the title is one heading ("english, classic, daily sat 24 oct") and the tries left are said again when they change. A quartet or a relay race names the board first, and a blind row ends with its counts. In a browser the labels turn on when a screen reader reaches the page's hidden "enable accessibility" button (#343).

- Game: the button of the rules says "rules" beside its icon
  A bare "i" said nothing on a phone, where a tooltip needs a long press (#300).

- Colour-blind tiles: blue and yellow, with a mark on each coloured tile
  A new switch under look, off by default, with a small preview of a guess without and with it. On, the right place is blue instead of green, on every board, key and example that shows it, and yellow stays the wrong place. A tile or key also carries a mark under its letter, a bar for the right place and a ring for the wrong place, so its meaning never rests on the hue. Grey tiles are as before. Kept with the settings and in a backup (#340).

- A double tap on the green hints puts their letters in place and locks them
  The strip of green hints under the board (the small tiles with the letters known to be in their places) now reacts to a double tap like a double tap on the greens of the board: the row being typed gets every green found so far, plus the hint letters in their places, all locked (the other locks go, as with the greens). A single tap does nothing. A screen reader has it as the action "lock greens" on the hint; the strip reads as before.

- Game: a one-line tip under the tries left teaches the hidden gestures
  The gestures (double tap a tile to lock it, double tap a green to lock the greens, swipe the row to clear it, drag the space key to move the cursor, hold a hint to buy it) were taught once and never again where they are used. A single tip line in the accent now sits under the tries left, with "got it" to put it away. A tip comes back only when its gesture was not used, and its tip not dismissed, in the last 10 games (25 once it was shown three times); never more than one tip at once, and two games with no tip between two tips. Long press a key, where it exists, is an optional extra (#281).

- Hints: a ring round the price fills as you hold; short taps say so in the row
  Holding a hint's row now draws a ring round its price pill in the hint's colour, while the row fills as before. A tap too short to buy says "tap too short. are you sure?" in the row's own line instead of a toast that covered the board, and the line above the hints is centred like the text over it (#305).

- Accessibility: clearer grey letters, bigger captions and touch targets
  Grey (absent) letters on tiles and keys are one tone lighter in the dark themes and one darker in the light one, 4.5:1 on their tile (5.36 and 4.82), and one tone more under high contrast (#302). A stepper's chevron at an end is drawn at 3:1 against its box instead of fading out; the hint row out of lex keeps its fade (#307). Captions and the line under each hint row are 13, up from 12 and 11 (#342). The geography "i" is a 24 dp dot in a 32 dp slot, and its touch area runs over the page edge: 48 wide and one row high. The slider and language pill arrows are 48 by 48, the language pill 48 high and 228 wide so "nederlands" stays whole, the settings cog and the words banner's close 48; the dots under a slider are hidden from screen readers (#319, #341).

- Share any finished game from its end sheet, with your name and no squares
  Every daily (classic, quartet, relay race, lockdown, blind, geography, equations, mastermind), every ordinary game and every made puzzle now has a share button beside review on its end sheet. It opens a sheet with your profile name (editable, or left out with "add my name"), a preview of exactly what is sent, and copy or share. The text gives who, the day, the result, the totals and each try's skill, luck and risk (a quartet or relay race: skill and luck, and the try each board was solved on); there is no grid of coloured squares, as friends know each other's openers. The link button in the bar of a finished game is gone: the share sheet replaces it (the history's link button stays) (#284).

- A shared link says who sent it, and the try they finished on
  A link now carries the sender's name (when given), a short id made once per install, the avatar colour and the guesses, disguised so a chat does not show the answer. Whoever opens it sees each sender under the bar of the game: initial in their colour, name and the try they finished on (✕ when not solved). Senders are kept on the phone for 30 days, one per id, not backed up and never logged (#284).

- A shared daily opens as your own today, as a normal game after its day
  A link to today's daily opens your own daily of that mode, scored. A link to an earlier day plays it as an ordinary game: it is not that day's daily (no streak and no daily score) and is listed in the history, with its date (#284).

- A link to a game already played here opens how it went, not a new game
  Opening the same link twice or thrice no longer starts the game again or counts anything again. A game is the same when it is the same daily (language, mode and day) or the same words in the same language, mode, length and tries, whoever sent it and whether it was scored; the link then opens that game as it ended, from the history, with a note that it was played on this phone already (#284).

- Dailies: a second tap while one opens no longer opens it twice
  Opening a daily first asks the server the time when the last answer is over ten minutes old, which can take up to a second and a half. A second tap on the daily in that wait opened the same daily again, under the first, so back on a finished daily showed that daily once more. A daily now opens once however often it is tapped, from today, the old home's daily button and the end sheet's "next daily" (#383).

- Game modes: play alone in the last row; diy is in you > play
  The game modes sheet no longer has a diy button beside play: play is one full-width pink button in every mode. Diy keeps its own row in you > play, shown from game 6 as before, so nothing becomes unreachable, and the sheet has a little more room.

- Solver settings: the length is a slider, not a list
  A correction to the last notes: in the solver settings the length is the dot slider, shortest to longest, and a tap or a drag on its track picks a length. It does not open a list of lengths, as the notes on the solver settings sheet said.

- The solver from learn opens on the mode learn shows
  The solver row in the learn tab now opens the solver on the mode learn is showing (quartet in learn, the quartet solver), not on the free play mode. The solver row in you still opens on the free play mode, and a mode only browsed in learn still never changes the free play mode (#331).

- Tests: the helper line check no longer depends on a random answer
  A test of the full helper drew a random answer, so now and then its line read "1 possible word" (or the game ended on the first guess) and the test failed. It now plays a fixed answer and checks the exact count of possible words.

## 0.17.13

- Game modes: a compact sheet like settings; the solver moves to learn
  The game modes popup is now a sheet attached to the bottom, like settings and mode settings, with the sheet's handle, title and close cross. It takes the compact look of mode settings so it needs less room: the mode is one full-width box with its name, a one-line description ("four at once · +3 tries", "greens lock · lose hearts") and its dots; what the daily always uses is behind the info button in the header, as on mode settings; the dim notes under each control are gone; shared letters is the dot slider with a word on what the stop means; the pool choice is the compact stepper; the difficulty is mode settings' compact matrix, its cells a little shorter; the word draw and the helper (colour logic in blind) sit side by side as two small boxes, the helper greyed where it does not show. Play and diy share one row (mastermind has no diy, as before). It fits a 360 by 640 phone with no scroll in every mode. Learn and the solver leave the popup: learn has its own tab, and the solver is now the last row of train in the learn tab, dimmed with no tap in blind, equations and geography, as it was disabled there before (#379).

- Shared letters and the solver's length take the diy's dot slider
  A number outside the difficulty matrix is now set by the dot slider of the diy page: a hairline track with a dot for each stop, low to high, the chosen part pink and a flat pink thumb. In quartet and relay race the shared letters (0 to 30% in steps of 5) are one on the mode settings page, with the chosen value and a word on what it means ("may share a letter"), and on the game modes popup, where the stop says the same. The solver settings' length is one too, shortest to longest: a tap or a drag on the track picks a length, in place of the list it opened. The difficulty matrix stays as it is. On a narrow line a slider's title now gives way before its value does.

- Diy: the mode settings' look, dot sliders and the game's tile edges
  The diy page keeps its layout. The language box and the board, rules, timer and source boxes take the look of the mode settings' steppers: the flat tonal box with no edge, the caption in the softer ink, the value bold, the material chevrons (dim at an end), and under each swiper's value a dot for each choice, the chosen one pink. Length, tries and hearts become a new slider: a hairline track with a dot for each stop, the chosen part and its dots pink, and a flat 14 px pink thumb with no halo, in the same 28 px row; hearts stays greyed outside lockdown. The tiles keep their size and radius and take the game tile's edges: an empty slot a 1 px line (at half strength in a quartet's words not being typed), a letter a 1.5 px faint edge, the cursor a 2 px ink edge with its glow in place of the pink one, and a word not in the list turns red, letters and edges (#334).

- Languages: "choose languages" shows the flags still to add
  The row that ends every language popup had an empty tile (its plus icon was missing). It now shows up to four flags of the languages not ticked yet, the first four in the switcher order, one flag per language (gb for english, br for portuguese): four in two rows, three as two over one, two side by side, one at full size, and the world icon once every language is ticked. It changes only when a language is ticked or unticked (#335).

- Flags are a little bigger everywhere, drawn as icons
  A flag's size is now its height, as an icon's is, with 2 dp corners, so every flag grows by about 15%: 22 high in the language popup and the chooser, 24 in the first run, 20 on the home bar and achievements, 16 in game headers and pages, 14 on the language pill and the you tab. Flags stay the app's own vector flags; the unused emoji fallback is gone (#335).

- Solver settings: a sheet like the others, with a close cross that shows
  The solver's settings sheet is now built like every other sheet: the page colour, the 22 px title and the close cross (before, its close button drew nothing, because its icon was missing, and its boxes' edges were the sheet's own colour, so they could not be seen). The mode is the standard mode slider, as in history and learn; the language and the length are the compact sliders of mode settings, the language by its name ("english") with its flag. Tapping any of them opens its list of choices, as a tap on the other sliders does: the mode and the length their own lists, the language the language popup. Geography and equations, which are in English only, grey out the language as before (#332).

- Solver: the line under the plot is whole, not cut in half
  "use it, then tap its tiles to see where the game puts you" needs two lines on a phone, and its box was one line high, so the second line was cut. It now has two lines of room, so it is whole, and the plot does not move when it turns into "n words if the game shows this" (#332).

- Web: no reminders row in settings, as the web cannot send them
  The web app cannot schedule notifications, so its settings no longer show a reminders row that opened a sheet saying only "reminders work on the phone app". The play card keeps vibrate, sound and squish past rows. The phone app is unchanged (#275).

- Your name shows its count, 6/16, pink and bold at the 16 cap
  The name field on the "you" sheet now shows how many of its 16 characters are used, in the dim tone under the field at the right. At the cap it reads 16/16 in pink and bold, so it is clear why a 17th letter does not appear. Before, the cap was silent (#325).

- Avatar colours have an edge, pink on the chosen one; the sheet is renamed
  Every avatar colour swatch now has a 1.5 px edge in the line tone, pink on the chosen one, so the stone colour no longer vanishes on the sheet (it was 1.08:1 against cream, 1.14:1 against olive-black). All four colours are still offered and nobody's avatar changes. The sheet is now titled "your name and avatar", as the web app has no photo (#326).

- Log and backup: exports are browser downloads on the web, one line each
  On the web the log exports always failed ("could not save the log to downloads on this device"): they now download the text file through the browser. The web app's backup card loses "save a backup to downloads", which always failed there; "download" (a browser download) and "upload" stay, and the phone app keeps all three. The log buttons read "export run" and "export all", which fit on one line, and "view this run" opens the app's own hairline dialog with the close cross at the top, like every other dialog, instead of a "close" button at the foot (#337).

- Docs: screenshots retaken for 0.17.12
  Every readme screenshot and the hero are retaken from the current app: the learn tab with its caption, mode settings on one screen with the ringed cell and compact sliders, the history and playstyle with chips in a row and locked styles, sliders that wrap, the shorter keyboard, the dates on a daily, and the achievements list. The quartet has one board solved, so its played letters show grey on the keyboard; the blind game has a 0 · 0 guess whose settled tiles carry the white dot; the shared game's word card shows a meaning. The alt text of the learn tab, mode settings, history, choose your dailies, playstyle, quartet, blind and share pictures says what they now show.

- Meanings are kept 7 days: history and the end sheet show them offline
  A Wiktionary entry the app fetched is now kept on the phone for 7 days after it was fetched, not only until the app closes, so the end sheet and the history show a word's meaning again at once, offline too and without asking Wiktionary again. After 7 days it is deleted and fetched again when next wanted. A word Wiktionary has no entry for, and a lookup that failed, are not kept. At most 1,500 entries are kept (the oldest go first), about 1 KB each; they are not in the backup. The web keeps them only while the page is open.

## 0.17.12

- Learn is always at 5 letters, 8 tiles for the equations
  Every learn page (the opening, the styles, practice, the drills, three words, read the clue, how to master and guess the best) now works at 5 letters in every word mode and at 8 tiles for the equations, whatever length free play is set to; free play keeps its own lengths. The line under the learn tab's mode slider now names that length for every mode, not only classic ("... splits the rest best · 5 letters", or "· 8 tiles"). The slider comes first, and the line under it keeps the room of its longest version among the open modes, so the slider and the rows under it no longer move when the mode changes. Learn progress kept at other lengths stays in the log but is not shown (#261).

- Achievements: "learning lengths" is gone, the lex it paid stays
  With learn at one length, the "learning lengths" achievement (two, three, four lengths learnt, every length learnt) is removed. Its progress is dropped when the app starts and when a backup is read; the lex it already paid stays in the balance and the ledger. There are now 206 achievements with 809 levels (#261).

- Learn tab: comes with the second mode; how to play classic is in you
  While classic is the only mode open, there is no learn tab: the "you" tab ends with a "learn" group holding how to play classic, and the screen after the first game says "open you, then tap how to play classic." From the second mode (quartet, at game 4) the learn tab shows how to play every open mode, with no mode slider or caption, so nothing shifts, then a dim "drills for every mode · opens at game 24 · n games to go". From game 24 the page is as before. Veterans and "show everything now" have the tab from the start. The skip card now lists the learn tab at game 4 (#323).

- Mode settings fit one screen, with the chosen cell ringed in pink
  Less text and less space on mode settings, with every control kept. The explanation is one line ("same in other modes: length, tries"). Section names now sit beside their sliders, with the dots under them. Sliders (48 high) and grid cells (26 high) are shorter, and each description is one short line. Quartet and relay race, which have no helper, say so in one line ("helper · classic + lockdown only") instead of showing a greyed slider that does nothing. The difficulty grid gives the unit once in its corner ("tries", "hearts") and puts the number above each level. Its legend shows only what the grid does not ("5 letters · 11,797 words"). The chosen cell gets a 2 px pink ring instead of a small tick, and the legend swatch is that cell's real colour. A long description wraps instead of being cut. Every mode now fits without scrolling on a 360x640 or 360x720 phone. The ring, the swatch and the wrapping also apply in the game modes popup (#329).

- Sliders wrap round: next on the last choice goes back to the first
  Every slider with arrows (the language pill, the mode sliders of learn, history, playstyle, mode settings and today's free play, the words tab's language filters and the achievements medal filter) now goes round at both ends, by arrow and by swipe: next on the last choice shows the first, previous on the first shows the last. No arrow is ever greyed out any more. A slider with one choice still shows no arrows; one with two wraps too. Sort pills, segmented controls and number sliders have no arrows and are unchanged (#264).

- Achievements: a medal filter lists every achievement earned at that medal
  Filtering on bronze, silver, gold or platinum now lists every achievement with a level of that medal earned, even when it has since gone higher, so the list matches the count on the filter (a silver count of 3 lists three). Before, only achievements whose top medal was that one were listed. A medal with none earned says "none earned at this level yet", and a short list keeps the screen's height so the filter does not move (#262).

- History and playstyle: chips in a row, simpler game rows, short rules
  On the history page the skill, luck and risk chips under the plot now sit in a row and wrap, instead of one to a line. A game row is two lines a side: the date and tag over the answer and its earned icons, the result and time ("3/6 · 1:42", without "solved in") over the skill. On the playstyle screen a style you have not been shows a dim lock and "locked" in place of "?" and "???". How a style is read is now short lowercase lines, one idea each, with the same numbers (#328).

- Quartet: a solved board's played letters turn grey
  Once a board is solved, the letters its guesses marked (green, yellow or grey as played) show plain grey on its quarter of the key, the grey of a letter not in the word, so only the boards still to solve show colour. Letters the solved board never tried stay plain on its quarter, deduced or not. This replaces the colours-as-played behaviour of #362. Boards still in play are unchanged.

## 0.17.11

- Today: the promo cards have round corners like every other card
  The "more opens as you play" card and the card for something new on today now use the 12 corner of every card and group on today, words, learn and you, instead of the square corner of the hairline dialogs (#295).

- Sliders with one choice show no dead arrows
  A slider with a single choice (the language pill with one language, the free play bar at games 1 to 3, a filter with one language) no longer shows two greyed arrows that do nothing: the name sits centred in the same width and still opens its list when tapped (#296).

- Today keeps to one column on a wide screen
  On a desktop or wide window, today now sits in the same 480-wide column as words, learn and you, so its rows, language pill and free play bar no longer stretch across the window. The tab bar stays full width (#338).

- Choose your dailies: the four sorts in one row; handles only for my order
  The sheet's sort is now one segmented control (status, my order, name, streak), so every sort is in sight, instead of a slider that showed one at a time. The drag handles show only under "my order", the one sort today follows the order in; under the others the rows get their padding back. The explanation is now one line: "a hidden daily keeps its streak." (#297).

- Words: the language pill says it is a filter
  The language pill on the words tab (my words and collected) has a "language filter" line under the name, and its popup is titled "filter by language", so it no longer reads as the language switcher of the other tabs (#321).

- First run: every mode on one screen, then learn them or skip
  After the first game, one screen names every other mode (its icon, name and line) and says that the choose-dailies button on today picks which dailies you see and in what order. "learn the modes" opens the tour; "skip" asks first ("skip the modes?") and lists the game on which each mode opens. "skip anyway" goes to today, which then shows the card "more opens as you play".

- Mode tour: learn and next stay in one row at the bottom
  Each mode's card sits at the top of the page, so the icon and name do not move from page to page. "learn" and "next" ("finish" on the last page) are in one fixed row at the bottom, and the page dots are stronger: grey, with the current page a pink bar (#263, #290).

- Blind lesson: the first guess shows the dots, and each dot is explained
  The blind lesson's first guess now always gets 0 right, 0 elsewhere: its word is one that shares no letter with the guess, fixed among those at the second guess (one green and one or two yellows for it). So all five tiles are settled with the dot at once. The coach line follows what the board shows: what a dot is (worked out for you, basic sums only) and the settled dot, a later settled tile and why, then each plain-tile dot (grey, yellow, green) the first time it appears, each with an example tile.

- Blind: the dot on a settled tile is black (white in the dark theme)
  The small dot on a tile the counts settled was drawn in the tile's own text colour, faded; it is now black in the light theme and white in the dark one on every tile, in games, the end board, the lesson and Learn mode (where the "i" of a settled tile is drawn the same way). The grey, yellow and green dots on plain tiles keep their colours.

- Quartet: a solved board's keys keep the colours it played
  On the quartet keyboard, a solved board's quarter of each key now shows what its own guesses marked (green, yellow or grey), instead of turning grey on every key marked anywhere. A letter that board never tried stays unmarked, so such a key goes back to a plain outlined key until every board has marked it. The letters on the split keys have a stronger halo (wider, fully opaque outline and a heavier soft shadow), so they read better over yellow, green and grey.

- First run: picking a language closes the folded list
  The chosen language moves to the top and the other languages fold away again.

- First run: the language list folds, so start playing is always in sight
  The first screen shows the chosen language on top and folds the other 16 under one row ("16 more languages") that opens and closes with a tap. "start playing" and "i know how lexodle works" are pinned to the foot of the screen, whatever is open, so there is no scrolling to reach them.

- First game: the colour legend uses the letters of your own guess
  After the first guess, the legend under the board shows each colour your guess got, with your own letters on it ("e right place · a in the word, wrong place · c r n not in the word"), instead of a fixed example that could contradict your row. A colour your guess did not get is left out.

- Wiktionary lookup works again
  The app now names itself (lexodle and its version) when it asks Wikimedia,
  as their policy requires; requests without a name were being refused.

- Relay: the mode icon is an arrow, not a knight
  The relay race's icon is now the filled Tabler arrow (arrow-big-right-lines), in the mode wheel, on today's rows and on the relay wins achievement. The knight stays where it is used for the maverick playstyle and in the profile icon choices.

- First run: a short lex and hints step after your first win
  After "continue" on the first game, one screen says what lex and hints are (grey 10, yellow 25, green 50 lex; the first hint is free; a hinted game pays no lex) and what skill, luck and risk mean, each in a line. The formulas fold under "the maths". Okay goes on to "play it again any time" as before.

- Skipping the tour: Today says what opens as you play
  After "i know how lexodle works", Today shows a "more opens as you play" card listing when lex and hints, the learn tab, achievements, quartet, my words and every mode open. Its "show everything now" switch opens all the tabs and free play modes at once (each new thing still gets its card), and is kept, and saved in backups.

## 0.17.10

- End screen: quartet and relay race match classic; word rows in green or red
  The end screen of a quartet or a relay race now has the classic one's spacing (a gap above and below each rule) and shows each word as a word row the full width of the panel: the board named first ("board 2 · water", "word 2 · water" in a relay race), the bookmark in sight, and a chevron that opens the word's entry (the bookmark was hidden in a fold). On every end screen the word is green when it was found and red when it was missed (it was pink in a one-word game). A one-word loss says "the word was rubel" with one space, not two.

- End screen: the medals fold into one row, so the word stays in sight
  A game can earn five to nine medals, and their list pushed the word below the fold. The end screen of every game (one word, quartet or relay race) now shows them as one row: the lex they paid, how many ("+7 lex · 5 medals") and their icons, with a chevron. A tap opens the list as it was (each row still opens its achievement), and a tap again folds it. It always starts folded.

- Dailies: the end screen has "next daily"
  A daily's end screen had nothing where free play has "replay". It now has "next daily", which opens the first of your dailies not done today, in the order Today lists them (in place of the game, so back goes where you came from). When every other daily is done, or you play classic only, the button is not shown (what to offer then is still to be decided), and a practice day has none.

- Toasts no longer cover the keyboard; close them with × or a drag
  On a screen with a keyboard (a game, a quartet, a relay race, a lesson, learn) a toast sits just above the timer and hint pills, over the tries-left line, or just above the keys where there are no pills, instead of over the space key. Every toast's background is 75% opaque (its text keeps its colour), it has a × close button on its right, and a drag of more than 60 px in any direction dismisses it.

- Equations: the title shows no language flag
  An equation has no language, so the title of an equations game (and of its lesson) shows only the calculator and the length or the date.

- Lockdown: a lost heart is clearly visible; one wording for a wrong word
  A lost heart was a faint outline in the tone of a surface; it now keeps the heart red, as a cracked outline at 75%. A word that is not in the list says "not in the word list. you lose a heart." in the game and in its lesson (the game said only "not in the word list", the lesson "not a word. you lose a heart.").

- Hints: a hinted letter is marked on the keyboard
  In a one-board game (not blind), a yellow hint turns its letter's key yellow and a green hint turns it green, as a guess would. A colour a guess already gave is never made worse: a green key never goes back to yellow.

- Accent keyboards: the space key is balanced and the keys are one height
  The accented letters go beside the space key, the same number on each side (up to 3), and an odd one is tucked into a free place of the letter rows; what does not fit forms one row above, as before. The space key is never wider than before, every key including the space key is 56 px high instead of 58 (the space key was 50), and most accented languages lose a row, so the board shows one more row.

- Achievements: each level name is used by one achievement only
  Some level names were shared by two achievements (quick sum, fast sum, locked in, clean sheet and others), so a name could not tell them apart. The renamed levels keep their tone and their place in the ladder: daily sweep, on track, lucky strike and others. Only the names change, not what earns them.

- Mode settings: says what else a setting changes, and why helper is grey
  The line under the mode said only "shared by classic, quartet ...". It now names what is shared: the word length with every word mode, the tries with classic, quartet, relay race and geography, the shared letters with quartet and relay race. In a mode with no helper, the greyed helper says it is for classic and lockdown.

- Dailies: the change in your own time, and one date format
  The first daily's note and a daily's end screen said the dailies change "at midnight in india"; they now give that instant on the player's own clock ("23:00 your time"). A daily's title and end screen write the date as Today does ("fri 18 dec"), not as 2026-12-18.

- Word entries: try a failed lookup again; the bookmark hint fits
  When Wiktionary cannot be reached, an end screen or a collected word offers "try the lookup again", as a saved word's page does. A collected word whose bookmark is already filled no longer says to tap it to keep a copy: it says the copy is kept and that a tap removes it.

- What's new says so when a build has no list of changes
  Only a release carries the list of changes; the web app is built without it, so the row did nothing. It now says "no list of changes comes with this build", and a list that cannot be read is logged.

- Achievements: the counts say what they count
  A row said "1/4" and "×1" with no words. It now says "1/4 levels", and "done 1×" for how often the top level reached was done.

- Achievements: the log of what you earned is the "achievement log"
  The clock button of achievements and the page it opens were both called "history", like the history page of your games. They are now the achievement log.

- First run asks for a "word language"; language names are lowercase
  The first screen's caption says "word language", since only the word lists change with it. A language's name is lowercase everywhere: the language popup, the languages sheet, home and language mastery wrote it with a capital, as the first screen did not.

- First game: "skip tutorial" and the guess limit
  The button that ends the first game once its lessons are done says "skip tutorial" (it said "that is enough"), and the last coach line says the first game has no guess limit while a real game has one.

- Choose your dailies: says the choice is per language
  The note at the top of the sheet adds that the choice is for the word language in use, and that each language keeps its own dailies.

- Blind help: says which tiles colour and which move the cursor
  How to play in a blind game said both "tap a letter to colour it" and "tap a tile to move the cursor". It now says a tile of a past guess is coloured and a tile of your row moves the cursor.

- Review: the help of skill, luck, risk and bits is lowercase
  The explanations a pill and an info dot of the review open, and the risk line, are lowercase like the rest of the app; the one-letter names (H, N, guess A) keep their capitals. Nothing is reordered.

- Settings: the chip of support and about lights up as you read them
  The short last sections could never scroll up to the head of the page, so the marked chip stayed on log (or support) at the foot. Over the last half screen of scrolling the mark now moves down the page, and at the foot the last section in view is marked.

- A daily reviewed from the history counts the words left as the game did
  A daily's review from the history worked over the free game's word list, not the daily's own (which still holds the words since taken out), so its words left could differ from the review at the end of the game (124 against 122). It now uses the daily's list, and an older quartet or relay daily keeps to its 3,000 words, as the game did.

- A lost daily's end sheet shows streak 0, in the daily's own mode
  The end of a single-board daily showed the classic streak of the language set, whatever the mode, so a lost lockdown, blind, geography, equations or mastermind daily could read streak 1. Every daily now shows the streak of its own language and mode as that day left it: 0 on a loss.

- Typing a whole word past a locked letter no longer shifts the rest along
  A letter typed just as the cursor passes a locked letter (a green in lockdown, or a letter you locked), and the same as it, steps over it, so pudgy typed in full with its p locked stays pudgy instead of becoming ppudg. Typing round the locked letters works as before.

- A quartet end sheet no longer shows two rows called four at once
  The top level of the quartet fastest time is now called four in a trice, so a fast quartet won in six guesses lists it apart from the one-time four at once.

- The solver opens on the free play mode, not on a mode browsed in learn
  Browsing geography in learn used to make the solver open on geography; it now opens on the mode you play (classic until you choose another).

- Browsing a mode in learn no longer changes the free play mode
  The mode pills of learn (and a learn address with a mode in it) choose the mode for learn alone. The streak card, the playstyle, the solver and the free play bar stay on the mode being played; learn goes back to the free play mode whenever one is chosen.

- Docs: the screenshots show Android's status bar and gesture handle
  Every phone screenshot in the readme and the wiki has the status bar and the gesture handle drawn on it, and the app laid out between them, as on a phone.

- A finished board shows where your hints gave a letter
  A bulb sits in the corner of each tile of the winning word a hint gave: yellow for a letter that is in, green for a letter in its place, with a thin white edge and a soft glow. The summary lists each hint bought above the achievements, the letters ruled out as small grey tiles; in a quartet or a relay race each line names its board. A daily opened again shows its hints, and a game with no hint looks as it did.

- Blind games: the finished board keeps the player's own colours
  The end board no longer shows the real colour of every tile: it keeps what the player pencilled or the counts fixed, a tile left plain stays plain, and the winning guess is all green. A pencilled colour that was wrong still has its red edge and soft glow.

- The answer is looked up without naming it
  The answer is no longer looked up while a game is played: only the words the colours still allow are, so the requests show nothing the clues did not (at most ten, in a random order), and the answer's own entry is fetched at the end if it was not among them

- Hint picks no longer depend on the answer
  A bought hint's pick is a random draw kept with the game, no longer a function of the answer

- Log errors record only their type
  The log records only the type of a log read or export error

- Solver: works on the whole list, and stops at a guess of a game in progress
  The solvers no longer leave the answers of games in progress out of their lists, which let a guess with every tile green test whether a word was the answer. They work on the whole list from the colours entered, and a row that is a guess of a game not finished yet stops them until that game is over.

- Half-played games no longer keep the answer in plain
  A game left half played no longer keeps its answer in plain on the device: a free game keeps it hashed, a daily keeps none; older saves are converted when the app opens

- The puzzle link button shows only once the game is over
  The link button of a free game shows once the game is over: its link carried the answer, hashed, during play

- An added answer turns red like any unlisted word
  A friend's word (or an old daily answer) that is not in the word list turns red as it is typed, like any word not in the list, so typing no longer gives it away; it still wins when entered

- After the first game: replay it from learn, how to play classic
  It used to point at a help icon on the you tab, which does not replay the game

- In a mode lesson, got it hides the tip shown; the lesson goes on
  It used to end the whole lesson; got it at the end still finishes it

- Free play replay starts the next game with its timer back at zero
  The timer stayed stopped at the last game's time, in single and four-word games

- Mastermind: no limit in free play, 6 tries in the daily, everywhere
  The tour, the help sheet and choose dailies said no limit for the daily too

- The status line over the boards has no blurry dark glow under it

- Counts read right for one: 1 word saved, 1 word won, a 1 day streak

- Diy is named diy on its page too, not make your own
  Its step in the ladder says make a puzzle and share a link: a diy game has no daily

- The last game line in you: yesterday by the calendar, mastermind tries
  Yesterday is the day before, not 24 hours before, so a change of the clocks does not skip it; a free play mastermind reads solved in 7, not 7/7.

## 0.17.8

- Blind games: at the end the board shows the real colours, and a tile whose pencilled colour was wrong has a red edge and a soft glow

- Lex: the balance is capped at 250; what would go past it is not paid, and a saved balance above it comes down to 250

- Blind games: a tile with no colour carries a small grey, yellow or green dot when its letter is coloured on another tile; the blind lesson and help teach it with the auto-colour rules

- The root word of an answer that is a form of another word ("plural of gove") is fetched from Wiktionary during the game, right after the answer's own entry, so its meaning is there when the game ends

- Docs: wiki page on blind auto-colouring, settings sections, letters of a language, lex; screenshots retaken

- Docs: every screenshot is one phone screen in a Samsung Galaxy S25 Ultra frame (appscreen, credited in the readme), plus a hero image

## 0.17.7

- A doubled letter with every copy grey in a guess is grey on the blind keyboard

- Red dots on blind tiles follow the laws of one letter: grey in one guess and yellow or green in another, or green at a place and grey or yellow there elsewhere; a tile with no colour counts as the colour the logic proves

## 0.17.6

- Typing naive counts as naïve when that is the answer, and the earlier guesses are marked as if it were plain

- From 14 December 2026 the pools hold only words a language's keyboard can type: no daily answer, guess or free-play word has a letter outside its language's own

## 0.17.5

- Streaks pay 5, 15, 20 and 25 lex
  The four levels of every streak (wins in a row, dailies in a row, in every mode) pay 5, 15, 20 and 25 before the mode's multiplier. Once a run reaches the top level it starts again for the achievements, so the levels can be earned again; the streak shown is not touched.
- Lex follows how rare a level is
  A level that real play rarely reaches pays more than its medal (1, 2, 3, 5 at the least, 20 at the most), measured over 330 games: the one-shot and top-tier wins pay the most. Levels the measure has no games for keep the medal's lex.
- Four one-off achievements folded into their tiers
  Mind reader, two to solve, third eye and lightning asked for what a tier already did, only stricter. They are gone. The top tier of mastermind speed, equation speed, blind speed and fastest time now pays 10 lex before its mode's multiplier (20 in blind), as these wins are very lucky. Every other tier pays 1, 2, 3 and 5. What was earned stays paid.
- Locking greens says so when there are none
  A double tap on the guesses with no green found yet now says "no greens to lock" instead of "all greens are locked".
- A finished daily opened again shows its time
  Opening a finished daily from the today page showed time 0:00, here and in the review. It now shows the time the game took, and the time of each step.

## 0.17.4

- Settings: every section has its own chip and card
  Backup, updates, faster openings, log, support and about are separate sections, each a hairline card like look and play, with a chip of its own. The chip row scrolls, fades at the edge that has more, and keeps the marked chip in view.
- Settings: the chip you tap stays marked
  Tapping about marked data, because the short last section cannot reach the top of the page. The chip tapped is marked until you scroll by hand.

## 0.17.3

- The screen stays on while a game is going on (Android)
  It stays on for three minutes after your last move, so thinking about a guess no longer dims it; after that the phone's own timeout applies again. It goes back to normal at once when the game is over or left.
- Downloads go on when you leave the app (Android), and a dropped connection is tried again
  The openings and the update download under a foreground service with a progress notification, so Android no longer stops them when the app is left. A connection that drops (a lookup, the update check, an opening, the update download) is tried again a few seconds before giving up: three tries, the update download three too.

## 0.17.2

- collected words: a lighter bookmark on every tile
  Each tile of the collected grid carried a full button with a tooltip and a listener of its own. A tile has a light bookmark now, and the grid draws about a quarter faster.
- Added: the time a game took is on its end screen (also in the review and the history), and each step of the review shows the time that guess took, in seconds, minutes or hours. Games played before show a dash for the steps.
- Blind games: a colour you set on a tile changes no other tile (it used to spread to the same letter in other rows). A mismatch between tiles is told by the red dot, as before. Games saved earlier open with their colours as they were.
- Fixed: tapping the settings cog again while settings was open stacked another settings page on top; one back now closes it.

## 0.17.1

- Fixed: a game that paid lex was refused when the app was opened again, so it left the history (and a reopened daily showed no achievements). Those games are read again, and the ones already dropped are restored from the copy the app kept.

- Settings now looks like its design: flat hairline cards with hairline-separated rows, a pinned chip bar that follows the scroll, the text size track in the look card, and a preview of squished and full rows. The about, data, play and look chips now scroll to their sections (they did nothing before).

## 0.17.0

- Settings: a new layout with chips to jump to look, play, data and about. New high contrast option (pure ground and text, full-strength edges), a text size (small, normal, large, huge) that applies everywhere, and an option for quartet and relay to keep past rows full size instead of squishing them.

## 0.16.4

- A day opened from the streak that is played back from the history (its save is gone) now shows the achievements and lex it earned, as the saved days do.

## 0.16.3

- Achievement texts: a level that asks for several games now says so up front ("win 5 mastermind games in 4 guesses or fewer", not "win a mastermind game in 4 guesses or fewer 5 times"), and the grammar is fixed ("an equation game", "relay race", "quartet").
- Review: a tap on a guess in the table no longer scrolls the page to the top; it stays where it is (back, next and the arrow keys still start the new guess at the top).
## 0.16.2

- Equations: a guess that is the answer with only what is commutative moved (the numbers of a product or of a sum in another order) wins, when every clue so far allows it. `92×6=552` wins for `6×92=552` if the clues did not tell them apart, so a try is not lost to the other order. Subtraction and division are never swapped. Reviews and replays follow the same rule.
- Update: after cancelling Android's installer the buttons are no longer stuck. While the installer is thought open the update button reads "install again" and opens it again with no new download, and opening the settings clears the stale "Android is installing it" note.
## 0.16.1

- A day played opens from the streak as it ended, whatever its age: finished dailies are now kept (an unfinished one is still forgotten after a week), and a day from before that is played back from the history.
- A blind daily opened again later keeps the colours the player had pencilled on its tiles.
- A tap on a day of the streak (the week or the month) opens it: a day played shows its game as it ended (a day older than a week, its review), and a day missed or left unfinished opens as practice, which counts for no streak, statistics, achievement or lex.
## 0.16.0

- Docs: the achievement counts (211, 817 levels) and the new lex rules are in the readme and the wiki.

- About 35 new achievements: every mode now has luck, skill, risk taking, guess count, win streak, daily streak and time achievements, plus geography streaks, "beat your median" and a hint-free run, and nine hard one-time achievements that pay extra lex. Lex already earned is granted for them from your history.
- Lex: blind and quartet pay double, relay one and a half. A game where a hint was used pays no lex.
- The opening level of several achievements is lower; the platinum level is unchanged and the levels between are evenly spaced, in multiples of 5.
- Every achievement row on the list shows the lex its platinum level pays (a one-time achievement shows what it pays).
- Blind (the game and the dailies): a red dot marks only what the counts and the coloured tiles show at once, as before for a row with too many greens or yellows. A colour that only a long deduction rules out (a grey on a letter that must be yellow) is no longer given away; the player finds it. Learn > master keeps its exact dots.

## 0.15.13

- A tap on an earned achievement in the game summary opens its popup: every level with its medal, what it asks, and the day it was earned.
- A daily opened again after it was played shows what it earned and the lex it paid, as the summary did when it was played (the game row keeps the lex of each level beside it).
- Docs: the readme, the wiki and every screenshot are brought up to 0.15.12 (the screenshot test's history and solver steps follow the current screens).
## 0.15.12

- A yellow hint never repeats what the board shows: when every letter of the word has already been guessed (found, or shown yellow), it is refused for free with "every letter of the word is already known" instead of naming a letter already on the board.
- Mastermind: once the guesses have found every letter of the word, the other keys go grey, as in every other mode.

## 0.15.11

- Lex: an achievement that reaches a higher level the same day now pays the balance (its medal's value less what it already paid that day), instead of nothing.
- The game summary says why an earned achievement paid no lex, in two small dim words where the lex would be: "hint used" or "paid today".

- Blind: the game colours only what one guess's counts settle (with the letters that are out and the greens found) and what the letters together settle. What a guess says is not in a place is no longer carried to the other guesses to colour more tiles; the player colours those, and a red dot still shows a colour that cannot be.
- Lockdown: a word typed that is not in the list is no longer outlined red before enter (the enter costs a heart, and the red gave it away).

## 0.15.10

- Learn > master blind: a long press on a key explains it (how many of the words that fit have the letter in place, elsewhere, or not at all, and why the fill is a chance, not a count). A letter that is not certain never fills its key, so a likely word does not look like a sure one.
- Blind: a tap on a tile passes over a colour the row's counts have no room for (green or yellow already placed as many times as the counts say), so a doubled letter goes straight to grey instead of cycling into a red dot.
- The tries line says "1 try left" on the last try, not "1 tries left" (game, quartet and relay, drill).

- the hints bought never cover the boards, and a board's hints share a row
  The boards leave room under their last row for everything that floats over them, however many hints are bought (the room followed a fixed height before, so a few hints hid the last row). The hints of one board and kind are one row: two greens are one row of five with both letters in place, yellows or greys a row of tiles.

## 0.15.9

- the learn pages keep their game when a popup opens
  A learn page (how to master, the opening, the sequence, guess the best, the styles) was rebuilt from nothing each time a popup opened or closed over it, so how to master lost its game. It keeps its state now.

## 0.15.8

- a hint cannot be undone, and its toast goes with the game
  Buying a hint is final: the toast no longer has an undo and is taken away when the game ends or is left, so it does not stay over the next screen.
- toasts stay a shorter, even time
  Every toast goes through one rule: 1.5 s, and 40 ms more for each letter past 25, never over 3 s (they were 2, 3 and 4 s, and the default 4 s for the saved word and link copied ones). The update toast, which has a link and a close, stays 10 s instead of 15.

- the key popup no longer has a yellow double underline
  The small popup above a pressed key drew its letter with the double underline of a text that has no Material above it. It sits on a Material now and asks for no decoration.

- blind: a letter a guess has twice is coloured copy by copy
  The colours pencilled on the copies of a doubled letter (elden has two e) belong to that row only: what another row says of that letter at that place no longer carries over to them, so one copy can be green and the other grey, as the counts want. A grey copy does not grey the letter on the keyboard.
- blind: the game colours what is obvious for you, and fixes it
  A tile is coloured and dotted when one guess's counts settle it, given the tiles already fixed: a guess with no right letter rules its letters out; a guess whose open tiles are as many as its missing right letters has them all right; one whose right letters are all found greys the rest; a green is the letter at its place in every guess, and a guess with no green left says where its letters are not. With b, l, i out, the m and p of blimp (two right letters, none in place) are yellow; the first e of elden is green and the second grey. What takes several guesses weighed together is left to you. It never looks at the word list, so it cannot give the answer away.
- learn: the blind master game colours all that the counts settle
  In learn, the blind game fixes every tile that can have one colour only, whatever the word (worked out from the counts of all the guesses together), and still shows how the words that fit split on the tiles left open.
- learn: every colour of the blind master game has an i that says why
  A coloured tile carries a small info dot: tap it to read the reason. A tile the counts set says which guesses settle it and how; one you marked says how many of the words that fit agree, or, with a red dot, which of your colours it cannot be true with.
- blind: red dots go on the colours that cannot be true together, at once
  Two greens pencilled in a guess that has one, two letters green at one place, a yellow in a guess with no yellow, a colour that another guess rules out: the tiles that take part in the conflict get the red dot, as soon as it arises and on those tiles only (not on the whole row).
- blind: a green is the letter at its place, in every row
  A green pencilled on a letter shows on every tile of that letter at that place, also on a guess that has the letter twice; the yellow and the grey of a copy of a doubled letter stay on their own tile.
- blind: the keys show what the board shows and what the counts settle
  A key is green or yellow when a tile of its letter is, grey when the counts rule the letter out, and never grey when they put it in the word.

## 0.15.7

- no animation holds the game up: a row turns in under half a second
  A guess turns its tiles in 0.43 s (0.25 s a tile, 0.045 s apart; a long word is still done in 0.45 s) instead of 1.6 s, and nothing waits for it: the next letters are typed while it turns, the keys take their colours tile by tile, a new guess ends the flips still running, and the end panel comes the moment the last tile is round. The rows of a game with several tries really turn now (they did not, and the keys and the panel waited 1.6 s for nothing).
- blind rows show two blank boxes that flip to their counts
  Every row of a blind game has its two greyed boxes from the start; when a guess is made both counts flip like a tile (0.25 s), at once with the first letter, to their number in green and yellow.
- a typed letter pops its tile, and the small moves are quicker
  A letter pops its tile (0.12 s); a refused enter shakes the row for 0.3 s, a broken heart falls in 0.42 s instead of 0.9 s, a quartet row opens in 0.25 s with its colours at once, sheets and pages come in 0.24 s and leave in 0.2 s, and the end panel rises in 0.24 s. Reduced motion shows everything where it ends.
- a letter nobody tried stays a plain key on the quartet keyboard
  A solved board's part is grey only on the keys that were tried; an untried letter (j, f, k) is not greyed at all.
- a solved quartet board keeps its open row in line with the others
  The row at the guess just made is open (blank) on a solved board too, and on a relay board that waits, so the boards line up.

- failed dictionary lookups are tried again while the game goes on
  The answers are looked up in Wiktionary in the background from the start of the game; one that fails (the network, or a request to slow down) is tried again after 4, 12, 30 and 60 seconds, so the entries are ready and kept when the game ends instead of starting to look up then.

## 0.15.6

- guesses flip their tiles over, and a word not in the list goes red
  A guess turns its tiles over one after the other (every tile takes the same time, the last too), then the keys and the end panel follow; in blind the letters flip and the two counts flip in after them, and a tap on a pencilled tile flips it to its next colour. Reduced motion skips the flips. A typed word that is not in the list turns red once every letter is in, and a refused enter shakes the row a little.
- quartet and relay squish the rows other than the one to type
  Only the row being typed is full size; the other rows of a board are thin strips with their colours, so all four boards show at a glance. A row opens when it is its turn and closes when the guess is made.

## 0.15.5

- quartet and relay float their tries and pills over the boards too
  The tries left, the hints bought, the timer and the hint pill float over the foot of the boards of a quartet and a relay race, as in the other modes, with the same shadows. The keyboard stays solid below.

- a solved quartet board is grey on the keyboard
  The part of every key that belongs to a solved board is grey, whether the letter was tried or not, so only the boards still to solve show colour.

## 0.15.4

- a bulb marks the games and dailies played with a hint
  A game played with a hint wears a bulb before its skill in the history, a daily done with one wears it before its flame on the today page, and the day of the streak week gets a bulb badge on its flame. The streak itself is safe, as ever.

- red dots on two greens at one place
  Two different letters pencilled green at the same place of the word each get a red dot (a place has one letter), as a row whose colours exceed its counts does.

## 0.15.3

- locking the greens keeps the letters typed in the open cells
  The double tap on the counts that locks the pencilled greens no longer wipes the letters typed in the other cells of the row.

- swipe left along a blind row to clear its colours
  The swipe that clears the row being typed now also clears the colours pencilled on a submitted blind row (in the game and in the learn page's blind game), except the tiles the counts settled.

- red dots show as soon as a row has more colours than its counts
  A row with more greens or yellows pencilled than its counts say gets the red dots at once, not only when every tile is coloured. Tiles the counts settled (dotted) never get one.

## 0.15.2

- the game screen floats its tries and pills over the boards
  The tries left (plain text with a deep shadow), the timer and the hint pill float over the foot of the boards, each pill with its own shadow, in one transparent field above the keyboard. The boards run on beneath, and the keyboard stays solid.
- achievements: the sort pills fit their words and keep a gap
  The sort pills shrink to their words and sit in the row of the sort label, and a sorted list keeps a gap above it where the section label used to be.
- blind colours only what the counts settle
  The colour logic is gone apart from the dotted tiles the counts settle outright (a letter ruled out, a row with every letter right). Everything else is yours to colour, with no rule stopping a tap. When every tile of a row is coloured but the greens and yellows do not match its counts, its coloured tiles get red dots.
- hints in every mode
  The hint bar shows in blind, equations and lockdown as in classic and quartet (mastermind has no fixed word to hint at).

## 0.15.1

- blind is an eye off, the knight has an eye
  Blind's icon is Tabler's eye off, in place of the magnifier with a question mark (which stays for the read the clue lesson and the detective playstyle). The knight, the icon of the relay race, the maverick playstyle and an avatar, has an eye: a dot in its head.

- mastermind is a brain
  The ghost is the brain everywhere the mode's icon shows: the mode slider, the daily tile, the learn pages and the mastermind wins achievement. The player's default avatar is still the ghost.

- saved words keep the entry of their root word
  A word that is a form of another ("goves: plural of gove") now looks up the root and keeps its entry with the saved word, so the meaning of the root shows under the sense and opens without a connection. Words saved before are filled in the first time they are opened.

- the end screen names the word in the row of its pronunciation
  The "the word was ..." line is gone. The word leads the row of its pronunciation and listen button, and the bookmark that saves it is at the right end of the same row. While the entry loads, or when there is none, the row is the word and the bookmark alone.

- quartet: a key nobody tried is a plain key
  A letter ruled out on one board (because that board's letters were all found) was drawn as a grey quarter, the same grey as a letter you guessed that was absent, so an untried key looked tried. A key now shows only what the guesses marked; the whole key goes grey once every board still in play has ruled the letter out, as in the other modes. A grey hint still shows on the board it was bought for.

- the game summary names the lex an achievement paid
  Each earned achievement row is its icon, its name and the lex it paid (+5), instead of its description. A game with hints, or an achievement already paid that day, shows no number. Before lex is unlocked the row says what the achievement asks, as before.

- classic is a target
  The puzzle piece is a target wherever classic's icon shows: the mode slider, the daily tile, and the how to play row of the learn page (which now wears the icon of the mode it is for).

- the sheets can be dragged by their handle
  The handle at the top of settings, history, achievements and the other sheets now pulls the sheet down: a drag of a third of its height, or a fling, closes it, and a short drag settles it back. The target is the width of the sheet and 44 high, much more than the drawn handle.

## 0.15.0

- you: the player is the hero of the page
  A large avatar with the name and "113 games · since 2026-09-02", on a card of its own, replaces the player chip. The streak card carries the numbers of the mode on show (streak, best, won, skill) above the week. The rows say something: achievements shows its medals (7 bronze · 2 silver · 1 gold), history the last game, the playstyle is a row of its own, languages shows the ticked flags, and mode settings just says it is for free play.

- reminders are per language
  Each language has its own reminders: on or off, the time the dailies open, the nudge times and days. While the reminders sheet is open, the pill in the top bar picks the language you are editing, and a notification names only that language's dailies. The reminders you had become those of the language you were using.

- history, achievements and the playstyle take the top bar's language pill
  While one of these sheets is open, the pill in the top bar is its language choice: it has an all stop, and all is where it starts. The sheets no longer carry a language slider of their own, and choosing a language there does not change the language of the app. History and the playstyle can now be read for all languages together.

- settings, mode settings, history, achievements, reminders, what's new and about open as sheets from the bottom
  Each rises to just below the top bar, which stays on show and live (the language pill and the cog work while a sheet is open), and has its own top bar with the title and a close button. Reminders, what's new and about open on top of settings as sheets of their own. What the daily always uses is no longer a list on the mode settings page: one info button in its top bar opens it as a sheet.

- the language slider is the top bar
  The title row is gone from today, words, learn and you: a small round pill with the language's full name takes its place, as wide as the longest name the app shows, with the settings cog at its right. The top bar has no background: the pill and the cog float on shadows, and a strong shadow from the top edge of the screen darkens what scrolls under them. Words puts its tabs under the bar and the sort button beside the search field; you moves the player chip into the page; today shows the date on the "your dailies" line, and its free play strip floats over the list with no background.

- frosted tab bar
  The bottom tab bar is frosted glass, and the pages scroll under it.

## 0.14.4

- quartet: keys no board has marked are outlined
  A key greyed on one board only was drawn as a filled key, so it looked tried. It is outlined like any untried key, and filled only once every board has marked it.

- words: no back arrow on the tab
  The arrow showed when any screen lay under the tab. It shows only when words is opened as a screen of its own.

- today: all done at the foot of the list, free play in the slider
  The all done line is the last row of the scrolled area. The slider says free play under every mode, and floats on a soft shadow, like its play button. Dialogs, sheets, menus and the key popups have a deeper shadow too.

## 0.14.3

- words: the lists scroll smoothly
  Both lists built every row at once, however long: the collected grid was drawn whole, and with the all stop that was every word of every language. The rows are built as they scroll into view now.

- abbreviations and respellings are no guesses and no free play answers
  The words the English Wiktionary shows as nothing but an abbreviation, an initialism or an acronym (1,044 in all 17 languages: intnl, accts, https, mtdna, the Italian alcun and allor, the German hasts and wills, and so on), the English words spelt as they are said (gonna, wanna, kinda, comin, goin and the rest) and the typo rythm are taken out of the words you can guess and of the words free play and the learn pages draw. Words that are shortenings of a longer word and words in their own right, such as condo, corgi, queso and minke, stay. The dailies keep drawing from the whole list, so the word of a day does not change, and that day's word is always a guess.

## 0.14.2

- dailies: abbreviations and respellings are never the answer from 27 nov
  intnl was in the pool, with accts, apprx, instr, mtdna, https, rythm and the stretched sounds of chat (whyyy, grrrr, mmhmm), and so were words spelt as they are said (gonna, wanna, gotta, kinda, sorta, outta, dunno, gimme, lemme and a few more). Beyond those, in every language, the five-letter words the English Wiktionary shows as nothing but an abbreviation, an initialism or an acronym (427 of them: 152 English, 142 Italian, 39 Portuguese, 27 French, 25 German and so on) are never the answer either. A word that is only partly an abbreviation (Indonesian buku, one sense in ten) is kept. They stay valid guesses, and earlier days keep their word.

- once every letter is found, the other keys go grey, in every mode
  When the letters found (green or yellow, counting a repeated letter as often as one guess showed it) make up the whole word, no other letter can be in it, so their keys turn grey on the classic, lockdown, equations, quartet and relay boards (the blind game already did). On a quartet each board greys its own quarter of a key.

- words: the collected list has an all stop too
  Like the saved list, the collected one can show every language at once: the words of each language one after another, with the flag of its language on each tile. The count line says how many words were won and how many are saved.

- today: the tiles keep their room
  The tiles of the dailies were squeezed to fit the screen and clipped their state line. They keep at least 128 px now, and the list scrolls when there are many. The free play strip shows the mode's name under a free play label instead of a clipped one-line text.

## 0.14.1

- a language switcher on today and learn, and several languages in you
  The language slider of the words page is now on today and learn too. In you, the language row is now languages: tick the ones you play and they are the stops of every language slider (at least one stays ticked). Tapping the name on any slider opens a popup list of its choices, and the language popup ends with a choose languages row. The free play strip has a play button beside it, since a tap on its name opens the popup.
- one sheet for every picker
  The language popup was the oldest sheet in the app (flat rows, an olive band, small corners). It now looks like choose your dailies: the same sheet, a 22 px title, one grouped list with icon tiles, the choice in green with a check.

- you: solver and diy say what they are
  Each row has its own short line under its name, like the others in the menu.

- every board uses the same tile and cursor glow
  The quartet and relay boards, the blind and mastermind boards, the lessons and the learn pages drew an older tile. They now use the one the classic game has: rounded, outlined while empty, filled when marked, and the glowing cursor tile. The glow is also softer and tighter, so the edge of a board no longer clips it.

- keys sink when pressed and a letter pops up above the key
  A pressed key sinks a little under the finger, and a letter key shows a small key with its letter above it, so the finger does not hide it. Near the edge the popup shifts inward. Enter, delete and the space only sink. There is no popup once the game is over.

- words: the line under the search is below it on both lists
  The saved list had its count line above the language slider; it is now below the search, in the same small dim type as the collected list.

- the words header sits on the same line as the settings cog
  The two tabs were pushed to the bottom of the header row; their text is now on the centre line shared by the cog and the other screens' titles.

- keys not tried yet are outlined again
  A key you have not used is an outline on the page, like an empty tile, instead of a grey fill; keys that got a colour are filled as before.

- sliders follow your finger
  Dragging a slider (modes, languages, medals, sort) moves the name with the finger and brings the next one in from the side. Let go past a third of the way, or with a flick, and it settles on the next choice; otherwise it slides back. At the first and last choice the drag is held back.

## 0.14.0

- a new look: tonal colours, one slider for every choice, a flat tab bar
  The colours now come from generated tonal ramps (an olive grey, pink, green, yellow, red, blue) instead of a Material You scheme: every surface, text and edge is one tone of them, on the black, night and cream grounds. Groups, fields, chips and keys are filled with a tone and have no border; corners follow their role (6, 10, 12, 28). Choosing a mode or a language is always the same slider (arrows, the name with its icon, dots, a swipe) and the rows of chips that scrolled under a fade are gone. The tab bar is flat, on the page colour, with a line in the accent over the tab you are on.

- every screen in the new look: one header row, grouped lists, tonal keys
  Today, words, learn, you, the game, its keys and pills, the opening, guess the best, settings, achievements, history, mode settings (the difficulty grid now runs from blue, the easiest, to pink, the most brutal), choose your dailies and a saved word all follow the same rules: space and tone tell groups apart instead of lines, an empty tile is outlined and a marked one is filled, and every screen one level down has the same header with a back arrow.

## 0.13.3

- the streak calendar goes back through the months and opens a day
  The month of the streak card has arrows beside its name: the left goes to the month before (as far back as the daily log reaches), the right to the month after (never a future one). A month of another year says its year. A day with a kept game (solved, super solved or lost) opens the review of that day's daily, the same screen the history opens; days not played, days to come and days with nothing kept cannot be opened. The month opens on the current month each time.
- words: underlined tabs, scrolling language pills and a sort button
  The two tabs of the words page (saved, collected) are plain text in a one-line header with the settings cog, the one on show underlined, like the other pages. The language pills scroll sideways under a fade, and a sort button is fixed at the right end of the row on both lists: newest first, oldest first, a to z, z to a (the button is tinted when the list is not newest first). The sort pill of the saved list is gone.
- the tile the cursor is on glows
  The tile the next letter or digit goes into has a glow around its border: soft on the cream theme, stronger on night and black. Nothing else about the tile changes.

## 0.13.2

- dailies: no spellings like comin as an answer, from 25 nov
  60 English words that are another word with its final g dropped (comin, goin, nothin, takin) are never the answer of a daily from 2026-11-25: every daily mode, the quartet and the relay race draw again when one comes up. Earlier dailies keep their words, and the retired words stay valid guesses.

## 0.13.1

- the meaning of the root word, under the form that names it
  When a meaning of the answer says it is a form of another word ("plural of deke"), the meaning of that word is set right under it, in the same part of speech (a plural noun's root as a noun). English wording only for now.
- learn: four things for classic, blind and mastermind
  Learn now holds the opening, how to play, how to master and guess the best. The opening goes three guesses deep: the best first guess, the five likeliest replies (with how much of the words they cover), any other colours you set or draw by chance, and the best second and third guess for each. How to master is a game with a hidden word (in mastermind an opponent that answers as a word that still fits) and every number to hand: the words that fit and how we got to them, the likeliest answers, the best guesses for skill, the best bets for luck and the logic of each colour, letter by letter; the plots behind the info dots can be read column by column. In blind the tiles are pencilled with the colouring logic of the game, and the keys show the chance of each letter stacked (green at the bottom), grey only for what the counts rule out. Guess the best is a quiz: which of four guesses splits the rest best, and which got the luckiest reply. The other modes keep the learn pages they had.
- blind: the rest of the commonsense colouring
  The helper now works the counts through to the end: four letters of a guess out make the fifth the right one; a guess with all its greens placed has its other right letters yellow, and with all its yellows placed, green; as many places that can be green as a guess has greens make them green; a letter in the word that can only be in one place is green there; a place that is green with one letter is yellow for the others. What follows from the counts alone has the dot and is fixed; what follows from your own marks follows them, and a tap on it says so, so you change the mark it follows from.
- blind: the rest of a guess turns grey once its right letters are marked
  When a guess has as many right letters marked as its counts say (tares with one right, t marked yellow), every other letter of it is grey by itself, on the board and on the keyboard. Tapping one of them takes the mark and the one in the way stands down. Unmark the right letter and the greys go.
- blind: pencilling a letter that is already green elsewhere
  Tapping the same letter in another place starts yellow, and a second tap makes it green beside the other green (a doubled letter). Where the counts cannot allow two greens, the earlier green turns yellow by itself, so nothing has to be undone by hand.
- blind: the helper colours only what cannot be otherwise
  A tile gets the helper's colour only where no other colour is possible for that letter in that place: a letter ruled out is grey (and, once every letter of the word is found, so is every letter not found), and a letter the counts put in the word is yellow where its guess has no green, green where it has no yellow. These tiles carry a small dot and cannot be changed; every other tile is the player's to colour, and a letter the counts put in the word can no longer be pencilled grey.
- blind: one tap swaps a mark
  When a count allows only one of two letters to be right (tares with one yellow: t or s), marking s after t takes the yellow from t in one tap, instead of unmarking t first. It only happens when exactly one mark is in the way; with two, nothing is guessed. A tap is passed over to the next colour that fits, and refused only when the tile cannot be cycled.
- blind: a won game no longer colours the board by itself
  The winning row turns all green and nothing else changes: the other rows keep the colours they had before the last guess.
- mastermind: the daily has 6 tries
  The mastermind daily is limited to 6 guesses like the other dailies: the board has 6 rows and the daily is missed if none of them is all green. Free play mastermind stays endless, and dailies solved before keep their results and streaks.

## 0.12.3

- mastermind: learn and playstyle follow how the mode is played
  There is no tries limit and no fixed word in mastermind, so the closing drill now asks which guess splits the last words best (the expected words left, no tries and no win percentages), and practise shows no answer: the opponent replies as in the game and each guess is judged by its split. In your playstyle a guess that fits all the clues is a closer only with two words left, when nothing else can win; before that, a top split is a prober.

- history: the range of the chart is remembered
  The history chart opens on the days, weeks or months you last chose.
- solver: the solver is chosen in the settings sheet, and there are no tries
  The row of mode pills is gone from the solver page: which solver it is (classic, quartet, ...) is the first choice of the solver settings sheet, and the title names it. The tries slider is gone too, as it only shaped the advice near the end and the solver does not weigh risk.

## 0.12.2

- solver: alternatives and a plot in every mode
  The quartet, relay race, blind and equations solvers get the same cleaner page as the classic one: five alternative guesses with a plot of how each splits the words that fit (for quartet and relay race, one board at a time; for blind, by the two counts), and the group your marks lead to lit as you tap.

- solver: one header, a settings sheet, alternatives and a plot of the groups
  The solver has one header (back, solver, its settings and the app settings) and almost no text. Its settings sheet holds the language, length and tries, for the solver only. Each round offers five alternative guesses with the expected words left; choose one to see how the words that fit would split by the colours it could show, a bar for every group (the plot scrolls sideways when it is wide), use it, and as you tap the tiles to match the game the bar of that group lights with its number of words. A word of your own gets the same plot.
- you: the streak card is dragged as a whole
  The mode name, the streak and the week (or the month) move with your finger and the dots sit under them; the arrows and the strip are gone, and the show the month button stays where it is. It stops at the first and the last mode.
- diy: the swipers fade out a long way before the sides
  Only the middle third of a swiper shows its words in full.

## 0.12.1

- diy: a new make your own page, with a link popup
  Language is a dropdown on top; board, rules, timer and source are swipers (each titled inside, with chevrons, stopping at the ends); length, tries and hearts are sliders, and lockdown now has both tries and hearts (hearts are greyed until the rules are lockdown). The word pool is gone. Create is greyed out until the word is complete and in the word list; it then copies the link and shows it in a popup with copy and share (the Android share menu).
- diy: the word must be in the word list
  A made word has to be in the language's list, as every guess does, so a puzzle nobody can solve ("iiiii") cannot be made. Links made before still play.
- today: the free play strip goes round
  After the last mode comes the first, and before the first the last, so you can keep dragging one way.

## 0.12.0

- today: list or tiles, sort, and your own order
  The count row of Today has two icon groups: one to choose, sort and play the other dailies, and a switch between rows and tiles (eight tiles fit on the screen). The choose sheet now has a drag handle on each daily to put them in your own order, pills to sort Today (status, my order, name, streak), and a play button on the dailies you hid. The "choose dailies" and "more dailies" rows are gone. The choice and the order are kept.
- dailies: hiding a daily keeps its streak
  The sheet no longer warns that dropping a daily ends its streak, because it never did: the streak counts from the games played, and a hidden daily can still be played from the sheet.
- you: the mode header of the streak card is a ratchet
  The mode name and icon at the top of the streak card are dragged like the free play strip, and the calendar (the streak and the week or the month) moves along with it, while the show the month button stays where it is.

- geography: the answer's info comes from wikipedia, with a photo and a map
  At the end of a geography game the answer shows what the place is, a short extract and its photo from English Wikipedia (not a Wiktionary word entry), a map with the place marked, and a link to its page. The map is drawn offline from a small bundled outline. If Wikipedia has no photo or coordinates, that part is left out.

- history: every game is listed, practice ones marked not scored
  Made puzzles and puzzles opened from a link now appear in the history with a "not scored" tag (a time-out too). They do not count as a game played, and they give no streak, medal, lex or playstyle, and they are left out of the skill, luck and risk averages and plots.
- today: the free play strip, a ratchet under a fixed box
  The free play control at the bottom is a strip of every open mode. The selection box stays in the middle and the modes slide under it, clicking from one to the next with a tick, snapping when you let go. Tap a neighbour to move to it, tap the box to start free play. Tapping a daily no longer changes the free play mode, and learn still opens on it.
- diy: choose the word length
  Every puzzle has a length pill (4 to 8 letters, and the lengths places have for geography), and the entry shows exactly that many tiles.

- solver: every mode, and your own games stay hidden from it
  The solver opens on any mode you have open (pills at the top): classic, lockdown, quartet, relay, blind, equations, mastermind and geography. It leaves out the answers of your games in progress and of today's dailies you have not finished, so it cannot solve them.
- diy: a few pills instead of modes
  Board (classic, quartet, relay), rules (lockdown or classic), timer (1 min, 5 min or unlimited), word pool (sigmoid, frequency, equal), pool source (classic or geography) and language. A made puzzle can have a time limit: when it runs out the game is lost. Links made before still play as they did.
- language: one immersive picker everywhere
  The language popup is a full-height sheet in the app's own look, used wherever a language is chosen.

- blind: guesses that share no letter settle the rest together
  When the right letters of guesses that have no letter in common add up to the word's length (3 from one guess and 2 from another, for five letters), every other letter is greyed out on the keyboard and the grid.

## 0.11.0

- every game has a timer, and the time is in history
  A pill left of the keyboard counts your play time from the first key you press until the game ends. It pauses when the app is in the background and keeps its time when a saved game resumes. History shows the time next to the result. Games from before have no time.

- settings: one button on every page, and everything in it
  A settings button sits top right on the tabs and the secondary pages. Theme (first), reminders, backup, support, what's new, sound, haptics, updates, the log and about all live there, each opening at its step. The you tab no longer carries them.
- learn opens after the first game, with how to play
  Until game 24 learn shows only a how to play for each open mode, and a mode is added as it opens. The how to play button and row are gone from you.
- today: the mode icon is in the square, and free play has no dots
  Each daily's icon now sits in its square: green when solved, yellow in progress, a red icon when missed (the skull is only in the streak calendar). The free play button no longer shows pending-daily dots.

## 0.10.2

- one ladder: every row, tab and card opens at its step
  What a player sees now opens by the games played, from one list. A mode taught early in the first run opens at once, and what is scheduled up to its step opens with it. An intro card waits until it is handled, one at a time, and no mode is named before its step. The new look is the only look: its switch is gone.
- game over: skill, luck and risk in two steps
  From the second game the panel shows the three numbers with a line each. The full maths and the detailed analysis come once every mode is open. The medals list comes with achievements and the save-word bookmark with my words.
- diy has a mode row, and the solver follows the mode
  Make a puzzle in any open mode without switching today first. The solver row says which mode it solves.
- mode settings open for every open mode, and what's new has a row
  A mode's free play settings no longer wait for three plays of it. You has a "what's new" row.
- today: pending dailies show on the mode button for every open mode

- settings: only what has no other home
  The settings page no longer repeats the theme, backup and support, which are rows on you. It keeps vibrate, sound, the new look switch, updates, faster openings, the log, and about and licences.

- equations keep their own tries
  Choosing an equations difficulty (brutal is 3 tries) also changed the tries of classic, quartet and relay. Equations now have a setting of their own. If classic free play was stuck on fewer tries, set it again in mode settings.

- you: language, how to play, solver, diy and settings are back
  The new look had dropped them. You has a row for each: language, how to play and settings always, solver and diy from game 6. A failed screen falls back to the right home, and what's new shows once after an update.
- you: backup and support open only their own section
  They no longer open the whole settings page. The achievements row shows the lex pill.
- learn, history and playstyle: mode pills in one scrolling row
  The row scrolls sideways with its edges faded only where there is more. Learn gets its own mode pills.
- today: a finished daily opens its game over screen
  Tapping a solved or missed daily on today showed a placeholder message instead of the game. It opens the finished game, with its game over and review screens, again.

- lex chip: readable in dark and black
  The gem and number sit on a deeper green with a lighter yellow, so they no longer wash out. Light is unchanged.

## 0.10.1

- today: one button for free play and the mode
  The bottom of today is one plain button, free play and the mode name. With one mode open a tap starts it. With more, swipe or use the arrows to change the mode, tap to play it. The daily is started from its row.

- free play plays the mode in view
  Free play on today no longer opens the mode menu: it starts a free game of the mode you are on. The mode menus come later, from the you tab. The every mode card now just dismisses.

- today: free play stays on one line
  The free play button no longer wraps onto two lines on a narrow phone.

- your first daily says how a daily differs
  The first time a daily opens, a short sheet says: one word a day, the same for everyone, new at midnight in india, the number of tries, it is logged for your streak and history, and free play is for practice. It shows once.
- today shows one card at a time, and it opens the feature
  The next-up card is gone. A card for what just opened (a mode, achievements, history, my words, learn) is tappable and takes you into it; once handled, it does not come back.

- a quiet border where a page needs one
  Cards on the page, outlined buttons, text fields, dialogs and sheets have a thin, faint border again (0.75 px, about 1.5 to 2:1 against the page); a focused field has a clear line. Shades still separate everything inside a card.

- the new look is the app
  Today and you are the first two tabs; words joins at game 9 and learn at game 24 (a veteran has all four). The first launch asks for a language and a theme, then plays your first game. Anyone who turned the new look off keeps it off; the switch is in the settings.

- words: every language looks a word up in its own wiktionary
  Meanings, pronunciation, origin and synonyms of the answer and of saved words come from the Wiktionary of the word's language: French, Spanish, Italian, Portuguese, Catalan, Romanian, German, Dutch, Swedish, Danish, Norwegian, Polish, Czech, Hungarian, Turkish and Indonesian. English stays on the English one. A french word's link reads "wiktionnaire", and so on for each edition. Entries saved before stay as they were. A word can always be saved, with your own notes, if the lookup fails.

- words: saved and collected are the header, and swipe
  The two lists are the page's header and swipe sideways. A banner floats at the bottom on both lists with the count and the next trophy, and can be dismissed. It comes back for the next trophy.
- you: the streak card swipes between modes
  A swipe header with arrows and dots replaces the mode pills. The month hides the week, and its day cells have a faint border.
- history: playstyle has its own card
  The playstyle card sits under the chart. The summary line is shorter, with the mode icon. Games are shaded rows. The playstyle screen is a page with a back button.
- achievements: lex is a chip at the top right
  It opens the rule and the total earned. The three most recent achievements show what they paid.
- the tab bar has a shadow, the app stretches at the end of a scroll
  Buttons, cards, dialogs, chips and fields share one radius (6), switches are higher contrast, and the ladder has the every-mode step at game 6 and learn at game 24.
- my words: a word with no entry has a retry
  A word is saved even when the lookup fails. Its page says no entry was kept
  and asks for your own notes, and "try the lookup again" fetches the entry
  later and keeps it with your note.
- you: mode settings for free play, one mode at a time
  A new page in you changes the free play settings of a mode you have played
  three times, without switching to it. It lists what each daily always uses.
  The word draw, hearts, blind tries, equation length, colour logic and
  mastermind pool are each mode's own. Tries, length, helper and shared letters
  are one setting, shared by the modes that use them.
- you: the chip is the header; lex joins achievements
  The you page opens with your username chip. Every row has an icon. The order
  is achievements (lex and hints sit at the top of that page, the balance on
  the row), friends and social, reminders, history (with your playstyle),
  backup, support.
- lex: the hint currency, kept and backed up
  Achievements pay lex: bronze 1, silver 2, gold 3, platinum 5. Only the
  highest level a game earns pays, an achievement pays once a day in each
  language, and a game in which a hint was used pays nothing (streaks are
  untouched). Hints cost 10 (grey), 25 (yellow) and 50 (green), can be undone
  until the next guess, and every player has one free hint to start. Players
  with achievements get a one-time starting grant of the medal values they
  hold (formula awaiting confirmation); new players see lex once they have
  played a game. The backup carries the balance and the ledger.

- no more borders on buttons, cards, chips and fields
  Controls are flat fills now. The letter tiles, the keys and the thin lines
  between list rows keep theirs. The black theme has two more fill shades so
  cards and dialogs stay visible on true black.
- hints: spend lex on a clue, with one free hint to start
  A lamp above the keyboard opens three hints: a letter that is not in the
  word (10 lex), a letter that is in it (25) and a letter in its place (50).
  Hold a hint until its bar fills to buy it; undo works until your next guess.
  The hint shows above the keyboard. A game with a hint pays no lex, and the
  streak is safe. Classic, lockdown, geography, quartet and relay have it (not blind, equations or mastermind).
- new look: today, words, learn and you as tabs, as they are taught
  The bar shows today and you first; words joins at game 9 and learn, the last
  piece, at game 24. Today lists your dailies, with the state of each in words
  and a streak; you choose which dailies are yours. The you tab has the streak
  week (with a month view), the theme, a username chip with an icon in the
  logo's colours, and your numbers.
- equations get fewer tries: easy 7, normal 5, hard 4, brutal 3
  A guess can test a lot of numbers at once, so the daily (normal) has 5 tries,
  not 6, and the difficulty grid of the equations says 7, 5, 4 and 3.
- history: a days range beside weeks and months
  The plot can show the last 50 days. Weeks and months are unchanged.
- achievements: the recent ones first, and sorting
  The three achievements earned most recently sit on top, and the list can be
  sorted by closest to the next level, by medal, or a to z.

## 0.9.0

- my words: save words, and collect every word you win
  A bookmark beside the answer on the end screen (lost games too, and on each
  word of a quartet or relay race) saves the word (not a geography or equation answer) with a copy of its
  Wiktionary entry, so it opens without a connection. My words, next to how to play on the
  home page and as a card in learn, lists them with a language filter, search
  and sort, a note of your own on each (shown cut short in the list). Every
  word answer of a won game is also collected like a trophy, by language (and
  places for geography; equation answers are not), in a second tab; its entry is fetched when you open it, and
  the bookmark keeps a copy. Three achievements: word collector (the top level
  is every word of the language), word keeper and annotator. Wins already in
  the history are collected when the achievements are rebuilt. The backup
  carries it all.

- themed is now called geography
  The themed wordle is renamed geography, and the other themes (mythology,
  history, mathematics) are hidden for now; their code stays. Saved games and
  settings keep their place.
- luck achievements average every guess
  A guess made with one word left has no chance in it, so scores 0 luck, and the
  achievements now count it, as the luck on the end screen does. Before, the
  achievement skipped it, so +16% on screen could earn a +20 achievement.
- mastermind and geography have a daily
  Both modes get a daily button on the home page, a streak and a calendar, like
  the other modes. The mastermind daily has no word and no limit on guesses:
  what it says to each guess is drawn from the date, so everyone who makes the
  same guesses gets the same replies (always random pools). The geography daily
  is one five-letter place, English only. A clean sweep counts the dailies a
  language offers, so the geography one is not asked of other languages.

## 0.8.0

- every mode with one board has its own playstyle
  Classic, lockdown, blind, equations, mastermind and themed each read a
  playstyle from their own last 100 games, in each language. The playstyle card
  and the glyph on the home page follow the mode, and the card says which mode
  it is for. The card has a mode filter with an "all" option (every mode with a
  playstyle, read together). The backup carries them all. The quartet and the
  relay race, which play several boards, have none.
- the history can be limited to one mode
  A mode filter under the languages (with "all", the default) limits the overall
  card, the trend and the list of games to that mode.
- the tests run on every pull request
  A CI workflow runs the analyzer on lib (errors only), every test and the paper check
  on each pull request and each push to main, and the debug APK is built on pull
  requests that touch the app.
- blind greys the keyboard once every letter is found
  With the colour logic on, when as many letters are green, yellow or settled by
  the counts as the word has, every other key turns grey.
- a game shows only the top level of each achievement
  The end panel and the history list, and count, only the highest level of an
  achievement a game earned, not every level passed on the way.

## 0.7.3

- the achievements history is a page of its own
  A history button at the top right of the achievements screen opens it.
- a full set achievement, with four levels
  Level 1 is earned once the first level of every other achievement has been
  earned (in any language), level 2 once the second has, and so on to level 4.
- achievements can be earned again
  Every level that counts up (and the days with every daily, the modes won in) starts
  again after its top level, and a repeat of a best-of level or a streak run is shown
  as an unlock like the first. The first win of each mode is earned once. Language
  mastery, the completionist and the styles worn stay once.
- a game in the history shows the achievements it earned
  A strip of their icons on its row, and the full list on its review page, under
  "earned in this game", for classic, quartet and relay games alike. They are kept
  with the game and in the backup. Games from before show none.
- the draw row above the mode button follows the mode, and each mode keeps its own
  The words of a mode: curve, every word, or by frequency, kept for that mode.
  The themed wordle: curve or every place. The equations: nothing to choose, and
  it says so. The mastermind: the pool of a reply, random or the largest. A
  backup carries the choice of every mode; the daily is not affected.
- a lost daily is a red campfire with a cross
  In place of the flame: on the day of the week where the daily was played and
  lost, and as the big icon of the streak card when today's was lost. A day not
  played keeps its unlit flame.
- the streak card is greyed out where there is no daily
  The themed wordle and the mastermind have no daily and so no streak: the card
  stays on the home page, greyed out, and says no daily.
## 0.7.2

- learn weighs the equations and the mastermind as the game does
  The learn pages used the answer curve of the setting for the equations and
  the mastermind, where the game counts every one as likely as the next; so a
  skill in learn could differ from the same guess in the game. They now use
  equal chances there too, which is also what the precomputed openings hold.
- the key of a precomputed opening is the same on the web and on the phone
  The key hashed with a multiplication that a web build rounds, so the web
  asked for files that did not exist. It is now done in 16-bit halves, and a
  test pins the keys. Openings kept before this are worked out again once; the
  precompute workflow has to be run again.
- the styles page names equations and places, the tab names the page on top
  The styles page said "words" in the equations and themed modes. The tab of a
  learn page opened by its address (the guide) was renamed by the page under
  it; now only the page on top names it. The opening page no longer asks for
  second guesses that the precompute workflow never makes for a small list.
- read the clue counts, and the learn pages take keys
  A finished round of read the clue is kept in the learn log, shows its
  progress on the learn home, and earns two new achievements for each mode
  (rounds finished, ten of ten). In choose the best, closing and read the clue
  the keys 1 to 4 choose and enter goes on. Make your own now takes the
  computer's keyboard: type, backspace and delete, shift and backspace clear
  the word, enter makes it.
- precomputed openings, on the web and on the phone
  The web reads the opening of a list from the `precomputed` branch instead of
  working it out (a minute on the web), and the opening page shows the best
  second guesses at once. On the phone, settings has a faster openings section
  that shows the size of the language in use, the equations, the places and
  every list, and downloads the ones chosen; they can be removed again.
- learn achievements are counted for each mode
  Practice, choose the best, closing and three words have their own levels in
  every mode, worded for it (equations, places, words); what was earned in
  classic stays where it was. The days in a row, the languages and the lengths
  count whatever the mode. A learn event now knows its mode (an old one is
  classic's), and the progress on the learn home is that of the mode in view.
- practise a word takes everything the game takes
  Its keyboard takes the colours of the guesses; delete, shift and backspace,
  and shift to lock work; a swipe clears the row; a tap moves the cursor and a
  second tap locks a letter; a double tap on the guesses locks the greens. The
  three words page and the solver take the same keys. A mouse now drags lists
  as a finger does.
- the hint with one word left is one line
  It said it split 1 equation into 1 groups; it now says only that word fits.
- a workflow that precomputes the openings
  Run by hand, it works out the opening of every list ahead, with the app's own
  scoring, and publishes it to the `precomputed` branch (the web app and the
  phone's download will read it; that comes next).
- practise an equation no longer crashes
  The learn pages worked at the word length (5) in the equations mode, where no
  equation has that length, so the page broke. They now use the length of the
  equations, and the number pad, as in the game.
- learn addresses carry the mode
  `#/equations/learn/free` instead of `#/learn/free`: each mode's learn pages
  have addresses of their own, and opening one chooses that mode.
- learn talks about equations and places in those modes
  The learn pages said "word" in every mode; the equations mode now says
  equations, the themed mode places.
- the browser tab names the learn page
  The tab reads like `classic/learn` or `equations/learn/guide`, and the guide
  has its own address, so the browser's back and forward keep it. So does each
  licence text.
- the learn drills work in every mode
  The opening, practise, choose the best, closing and three words now run on
  the words of the mode in view: the equations, the places, or the words of the
  language. Blind shows the counts, not the tile colours.
- learn is short, with pictures
  The strategy page of each mode is short lines under headings, with crops of
  the real tiles where a picture says more.
- how to play is short, with pictures
  Each mode's help shows crops of the real tiles under short lines: the rules
  and what the colours mean, typing, spaces, locks and erase. The same parts
  read the same in every mode.
- make your own works in every mode with an answer
  Classic, lockdown (with its hearts), blind, quartet and relay (four words),
  equations (a true equation, on the number pad) and themed (a place). The link
  carries the mode, so whoever opens it plays that mode as practice. The
  mastermind has no answer to make up, so it has no button there. Links made
  before still open as classic.

- learn has the graduation hat
  On its button in the game modes and in the title of every learn screen.

- mastermind: skill, luck and a review after the game
  Each guess is scored against the words still possible, and the game is
  reviewed against the word it settled on, which fits every reply. The random
  pool has luck too; the largest pool has none, since its replies have no
  chance in them, so it shows skill only. New achievements for skill and luck.

- double tap for the greens works over the gaps too
  Over the submitted guesses as one area: on a tile, in the gap between tiles or
  between rows, or one tap on a row and the next on another. A quartet or relay
  does it per board.
- the space key moves the cursor on every keyboard that has one
  The solvers, the learn page and the three-words page too, as in the games.

- equations: the number pad is laid out like a keypad
  = ÷ × − along the top, 7 8 9, 4 5 6 and 1 2 3 with a tall + and a tall enter
  on the right, then a small 0 and a wide backspace, and the space under it all.
  Dragging the space moves the cursor, as in the other modes.

- the cursor moves by dragging the space key, not the whole keyboard
  As along the space bar of a phone keyboard, and only in the games: not in the
  solvers. The other keys only type.

- haptics for what had none
  A lock going on is a firm click and coming off a light one; erasing a row, a
  swiper stepping, the end panel reaching the top or bottom of its travel, a
  right or wrong answer in a drill, and an incomplete row in the solver all have
  a feel now; the achievements of a game end are three knocks, each harder,
  after the win or loss. The settings switch still turns them all off.

- the end panel shows the boards when it is pulled down
  The boards run on beneath it, so lowering the panel reveals them instead of
  an empty space, and they can be scrolled above it.

- drag along the on-screen keyboard to move the cursor
  A tile for every few finger-widths, with a tick, as along the space bar of a
  phone keyboard. Taps still type. In the games and the solvers.

- equations: the opening is scored the first time the mode is used
  The moment it is chosen (or its length changes), on another thread, and kept
  for every later game. The ten openings used last are kept, older ones are
  worked out again if wanted.

- equations: skill, luck and a review after the game
  Scored as words are, against the best equation that could have been played.
  The opening is searched on another thread from the moment the game starts and
  kept for the next game (about 10 seconds the first time at 8 tiles). New
  achievements for skill and luck. History opens an equations game in its
  review.

- mastermind: the word's wiktionary page loads before the last guess
  The word is known once only one is left, so it is looked up then, and the
  game over page has it at once.

## 0.7.1

- the app looks for an update when it opens, and a toast says so
  Each time it starts (on Android), unless the check is switched off in
  settings. The toast has an underlined link that saves a backup and downloads
  the update; the settings show how it goes. The equations pad has the space
  key, wider.

- a yellow dot above a chevron when a daily is pending that way
  The nearest pending daily in each direction round the modes, so at most two
  dots, one above each chevron. The mode in view is not counted.

- split keys: the letter has a stronger shadow
  A ring of shadow in the opposite colour all round the letter, so it reads
  over yellow and green.

- history: equations and mastermind games can be opened
  Tap one in the list to see its board as it was played, each guess coloured.
  They have no review, so the board is all there is.

- the mode swipe is a ratchet
  A drag across the whole button turns three modes: the face follows the
  finger and takes the next mode as each third is passed, with a tick. A short,
  quick flick is still one mode.

- achievements for winning in every mode and for every daily of a day
  Every way in (win in 2, 4, 6 or 7 different modes), a full day (solve 2, 3,
  4 or 6 different dailies in one day) and clean sweep (every daily on the
  same day, 1, 7, 30 and 100 days). The equations daily now counts among the
  dailies and double fires too.

- hold alt to see every shortcut and gesture
  After a tenth of a second a frosted pane lists them, for as long as alt is
  held. It takes no touch or key: the screen under it goes on working.

- a swipe from right to left erases the row being typed
  Over the current guess only. Shift and backspace do the same on a keyboard,
  and delete works like backspace. The game's own locks stay.

- an update is downloaded once
  If Android's installer is closed (or the install permission is asked for),
  pressing install opens it again on the file already downloaded, checked
  against GitHub's checksum, instead of downloading it a second time.

- learn has a strategy guide for the mode you have selected
  Every mode has one: how to play it well. The word drills stay for the modes
  that play single words with the usual colours (classic, quartet, relay,
  lockdown, mastermind); equations, blind and themed show the guide alone.
  The learn button in game modes now works in every mode.

- every game has a help button with the rules of its mode
  At the top right, daily games too: the rules and colours of the mode, then
  typing, spaces (blanks), locks and what a daily is.

- equations: the keys are a number pad
  Digits in three rows of three with 0 under them, the signs beside them, then
  enter and backspace.

## 0.7.0

- new mode: mastermind, no daily
  The word is not chosen: every guess is answered as a word still possible
  would answer it, and you win by guessing the word that is left. Random draws
  one of the words left, so the reply that keeps the most is the likeliest;
  largest always keeps the most, with no chance in it. There is no limit on
  guesses. It has achievements for wins and for short games in both.

- new mode: equations, with a daily
  Guess a true equation of 6, 7 or 8 tiles: digits and + − × ÷ =, one = with a
  sum on the left and a whole number on the right, no leading zeros and no lone
  0. The colours work as in classic. The daily is 8 tiles, 6 tries, the same in
  every language. It has no skill, luck or review; it has achievements of its
  own (wins, quick wins, last try, brutal, speed and a daily streak).

- the modes swipe: blind after lockdown, themed last
  The order is classic, quartet, relay, lockdown, blind, equations and themed
  (English only). Saved games and settings are not affected.

- blind: double tap on the counts locks the pencilled greens
  The guesses of a blind game cycle their colour on a tap, so they cannot lock;
  the counts do instead, as the board does in the other modes.

## 0.6.0

- the end panel scrolls and moves with it
  Scroll the text up and the panel rises, to three quarters of the screen, then
  the text scrolls; scroll down and the text returns to the top, then the panel
  drops. The handle and the result row stay in place and drag the panel. The
  boards no longer move: the panel slides over them.

- double tap on a board's guesses clears the typed row
  Locking the greens keeps only the locked letters; the other letters typed in
  the row are cleared. In a relay race only the board in play can lock.

- english: contractions without the apostrophe are no longer words
  Hasnt, didnt, thats and 28 more (31 in all) are removed from the word list.
  The daily words change with the list, so this ships right before midnight.

## 0.5.1

- blind: control cycles the colour under the cursor
  Like shift locks: a tap of the control key gives the letter under the cursor
  its next colour, as tapping it in the guesses does.

- themed: the best 500 places are likely, the rest have a small chance
  The curve falls away sooner (half at the 550th place, little past the 650th),
  and every other place keeps a small chance, a few in a hundred in all. The
  game options still give the frequency or the equal chance.
- faster, sharper and luckier wins in every mode
  New achievements for the fewest guesses, the best average skill and the best
  average luck in lockdown, blind and the relay race, and the luck of a quartet.
  On the first start after this update they are worked out once from the games
  kept; from then on they are earned as games are played.

- the achievements are listed by section
  General, milestones, then quartet, relay race, lockdown and blind, then the
  streaks, each under a heading.
- the end panel rises from the bottom
  It slides up in 0.3 seconds with a square top border and a shadow on the
  guesses, and the gap between the handle and the guesses is as thin as can be.
- every game left unfinished resumes, with its locks and colours
  Leaving a game and coming back puts it as it was: the word (or words), the
  guesses, hearts, the half-typed row with its locks and cursor, and a blind
  game's colours. This was only so for the daily. A finished game is not kept.
  A practice or a puzzle from a link is still not kept.
- double tap the guesses to lock every green
  A double tap on the submitted guesses locks all the greens found so far, in
  place of the locks you had set, and a toast says so. In a quartet it follows
  the board you tapped. The locks are yours: the same colour, and unlocked as
  usual. Not in a blind game, which has no greens to read.
- quartet: locks clear when a word is solved; the cursor has its own colour
  Locks stay between guesses until a board is solved, as in a relay race. The
  cursor border is the ink colour, so it no longer looks like a (pink) lock.

## 0.5.0

- learn: tap a guess to see why it scored as it did
  It shows how the guess and the best guess split the words that fitted: the
  groups, the biggest group, the words left and the bits.
- learn: the styles, taught
  The three habits of the opening (gambler, maximiser, eliminator) and the two
  of the end (closer, prober) with their rules, when each is right, and a real
  example of each. Luck is explained, with an example that averages nothing.
- learn: every graded guess says which habit it counts as
  Practice, choose the best and closing name the habit and the numbers behind
  it, the habit of the best guess, and the luck, which is the answer's doing.
- learn: fourteen achievements for learning
  Practice, flawless words, unaided words, rounds of choose the best and of
  closing, three words, a learning streak and a full lesson. They count once for
  you, not per language.
- learn: a home with six entries and your progress
  The opening, the styles, practise a word, choose the best, closing and three words, each
  with a trend of its skill in the language and length, and the days in a row.
- learn: three words, to find a set that tells the most
  Type three words to play first, whatever the answer. It scores what they tell
  together and the chance to win by the fourth and fifth guess, against the best
  set the app could find. They need not start with the best opener.
- learn: closing, ten endgames
  Few words fit and two or three tries are left: pick the guess most likely to
  win in time, from the exact chances. Often it is not a word that fits.
- learn: the opening, a lesson
  The best first guess for your language and length, and for each of the colours
  it is most likely to show the best second guess. Compare the next best openers.
- learn: choose the best, with the groups behind each pick
  Each position shows the clues so far and four words; pick the one that splits
  the words that fit best. The groups of every option can be shown, with their
  chances, bits and what each adds to the words left.
- learn: a hint button and undo
  The hint gives the best guess in three steps (the letter, the word, why).
  Undo takes the last guess back with the words that fitted before it.

- the draggable bar is on every end panel
  The quartet and the relay race have it too, not only a single word.

- places: the obscure tail is never the answer
  Every place past the best known thousand or so still had one chance in the
  draw, which added up (mehetia, an island). They are still valid guesses, but
  can no longer be drawn.

- relay and quartet: one guess for each of the last 3 words
  Two achievements, baton pass (relay race) and domino (quartet): win with one
  guess for each of the last three words, 1/5/15/40 times. The skilled cousin of
  luckiest man alive, which is luck. In a relay race a free ride counts.

- the end panel can be dragged
  A bar on top of the analysis under a finished game drags it down to show more
  of the guesses, or up (or with a double tap) to read about the word.

- lockdown: the game's locks are green, yours are pink
  A letter the game locked (a green in lockdown) has a green border and lock;
  one you locked keeps the accent colour.

## 0.4.6

- dailies change at midnight India time for everyone
  The date of a daily is the date in IST (UTC+5:30), the same instant all over
  the world.
- the words of the dailies cannot be read off the source
  The daily draw is salted with a secret put in at build time.

- blind has a daily
  One word, five letters, 10 tries, the same for everyone, with a streak, a
  calendar and a streak achievement of its own (blind kindling to blind phoenix).
- the daily quartet and relay race may share a letter
  From 2026-11-01 a daily word may share a letter with an earlier one with a
  10% chance, as in any other game (a word with a letter twice counts as
  sharing). Before, they shared none, which favoured words with a letter twice.

- relay race: locks do not carry to the next target
  When a target is solved, the next word starts with nothing locked.
- abbreviations are out of the word lists
  Acronyms and abbreviations that an en.wiktionary entry let in (http, nato,
  covid, lgbt, afaik and others, 36 in English, one each in Spanish, French and
  Swedish) are removed; tools/abbreviations.py keeps them out of a rebuild. It
  moves the daily picks after them.

- quartet and relay: the screen stays smooth while they are analysed
  The analysis of each guess of a quartet or relay race now runs on other
  threads, as a classic game's does. It ran on the screen's own, which made the
  second guess hard to type.
- quartet and relay: doubled letters are not favoured
  Words kept from sharing letters tend to be words with a letter twice, so a
  daily could be four of them. From 2026-11-01 at most two of a daily's four
  words have a letter twice; in other games a word with a letter twice counts as
  sharing a letter.

- blind: a doubled letter can be green in two places
  A letter may be green in several positions. The limits are: a position is
  green with one letter, no more letters than the length are green or yellow,
  and a letter is never yellow in every position.
- bafta is not a word
  Removed from the English list (it moves the daily picks after it).

- blind games do not count greens whose places are unknown
  The game phase and the playstyle of a blind guess no longer treat the
  places of earlier greens as known.

- blind review shows the real colours and both counts
  The tiles of a blind game's review are the colours the guesses really had,
  with the two count squares beside each row.
- quartet keys have a soft shadow
  A key every board has greyed no longer blends into the page.

- blind: colour logic keeps your pencil possible, and can be turned off
  Green and yellow belong to a letter in a position. A letter is green in one
  position (a new green sends the old back to yellow), a position is green with
  one letter, a letter yellow everywhere else it can be can only be green, a
  green or yellow letter cannot be grey, and a row cannot show more than its
  counts; a toast says why a colour was passed over. The game modes screen has a
  colour logic switch for blind: off marks nothing for you and lets you pencil
  anything on any tile.

## 0.4.5

- blind: a colour you pencil on a letter shows everywhere
  It marks that letter on every tile and on the keyboard, with the colours the
  counts already settle.

## 0.4.4

- blind marks the obvious on the keyboard and the grid
  A guess with 0 right and 0 elsewhere greys all its letters; one whose counts
  add up to the word length turns its letters yellow and greys every other
  letter. Deduced greys are fixed; deduced yellows can only be tapped between
  yellow and green.

## 0.4.3

- lockdown skill counts only the guesses you were allowed
  Skill in lockdown is measured against the best word that keeps the locked
  greens in place, not the best word in the whole list, in play, in the review
  and when history is re-scored.
- places: only the best known 1,000 are likely answers
  The geography draw curve is about even for the 600 most read places and
  falls to almost nothing past the 1,000th (it was 1,200 and 2,000). Every
  place is still a valid guess.
- the first guess is analysed faster after the first time
  The opening analysis of a position is kept in the app's cache (4 bytes per
  word, at most 10 MB, oldest deleted first) and reused on later starts. The
  luckiest guesses of that first guess are worked out when you open its review.
- what's new is shown after an update
  The first start of a new version lists its changes once.
