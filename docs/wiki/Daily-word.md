# Daily word

Everyone gets the same word on the same date, in every language: the date and the language are
hashed to pick a word, with no server involved. **From 2026-10-30** the whole word list is in play and
each word has a chance on a sigmoid curve of how common it is: the 2,500 commonest words are almost
equally likely, the next 500 fall from 100% to 50% of that, the 500 after fall from 50% to 0%, and
the rest have almost none. The curve is at half at the 3,000th word and is the same in every
language, however short its list (a short list most likely means an incomplete one):
`chance = 1000 / (1 + exp((rank - 3000) / 125))`, in whole numbers so that every device draws the same
word. Before that date the pick was one of the 3,000 commonest words, each equally likely, and those
days keep that draw. Every word of the list is a valid guess in a daily, whatever the date, except
the abbreviations and respellings (intnl, gonna and the like): from 2026-11-27 those are no guesses
at all, and they are never a daily's word. Sixty English words spelt without a final g (comin, goin)
are never a daily's word from 2026-11-25, though they stay valid guesses; earlier days keep their word.
From 2027-01-01 no daily's word is only a name (*hamburg*): a day that would have one gets another word, and no other day changes. From 2027-01-05 the same goes for a word that no spelling dictionary of the language has (*untill*, *bruh*; see [Word lists](Word-lists)). The mastermind daily picks what it says among the words that can be an answer, so its replies differ from an older version's in the languages that lose many (English most).
From 2026-12-14 no daily's word has a letter its language's keyboard has no key for (*naïve*, *café*; see
[Word lists](Word-lists)), and from 2027-01-04 one that was missing its plain spelling can be drawn by it (*crepe* in German).

A word is not picked again within 90 days: each day's pick is redrawn if it was a daily in the last
90 days, replayed from a fixed start date (2026-10-26, and 2026-10-30 for the curve), so it depends
only on the date and not on when the app was last opened. A daily is always five letters and six
tries, whatever the settings say. Its skill and luck are worked out under the same chances the word
was drawn by, and the review says so.

**Each mode has its own daily.** The quartet and the relay race have a daily of their own: four
five-letter words, drawn on the same curve by the date, the language and the mode, the same for
everyone, with 9 tries (quartet) and 10 (relay). As in any other game, a word may share a letter
with an earlier one with a 10% chance, and a word with a letter twice counts as sharing one (before
2026-10-31 the words shared none, which favoured words with a letter twice). The **lockdown** daily
is a single word with 6 tries and 5 hearts. The **blind** daily is a single word with 10 tries,
played by the counts alone. The **equations** daily is one 8-tile equation with 5 tries, the same in
every language. The **mastermind** daily has no word and 6 guesses (it is missed if none of them has
every letter in the right place): what it says to each
guess is drawn from the date, the language, the number of the guess and the guess itself (from the
pool of words still possible, as in the random pool), so everyone who makes the same guesses gets
the same replies, and the daily always uses random pools. The **geography** daily (English only) is
one five-letter place name with 6 tries, drawn on the places' own curve by the date. The **duo** daily
is two words with 7 tries. The **rescue** daily, from 5 January 2027, is a single word with no limit,
opened by 3 words drawn from the date and the answer, so everyone gets the same ones. The **liar** daily is a single word with no limit, and tells everyone the same
lies. The **blitz** daily is one run a day: a chain of words drawn from the date, the same for everyone;
it is solved when at least one word is, and a **double fire** at five words or more. Today lists the dailies you chose (from game 4, in the choose sheet opened from today's count row; the choice is per word language, and the sheet says so); each row plays that mode's daily. The ones you hid are in the same sheet, where you can still play them. Each mode has its own streak, calendar and best. It is saved as you go, so closing the page
cannot reroll it, and it is played once a day. The end screen of a daily has **next daily** where free play has replay: it opens the first of your dailies not done today, in the order Today lists them. When every other daily is done (or you play classic only), the button is not there.

- **The day** is the calendar date in India (IST, UTC+5:30) for everyone, so the dailies change at the same instant all over the world (18:30 UTC). Today shows the time left;
  the first daily's note and a daily's end screen give that instant on your own clock (*23:00 your time*
  in Paris in winter), and a daily's title and end screen write its date as Today does (*fri 18 dec*).
- **The clock.** So that the device clock cannot be set to another day, the app asks the server it
  is hosted on for the time (the `Date` header of one request, nothing else, no other service)
  when it starts, and again before opening the daily if the last answer is over ten minutes old.
  After that the time moves on by a monotonic clock that the player cannot change, so changing
  the device date afterwards does nothing. **If the server cannot be reached, the system time is
  used**, quietly, so the daily still plays offline. Anything saved on the device can of course
  still be edited by the person who owns it.
- **The streak** counts the days in a row on which a daily was solved **in that language and mode**: each
  language and each mode has its own streak and its own calendar (see [Languages](Languages)). A day not played
  yet does not break it; a day missed does. The end of a daily shows the streak of its own language and mode as
  that day left it, so a lost daily shows streak 0. Today shows each daily with its mode icon in a square (green solved, yellow in progress, red when missed) and a flame with its streak. The you tab has a streak card that swipes between modes: the last seven days, today last, with a green flame for a solved day (two for a double fire), a skull for a lost one and a dim flame for a day not played, and a month view whose arrows go back through the months. A tap on any day up to today opens it: a day played opens as it ended (a finished day is kept, with a blind one's colours; one from before that is played back from the history), and a day missed or left unfinished opens as practice (no streak, statistics, achievements or lex). A **double fire** is a daily solved in three guesses or
  fewer, or with every guess at 80 skill or more.

## Sharing a game

Every finished game that has a link has a **share** button on its end sheet, beside review: every
daily, ordinary
games (every mode with a word to hash) and made puzzles. It opens a sheet with your name from the
profile (it can be edited, or left out with *add my name*), a preview of exactly what is sent, and
**copy** or **share** (the phone's share menu). The text has no squares: players know their friends'
openers, so it gives only who, the day, the result, the totals and each try's numbers:

```
maya · lexodle daily · thu 17 dec
classic · solved in 4 of 6
skill 64 · luck +39% · risk 62

each try: skill · luck · risk
1  89 · +58% · 32
2  66 · +48% · 16
3  2 · 0% · 100
4  99 · +50% · 100

https://aaronified.github.io/lexodle/#/puzzle?l=en&m=classic&d=2026-12-17&by=maya&id=k3x7&c=0&r=…
```

A liar game gives its guesses and the lies caught, and a blitz run the words solved. A blitz run of free
play has no puzzle to name, so its link opens the app.

A duo, a quartet or a relay race gives skill and luck (no risk) and the try each board was solved on;
a hint is said after the result and on the try it came before.

The link is the sync: nothing goes through a server. A daily goes by its date (`d=`), as everyone
has the same one; any other game by its words, hashed (`w=`), with the length, the tries and how the
words were drawn (`dr=s` by the curve, `dr=f` by frequency, left out when equally likely), which it is
scored by; a made puzzle by its own link. On top, it carries the sender's name (`by=`, when given), a short id
made once per install (`id=`), the avatar colour (`c=`) and the guesses (`r=`, disguised so a chat
does not show the answer). The app finds a hashed word by hashing the words of that length in the
language until one matches; a hash is a disguise, not a secret.

Opening a link:

- **today's daily** opens as your own daily, scored as if you had opened it from today;
- **a daily of an earlier day** plays as an ordinary game: it counts in the statistics, the achievements
  and the lex, but it is not that day's daily (no streak and no daily score);
- **any other game**, drawn at random or made by someone, plays as an ordinary game and counts too,
  once on a phone; left half played, it comes back as it was. A puzzle you made yourself is not
  scored on your own phone;
- **a game already played on this phone** (the same daily, or the same words in the same mode,
  length and tries) starts nothing and counts nothing again, however often the link is opened: it
  opens that game as it ended, from the history.

Who sent it shows under the bar of the game: each sender with their initial in their colour, their
name and the try they finished on (✕ when they did not solve it). The senders are kept on the phone
for 30 days, one per id, not backed up and never logged. An older link with the guesses in plain
(`g=crane.slate`, as the history's link button still copies) opens already played, and is not scored. A
link with a damaged hash, a day still to come, or a language or mode the app does not know, opens
the home page instead. On Android the link opens the app itself; elsewhere it opens the web app.
