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

**Learn** is a tab (from game 1; until game 24 it holds only a how to play for each open mode, a short lesson of the rules and the screen; from the second guess, **got it** hides the tip shown and the lesson goes on). From game 24 the learn home holds a strategy
guide for the mode, the how-to-play lesson, the opening and the styles lessons (for classic, blind and mastermind also how to master and guess the best, a quiz of four guesses), five drills
(read the clue, practise a word, choose the best, closing, three words) and *my words*. Each drill
shows how it has been going in the language you chose (a row of blocks for the skill of
the last twelve, and the last result), and the home shows the days in a row you have learned something.
Learn always works at one length, whatever free play is set to: 5 letters in every word mode, 8 tiles
for the equations. The line under the mode slider says so for every mode, and keeps the same room
whichever mode is chosen, so the slider stays where it is.
The mode pills at the top of learn browse a mode for learn alone: the free play mode, the streak
card, the playstyle and the solver stay on the mode you play. Learn starts on your free play mode,
and goes back to it whenever you choose another free play mode. What
you do there is kept on the phone, in backups, apart from the game history.

**Practise a word** shows you the answer and asks you to find the best
guess at each step. Guess as usual; after each guess it gives the skill of the guess and the best
guesses there were, and the words that still fit the clues are listed at the bottom (the 120 most
common; tap one to use it). It uses the language and pool you set, at the length of learn, has no tries, is not
scored and is not kept in the history. Solve the word and start another. In mastermind it shows no answer: the opponent replies as in the game, and each guess is judged by its split.

**Why a guess scored as it did.** Tap the line under a guess. It says how the guess split the
words that fitted (the groups, the biggest group, the words expected to be left and the bits),
how the best guess split them, and what the difference was: more groups, a smaller worst case, or
that the best guess could itself have been the answer.

**Hint.** Before you guess, the hint button gives the best guess in three steps: its first letter,
then the word (tap it to use it), then why it is the best. Each press is one step.

**How to master** (classic, blind and mastermind) is a game with a hidden word, with every number to hand. In blind, every coloured tile has an *i* that says why, and the red dots are exact (see [Blind auto-colouring](Blind-colouring)); a long press on a key explains it: how many of the words that fit have the letter in place, elsewhere, or not at all, and why the fill is a chance, not a count. A letter that is not certain never fills its key, so a likely word does not look like a sure one. A swipe left along a row clears its colours.

**Undo** takes the last guess back, with the words that fitted before it, so you can try another.

**Styles.** A playstyle is two habits: three in the opening (a gambler, a maximiser, an eliminator)
and two at the end (a closer, a prober); see [History and playstyles](History-and-playstyles). Every
guess learn mode grades says which habit it counts as and the numbers behind it (its risk, its rank
among the guesses, the fresh letters, whether it fits the clues), by the same rule the playstyle
uses, or why it counts as none; and what the best guess counts as. **The styles** lesson teaches
the five: the rule, when each is the right guess to play, and a real example worked out for your
language (an opening position for the three, an endgame for each of the two).

**Luck** cannot be taught: you pick the guess, never the answer. Learn mode explains it instead. Each
graded guess says what its luck was and that it was the answer's doing, and the styles lesson shows
one guess by where the answer is: a big group leaves many words (unlucky), a small one few (lucky),
and weighted by their chances the luck over all answers is exactly 0.

**Choose the best** shows a position, the guesses made so far with their colours and how many
words still fit, and four words. Pick the one that tells the words that fit apart best. It says
whether you were right (nothing offered did better), the skill of every option, and why, in the
same words as learn mode. **Show the groups** lays out every option step by step: the colours each
group of words would show, how many words are in it, the chance the answer is there, the bits that
gains, and what it adds to the words left on average (the sum is the number shown), with the group
the answer was in marked. A round is ten positions, with how many you got right and the average
skill at the end. The positions come from a random word of your language that one or two
common guesses have been played against. Words already played, or that tell nothing, are not
offered. It is not scored and not kept in the history.

**Closing** is the endgame: three to ten words fit and two or three tries are left. Four guesses are
offered and the right one is the guess most likely to win in time. Each is graded by the exact
chance, worked out over what could follow, so a word that cannot be the answer but splits the rest
(so that the next guess is nearly sure) can beat a word that fits. It says for each: whether it can
be right now, how it splits the rest, and the chance it wins within the tries. In mastermind, which has no fixed word and no tries, closing asks which guess splits the last words best instead, with no win chances. Ten positions make a
round.

**The opening** is a lesson, not a quiz: the best first guess for your language, how it
splits the words, and the first guesses nearly as good (tap one to compare). Below it, the five
likeliest replies to the first guess, with how much of the words each covers; for each, the best second guess and about how many words
are left after it, and the best third guess after that. Tap an outcome for the other good second guesses and the words that fit it, or any other colours you set or draw by chance. The
second guesses are worked out one outcome at a time, so the list fills in.

**Three words** asks for three words to play first, whatever the answer. The better the colours of
the three tell the words apart together, the surer the fourth or fifth guess. Each set is scored on
every word of the list: the bits after each word, the groups the answers fall into, the words left
on average, and the chance of winning by the fourth guess (the best word of each group) and by the
fifth (the best word, then the best of what its colours leave; a lower bound for very large
groups). Skill is its bits against the best sequence the app found: a search that takes the best
opening guesses and adds, one at a time, the word that tells the most, so there may be a better set.
The three need not start with the best opener, and the order does not change what they tell.

**Read the clue** shows a guess with its clues (the counts, in blind) and four words; pick the one
that fits every clue. A wrong pick shows the colours it would have given. Ten to a round. In
choose the best, closing and read the clue the keys 1 to 4 choose, and enter goes on.

Every learn page works in every mode, on the words of the mode in view (the equations, the places,
or the words of the language), and its address names the mode (`#/equations/learn/free`). A learn page keeps its game when a popup opens over it.

**Achievements.** Learning earns [achievements](Achievements): words practised well, flawless
words, rounds and perfect rounds of the drills and of read the clue, sets of three words, words found with no hint, learning in several languages, a streak of days, and a full
lesson (practice, choose the best, three words and closing in one day). Each mode counts its own. A word typed straight in, with the answer in front of you, does not count; what counts
is the quality of the guesses. They show at the end of a word or a round, and are kept once for
you, not per language.
