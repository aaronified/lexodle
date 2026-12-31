"""Build the lists of words that are guesses and never the answer.

A word is in assets/words/<code>.txt because a Hunspell dictionary or the
English Wiktionary has it. The Wiktionary has misspellings, chat words and words
of other languages too (untill, bruh, ooooh), so an answer has to be in a spelling
dictionary, or be one of the words kept by hand in keep_words.py. Every other word
goes in assets/words/undrawn/<code>.txt, most frequent first within a length.

The dictionaries are the ones build_words.py filters by. No dictionary has all
the forms of its language (the Norwegian one lacks noen and poeng, the Hungarian
one nekem and jogok), so in the languages of SECOND a word that LibreOffice's
own dictionary has is fine too. The English and the Swedish ones of LibreOffice
hold many names and foreign words, so they are not asked. Russian and Ukrainian
have an empty one: their dictionaries were the whole filter.

A word taken off or put on a list changes the draw: give it a day of its own
(see dictionaryAnswersFrom in lib/retired_words.dart) once a list has shipped.

Usage:  python build_undrawn.py          every language
        python build_undrawn.py en de    just these

Needs:  the hunspell command (apt install hunspell). Dictionaries are downloaded
to tools/dictionaries/ (not committed).
"""
import re
import subprocess
import sys

from build_words import APP, DICTS, HUNSPELL_ONLY, LANGS, LIBRE, OUT, fetch, get
from keep_words import is_kept

UNDRAWN = OUT / "undrawn"
SECOND = {
    "es": ["es/es_ES", "es/es_MX", "es/es_AR"],
    "fr": ["fr_FR/dictionaries/fr"],
    "de": ["de/de_DE_frami"],
    "it": ["it_IT/it_IT"],
    "pt": ["pt_BR/pt_BR", "pt_PT/pt_PT"],
    "nl": ["nl_NL/nl_NL"],
    "pl": ["pl_PL/pl_PL"],
    "da": ["da_DK/da_DK"],
    "nb": ["no/nb_NO"],
    "tr": ["tr_TR/tr_TR"],
    "ro": ["ro/ro_RO"],
    "cs": ["cs_CZ/cs_CZ"],
    "hu": ["hu_HU/hu_HU"],
    "ca": ["ca/dictionaries/ca", "ca/dictionaries/ca-valencia"],
}


def second(path):
    """A dictionary of LibreOffice, downloaded once."""
    folder, name = path.rsplit("/", 1)
    d = DICTS / "libreoffice"
    d.mkdir(parents=True, exist_ok=True)
    for ext in ("aff", "dic"):
        f = d / f"{name}.{ext}"
        if not f.exists():
            print(f"  downloading {path}.{ext}", file=sys.stderr)
            get(LIBRE.format(c=folder, f=f"{name}.{ext}"), f)
    return d / name


def missing(words, dictionary):
    """Those of [words] that [dictionary] does not accept."""
    run = subprocess.run(
        ["hunspell", "-i", "utf-8", "-d", str(dictionary), "-l"],
        input="\n".join(words) + "\n", capture_output=True, text=True, encoding="utf-8", check=True)
    out = set(run.stdout.split())
    # (a dictionary that does not open prints nothing, which would accept all)
    if "xqzzkwv" not in out:
        raise RuntimeError(f"{dictionary} was not read: {run.stderr[:200]}")
    return [w for w in words if w in out]


def plain_spellings(code):
    """The plain spellings that take the place of borrowed words with an accent."""
    text = (APP / "lib" / "plain_spellings.dart").read_text(encoding="utf-8")
    m = re.search(rf"^  '{code}': \{{(.*?)\}},", text, re.S | re.M)
    return re.findall(r":\s*'([^']+)'", m.group(1)) if m else []


def build(code, dirs):
    lines = (OUT / f"{code}.txt").read_text(encoding="utf-8").split("\n")
    words = [line.split("\t")[0] for line in lines if "\t" in line]
    words += [w for w in plain_spellings(code) if w not in set(words)]
    left = [*words, "xqzzkwv"]
    dictionaries = [fetch(d)[0] for d in dirs] + [second(p) for p in SECOND.get(code, [])]
    for d in dictionaries:
        left = missing(left, d)
        if code == "de":  # German writes its nouns with a capital
            nouns = set(missing([w.capitalize() for w in left] + ["xqzzkwv"], d))
            left = [w for w in left if w.capitalize() in nouns or w == "xqzzkwv"]
    out = [w for w in left if w != "xqzzkwv" and not is_kept(code, w)]
    by_length = {}
    for w in out:
        by_length.setdefault(len(w), []).append(w)
    (UNDRAWN / f"{code}.txt").write_text(
        "".join(" ".join(ws) + "\n" for _, ws in sorted(by_length.items())), encoding="utf-8")
    print(code, {n: len(ws) for n, ws in sorted(by_length.items())}, "of", len(words), file=sys.stderr)


def main():
    UNDRAWN.mkdir(parents=True, exist_ok=True)
    only = set(sys.argv[1:])
    for code, _, _, _, dictdir, _ in LANGS:
        if only and code not in only:
            continue
        if code in HUNSPELL_ONLY:
            (UNDRAWN / f"{code}.txt").write_text("", encoding="utf-8")
            continue
        build(code, dictdir if isinstance(dictdir, list) else [dictdir])


if __name__ == "__main__":
    main()
