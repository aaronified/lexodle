# Solver and learn mode

## Solver

The **solver** (open it from the **solver** row of you, from game 6; it works in every mode) helps with a game you are playing
elsewhere. It opens on your free play mode (never on a mode you were only browsing in learn). Its own settings sheet picks the mode, the language and the length, for the solver alone, and leaves the game's settings as they are; the difficulty and the tries are the game's
(the answer is one of the words of the chosen pool, and it counts the tries). Type each guess, tap
its tiles to match the colours the game showed (grey, wrong place, right place), and add it. It lists the
words still possible, most likely first, and recommends the next guess: the word that leaves the
fewest words in expectation, drawn from the 600 likeliest of the words still possible plus the 600 most frequent words the
game accepts.

The advice follows the tries left: with two left it picks the guess most likely to solve it by the
last try (the most groups, weighted by how common each word is), and with one left only the
likeliest word that fits, since nothing else can win. Tap a word to use it as the next guess. Each round also offers five alternative guesses with the words expected to be left; tap one to see how the words that fit would split by colour, a bar for each group. Every solver works on the whole word list, from the colours you enter alone. A row that is a guess of a game you have not finished (a game kept for resuming, or a daily half played) stops it: it lists no word and recommends nothing until that game is over. It never looks at the answer, so it cannot give one away.
Guesses are scored over every word the game accepts, and the answer is looked for among all of
them; the *word draw* setting in mode settings (sigmoid curve, every word, by frequency) sets how
much likelier commoner words are taken to be.

In the **quartet** and the **relay race** the solver follows the mode too (and counts the extra
tries those modes give). Type each guess once. In a quartet, tap the colours each unsolved board
showed; in a relay race, those of the board that is on. It narrows every board and recommends the
next guess for them together, the one with the best skill across the boards (each weighted by how
much is left to find out on it, as in the review), and on the last try the word that fits the most
boards. When a relay race opens the next board it already has every earlier guess applied, so tap
in the colours that board showed for each of them; any row can be corrected by tapping its tiles.

## Learn mode

**Learn** is a tab (from game 4; until game 24 it holds only a how to play for each open mode, a short lesson of the rules and the screen; from the second guess, **got it** hides the tip shown and the lesson goes on). From game 24 it shows, top to bottom:

- **how to play**: the same bar as free play on today. Turn it to a mode and press **learn** for that mode's lesson.
- **the maths behind it**: one real position of your language, in four tabs.
  - **bits**: the words a clue leaves; try the answers, and see what halving them is worth.
  - **skill**: four guesses, how each splits the words left, its expected gain and its skill.
  - **luck**: where the answer can be for each guess, and what that answer is worth.
  - **risk**: the chance of gaining less, or more, than a guess's average.
- **classic / blind / liar**: the pills switch the material below.
  - classic: **how to master**, **the opening** and **guess the best**.
  - blind: **how to master**, **what a count says**, **comparing guesses** and **pencil**.
  - liar: **how to master** and **spot the lie**.
- **solver**, opening on classic (from game 6).

Learn always works at one length, whatever free play is set to: 5 letters. It browses its own mode and leaves the free play mode as it is.

**How to master** (classic and blind) is a game with a hidden word, with every number to hand. In blind, every coloured tile has an *i* that says why, and the red dots are exact (see [Blind auto-colouring](Blind-colouring)); a long press on a key explains it: how many of the words that fit have the letter in place, elsewhere, or not at all, and why the fill is a chance, not a count. A letter that is not certain never fills its key, so a likely word does not look like a sure one. A swipe left along a row clears its colours. **Undo** takes the last guess back, with the words that fitted before it, so you can try another. In liar, how to master is the guide to reading lies.

**The opening** is a lesson, not a quiz: the best first guess for your language, how it
splits the words, and the first guesses nearly as good (tap one to compare). Below it, the five
likeliest replies to the first guess, with how much of the words each covers; for each, the best second guess and about how many words
are left after it, and the best third guess after that. Tap an outcome for the other good second guesses and the words that fit it, or any other colours you set or draw by chance. The
second guesses are worked out one outcome at a time, so the list fills in.

**Guess the best** shows a position and four guesses: which splits the words left best, or got the
luckiest reply. The keys 1 to 4 choose, and enter goes on. Ten answers make a round.

**Spot the lie** shows a few rows of a game of liar against a hidden word, one tile of each lying.
Tap the lie of every row. Boards are made so that only one set of lies fits the words the game
accepts, so each can be reasoned out. They start at 3 rows and grow to 6 as you solve them. It
is not scored.

**Achievements.** Classic and blind learning earns [achievements](Achievements): words solved well in
how to master, flawless words, words solved without looking at the words or the best guess, and (classic) rounds of guess the best.
They are kept once for you, not per language.
