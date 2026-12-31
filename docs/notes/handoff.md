# Handoff, 31 December 2026

What is under way and what was decided, for whoever picks it up next. Pull request and branch states move: check them on GitHub first.

## Rules that hold

- A mockup or pictures before a new screen merges. Pull requests merge when CI passes, except #494 (waits for its Play Games IDs) and #485 (paused).
- A release is needed before January 5 for the dated changes below. Release only when the owner asks.
- The server is deployed separately from the app, with the owner's approval.
- Later: a first-guess (precompute) run without "keep", once most phones have updated.

## Under way

| Work | Where | What was decided |
|---|---|---|
| Word packs and the adult pack | #518 (`word-packs`), #519 for the server's part; a draft for the rest | English only. 18+ by Google's age group. No daily: free play and duels, switched on in settings. Lengths with under 50 answers are greyed, with the reason. Never in the Play Store build |
| Custom modes | Draft to come; builds on #518 | Length, guess pools, answer pools, answer selection (sigmoid, frequency, random), rules that combine, solo or duel, 3 saved. What cannot combine says so; lockdown and blind never do. Rescue and time trial are rules here |
| Rescue mode | `rescue-mode`; draft to come | 3 given words with at most 3 different coloured letters between them, unlimited guesses, a daily |
| Blitz chain | #520 (`blitz-chain`) | Each word starts with the last letter of the one before, which fills the first row; then 5 guesses |
| Obscure words are never the answer | #521 (`dictionary-answers`) | Every language, from January 5 |
| Choppy animations | Draft to come | Seen on a 120 Hz phone with the scratch card tiles |

## Not started

### Liar redesign

First a mockup with a full, playable game that the owner can comment on; built only after approval. Decided:

- The keyboard always follows the board as it stands, marked or not, and changes when a tile is marked.
- Obvious contradictions show in red, as in blind. Red may say that rows cannot all be right, never which one lies.
- A repeated guess is refused.

Read in the code, not yet tried in play:

- `liarKeys` (`app/lib/liar.dart`) skips every row with no mark, and leaves a letter blank when a grey and a colour disagree. What a key shows then is still to be settled.
- `spentWords` in `app/lib/liar_page.dart` is empty, so repeats are accepted.
- The red dot of blind is `wrong` on `MarkTile` (`app/lib/ui.dart`); `gameRow` in `app/lib/row_game.dart` does not pass it on. The contradiction logic in `blind_logic.dart` works from counts, so liar needs its own.
- A long press on a key explains only marked rows (`_keyWhy`).
- These texts would no longer be true, in every language: `liarHelpKeys`, `liarHelpSame`, `liarGuideProof`, `liarGuideBlank`. The lesson and `app/test/liar*_test.dart` change too.

### Repeated guesses refused in every mode

`game.dart` and `multi_game.dart` refuse them (`gameAlreadyGuessed`). Liar does not. Check blitz, mastermind and relay. A repeat counts within one hidden word and costs nothing.

## Waiting for the owner's approval

- 12 other buttons that screen readers cannot open (found after #517).
- The game analysis cards.
