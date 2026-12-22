# Blind auto-colouring

A blind guess shows only two counts: how many letters are in the right place and how many are
in the word but in the wrong place. Which letters they are is left to you. The game can colour the tiles that the
counts settle on their own, and mark the colours you pencil that cannot be true. It does this in two
places, with two different depths:

| | In a game | In learn mode (how to master) |
|---|---|---|
| Logic | the **obvious rules**: one guess's counts at a time | the **exact logic**: all the guesses weighed together |
| Coloured for you | what a glance at the counts settles | every tile that has one colour whatever the word is |
| Red dots | the plain ones: what the counts and the coloured tiles show at once | exact: every colour that cannot be true, with its partners named |
| Why a colour | the tile is dotted | an *i* on every coloured tile says why |
| Setting | **colour logic** (on by default), in the mode settings of blind | always on |

Neither reads the word list. The colours are worked out from the guesses and their counts alone, so
nothing shown can tell which dictionary words still fit.

## What the counts say

The word is a string of letters. A tile (a letter at a place of a guess) has a colour that depends on
the word alone:

- **right place** when the word has that letter at that place;
- **wrong place** when the word has the letter elsewhere, and a copy of it left for this tile;
- **grey** otherwise.

For a letter the guess has once, grey means the letter is not in the word, and wrong place means it is in
the word and not here. For a letter the guess has twice or more, a grey copy only says the word has
fewer copies than the guess shows. So the wrong place or grey of a doubled letter belongs to that row and
carries to no other.

A row's two counts are the constraints. The right places are those where the word has the guess's
letter. Right and wrong places together are the right letters: for each letter, as many copies as the
word and the guess both have.

What carries from one row to another: a right place is a fact of a letter and a place, so it is the same on
that tile in every row. A letter that is out of the word is grey wherever it stands.

## In a game

With the **colour logic** on, the game colours what its **obvious rules** settle. Each rule reads one
guess's counts, given the tiles already settled, and they are repeated until nothing new follows:

1. **None right.** A guess with no right letter rules all its letters out. A letter that is out is grey on every tile.
2. **All found.** When the settled tiles of a guess already make up all its right letters, its other tiles are grey, and a letter whose tiles in that guess are all grey is out. *Savvy* with 2 right places, once s and a are settled, leaves v, v and y grey, and v and y are out.
3. **All right.** When the open tiles of a guess are as many as the right letters it still lacks, each of them is right: its letter is in the word, and it is in the wrong place when it cannot be in the right one.
4. **In place.** A right-place tile is its letter at its place, so that letter at that place is right in every guess and no other letter is right there. When the tiles that can still be right are as many as the right places the guess still lacks, they are right.
5. **Together.** Guesses that share no letter and whose right letters add up to the length of the word hold every letter of it, so every other letter is out.

A tile the rules settle carries a small dot and you cannot change it. The dot is black in the light
theme and white in the dark one, whatever the tile's colour (in Learn mode, the *i* on such a tile
is drawn the same way). The letters the rules put in
the word or out of it colour the keyboard: a letter that is out is grey, one that is in is never grey.
A grey copy of a doubled letter says nothing of the letter on the keyboard, unless every copy of it in
the guess is grey, which puts the letter out.

What only follows from several guesses weighed together is left to you. If *minds* has one right
letter, m or s, and *blimp* put m in the word, it is the m: the exact logic says so and the game does
not, until you find it. A won game adds nothing to the colours.

### Your pencil and the red dots

A tap on a tile of a past guess pencils a colour on it (right place, wrong place, grey, none, passing over any
colour the row's counts have no room for); a tap on a tile of the row you are typing moves the cursor
instead. Each tile keeps its own colour. In a game a pencilled tile gets a **red
dot** when its colour cannot be true by what is plain on the board:

- a row with more right places or more wrong places than its counts, or a row coloured all over that does not match them;
- two different letters right at one place (both get the dot);
- **a letter cannot be grey and in the word.** When every copy of a letter in a guess is grey, the letter is out of the word, so a wrong place or right place of that letter in any guess clashes with it, and both tiles get the dot (a grey *l* in *loads*, a wrong-place *l* in *child*);
- **a right place is a place.** A letter right at a place cannot be grey or in the wrong place at that place in another guess;
- a tile with no colour of its own counts as the colour the logic proves for it, so a grey pencilled on a letter the logic proves is in the word gets the dot.

The game does not give away a long deduction with a dot: a colour that only a chain of guesses rules
out is left for you to find.

### Dots on plain tiles

A tile with no colour carries a small dot in the corner when its letter is coloured on another tile: grey if the letter is grey there, wrong place if it is in the wrong place there, right place if it is right there (right place before wrong place before grey, as on the key). It only says the letter has a colour somewhere; the plain tile's own place may well be a different one. Learn mode shows the same dots, and the help sheet teaches them with the auto-colour rules. The blind lesson's first guess always gets 0 right, 0 elsewhere (its word is one that shares no letter with the guess, fixed among those at the second guess), so all five tiles are settled and dotted at once; its coach line then explains each kind of dot the first time the board shows it, with an example tile: a settled dot, then a grey, wrong-place or right-place dot on a plain tile.

### At the end

The finished board keeps the colours the player gave it (pencilled, or fixed by the counts); a tile left plain stays plain, and the winning guess is all right places. A tile whose pencilled colour was not the real one has a red edge and a soft red glow. The red dots and the plain-tile dots are gone by then.

## In learn mode

**How to master** has a blind game with a hidden word and every number to hand (see
[Solver and learn mode](Solver-and-learn-mode)). Its colouring is the **exact logic**, a search over
every word the counts allow: a letter for each place, and a number of copies for each letter. The
search is bounded by a count of steps, never by a clock, so the same guesses always give the same
colours. If it ever runs past its budget it says so in the app log and falls back to the obvious
rules, which find less and never lie.

- **Every settled tile is coloured.** A tile is *forced* when it has the same colour in every word that fits the counts, whether one guess says so or several do together. A letter is in (out) when every word that fits has it (lacks it). The *minds* and *blimp* case above is coloured here.
- **Every colour has its reason.** A coloured tile has a small *i*: solid on a tile the counts set, faint on one you pencilled. It opens why: *forced by guess 3 alone* or *forced by guesses 2 and 4 together*, with the sentence of the obvious rule when one applies; for a colour you pencilled, how many of the words that fit agree with it, or that none does.
- **Exact red dots.** A pencil is *conflicting* when no word that fits gives every pencilled tile its colour. The red dot is on every pencilled tile that takes part in a smallest conflict, so a pencil that can be true has no dot, and a tile that every way of mending the pencil keeps is not dotted. The *i* names the partners ("it cannot be true together with the wrong-place m of guess 3"), or says that no word gives the tile that colour.
- **Keys.** A long press on a key explains how likely its letter is in place, elsewhere or out, over the words that fit; a letter that is not certain never fills its key.
- **The first lessons** of the blind mode use the obvious rules of a game.

## Code

| File | What it holds |
|---|---|
| `app/lib/blind_obvious.dart` | the five obvious rules, with the sentence that says why |
| `app/lib/blind_logic.dart` | the exact search, the plain red dots and the exact ones |
| `app/lib/blind_pencil.dart` | the pencil: the tap cycle, what is shown, the keyboard colours |
| `app/lib/master_game.dart`, `master_page.dart` | learn mode's game and the *i* behind each tile |

The maths and the proofs are in [the paper](https://github.com/aaronified/lexodle/tree/main/docs/paper).
