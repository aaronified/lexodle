"""Build the per-language word lists the Flutter app ships.

Every language is built the same way:

1. candidates: the words `wordfreq` knows for the language, in its own script
   (Latin letters, or the letters of ALPHABETS), 4 to 8 letters long, most
   frequent first;
2. filter: a candidate is kept if the language's Hunspell dictionary accepts it
   (inflected forms included) or en.wiktionary.org has it as a lemma or a form
   of the language (the dictionary lacks many words Wiktionary has, and the
   other way round), and it is not a Roman numeral or a swear word. Hunspell stores proper nouns
   capitalised, and the candidates are lowercase, so names (david, texas) and
   most abbreviations drop out. German nouns are capitalised in its dictionary,
   so German also tries the capitalised form;
3. the first POOL accepted words of each length are kept (30,000: in practice all), with a weight from
   their frequency.

Spelling variants (English US / UK, Portuguese Brazil / Portugal) are one
language each. wordfreq has one frequency list per language and the variants'
dictionaries filter it differently (colour is accepted by the UK dictionary
and not by the US one), so a merged language keeps a word if any of its
dictionaries accepts it, and its weight is the average of the weights the
variants give it: the full weight when every dictionary accepts the word, half
of it (two variants) when only one does, since the other variant never uses
it. The first POOL words by that averaged weight are kept.

Two things differ: Indonesian uses LibreOffice's dictionary (wooorm has none),
and the two Portuguese lists get a second filter, because the Portuguese
dictionary accepts many names in lowercase (paulo, maria, brasil). A word must
also have its lowercase page on en.wiktionary.org as a Portuguese lemma or
non-lemma form, which names do not. Finnish was dropped: no Hunspell dictionary
exists for it in either collection.

Russian and Ukrainian are written in Cyrillic: a candidate has only letters of
the language's own alphabet, so a word of the other one with a letter it lacks
(ы, і) is out at once. A word with an apostrophe or a hyphen is no single run of
letters and is out, as in every language. Their dictionaries are by far the
largest here and list the inflected forms, so they are the whole filter
(HUNSPELL_ONLY): Wiktionary is not asked. Russian ё is written е, as most
Russian text writes it: the two spellings of a word are one word, their
frequencies added up, and the line of a word that is spelled with ё has that
spelling as a third column, which is only used to look the word up.

Output (assets/words/): <code>.txt, lines of `word<TAB>weight[<TAB>spelling]`, sorted by weight
descending within each length; languages.json (names, flags, lengths, counts,
filter); SOURCES.md (the dictionaries and the licences they state).

Usage:  python build_words.py            build every language
        python build_words.py en-GB      build just these, keep the rest

Needs:  pip install wordfreq spylls pillow
Dictionaries are downloaded to tools/dictionaries/ (not committed).
"""
import json
import re
import sys
import time
import unicodedata
import urllib.parse
import urllib.request
from pathlib import Path

from non_words import is_non_word  # noqa: E402
from swears import is_swear  # noqa: E402
from abbreviations import is_abbreviation  # noqa: E402

APP = Path(__file__).resolve().parent.parent
OUT = APP / "assets" / "words"
# a Roman numeral, which no word list should hold
ROMAN = re.compile(r"^m{0,4}(cm|cd|d?c{0,3})(xc|xl|l?x{0,3})(ix|iv|v?i{0,3})$")
DICTS = Path(__file__).resolve().parent / "dictionaries"
LENGTHS = range(4, 9)
POOL = 30_000  # most words kept per language and length
MIN_POOL = 400  # a length with fewer words than this is not offered
EXAMINE = 250_000  # most candidates tried per length
FREQUENCY_ONLY_ZIPF = 3.0

# lists whose dictionary words also need a Wiktionary entry: the Portuguese
# dictionary accepts many names in lowercase (see the module docstring)
WIKTIONARY_REQUIRED = {"pt"}
# languages whose Hunspell dictionary is the only filter (see the docstring)
HUNSPELL_ONLY = {"ru", "uk"}
# the letters of a language that is not written in Latin letters, as the pools
# hold them (lib/own_letters.dart has the same); a letter of FOLD is written as
# another one
ALPHABETS = {
    "ru": "абвгдежзийклмнопрстуфхцчшщъыьэюя",
    "uk": "абвгґдеєжзиіїйклмнопрстуфхцчшщьюя",
}
FOLD = {"ru": str.maketrans("ё", "е")}
WIKT_API = "https://en.wiktionary.org/w/api.php"
WIKT_UA = "lexodle-build/1.0 (https://github.com/aaronified/lexodle)"

WOORM = "https://raw.githubusercontent.com/wooorm/dictionaries/main/dictionaries/{c}/{f}"
LIBRE = "https://raw.githubusercontent.com/LibreOffice/dictionaries/master/{c}/{f}"

# code, name shown in the app, language heading on en.wiktionary.org,
# wordfreq code, dictionary directory (None: no dictionary; a list: the
# variants of one language, merged), flag.
# A flag is "svg:<name>" (or "svg:<a>+<b>", two flags side by side, for a
# language that merges two variants), a file in assets/flags/ (Twemoji graphics, CC BY 4.0,
# and the Catalan flag drawn for the project). They are not emoji: an emoji
# needs a font the device may not have, and a web page fetches one.
LANGS = [
    ("en", "English", "English", "en", ["en", "en-GB"], "svg:gb+us"),
    ("es", "Español", "Spanish", "es", "es", "svg:es"),
    ("fr", "Français", "French", "fr", "fr", "svg:fr"),
    ("de", "Deutsch", "German", "de", "de", "svg:de"),
    ("it", "Italiano", "Italian", "it", "it", "svg:it"),
    ("pt", "Português", "Portuguese", "pt", ["pt", "pt-PT"], "svg:br+pt"),
    ("nl", "Nederlands", "Dutch", "nl", "nl", "svg:nl"),
    ("pl", "Polski", "Polish", "pl", "pl", "svg:pl"),
    ("sv", "Svenska", "Swedish", "sv", "sv", "svg:se"),
    ("da", "Dansk", "Danish", "da", "da", "svg:dk"),
    ("nb", "Norsk", "Norwegian Bokmål", "nb", "nb", "svg:no"),
    ("tr", "Türkçe", "Turkish", "tr", "tr", "svg:tr"),
    ("ro", "Română", "Romanian", "ro", "ro", "svg:ro"),
    ("cs", "Čeština", "Czech", "cs", "cs", "svg:cz"),
    ("id", "Indonesia", "Indonesian", "id", "id", "svg:id"),
    ("hu", "Magyar", "Hungarian", "hu", "hu", "svg:hu"),
    ("ca", "Català", "Catalan", "ca", "ca", "svg:ca"),
    ("ru", "Русский", "Russian", "ru", "ru", "svg:ru"),
    ("uk", "Українська", "Ukrainian", "uk", "uk", "svg:ua"),
]


def source(dictdir):
    """(url template, {local: remote}, origin) for a dictionary, or None."""
    if dictdir is None:
        return None
    if dictdir == "id":
        return LIBRE, {"index.aff": "id_ID.aff", "index.dic": "id_ID.dic"}, "LibreOffice/dictionaries"
    return WOORM, {"index.aff": "index.aff", "index.dic": "index.dic"}, "wooorm/dictionaries"


def get(url, dest):
    req = urllib.request.Request(url, headers={"User-Agent": "lexodle-build/1.0"})
    dest.write_bytes(urllib.request.urlopen(req, timeout=120).read())


def fetch(dictdir):
    """Download a dictionary once; return (path, licence text)."""
    tpl, files, _ = source(dictdir)
    d = DICTS / dictdir
    d.mkdir(parents=True, exist_ok=True)
    for local, remote in files.items():
        if not (d / local).exists():
            print(f"  downloading {dictdir}/{local}", file=sys.stderr)
            get(tpl.format(c=dictdir, f=remote), d / local)
    lic = d / "licence.txt"
    if not lic.exists():
        text = ""
        try:
            if tpl is WOORM:
                get(WOORM.format(c=dictdir, f="readme.md"), d / "readme.md")
                m = re.search(r"## License\s+(.+?)(\n\n|\Z)", (d / "readme.md").read_text(encoding="utf-8"), re.S)
                text = " ".join(m.group(1).split()) if m else ""
                # "Dictionary and affix file: [(GPL-3.0 OR MPL-2.0)](url). Rest: ..."
                link = re.search(r"\[([^\]]+)\]\(http", text)
                text = link.group(1) if link else text
            else:
                # LibreOffice's Indonesian dictionary ships LICENSE-dict: LGPL-3.0
                get(LIBRE.format(c=dictdir, f="LICENSE-dict"), d / "LICENSE-dict")
                head = (d / "LICENSE-dict").read_text(encoding="utf-8", errors="replace")[:200]
                text = "LGPL-3.0" if "LESSER GENERAL PUBLIC LICENSE" in head and "Version 3" in head else "see LICENSE-dict"
        except Exception as e:  # a missing licence line must not stop the build
            print(f"  could not read the licence of {dictdir}: {e}", file=sys.stderr)
        lic.write_text(text, encoding="utf-8")
    return d / "index", lic.read_text(encoding="utf-8")


def wiktionary_get(params):
    q = urllib.parse.urlencode({"format": "json", "formatversion": "2", **params})
    for attempt in range(6):
        try:
            req = urllib.request.Request(WIKT_API + "?" + q, headers={"User-Agent": WIKT_UA})
            return json.load(urllib.request.urlopen(req, timeout=60))
        except Exception as e:  # rate limited or a hiccup: back off and retry
            print(f"  wiktionary retry {attempt + 1}: {e}", file=sys.stderr)
            time.sleep(2 ** attempt)
    raise RuntimeError("Wiktionary did not answer")


def wiktionary_members(heading):
    """The lowercase single-word titles, 4 to 8 letters, that en.wiktionary.org
    files as a lemma or a non-lemma form of [heading] (for example Portuguese).
    Names are not among them: their lowercase titles are other languages' words
    or do not exist. The category listings are fetched once, 500 titles a
    request, and cached in a text file; the check is then a set lookup."""
    path = DICTS / f"wiktionary-{heading}-members.txt"
    if path.exists():
        return set(path.read_text(encoding="utf-8").split())
    members, requests = set(), 0
    for kind in ("lemmas", "non-lemma forms"):
        cont = None
        while True:
            params = {"action": "query", "list": "categorymembers",
                      "cmtitle": f"Category:{heading} {kind}", "cmlimit": "500", "cmtype": "page"}
            if cont:
                params["cmcontinue"] = cont
            data = wiktionary_get(params)
            for m in data["query"]["categorymembers"]:
                t = m["title"]
                if t == t.lower() and 4 <= len(t) <= 8 and is_latin_word(t):
                    members.add(t)
            requests += 1
            if requests % 100 == 0:
                print(f"  {heading} {kind}: {requests} requests, {len(members)} words", file=sys.stderr)
            cont = data.get("continue", {}).get("cmcontinue")
            if not cont:
                break
            time.sleep(0.2)
    DICTS.mkdir(parents=True, exist_ok=True)
    path.write_text("\n".join(sorted(members)), encoding="utf-8")
    return members


def is_latin_word(w):
    return w.isalpha() and all(unicodedata.name(c, "").startswith("LATIN") for c in w)


def is_own_word(code, w):
    """Whether [w] is written in the letters of the language [code]."""
    abc = ALPHABETS.get(code)
    return set(w) <= set(abc) if abc else is_latin_word(w)


_candidates = {}


def candidates(wf, code):
    """{length: [(word, zipf, spellings)]} for a wordfreq language, most frequent
    first. The spellings of a word are the ways wordfreq has it written, itself
    or with a letter of FOLD (еще, ещё), most frequent first."""
    if wf in _candidates:
        return _candidates[wf]
    import math

    from wordfreq import get_frequency_dict, zipf_frequency

    fold = FOLD.get(code)
    by_len = {n: {} for n in LENGTHS}  # length -> word -> {spelling: frequency}
    for w, f in sorted(get_frequency_dict(wf).items(), key=lambda x: -x[1]):
        spelled = w.lower()
        if code in ALPHABETS:
            # one code point a letter, and no stress marks
            spelled = unicodedata.normalize("NFC", spelled).replace("\u0301", "")
        w = spelled.translate(fold) if fold else spelled
        if len(w) in by_len and is_own_word(code, w):
            by_len[len(w)].setdefault(w, {}).setdefault(spelled, f)
    out = {}
    for n, ws in by_len.items():
        uniq = []
        for w, spellings in ws.items():
            if len(spellings) > 1:
                z = round(math.log10(sum(spellings.values())) + 9, 2)
            else:
                z = zipf_frequency(next(iter(spellings)), wf)
            uniq.append((w, z, list(spellings)))
        if fold:  # the sums are not in order any more
            uniq.sort(key=lambda x: -x[1])
        out[n] = uniq
    _candidates[wf] = out
    return out


def acceptor(code, wf, dictdir):
    """accept(word, zipf) for one dictionary directory (None: frequency only)
    and the kind of filter it is."""
    from spylls.hunspell import Dictionary

    if dictdir is None:
        return (lambda w, z: z >= FREQUENCY_ONLY_ZIPF), (lambda w: False), "frequency"
    d = Dictionary.from_files(str(fetch(dictdir)[0]))
    if wf == "de":
        accept = lambda w, z: d.lookup(w) or d.lookup(w.capitalize())  # noqa: E731
    else:
        accept = lambda w, z: d.lookup(w)  # noqa: E731
    kind = "hunspell" if code in HUNSPELL_ONLY else "hunspell+wiktionary"
    if code in WIKTIONARY_REQUIRED:
        members = wiktionary_members(HEADINGS[code])
        hunspell_ok = accept
        accept = lambda w, z: w in members and hunspell_ok(w, z)  # noqa: E731
    # a name: the dictionary has the capitalised word and not the lowercase one
    # (German capitalises every noun, so it has no such test)
    is_name = (lambda w: False) if wf == "de" else (  # noqa: E731
        lambda w: bool(d.lookup(w.capitalize())) and not d.lookup(w))
    return accept, is_name, kind


HEADINGS = {}


def build(code, wf, dictdir, heading):
    import heapq

    HEADINGS[code] = heading
    spelled = {}  # word -> the spelling with ё, when it is a word
    cands = {}
    # Roman numerals (xviii) pass a dictionary but are no words to guess
    for n, c in candidates(wf, code).items():
        cands[n] = [(w, z) for w, z, _ in c if not ROMAN.match(w) and not is_swear(code, w)
                    and not is_abbreviation(code, w) and not is_non_word(code, w)]
        spelled.update({w: s for w, _, s in c if s != [w]})
    dirs = dictdir if isinstance(dictdir, list) else [dictdir]
    accepts, names, kind = [], [], None
    for dd in dirs:
        acc, nm, kind = acceptor(code, wf, dd)
        accepts.append(acc)
        names.append(nm)
    members = set() if code in HUNSPELL_ONLY else wiktionary_members(heading)
    if code in FOLD:
        # a word counts when the dictionary has it in any of its spellings
        plain = accepts[0]
        accepts[0] = lambda w, z: any(plain(s, z) for s in {w: 0, **dict.fromkeys(spelled.get(w, []))})

    def listed(w):
        """Wiktionary has the word, which no dictionary accepts, and it is no name."""
        return w in members and not any(nm(w) for nm in names)

    lines, lengths, counts = [], [], {}
    for n in LENGTHS:
        kept = []
        if len(accepts) == 1:
            for w, z in cands[n][:EXAMINE]:
                if accepts[0](w, z) or listed(w):
                    kept.append((w, max(1, int(10 ** z))))
                    if len(kept) >= POOL:
                        break
        else:
            # merged variants: the weight is the average over the variants,
            # a variant that does not accept the word counting as 0. A later
            # candidate can weigh no more than its own raw weight, so the scan
            # stops once the POOL-th best averaged weight is above it.
            top = []  # min-heap of the POOL best averaged weights
            for w, z in cands[n][:EXAMINE]:
                raw = max(1, int(10 ** z))
                if len(top) >= POOL and raw <= top[0]:
                    break
                votes = sum(1 for acc in accepts if acc(w, z))
                if not votes and listed(w):
                    votes = len(accepts)  # no variant is singled out
                if votes:
                    avg = max(1, round(raw * votes / len(accepts)))
                    kept.append((w, avg))
                    if len(top) < POOL:
                        heapq.heappush(top, avg)
                    elif avg > top[0]:
                        heapq.heapreplace(top, avg)
            kept.sort(key=lambda x: -x[1])  # stable: ties keep the raw order
            kept = kept[:POOL]
        counts[str(n)] = len(kept)
        if len(kept) >= MIN_POOL:
            lengths.append(n)
            for w, c in kept:
                # (the other spelling only if the dictionary has it)
                other = next((s for s in spelled.get(w, []) if s != w and plain(s, 0)), None)
                lines.append(f"{w}\t{c}\t{other}" if other else f"{w}\t{c}")
    return lines, lengths, counts, kind


def write_sources(manifest):
    built = {m["code"]: m.get("filter") for m in manifest}
    rows = []
    for code, name, _, _, dictdir, _ in LANGS:
        dirs = dictdir if isinstance(dictdir, list) else [dictdir]
        src = source(dirs[0])
        if src is None:
            rows.append(f"| {name} (`{code}`) | frequency only (zipf >= 3) | none (no dictionary) |")
        else:
            extra = " or an en.wiktionary.org entry (not a name)" if built.get(code) == "hunspell+wiktionary" else ""
            if code in WIKTIONARY_REQUIRED:
                extra = ", and for dictionary words an en.wiktionary.org entry"
            ds = " and ".join(f"`{d}`" for d in dirs)
            merged = ", variants merged (weights averaged)" if len(dirs) > 1 else ""
            lic = "; ".join(f"`{d}`: {fetch(d)[1]}" if len(dirs) > 1 else fetch(d)[1] for d in dirs)
            rows.append(f"| {name} (`{code}`) | Hunspell, {src[2]} {ds}{extra}{merged} | {lic} |")
    (OUT / "SOURCES.md").write_text(
        "# Word list sources\n\n"
        "Candidates come from [wordfreq](https://github.com/rspeer/wordfreq) (CC BY-SA 4.0). "
        "Each is kept if the language's Hunspell dictionary accepts it or en.wiktionary.org has it as a lemma or form of the language ; only the filtered "
        "word lists are shipped, not the dictionaries. The licence is the one each dictionary "
        "package states for its dictionary and affix files.\n\n"
        "| Language | Filter | Dictionary licence |\n| --- | --- | --- |\n" + "\n".join(rows) + "\n",
        encoding="utf-8")


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    only = set(sys.argv[1:])
    manifest_path = OUT / "languages.json"
    old = {m["code"]: m for m in json.loads(manifest_path.read_text(encoding="utf-8"))} if manifest_path.exists() else {}
    manifest = []
    for code, name, wikt, wf, dictdir, flag in LANGS:
        if only and code not in only and code in old:
            # not rebuilt: keep its word list and counts, refresh the rest
            manifest.append({**old[code], "name": name, "wikt": wikt, "flag": flag})
            continue
        lines, lengths, counts, kind = build(code, wf, dictdir, wikt)
        (OUT / f"{code}.txt").write_text("\n".join(lines), encoding="utf-8")
        manifest.append({"code": code, "name": name, "wikt": wikt, "flag": flag,
                         "lengths": lengths, "counts": counts, "filter": kind})
        print(code, name, kind, counts, file=sys.stderr)
    manifest_path.write_text(json.dumps(manifest, ensure_ascii=False, indent=1), encoding="utf-8")
    write_sources(manifest)


if __name__ == "__main__":
    main()
