# Offline and privacy

Lexodle keeps what you play on your device. If you sign in, your games go to Lexodle's own server too,
so that you have them on every device you play on, and so that you can play with friends. Only gameplay
is collected, with the profile name, icon and colour you chose in the app. Nothing is ever sold. See
[Signing in](#signing-in) and [what other players see](#what-other-players-see).

Everything the app draws with is in the app, so a page or a phone asks no other site for a font, an
emoji, an icon or a flag:

- **Text** is JetBrains Mono, bundled. `python tools/check_glyphs.py` run from
  `app` (needs `pip install fonttools`) checks that it has every character the app can show: all the letters of
  every word list, the language names and the interface text. A character it lacked would be drawn
  from a fallback font, which a web page fetches from a font server.
- **Flags** are SVG files in `app/assets/flags` (the Twemoji graphics, and the Catalan flag drawn
  for the project), not emoji: an emoji needs a font the device may not have, Windows draws no
  flags, and a web page fetches an emoji font.
- **Sounds** are WAV files in `app/assets/sounds`.
- **Icons** are the Tabler SVGs in `app/assets/icons`; the Material icons font ships with Flutter.
- **The web build** is made with `--no-web-resources-cdn` (see the deploy workflow), so CanvasKit
  is served with the app instead of from a CDN.

What the app does ask for:

- **Wiktionary**, for the meaning of a word. Each language is looked up in its own edition:
  en.wiktionary.org for English; fr, es, it, pt, ca, ro, de, nl, sv, da, pl, cs, hu, tr and id on
  the edition with that code; Norwegian (nb) on no.wiktionary.org. The answer is looked up as soon
  as a game starts, so the end screen has it (in the mastermind, when one word is left), and when
  you save a word or retry a saved one. A lookup that fails is tried again after 4, 12, 30 and 60
  seconds, while the game goes on. The word looked up is sent (for a form, its root word too); your
  name, games and guesses are not. The request says it comes from lexodle, with its version and this
  repository's address, as Wikimedia asks. A saved word keeps a copy of its entry and opens without a lookup.
  An entry found is also kept on the phone for 7 days after it was fetched, so the end screen and the
  history show it again without a lookup, offline too; after that it is deleted and looked up again
  when next wanted. A word with no entry is not kept (it is asked again, in case one was added).
- **English Wikipedia**, at the end of a geography game: the app asks for the place's summary and
  photo (en.wikipedia.org, and the photo from upload.wikimedia.org), and a search by its name when the
  place has no known page. Only the place is asked for,
  nothing else is sent. The map is drawn in the app.
- **Pronunciation audio**, from upload.wikimedia.org (Wikimedia Commons), only when you tap the
  speaker.
- **The time**, from the site the app is hosted on (see [Daily word](Daily-word)).
- **Updates** (Android only): unless "check automatically" is off, the app asks GitHub's releases
  API (api.github.com, no account) for the newest version each time it opens. Updating downloads the
  APK from the GitHub release. See [Updates and support](Updates-and-support).

- **Lexodle's server** (lexodle.aaronified.workers.dev), only if you sign in. See
  [Signing in](#signing-in).

If any of these cannot be reached the game carries on, quietly.

The opening of a word list (the best first guess, scored ahead) is the one other thing it asks for:
the web app reads it from this repository's `precomputed` branch on GitHub when a list is large, and
the phone downloads it only when you tap download in the settings (**faster openings**), after being
told the size. Both are plain requests for a public file; nothing about you or your games is sent.
Without them the app works the opening out itself, slower.

Links (learn more, the entry on Wiktionary, a place on Wikipedia, the UPI button) are opened by your
browser or UPI app only when you tap them. A shared game's text and link (with the name you give, if
any) go to the clipboard or Android's share menu only when you tap copy or share, and to the app you
pick there. Nothing else leaves the device, unless you sign in.

## Signing in

Signing in is a choice, and the app is the same without it. The first launch asks once and can be skipped;
the button is always on the **you** tab, under your name. It opens Google's
account picker, and Google tells Lexodle's server which account it is.

What the server keeps for you:

- your finished games with their guesses, and what comes of them: dailies, streaks, achievements,
  playstyles, the lex balance, what you did in learn, and the words you collected;
- a number that Google gives to your account, so that you are recognised on the next device;
- the devices signed in, each as a code that means nothing elsewhere, and the day it was last used.

It does not keep your email address, name or photo. Google's answer has the address in it, which the app
shows you on the device so you know the account. Your settings and your saved words stay on the device.

Each game is sent a few seconds after it ends. With no connection the games wait on the device. Both the
app and the server log only that something went wrong and of what kind, never a word or a guess.

**Signing out** leaves the games on the device, or clears them there if you ask for that (on a shared
phone, say). **Delete account** erases everything on the server at once, for all your devices, and leaves
the games on the device you hold.

On the web, Google's button is drawn by Google's own script, as Google asks. The page loads it only when
it shows: at the first launch, and on the **you** tab, without being signed in.

## What other players see

Leaderboards, friends and versus work only when you are signed in. For them the server also keeps your
profile's name, icon and colour, a player ID of eight letters and digits that it gives you, how each daily
went, your friends and whom you blocked, and your versus games.

- **Leaderboards** count every signed-in player, but show a name, icon and colour only for those who turn off
  **stay anonymous**. It is on until you turn it off, right below the sign-in button, and is asked again when
  the games on the device are added. Afterwards it is on the **you** tab under your name, in the profile
  card's sheet and on the leaderboard, both ways. Everyone else is "a player", and so is everyone who gave
  no name: a name is optional, and never taken from Google.
- **Your playstyle** opens with a tap on your line of a leaderboard: the style, the average skill, luck and
  risk it comes from, your habits and the number of games. It opens for "a player" too, with no name, icon,
  ID or button. Friends also have it on your page.
- **Combined numbers** never show one player: how many friends and what share of everyone finished a daily, on
  the today tab; the averages of friends and of everyone at the end of a daily, on the leaderboards and in the
  history; and how many have a playstyle or a level of an achievement. The server leaves out an average of
  fewer than 5 players, or of fewer than 2 friends. **Everyone** is whoever finished at least one game on
  that day, or in those days (the last 30 for playstyles and achievements), signed in. Before you finish a
  daily you are told only how many finished it, not how it went.
- **Friends** see your name, which dailies you finished and your streak. How a daily went (tries, skill, luck,
  risk, your guesses, and whether you used a hint) shows to a friend only once they finished that daily too.
  Nobody is your friend unless you both agree, and you can end it or block a player at any time.
- **The end of a daily** shows the numbers of everyone who finished it, with no names.
- **Versus**: the players in it see how you did and your guesses once they finish theirs. In a live versus
  the other one also sees the colours of each row as you make it and how many letters you have typed,
  and the letters only once their own game is over. Your name shows only if you turned off **stay anonymous**
  or they are a friend.
- **Search** finds a name only of a player who shows it. Your ID finds you, but not your name.

The profile photo never leaves the phone, and nothing of your Google account is shown to anyone.

### How often the server is asked

What the server answered is kept on the device, for your account only, and is not asked for again while it
is new enough: today's leaderboard for 10 minutes, those of 7 and 30 days for an hour, the today tab's counts
and your friends for 15 minutes, and how many have a playstyle, an achievement or a trend for 6 hours.
Opening a page again, going back to a tab or starting the app again asks nothing meanwhile, so what other
players did can show that much later. What you do yourself shows at once: after a daily, a change of your
name or a new friend, the leaderboard is asked for once more. Today's leaderboard is not asked for before
you finished the daily, as the server gives it to nobody else.

Coming back to the app sends the games that wait, and looks for games from your other devices if it did
not in the last 2 minutes. Your playstyle's numbers are sent when the playstyle changes, or every 6 hours.
Versus games are not held back: a live one, and sending how yours went, go at once. Signing out or deleting
the account clears what was kept. The server itself also works out what everyone adds up to once in a
while, not for each request; your own line and your friends' are always as they are now, and a name you hide
is gone at once.

These times can be changed for every app from `app/web/server.json` on the site (a `fresh` block, in
minutes), without a new version: the app reads that file at each start, when you are signed in.

## Permissions (Android)

Internet, notifications (asked only when you switch reminders on) and run at startup (so reminders
come back after a restart). No storage, location, contacts or camera permission. The Downloads copy
of a backup needs none.

## What is kept, and where

Your games, playstyles, streaks and achievements are kept in the browser's storage (or the
phone's). The backup in the settings saves them all, per language, as one file you keep: with them
go the settings and reminders, the learn history, the saved words (with their entries), the
collected words and the lex balance. Not in it: your profile name and avatar, and the optional
photo.

- **Reminders** are local notifications scheduled on the phone (Android only). Nothing is sent.
- **The profile photo** is a copy of a picture you chose, kept as `profile.jpg` in the app's own
  storage on the phone. It is never uploaded and never backed up.
- **Also on the phone**, in the app's own files: the log (`files/logs`), the automatic backups
  (`files/backups`), downloaded openings (`files/lexodle-precomputed`), a cache of up to ten
  openings, and the Wiktionary entries fetched in the last 7 days (`files/wiktionary-cache`, at most
  1,500, one small file each of about 1 KB). The entries are only a copy of what Wiktionary shows:
  they are not in the backup and count for nothing. The web build keeps no entries between visits.
