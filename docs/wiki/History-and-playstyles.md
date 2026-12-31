# History and playstyles

Every finished game is kept (up to 10,000) as two tables, so that nothing is lost if the maths
changes: a row per game (when, language, mode, length, tries, pool, the answers, won, the daily
date) and a row per guess (the word, with its skill, luck, risk, bits and pool sizes, and what the
playstyle reads, cached under the version of the maths that made them). The guesses are the facts; the scores can be
thrown away and worked out again, which happens, game by game, newest first, when the history is
opened after the maths has changed (a game scored with older maths counts as played but is left
out of the averages until then). Rows are compact lists, and are saved a month at a time, so
finishing a game rewrites one month, not the whole record. The history is in the backup.

## The history page

Open **history** from the you tab (it opens at game 5; its line shows your last game, and your playstyle has a row of its own once you have one; a settings button is top right). The language pill at the top picks the language (see [Languages](Languages)), or all for every language together; the page is about that
language. Under it, a row of modes limits everything below to one mode (**all**, the default,
adds up every mode). It has:

- the time of each game, beside its result in the list of games (games played before the timer have none). The time of each guess is saved with the game and shown in its review;
- an **overall** analysis of every game, however many (games, won, skill, risk, luck, guesses
  to win; a guess made with one word left is left out of the averages, except in a quartet or a relay race);
- **how play changed**: a line each for skill, luck and risk over the last 50 days, 50 weeks (rolling
  seven-day windows ending today) or 50 months, with a gap where nothing was played. Tap
  or drag along it to pick a period and see its games, its numbers, the change on the last period
  you played. The chart opens on the range you last chose. Luck is drawn about the middle
  line, which is a luck of 0; see [Skill, luck and risk](Skill-luck-and-risk). Signed in, **with others**
  draws one measure at a time beside the average of your friends and of everyone who played in the period
  (see [what other players see](Offline-and-privacy#what-other-players-see));
- the games, newest first: **the last ten, and "load 10 more" as you need them**. Each opens its
  review, rebuilt from the guesses alone, over the same words the game had (a daily over the daily's own
  list), so its words left are those of the review at the end of the game. A game that earned [achievements](Achievements) shows
  a strip of their icons on its row (the first four and how many more), and its review lists them
  under "earned in this game". They are kept with the game (in the backup too); a game from
  before that was kept shows none. A game played with a hint wears a bulb before its skill, and a practice game (a missed day of a daily, or a puzzle you made yourself) is listed with a "not scored" tag: it counts as no game played and gives no streak, medal, lex or playstyle.

## Playstyles

Your **playstyle** is read, **per language and per mode**, from your last 100 games of the mode in
that language (a daily is one). Every mode with a single board has its own: classic, lockdown,
rescue, blind, equations, mastermind and geography. Duo, the quartet and the relay race have none, as they play
several boards at once, nor have liar and blitz, which give no skill. The playstyle card on the history page, under the chart, follows the mode filter, and says which mode it is for; tap it to open the playstyle page. The card has a mode filter too: "all" reads your last
100 games of every mode with a playstyle together. It is two habits: what you do early, and what you do at the end.

Each guess is counted as one thing, the first that applies.

| When | Behaviour | The guess |
| --- | --- | --- |
| early: 64 or more words left | **gambler** | has a risk of 75 or more |
| | **maximiser** | is in the top 10% of the guesses scored, by expected gain |
| | **eliminator** | has four or more letters never tried in the game |
| end: 16 or fewer words left, or 3 right places known | **closer** | fits every clue, so it can win |
| | **prober** | does not fit, is in the top 10%, and 3 or more words are left |

A **habit** is the behaviour with the largest share of a phase's guesses, if that is 40% or more.
You are rated once you have 10 games and 10 guesses in each phase. Your style is your early habit
and your end habit:

|                    | prober at the end | closer at the end |
| ------------------ | ----------------- | ----------------- |
| **maximiser** early | analyst           | maverick          |
| **eliminator** early | detective        | sweeper           |
| **gambler** early  | wildcard          | gambler           |

It moves as you play, and a margin of 5 points keeps one game either side of a line from changing
your habit. The playstyle page shows the share of each behaviour (in its own colour),
and the exact rules behind the info dot. The thresholds come from simulated players of the six
styles played through the app's own maths (paper, Playstyles); they are **not measured on people
yet**, so treat the style as a first reading.

In mastermind, which has no fixed word, a guess that fits every clue is a closer only with two words left, when nothing else can win; before that, a top split is a prober.

## When saved data cannot be read

The history is kept one block per month. If a stored row cannot be read (for example after a change
between versions), only that row is left out, not the month, and the rest of the progress (stats,
daily log, achievements, settings) is read on its own. The unreadable text is kept under its own key
with `:unread` added, so saving what was read does not overwrite the only copy. There is no message
in the app for this; each start prints one line to the device log (`lexodle: start v… found N keys,
M games, P played, R rows skipped`), readable with `adb logcat -s flutter`. Backups are still taken
whole or not at all.

## Sharing a past game

Each game of the list that is not a daily has a small link button: it copies a puzzle link for that
game, either the puzzle alone (the word hashed, so the link does not give it away) or the puzzle with
the guesses that were made, in plain, which opens already played and counts for nothing. Whoever
opens the puzzle alone plays it as an ordinary game: it counts, once. A daily is shared from its own end sheet (see [Daily word](Daily-word#sharing-a-game)). A link to a game already in the history opens that game as it ended, and is not played or counted again.
To open a game's review, tap the left of its row.

