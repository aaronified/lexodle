"""Swear words, slurs and vulgar words that no word list should hold.

Hand-picked per language, after going through the hits of the LDNOOBW lists
(github.com/LDNOOBW, CC BY 4.0) against the shipped lists: that list also holds
ordinary words (comer, mama, hård, sexy), which are kept here. Anatomy and
clinical words (penis, vagina, nipple) are not swears and stay. A word matches
as written or with its accents removed. Russian and Ukrainian words have too many
forms to write out, so theirs are found by their stem (STEMS), and й and ї are
letters of their own, not accented ones.

    python swears.py        remove them from the shipped lists and languages.json
"""
import json
import re
import sys
import unicodedata
from pathlib import Path

WORDS = Path(__file__).resolve().parent.parent / "assets" / "words"

SWEARS = {
    "en": """shit shits shitty fuck fucks fucked fucker fucking dick dicks cock cocks cunt cunts twat clit
        slut sluts slutty whore whores bitch bitches bitchy tits titty titties pussy porn porno milf orgy
        wank wanks wanker coon coons poof kike spic negro nigga nigger faggot fag fags dyke horny dildo
        boner twink spunk tosser nympho asshole bastard pissing blowjob cumming humping spastic
        bullshit bollocks arsehole skeet jizz prick retard rape""",
    "es": """puta putas puto putos culo culos coño verga mierda mierdas pinche cabrón cabron mamada follar
        marica maricón maricon ramera pendejo pendejos pedo joder jodido jodida cojones gilipollas
        capullo zorra polla boludo pelotudo carajo""",
    "fr": """pute putes putain salope salaud enculé encule bordel foutre pisser pédale pédé bander trique
        gouine connard connasse conne conné enfoiré branler branleur tapette chiasse couilles chiottes
        emmerder bite bité bitte nègre négro merde merdé merdeux chier étron nique niquer""",
    "de": """fick ficken ficker fickt fickte fotze fotzen nutte nutten muschi vögeln bumsen pimmel wichse
        wichser wichsen kanake schlampe hure huren arsch neger porno pissen pisser scheiße scheisse""",
    "it": """culo culi figa fica cazzo cazzi merda merde troia troie cagna pirla pippa sorca cagare cagata
        frocio sborra checca belino stronzo stronza stronzi puttana puttane cazzata scopare scopata
        pompino fottere cazzone cornuto zoccola terrone coglioni coglione bordello bocchino trombare
        mignotta sega tette""",
    "pt": """puta putas foda fodas foder merda porra vadia bosta cagar veado viado bicha cacete boceta buceta
        caralho cabrão biscate punheta cona corno queca""",
    "nl": """kont hoer hoerig slet snol drol teef wijf neuken pijpen stront naaien kloten rukken schijt
        schijten beffen hufter oetlul rotzak klootzak flikker shit""",
    "pl": """chuj dupa dupą dupek suka suką srać cipa cipą fiut kurwa kurwy kurwą gówno jebać jebany pojeb
        pojebany pizda pizdą kutas ciota ciotą dziwka dziwką ruchać wkurwiać chujnia burdel""",
    "cs": """srát zmrd píča pica kurva prdel prdelka hovno hajzl čurák kunda mrdat jebat sračka""",
    "da": """lort shit fuck luder fisse røvhul""",
    "hu": """szar szart szarok fasz faszt pöcs geci gecik kurva picsa punci balfasz seggfej segg seggét pina""",
    "nb": """ræva ræven shit pikk jævla jævlig dritt fitte kuker nigger pakkis ståpikk forbanna""",
    "sv": """fitta pitt runka knulla rövhål neger nigger skita jävlar subba arsle""",
    "tr": """siki sikin siktir götü göte götün götten orospu kaltak taşak yarak sıçmak çingene""",
    "ro": """pula pulă pizda pizdă pizde muie curva curve fute futut cacat căcat sugi târfă tarfa târfe boașe
        coaie cur""",
    "id": """anjing bangsat bajingan kontol memek pepek ngentot jancok sialan brengsek tolol goblok pelacur
        lonte jablay perek bencong banci kampret keparat""",
    "ca": """merda puta putes collons cabró cabrons polla cagar cagada mamada follar fotre fotut gilipolles
        maricó marica putada""",
}

# Regular expressions a whole word is matched against, for the languages whose
# words are found by stem.
_RU = """(на|по|о|до|за|ни|от|вы)?ху[йеяию]\\w* \\w*пизд\\w* бля \\w*бляд\\w* блят\\w* (вы|до|за|на|об|отъ|по|под|при|про|раз|съ|у)?[еъ]б(а|л|у|ан|ет|ёт|ну)\\w*
    долбоеб\\w* мудак\\w* мудил\\w* муд[ао]зв\\w* г[ао]ндон\\w* залуп\\w* манд[аоуеы] мандой (вы|за|на|по|с)?дроч\\w*
    сук[аиуе]\\w* сукой сукою сучк[аиуе] сучкой сучкам\\w* сучках сучек сучья сучье сучьи сучьей сучьим\\w* сучьих сучий сучар\\w* шлюх\\w* шлюш\\w* курв\\w* шалав\\w* потаску\\w* жоп\\w*
    (за|на|об|обо|про|по|вы|у|до)?сра(т|л|н)\\w* говн\\w* говен дерьм\\w* (за|на|обо|по|у)?сса(т|л)\\w* ссыт\\w* ссык\\w*
    (за|на|от|пере|по|с|у)?трахать\\w* (за|на|от|по)?трах(а|н)\\w* пид[оа]р\\w* педераст\\w* педик педик[аиу] педиков педикам\\w* педрил\\w* гомик\\w*
    жид жид[аыуе] жидом жидов\\w* жидам\\w* жидах жидка жидки жидок чмо чмошн\\w* нигер\\w* ниггер\\w* негр негр[аыуе] негром негров
    неграм\\w* неграх негрит\\w* чурк\\w* чурок чучмек\\w* черномаз\\w* хач хач[аиу] хохол хохл[аыуе] хохлом хохлов хохлам\\w* хохлах
    москал\\w* кацап\\w* сиськ\\w* сисек сис[яиюе] сисей сисям\\w* сисях титьк\\w* титек минет\\w* порно порнух\\w* хер хер[аеуы] хером херн\\w* херов\\w* похер\\w*
    нахер\\w* задрот\\w* ублюд\\w* бастард\\w* сволоч\\w* сволот\\w* падл\\w* паскуд\\w* мраз(ь|и|ью|ей|от\\w*) стерв\\w* быдл\\w* дебил\\w*
    хул[ие] дрюч\\w* путан путан[аые] (от|по)?соси(те)? отсосешь пердун\\w* пердеть изнасил\\w* насилов\\w* насилу[йюея]\\w* педофил\\w* дилдо оргия оргии оргий оргию оргией оргиям\\w* оргиях милф\\w*"""
_UK = """ху[йяєюї]\\w* \\w*пизд\\w* бля блят\\w* бляд\\w* \\w*[їє]б(а|у|л|н)\\w* (на|ви|за|роз)їб\\w* \\w*йоб\\w* мудак\\w* мудил\\w*
    г[ао]ндон\\w* залуп\\w* (за|на|по)?дроч\\w* сук[аиуо] суці сукою сукам(и)? суках сукин\\w* сучк[аиуо] сучкою сучкам\\w* сучках сучц\\w* суч(ий|а|е|і|у|ого|ому|им|ими|их|ій|ої|ою) сучар\\w* шлюх\\w* шлюш\\w* шлюсі шльонд\\w* хвойд\\w* повія повії
    повію повією повіям\\w* повіях курв\\w* скурв\\w* шалав\\w* жоп\\w* срак\\w* сраці дуп[аиуо] дупою дупі дупам\\w* дупах
    (за|на|обі|про|по|ви|у)?ср(ат|ал|ан|ут)\\w* г[іо]вн\\w* лайн[оауіе] лайном лайнам(и)? лайнах лайняни\\w* (за|на|обі|по|у)?сц(ят|ял|ик|ит)\\w* засцяли
    (за|на|по|пере)?трах(а|н)\\w* п[іи]?д[оа]р підр педик педики педика педиків педрил\\w* педераст\\w* педофіл\\w* гомик\\w* жид жид[аиуі] жиде жидом
    жидів\\w* жидам\\w* жидах жидк[аи] жидок жидик\\w* жидов\\w* чмо ніг[е]р\\w* нігг\\w* негр негр[аиуі] негром негрів неграм\\w* неграх
    чурк\\w* хач[аіу]? чорномаз\\w* хохол хохл\\w* москал\\w* кацап\\w* цицьк\\w* цицьок циц[яіюе] цицею мінет\\w* порно порнух\\w* хер хер[ауи] хером
    задрот\\w* виблядк\\w* ублюд\\w* бастард\\w* байстр\\w* сволоч\\w* сволот\\w* падл\\w* паскуд\\w* мразь мразот\\w* стерв[аиуоі]\\w* бидл\\w* дебіл\\w*
    хулі? хули дрюч[иа]\\w* лярв\\w* манд[аиіую] манде мандою муд[іяе] пердун\\w* пердіти лях лях[аиуі] ляхом ляхів ляхам(и)? ляхах ляхові ляхівк\\w* ляхівці зґвалт\\w* ґвалтує\\w* ґвалтув\\w* дилдо оргія оргії оргій оргію оргією оргіям\\w* оргіях"""
STEMS = {code: re.compile("|".join(f"(?:{s})" for s in stems.split())) for code, stems in (("ru", _RU), ("uk", _UK))}


def fold(w):
    return "".join(c for c in unicodedata.normalize("NFD", w) if not unicodedata.combining(c))


BAD = {code: {x for w in ws.split() for x in (w, fold(w))} for code, ws in SWEARS.items()}


def is_swear(code, word):
    if code in STEMS:
        return bool(STEMS[code].fullmatch(word.replace("ё", "е")))
    bad = BAD.get(code, ())
    return word in bad or fold(word) in bad


def main():
    manifest = json.loads((WORDS / "languages.json").read_text(encoding="utf-8"))
    for e in manifest:
        f = WORDS / f"{e['code']}.txt"
        lines = [l for l in f.read_text(encoding="utf-8").split("\n") if l.strip()]
        keep = [l for l in lines if not is_swear(e["code"], l.split("\t")[0])]
        counts = {}
        for l in keep:
            n = str(len(l.split("\t")[0]))
            counts[n] = counts.get(n, 0) + 1
        f.write_text("\n".join(keep) + "\n", encoding="utf-8")
        e["counts"] = {k: counts.get(k, 0) for k in e["counts"]}
        e["lengths"] = [n for n in e["lengths"] if counts.get(str(n), 0) >= 400]
        print(f"{e['code']}: removed {len(lines) - len(keep)}", file=sys.stderr)
    (WORDS / "languages.json").write_text(json.dumps(manifest, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
