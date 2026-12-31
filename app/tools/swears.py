"""Swear words, slurs, vulgar and sexual words that no player should meet.

Hand-picked per language, after going through the hits of the LDNOOBW lists
(github.com/LDNOOBW, CC BY 4.0) and of two more public lists
(thisandagain/washyourmouthoutwithsoap, dsojevic/profanity-list) against the
shipped lists. Genital anatomy, sex and every form of a word are in. Ordinary
words with a second meaning stay (butt, nude, hump, the Portuguese comer, the
Swedish hård), and so do the names of peoples and of who someone loves.

SWEARS holds words as they are. They match as written or without their accents,
and the lists in assets/words were built without them. A list of whole words lets
the forms through (milf was out, milfs was not), so the roots below it catch
those: regular expressions a whole word is matched against, in every language of
the Latin script (_COMMON) and in one (_ROOTS), without accents, or as written
when the root starts with =. KEEP holds the ordinary words the roots catch too.
Russian and Ukrainian words are found by their stem (STEMS); й and ї are letters
of their own, not accented ones.

The lists in assets/words keep what the roots catch, for the order of a list is
what a daily is drawn by: taking a word out would give every later day another
word than an older version of the app has. The app takes them out of play itself,
by lib/swear_words.dart (see lib/retired_words.dart), which this writes:

    python swears.py            write lib/swear_words.dart
    python swears.py --check    fail when it is not what this would write, or when a
                                word in play looks like a form of one that is out

A new word or root goes here, then run it. The check knows a form by its ending, by
a doubled letter and as part of a longer word; an ordinary word it stops at goes in
tools/swears_looked_at.txt.
"""
import json
import re
import sys
import unicodedata
from pathlib import Path

APP = Path(__file__).resolve().parent.parent
WORDS = APP / "assets" / "words"
PLACES = APP / "assets" / "geography" / "places.tsv"
DART = APP / "lib" / "swear_words.dart"
LOOKED_AT = APP / "tools" / "swears_looked_at.txt"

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
    # (ł is a letter of its own to Unicode: without this no root met srał)
    w = w.replace("ł", "l")
    return "".join(c for c in unicodedata.normalize("NFD", w) if not unicodedata.combining(c))


# The roots every language of the Latin script shares.
_COMMON = r"""\w*fuck\w* fuk(k|ed|ing|k\w*)? fuking phuck f+cked fcking bullshit
        shit(s|ty|e|es|ey|ter|ters|ted|ting|tier|head|hole|show|bag|post|storm)? bitch\w* biatch cunt\w*
        milf[sy]? gilfs? dilfs? porno\w* (mjuk|myk)porno? posporno porn porns porny porne pornstar blowjob\w*
        handjob\w* footjob\w* rimjob\w* nigg(er|a|ah|az|as|ers|ern|eren|erne) dildo\w* dildy dilda hentai\w*
        gangbang\w* bukkake cums?hots? creampie\w* puss(y|ies|ied) boobs? asshole\w* strapon\w* femdom\w* bdsm
        deepthro\w* fisting [ck]litor\w* clitos? vagin\w* vulv\w* penis\w* orga[sz]m\w* sperm\w*
        erot(i|y|o)\w* fellat\w* felati\w* cunnil\w* mas[tz]?t?urb\w* maszturb\w* onan(i|er)\w*
        prosti?[tyu]tu[eiotcz]\w* prostytu\w* sexu\w* sexy(s|er|st)? paedoph\w* p[ae]?edo(ph|f)[iy]l\w*
        sodom\w* incest\w* e[ij]a[ck]ul\w* genital\w* scrot(um|al|ums|o|i|ale|ali|ul|umul)? s[ck]rot(um|al)\w*
        testi[ck](ul|el|le|les)\w* phall(us|ic)\w* fal+(us|ic)\w* striptea\w* gigolo\w*
        bordel+(o|os|l|le|e|en|et|ene|er|erne|ls|s|u|y|i|ul|uri)? copula copule copules copulas copular\w*
        copulat\w* copulant copulent copuler copulan[od]o? coit(o|us|al|os|e|es|i|ale)? koitu\w* viagra
        kamasutr\w* sadomas\w* dominatri\w* libid(o|os|ine|ic[aoe]|\w*) nympho nymphos nymphom\w*
        nympho[sm]an\w* nymfom\w* ninfo ninfom\w* bastard\w* stripp(er|ers|erin|erinnen|eren|erna|ere)
        voyeur\w* twerk\w* sexting lolitas? hymens? smegma oralsex yaoi futanari ecchi f[eé]minazi\w*
        fetis\w* feticci\w* fetich\w* fetysz\w* fetitx\w* toples+\w* pubis pubien\w* puben\w* pubish\w*
        re[ck]t(um|al)\w* areol[aeo]\w* perine(o|u|um|al\w*|i|ei|ee) urethr\w* uretr(a|as|e|es|i|o|en|al\w*) testis
        [zj]igol\w* stript(iz|yz|er)\w* wibrator\w* callgirls? buttplugs? cockrings? shemales? ladyboys? punani anus anal orgi[ea]s? orgia[ks]t\w*
        orgii(le)? orgien vibrator\w* cybersex telesex analsex gaysex phonesex [ck]ondom\w* pederast\w* whore
        whores asshole"""

# The roots of one language; = is for a root that needs its accents.
_ROOTS = {
    "en": r"""damn fagots? trannie tgirls? shibari tribbing zoophile\w* ballgag\w* xvideos bangbus shlong golliwog\w*
        frottage chingon cojones maricon boches? \w*cunt\w* fuk fuked shyt\w* \w*shit twat\w* \w+shit
        \w*shit(s|ting)? shit\w* (bull|holy)?crap
        crap(s|o|y|ped|per|pers|ping|pier|piest|pola|load|loads|hole|ware)?
        dick(s|ed|ing|ish|bag|wad|wads|head|less|face|hole|weed|girl) cock(s|head|ring|suck\w*) penil\w* penes
        clit(s|ty)? labia labias smut(s|ty)? org(y|ies) semen cums? cumm(y|ies|er|ing|in) cumslut jizz\w* jism
        spunk(ed|ing)? spooge splooge erections? erectile sexe sexed sext(ed|s|ing)? sexay sexier sexily
        sexpot\w* sexbot\w* sexiest sextape \w*buttsex sexless sexpert\w* sexiness sexytime homosex sexting
        sexing desexed unsexed desexing unsexy sexes sexo sext wank\w* jerkoffs? jerkwad jerkface felch\w*
        anals anally anuses perianal assho\w* arse arses arsed arsey ars(ing|ehole\w*) smartar\w* asses
        butthole buttplug\w* buttload butthead buttface butthurt
        (bad|dumb|jack|fat|wise|hard|dead|head|lard|bitch|tight|whoop|smart|cheap|kick|suck|fuck)ass(es)?
        ass(hat|wipe)\w* bunghole bumhole ballbag cameltoe nipple\w* boob(age|ed|er|ie|ies)? booba boobies
        sideboob manboobs tit(s|ty|ties|tied|ted) jugg(s|y) whor(e|es|ed|ey|ing|ish|edom|eson) manwhore
        camwhore slut\w* skank\w* slaggy hooker hookers harlot\w* strumpet\w* brothel\w* callgirl\w* hussy
        hussies floozy floozie\w* [bh]imbos? trollop\w* slattern\w* pimp(s|ed|ing)? stripper\w* bastard\w*
        piss(ed|er|ers|es|ing|y|head|ant|ants)? fart(s|y|ed|er|sy|ing)? turds?
        damn(s|ed|it|ing|able|ably|est|dest) damndest dammit goddam\w* godd?ammit gotdamn bugger\w* sodding
        bollock\w* boll[io]x tossers? tosspot\w* pricks knobhead\w* bellend\w* minges? mingers? quim poon
        poontang poonani punani cooch coochie coochy cooters? goatse fanny fagg\w* fags? fagget homos? lesbos?
        lesbi poof(s|y)? poofter\w* lezz\w* dykes? dyker trann(y|ies) shemale\w* ladyboy\w* chomo gayboy
        gaylord\w* nigg(ah|az|ers?|as?|ard)? negr(o|a|es|oes|ito|itos|oid) neger nigra wigg(er|ers|a) coons?
        kikes? yids? spics? spicks? gooks? chink(s|y|ed)? wetback\w* dark(y|ies|ie) injuns? squaws? pakis?
        wogs? wops dagos? krauts? japs? honk(y|ies|ey) gyp(s|ped|po)? gypo coolies? jigaboo ragheads? kaffirs?
        heebs? hebes sambos? jewed china(man|men) redskins? beaners? mulat\w* shylocks? boong gringos?
        halfbree\w* abos bint retard(s|ed|o)? spaz spazz\w{0,3} spastics? mongs? mongoloid midgets? tards?
        gimp(s|ed|y)? rap(ed|ist|ists|ey|es|ing) gangrape molest\w* wincest twincest p[ae]?edos? pedobear
        grop(e|es|ed|er|ers|ing|ey) upskirt\w* voyeur\w* perv(s|y|ing|o|is)? pervert(s|ed|ing)? kinky kinkier
        kinkiest lewd\w* dommes? yaoi loli lolis lolicon lolitas? shota shotacon futanari guro ecchi cucks?
        cuckold\w* cuckhold cucked cucking threesome\w* cumshot\w* coital fornicat\w* foreplay shags?
        shagg(ed|ing|er|ers) boners? humping humper horn(y|ier|iest|iness) randy foreskins? gonads? pub(ic|es)
        schlong schmuck\w* putz peckers? todger\w* choad chode ballsack nutsack\w* douche(s|y|bag|bags|d)?
        mofos? motherf\w* muthaf\w* thots? hoochie twerk\w* camgirl\w* sharts? gobshite effing
        frigg?(ing|in|ed)? ponces? ponced poncey poncy feminazi hymens? glans nudie smegma smeg queefs?
        queef\w* fapp(ed|ing|er|y) boink(ed|ing|s)? jailbait cornhole\w* santorum blumpkin wanky numbnuts
        scumbag\w* pikeys? hotwi(fe|ves) porking poofies knobhead teabagged sumbitch bitchen put(a|o|as|os)
        culo merde mierda pendejos? cabron(es)? scheisse? chutiyas? bakchod bhenchod puta orgastic orgiast\w*
        hooters \w+porn
        fcuk\w* fucc(boi\w*)? fu{2,}ck\w* fk(ed|ing) feck(ing|er|ers|ed|in)? fock(ing|er|ers|ed)? fack(ing|er|ed)?
        frick(s|in|ing|en|er|ed)? sheit shi{2,}t cum(ed|ing|med) precum cunny jackoffs? asscrack bigass twunts?
        clunges? blowies? horndogs? ahegao eroge pub(e|is) pudend\w* perine(um|al) urethra\w* areola[ser]? test[ei]s
        labium rect(al|ally|ums?) penial nymphets? mutha sexpo unsex sexyness tittays? bewbs? raper\w* rapee\w*
        crapp(y|ier|iest|ily) crapola piss\w* schlongs chodes? shmucks? biotch\w* betch(es)? cockups? busty topless
        braless pant(y|ie|ies) fetish\w* perves? bangable libtards? leftards? tarded retarted reatard\w*
        nig(s|ro|ros|lets?) spiks? kafirs? gipp(ed|ing) zambos? taigs? humpers? vajayjay callboys? dongers? twinks
        skeets shart(ed|ing) hoochies gonadal douchers? xvideo hussie sheeit dild pusy badazz bukk?ak\w* pennis tittie
        fannies heshe peehole rentboys? nook(ie|y) shat stiff(y|ie) hardons?""",
    "es": r"""felac\w* bucetas? chuj cuck condon condones cornuto cornutos encul\w* foder estupro fufa guro loli lolis
        lolicon marico meretriz pakis? perianal travelo vibrador\w* mrda petera
        put(?!ativ|refa|rid|cha|t|sch|s$)\w+ hijoput\w* hideput\w* \w*mierd\w* cag[aouü]\w* culit\w* culaz\w*
        culon\w* culer[oa]s? culea\w* culeo culia\w* =coñ(?!ac)\w* pollas pollon\w* pollaz\w* soplapol\w*
        chupapol\w* gilip\w* \w*gilipoll\w* jod(?!hp)\w+ foll(a(?!je)\w*|o|e|en|es|emos) \w*cabron\w*
        \w*maricon\w* maricas? maricon rameras? zorras furcias? busconas? prostibul\w* carajos? \w*cojon\w*
        \w*cojud\w* huevon\w* huevad\w* g[uü]evon\w* \w*pendej\w* pedos? pedorr\w* chingo(?!l)\w* ching[au]\w*
        chingo mamadas? mamon\w* \w*bolud\w* pelotud\w* bolleras? tetas? teton\w* tetud\w* tetita\w* tetaz\w*
        pezon\w* chumino\w* conchud\w* concheum\w* conchetu\w* pich(a|as|ula|ulas) pingas? cipotes? vergas?
        vergon\w{0,1} vergaz\w* vergud\w* cachond\w* pajea\w* pajer[oa]s? pajiller\w* pajote\w* ojetes? =anos?
        mear\w* mead\w* mean meas meo mea meamos meaba\w* meando meon\w* bastard\w* malparid\w* sudacas?
        negrat[ao]s? charneg\w* jotos? marimach\w* sarasas? bujarr\w* trolos? cornud\w* violador\w* zurullo\w*
        garch\w* ortos? puñet(a|as|er\w*) =puñet(a|as|er\w*) lefa sexo sexos sexi sexis sexe sexa(d\w*)? semen
        eyacul\w* esperma\w* burdel(es)? falos? erecci\w* erectil\w* pubic\w* =penes? =pené =penean\w*
        escrot\w* ninfoman\w* pervert\w* mamahuev\w* verguer\w* culicag\w*
        (hijo|ji|jo|jue|hijue)puta(s|da|das)? emput(o|a|e|an|ar|en|ad[ao]s?|ece\w*) folleteo\w* maricad\w* capull(a|os|as)
        pinches tetamen teticas? zorr(on|ones|itas?) chochos? chochito\w* caraculo\w* coital(es)? recag\w+
        sexies sexopata\w* meandose ahuev\w* hueve(o|ar|an) pijazos? viagras pajeo pajee mamadita guevos? =güevos?
        polvazos? =periné""",
    "pt": r"""felac\w* arse boludo chingar =picha twink violador\w*
        put(a|as|o|os|ona|onas|ao|oes|aria|arias|eiro|eiros|eira|inha|inhas|edo|anheir\w*|ice)
        \w*merd(a|as|inha|oso|osa) emmerd\w* cag(?!uet)\w+ fod\w+ =fud\w+ cuz(ao|oes|inho|inhos|ona|onas|udo)
        bund(ao|oes|uda|udas|udo|ona|onas) piroc\w* caralh\w* cacet\w* bu[cc]et\w* =bocet\w* =bucet\w*
        xoxot\w* xotas? xan(a|as|inha|inhas) xerecas? xavasc\w* pachach\w* grel(o|os|inho|inhos) conas?
        cricas? punhet\w* siriric\w* bronhas? broch(ar|ou|ei|ada|adas|ado) broxa\w* boquet\w* esporr\w* tesao
        tesoes tesud\w* transa(r|s|m|ndo|ram|va\w*|do|da)? transou transei transem transo corn(os|a|as|ud\w*)
        babac(a|as|ao|oes) babaqui\w* porras bostas? bostinha bostao vadias vagabas? quengas? rameiras?
        meretri[zc]\w* bich(as|ona|onas|ice) viad(o|os|inho\w*|agem|ao|ona) boiol\w* sapat(ao|oes|ona|onas)
        fufas? paneleir\w* maric(a|as|ona|onas|ao|on) travecos? puteir\w* peitud\w* mamilos? tetas? mamadas?
        biscat\w* pirigue\w* peid\w* mij\w+ arrombad\w* escrot\w* estupr\w* c[ou]lh(ao|oes) culho\w* monhes?
        =piças? surubas? =ânus sexo sexos sexes sexe sexao semen esperma\w* =sémen =sêmen falos? erecc\w*
        erec(ao|oes) erectil puto vibrador\w*
        saporra brox\w+ enrab(a|ar|ad[ao]|am|ei|ou) quecas twinks yaois trepadas? penes =p[éê]ni
        baitola\w* pentelh\w*""",
    "ca": r"""felaci\w* culo puticlub pub[ií]c\w* ramer(a|es) vibrador\w* perianal pene culs culet culets conys?
        cony(a|es|ass?\w*) conyàs \w*collon\w* follat follar follad\w* follant follav\w* follem follen folli
        follin follis follo folleu =(re)?fot
        =(re)?fot(i|in|is|em|eu|en|ent|re\w*|ria\w*|ran|uda|udes|ut|uts|essin|ia|ies|ien|és|rà|ràs)
        \w*carall\w* cabron\w* =cabró put(a|es|er|ers|o|os|ot|ots|ada|ades|ej\w*|eta|etes|erio) bagass\w*
        meuc\w* barjaul\w* maricon\w* mariques marico \w*merd(a|es|er|ers|os|osa|oses|osos|ar|at|ats|eta)
        emmerd\w* cag(?!aner)\w+ pix(a|es|ar|at|ats|ada|ades|ant|av\w*|en|i|in|is|o|um|ums|era|aner|api\w*)
        =pixarà poll(a|es) mamad\w* mugro\w* tet(a|es) bastard\w* malpari[td]\w* gilip\w* xarneg\w* sudac\w*
        boller(a|es) titol(a|es) parrus condons? =condó cornu[td]\w* pets llepacul\w* =(sexe|sexes) sexi sexo
        sexis semen esperma\w* erecc\w* erectil\w* escrot\w* prostibul\w* violador\w*
        punyet(a|es|ers?) carrall""",
    "it": r"""stronz(?!io)\w* pedo penile petomane pubic[aoh]\w* puto viado \w*(?<!co)cazz(?!uol|ott)\w* minchi\w* belin(?!i?no)\w*
        bischer\w* nerchi\w* \w*merd(?!i?n?es)\w* cag(?!li|n|liar)\w+
        cac(a|are|arsi|ato|ata|ate|ati|ava|avo|ando|o) pisci(?!n|c|for|col)\w* scorr?egg\w* pet[oi] loff[ae]
        culon\w* cul(etto|etti|ata|ate|attone|attoni) \w*incul\w* \w*fancul\w* paracul\w* leccacul\w*
        fig(he|ona|one|ata|ate|hetta|hette) \w*sfig(a|he|at\w*) strafi\w* fich(ett[ae]) fregn[ae] =topa =tope
        =mona =mone =mussa sorche gnocc(a|he) tromba(t\w+|no|r\w+|v\w+|ndo) trombiamo
        scopa(t\w+|ndo|r\w+|v\w+|no|mi) scopiamo chiava(t\w+|r\w+|no|v\w+|ndo) (stra)?fott\w* sborr\w*
        pompin\w* bocchin\w* segaiol\w* ditalin\w* \w*puttan\w* troi(e|ata|ate|one|ona|oni|etta|ette|aio|ai)
        zoccol(a|e|ona|one) baldracc\w* mignott\w* batton[ae] bagasc\w* sgualdr\w* meretric\w* zinn[ae]
        tett(a|e|ina|ine|ona|one|oni) capezzol\w* \w*coglion\w* rompipal\w* cornut\w* bastard\w*
        \w*stupr(o|i|a|are|at\w*|av\w*|ator\w*) froc\w* ricchion\w* recchion\w* culatton\w* checc(a|he)
        buson[ei] negr(o|i|a|e|etto|etti|oide) terron\w* crucc(o|a|hi|he) mongoloid\w* arrapa\w* ingrifa\w*
        allupa\w* sveltin\w* guardon\w* pipp(e|one|oni|arol\w*) zizz(a|e|ona) porcodio diocane cunnilin\w*
        =ano =anali =anale peni? peni[ae]n[aeio] =pene sess(o|i|ual\w*|uat\w*) erezion\w* erettil\w*
        vibrator[ei] fallic\w* preservat\w* lupanar\w*
        spompin\w* pornazz\w* vaffa ficata \w*stupr(ano|ami|ino) negroidi negrett[ae] sboron[ei] sboro""",
    "fr": r"""suceu(r|rs|se|ses) paluch(er|e|é|ee)\w* coolies? hymens? spic bimbos? \w*merd\w*
        =chi(e|é|ée|ées|és|er|ez|ant|ants|ante|antes|ais|ait|ure|ures|otte|ottes|asse|asses|era|eur|eurs|euse|ent|aient)
        cons con(ne|nes|nard\w*|nasse\w*|nerie\w*|asse|asses|neau) =conné\w* deconn\w+ =dec?onn\w+ bites zobs?
        zizis? =pines? teubs? chibres? \w*couill\w* burnes? =burné roustons? foun(e|es) foufoun\w*
        =bais(e|es|é|ée|és|ées|ant|ait|ais|ent|ez|eur|eurs|era|euse|euses|aient|ons) niqu\w+ \w*fout(?!on)\w+
        foutons tringler =tringlé\w* troncher branl(?!ant)\w+ turlut\w* gougn\w* nichons? tetons? mamelons?
        negr(e|es|esse|esses|o|os|oide|oides|illon\w*) bougnoul\w* bicots? crouill\w* youpin\w* youtres?
        niak\w* rital(s|e|es)? boches? polaks? meteques? bamboulas? mongolien\w* batard(s|e|es)?
        cocu(s|e|es|fi\w*|age)? viols? viol(er|eur|eurs|euse|ez) =violé\w*
        put(a|e|es|o|os|ain\w*|ass\w*|aclic|eri\w*) catins? salop(?!ett)\w* salaud\w* garces? pouff?iass\w*
        petass\w* roulures? michetons? michets? enfoir\w* \w*encul\w* culs trouduc\w* fions? derches? pets
        =p[éè]t(er|e|es|é|ée|és|ées|ait|ant|ante|antes|ants|era|erai|eur|eurs|euse|omane|ent|ez|ais|aient)
        prout\w* piss(?!enl|a?lad)\w* godemich\w* =godes? partou[sz]\w* pedes? =pédé =pédés tapettes?
        tarlou\w* tantou\w* tafiol\w* fiott\w* gouin\w* travelos? lopettes? ostie osties caliss\w* tabarn\w*
        tabernac\w* criss plottes? sex(e|es|to|tos|toy|toys|tape|tapes|er|ue|ues) =sexué\w* erections?
        erectile\w* =anale?s? anaux phallo\w* cunni\w*
        =baiser(a|ai|as|ons|ont|ais|ait) baisables? =baisiez conards? conass\w* =chies =chier(ont|ai|ais|as)
        chieuses conchi\w* chiards? biroutes? biter fiotes? triques trisos? polacks? schleus? =éjac\w* coits
        pussys =péteux =p[éè]ter(ai|ais|ait|as|ons|ont|aient) =décriss\w* =viol(era|erai|eras|eront|ait|ant|aient)
        etrons
        queutard\w* radass\w* badass""",
    "ro": r"""pul(a|e|ii|ile|elor|oi) =pulă \w*pizd\w* muist\w* muie muiele muii
        fut(e|em|eti|ea|eam|i|ut\w*|ui\w*|ai|and|a|arisi\w*) =fuț\w* =căca\w* =cacat\w* cacac\w*
        curv(?!a?t)\w* =cur(ul|u|ului|uri) t[ai]rf\w* =târf\w* =tîrf\w* coai\w* =țâț\w* =ţâţ\w* sfarc\w*
        poponar\w* bulangi\w* gaoz\w* gaoaz\w* =pișa\w* =pisat =pisatu\w* =băși\w* =beși\w* basin(a|ile)
        violu?l? viol(ul|ului|uri|urile|at|ata|ate|ati|ator\w*|are|area|eaza) =violeaz\w* jidan\w* jidov\w*
        bozgor\w* labagi\w* labar(i|ul)? sex(ul|ului|e|i|ele) sexos\w* erecti\w* erectil\w* dezvirg\w*
        bastard\w* anale? anala =anală prezervat\w*""",
    "de": r"""luder[ns]? negros? penile \w*fick(?!le)\w* \w*fotz\w* votze \w*nutte\w* =möse =mösen =muschi\w* gevogel\w*
        =vögel(n|t|te|ten) (ge)?bumst\w* pimmel\w* \w*wichs(?!t?i?g)\w* wix+(er|en|t|e)\w* schlampen?
        (?!sch|th|sc)\w*hure(n\w*)? arsch\w* =ärsch\w* \w*(ver|kack|leck|fett|am|klug|lahm|an|po)arsch\w*
        neger\w* \w*piss(?!o)\w* \w*schei(ss|ß)\w* schiss\w* (be|an|ver)schiss\w* geschiss\w*
        kack(e|en|t|st|er|a|te|ten|haufen|\w*) gekackt \w*kacke furz\w* gefurzt titt(e|en|chen)\w* nippeln?s?
        kitzler\w* hoden\w* schwuch\w* tunten? \w*geil(?!bronn)\w* kanaken? itakern?s? polacken? tschusch\w*
        mongos? spast(i|en|is)? bastard\w* dirnen? bordell\w* zuhalter\w* dominas? erektion\w* erektil\w*
        sexe?n? sexes sextoys? sexing sexfilm\w* sexshop\w* sexspiel\w* sexleb\w* sexualit\w* anale[rsnm]?
        \w*pimper\w* verfi bumsen spermien samenerg\w* schwanzl\w* judensau morgenlatte bimbos? nigger\w*
        wichsen vergewalt\w* pornos? \w*sex
        \w*kackt\w* \w*kacken bekack\w* verkack\w* hurerei\w* huret hirnfurz\w* inzest\w* padophil\w* =vögelst
        =vögl(e|en|st) bumse(n|t|st)? nuttig\w* stricher\w* stripp(t|en|te|ten) spick unsexy tuntig\w* tunt verhurte?""",
    "nl": r"""zaadbal\w* bimbo'?s? kinky lesbi lesbo mong negroïde pedo polak poon wigger \w*neuk\w*
        kut(t\w+|je\w*|wijf|wijven|hoer|zooi|weer|zak|kop|land|ding|dag|werk|smoes\w*)?
        lull?(en|ig\w*|koek|len|\w*) kont(en|je|jes)? reet reten kontreet
        ho+er(en|tje|tjes|erij|en\w*|ig\w*|ige)? \w*hoer(en)? slet(s|ten|je|jes|terig\w*) snollen gepijpt
        gebeft beft tiet(en)? tietje\w* tepel\w* schijt\w* \w*geschijt scheet scheten scheetje stront\w*
        piss?(en|er|ers|ig|t|te|ten|bak\w*|sig|nijdig|) gepist gepiste pisse\w* \w*zeik\w*
        kakk(en|er|ers|erig) kakt gekakt kakte drollen flikkers mietjes? \w*kloot\w* klote\w* rotzakk\w*
        hufter\w* trutt?(en|je)? trut wijven rukkers? afruk\w* geil\w* opgeil\w* nikkers? neger\w* kaffers?
        verkrach\w* aanrand\w* bastaard\w* pooiers? bordeel bordelen condoom\w* anaal anale piemel\w*
        plassertje schaam(h|l)\w* kittelaar balzak\w* godver\w* verdomme seks seksen seksueel seksue\w*
        sexueel sexuele mongooltj\w* erectie\w* orgie+n? prostituees? kutten poepge hoerenj\w* spermab\w*
        zaadl porno\w* \w*(cyber|tele)seks roetmop\w*
        seks(bom|date|pop|club|tape|shop|werk|film|loze|loos|lijn|boek|show|spel|t|te)\w* gesekst sext
        (groep|wurg|homo|poep)se(ks|x) befte hoerer\w* kontgat\w* kontzak\w* kutkind\w* poepgat\w* flamoe\w*
        bosneger\w* pijpt(e|en)? pijpende gelul(d)? lamlul\w* droplul\w* lellebel\w* teefjes? trutjes? truttig\w*
        verklote\w* pis(vlek|link|buis|pot|paal)\w* reetjes? relnicht\w* mongool spast verdomd\w* verdomt goddomm\w*
        godsamme nond(e|ed)ju sodeju sjit snikkel\w* pedofiel\w* sloeries? nigra merde anussen genitaal\w* genitale[nr]? verdom pissiger
        rectaal\w* rectale\w*""",
    "sv": r"""avrunk\w* milf(ar|en|or)\w* tidelag\w* bimbos? bollocks dykes horeri kinky lort pervo pul(a|ar|at|ade|as) puta =skank svarting\w*
        \w*knull\w* fitt\w* \w*kuk(en|ar|arna|sug\w*|huvud\w*|s)? kuk pitt(en|ar|arna|sar)?
        =hor(a|or|an|orna|ig|unge\w*|hus\w*|bock\w*|as) lud(er|ret|rets|ern) slyn(a|or|an) subb(a|or|an)
        slamp(a|or|an) \w*skit\w* =röv =röven =rövhål\w* =rövslick\w* =rövhatt\w* =arsl\w* =arsel
        \w*piss(a|ar|ade|et|e|it|ig|igt|oar\w*|ad|as|en|nödig)? =d?jävl\w* =d?jävel\w* neger negern
        negr(er|erna|ers|oid\w*) blatt(e|ar|en|arna|es) svartskal\w* tattar\w* tutt(ar|arna|e|en)? pattar\w*
        runk\w* avsug\w* snopp(?!ig)\w* snipp(a|or|an) =kåt =kåta =kåtast\w* =kåtare =kåthet\w* =kåte\w*
        =våldt\w* \w*(?<!s)porr(?!t|o)\w* sexig\w* sexliv\w* sexkop\w* sexköp\w* samlag\w* mongo mongos
        =sköka\w* =skökor\w* fis(a|er|ar|it|ande|ig|en|ade) prutt\w* bastard\w* onane\w* erektion\w* analt
        anala bordell\w* kuksug\w* \w*fitt(a|or|an) sexslav\w* sexbrott\w* erotik\w*
        kuk(bild|ring|ens)\w* fnask(et|en)? slampig\w* slynorna subb(as|ar|arna) bokhor\w* =hor(ar|ade|ande) vafan
        transan? =\w+jävel\w* =\w+jävl\w* osexig\w* gruppsex\w* (barn|djur|tjat|homo|mun)sex =bögsex
        sex(akt|akten|lek|lekar|dejt|lust|film|scen|tips|bomb|show|prat|fest|shop|bild|ljud|mord|drift|video|orgie)
        sexl[oö]s\w* =sexvärt =sexdröm\w* hallick\w* stripp\w* husneger\w* spagg\w* anus(et|en) bimbon mongo[nt]
        orgier pervon piss\w* =pissöl lort\w* =fjärt\w* pungkul\w* =horans fnaskar? transor sexakt\w*
        horkarl\w*""",
    "da": r"""kinky pik(ke|ken|ker|kene)? kuss(e|en|er) fiss\w* =røv =røven =røve =røvhul\w* skid(e|er|ende|eri|es)? lort\w*
        piss?(e|er|et|emyr|ende|ed)? knep(pe|per|pet|pede|pes|t) lud(er|eret|ere|erne|ers) kaelling\w*
        =kælling\w* tøjt\w* perker\w* neger negeren negre negrene negres negerens patt(er|erne|e|en|en)
        voldt[aæ]g\w* voldt[oa]g\w* samlej\w* seksu\w* sexet sexede sexede\w* fandeme kraftede\w* nosser\w*
        diller(en|e)? tissem\w* prut prutt?(e|er|et) liderlig\w* hor(e|er|en|erne|eri|ede|ebuk|eung\w*|ehus)
        bastard\w* bordel\w* erektion\w* sexliv\w* anal(t|e) satme
        spasser\w* =pædofil\w* babser gokke\w* =sæden""",
    "nb": r"""bimbo foreplay hooker kike knepper kneppet liderlig lort patter pimp(ing)? pubes puta skank
        kuk(en|er|ene|k|a)? fitt(e|er|a|en|ene) \w*pikk(en|er|ene|a|et)? ræv =ræv\w* =røv =røva =røven rass
        rassen rasshøl\w* rasshull\w* \w*faen\w* jævl\w* =jævl\w* =jævel\w*
        \w*drit(e|er|t|ten|en|ing|ings\w*|tsekk|tunge|a|as|st|ete|pr\w*|bra|lei|full\w*|kul\w*|)? skitt skit
        skite skiter skitprat\w* skitst\w* \w*(?<!s)piss(e|er|a|et|et|ing|en|te)? pul(e|er|es|te|ing) knull\w*
        hor(e|er|en|a|ene|ete|ekund\w*|ehus|unge\w*|eri) ludder\w* runk\w* pupp(en|er|ene|a)? =kåt\w* neger
        negeren negre negrene negerne negr\w* pakkis\w* svarting\w* voldt\w* samlei\w* seksu\w* sexy sexen
        sexliv\w* mongo \w*føkk\w* promp\w* fis(e|er|en|a) onane\w* bastard\w* bordell\w* ereksjon\w* analt?
        anale kuksug\w* ståkuk porno\w*
        hestkuk\w* \w*kukk(en|er|ene) gatehor\w* hor(es|et|ebukk\w*) =horesønn\w* bedritne? drit(et|t\w*) niggere
        orgien?e?r? anusen sexens? sex(klubb|slav|scen|film|prat|press|gal)\w* usexy sugejobb\w* stripp\w* fjert\w*
        pisses =sæden =sædcelle\w* =sædbank\w* pedo pervo geil\w* pervo\w*""",
    "pl": r"""wytrysk\w* pieprzy bimbo semen (wy|o|z|za|ni|s|do|po|na)?chuj\w* huj(a|e|em|ow\w*|nia)? =hujów \w*kurw\w*
        \w*kurew\w* \w*pizd\w* \w*jeb(?!el)\w* cip(a|y|e|ie|o|om|ach|ami|k\w*|cia\w*|ek|sk\w*)? =cip[ęąa]?
        dup(a|y|e|ie|o|om|ek|ka|ke|ki|ko|ow\w*|ach|ami|sk\w*|cza\w*|cia\w*|czy\w*|na|ne|ny|ny|eczk\w*)?
        =dup[ęą] =dupk[ęąa] (?<!\w)suk(a|i|e|o|om|ach|ami|insyn\w*|in\w*) =suk[ęą] kutas\w* fiut\w*
        \w*(?<!o)gown(o|a|em|u|ie|ian\w*|iar\w*|iarz\w*|ien\w*|osz\w*) =gów(ien|n\w*)
        (na|za|ob|wy|po|prze|o|u|roze|ze|z)?sra(c|l|la|li|lem|lam|lo|ly|m|sz|nie|nia|niu|j|ja|jac|jacy|cz|czk\w*|czek|n[aey]|nego|nej|nym|nych|nymi|cie|my)
        zasran\w* =zasrań\w* =(na|za|ob|wy|po|prze)?sraj\w*
        szcz(ac|al|ala|ali|am|a|yny|yn|ynami|ynach|och\w*|anie|ajac\w*|aj)
        (na|za|ob|wy|ze)szcza(c|l|la|li|n[aey]|nego|nych|nym) \w*pierd\w* pieprzy(c|l|la|li|lem|lam|sz|my|cie)
        pieprzo\w* pieprzen\w* \w+pieprz\w*
        (wy|prze|po|za)?rucha(c|l|la|li|lem|lam|nie\w*|nia|nko|m|sz|j|ja|n[aey]|nego|cz\w*|jac\w*) dziwk\w*
        dziwek dziwkar\w* zdzir\w* ladaczni\w* burdel\w* ciot(a|y|e|o|om|ach|ami)? =ciot[ęą]
        =pedzi(o|a|u|e|ow\w*|owie|ów) pedryl\w* ciapat\w* czarnuch\w* zyd(ek|ki|kow|ka|kom)
        szwab(a|i|y|em|ow|om|ie|sk\w*)? szkop(a|em|y|ow|om|ie|sk\w*|ami)? kacap\w* zabojad\w*
        cyc(e|a|ek|ka|ki|kow|kami|kach|em|uszk\w*|uszek|at\w*|kiem|u|ow|y)?
        sut(ek|ka|ki|kow|kami|kach|kiem|kom|ku|kow\w*) srom(u|em|ie|ow\w*)? pochw(a|e|o|y|ie|ow\w*|ami|ach|om)
        =pochw[ęą] lechtaczk\w* =łechtacz\w* odbyt(u|em|nic\w*|nicz\w*)? moszn\w* minet(a|e|ka|ki|ke|y|o)
        =minet[ęą] prezerwat\w* seks(u|em|ie|i|y|ow\w*|ual\w*|ap\w*|afer\w*|oh\w*|uow\w*)?
        gwalt(u|em|y|ow|om|ie|ami|ach)? \w*gwalc\w* bekart\w* bastard\w* wzw[o]d\w* erekcj\w* erotom\w*
        analn\w* analem analu sexy sexu sexem sexi pornol\w* pornus\w* pornucho\w* dziwkars\w* obsran\w*
        spermy sperm onanizm\w* zasr\w* posran\w* osran\w* negroid\w*
        huju =pieprz[ąę] pieprz(ac|my) cipecz\w* cipc[eią]* dup(ci\w*|ce|ku|kiem|kow|kami|nie|nym) rzyci? srak[aieo]?
        (do|na|za|ob|wy|po|prze|ze|z|o)?sra(l\w*|cz\w*) dosrac szczal\w* szczaja szczajac\w* =prąci\w* lonow\w*
        cyc(us\w*|uch\w*|ami|owa) dyma(c|l|la|ly|li|ja|n[iye]|nie|nia|niu|nko|m|my|sz|j)? ruchan[iae] cwel\w* sucz\w*
        sutener\w* kitaj\w* seksik\w* minet lodzik\w* zbocze(n|ni|nie\w*|nc\w*) zboczon\w* kutafon\w* fiucie
        homos(ie\w*|iom|iow)? orgia(ch|mi) gowienk\w* (na|po|ze|za|ob|wy)?sra szcze szczy anusa viagr\w* lolit\w* (wy|po)rucha ruchaniu cycku""",
    "cs": r"""=pošuk\w* =šukačk\w* chuj =prč(a|y|u|e|i|ou) \w*kurv\w*
        =(na|vy|za|roz|s|z|do|u|při)?p[ií]č(a|o|u|i|í|e|y|ou|ám|ách|ami|ama|k\w*|us\w*|ovin\w*|it\w*|en\w*|ej\w*|ung\w*)?
        pic(a|y|u|o|ou|us) pizd\w* kokot\w* =č[uů]r[áa]k\w* =curak\w* hovn\w* =hoven\w* =hovín\w* =hovň\w*
        =(na|za|po|vy|se|ob|pro|do|o|u|pod|při|ne|nena|roz)?sr(át|al|ala|ali|alo|aly|aní|aná|aný|ané|aného|aných|anou|ané?m\w*|ač|ače|ači|ačka|ačky|ačku|ačce|ačkou|ačko\w*|aček|ačk\w*|anec|ance|anci|ej|áč\w*)
        =ser(u|e|eš|ou|eme|ete) =(na|za|vy|po|ne|ob|pro)ser(u|e|eš|ou|eme|ete|te) \w*prdel\w*
        prd(y|u|i|el|et|im|is|em|nul\w*|nout|nu|uch\w*|l\w+|ech|at|a|ak\w*|ik\w*|e|ite)? =prd\w*
        (?!\w*smrd)\w*mrd\w* \w*jeb(a|e|n|o|i|u|k|c)\w* \w*suk(at|al\w*|ani|an[aye]|a|am|ej\w*){0}
        =\w*šuk(at|al\w*|ání\w*|án\w*|á|ám|áš|ají|ej\w*|án|aný|aná|ně|na|nu) =\w*šoust\w*
        kund(a|y|u|e|o|ou|am|ami|ach|ick\w*|icka)? =kund[ěáí]\w* =buz(n|er|í|i)\w* teplous\w* =děvk\w*
        =děvek\w* =cour(a|y|u|o|ou|ami|ám|ách|ák) =cec(k\w*|ek|ík\w*|ky) sul[ií]n\w* varl(e|at\w*)
        sour(ek|k\w+) =šour(ek|k\w*) =pochv(a|y|u|o|ou|ě|ám|ách|ami) =pochev =poševn\w* =poštěv\w* =řiť\w*
        =řiti =řitn\w* =řití negr(a|i|y|u|ovi|em|u|ům|ech|ů|sk\w*|osk\w*|ř\w*)? =negř\w* =negr\w* =skopčák\w*
        =cigoš\w* \w*bastard\w* parchant\w* =znásil\w*
        sex(u|em|i|y|ech|uz\w*|ual\w*|uol\w*|bomb\w*|ů|appeal|e|ov\w*)? porn(a|u|em|ech|em|ak\w*|ick\w*)
        =nadržen\w* =soulož\w* erekc\w* erekt(il\w*|n\w*) \w*prcat\w*
        =(o|vy|pře|za)?prc(a|á|al\w*|aní|ám|áš|aj\w*|án\w*|aný|nu\w*)
        hajz(l|el|lu|le|li|ly|em|lem|lik\w*|lov\w*|lech|lum|lz\w*|\w*) =čub(k\w*|ek|čí\w*) =předkož\w*
        prezervat\w* =anál(ní\w*|u|em|ně|ním|ek)? varlat =ohoek =zkurv\w*
        =anál(ů|ech) analem orgi(e|i|em|emi|im|ich) varlet\w* =\w*šukám\w* chca(t|n\w*|l\w*) =(na|po|vy|za|u)?srán\w*
        neposer\w* pyj(e|i|em)? =židá[kc]\w* kurev(sk\w*)? dild\w* =úchyl(a|e|y|ů|ovi|em|ové|ák\w*|n\w*)? uchyl
        oplzl\w* (na|vy|za|po|ne|ob|pro|do)sr(at|al\w*|an\w*) (na|vy|po|ne|za|ob)ser posera gigol\w* =čubce bordel\w*
        =kuřb\w* rekt(a|u)""",
    "hu": r"""\w*fasz(?!in|ci|or|ad)\w* =\w*pöcs\w* \w*pics(a|á|i?n)\w* =pin(a|ák|át|ám|ája|ának|ában|ába|ázni|áz\w*|ás)
        punci\w* geci\w* \w*kurv\w*
        =\w*szar(ik|ni|t|ok|os|osat|osra|ság\w*|ral|ban|hat|nak|házi\w*|od|ra|ból|nál|uk|unk|e?szo\w*|ul|ér|tam|tál|tak|ják|juk|om|za|rágó\w*|ozó|ozik|ozni|ozz\w*|ozt\w*|oz|zsák)?
        \w*segg\w* valag\w* fing(a|i|ik|ok|at|ott|ni|as|\w{0,2})? =fing(ás\w*|ó|ós) hugy(?!cs)\w* =hugyo\w*
        \w*bas(sz|z)(?!k|us|ist|t[eé]r)\w* bazd?meg\w* bazzeg baz+meg\w* =kúr(ni|t|ás|tam|tál|ok|ják|ja|od|ta)
        =megkúr\w* riban[cb]\w* lotyo\w* cafk\w* szajh\w* ringyo\w* prostik?\w{0,3} strici\w* buzi\w* buzer\w*
        kocsog\w* =cic(i|ik|ije|it|is|iket|ijét|im|id|ijük|ink|ikkel|ijei|iről|inek|ivel|izés|izni|izik)
        =csöcs\w* =csecs =csecse =csecsek neger\w* =néger\w* ondo =ondó\w*
        szex(e|et|ek|en|re|ek|ben|ben|nek|hez|tol|rol|elni|el|elt|elek|elsz|elj\w*|eles\w*|eltem|i|is|ik|in|ibb\w*|it|u\w*|ual\w*|partn\w*|jat\w*|film\w*|munk\w*|sel|ta)?
        =szex(ről|től|ért|szel|nél|ből|elés\w*|elő\w*|eltük|ház\w*|ús\w*) erekci\w* kozosul\w*
        fatty(u\w*|a\w*) futyi\w{0,3} nuni\w{0,3} ovszer\w* anal(is\w*|isan) punczi bastard\w* pornoz\w*
        orgia(k|t|ra|n|kat|z\w*)? =orgi[áa]\w* =hímvessz\w* =hímtag\w* =here(zacs\w*|golyó\w*) =hímves\w*
        =faszi\w* \w*picsa
        =(be|le|ki|meg|el|össze)szar\w* perverz\w* =szopás\w* szopni""",
    "tr": r"""meni =sevişme\w* puta =am(cık\w*|cığ\w*|ına|ını|ın|ının|ım|ınd\w*) =sik(?!ke|h|lon|lop|a)\w* =yar+ak(?!t)\w*
        =yar+ağ\w* =taş+a[kğ]\w* =(?!götür)göt\w* orospu\w* kahpe\w* =kahpe\w* fahise\w* surtu[kg]\w*
        =sürtü[kğ]\w* kalta[kgğ]\w* kevase\w* pezeven\w* [gk]avat(?!a)\w* =piç\w* =ibne\w* =puşt\w*
        =pust(u|lar|luk)? =sıç(?!an|r)\w* bok(u|a|un|tan|lu|lar\w*|una|unu|um|undan|lama|luk|luyor)? osur\w*
        =vaj[ıi]n\w* seks(i|in|e|te|ten|le|iz|ler|li|lik|u\w*|ap\w*|iydi|ilik|itesi|se)? =seksü\w*
        =seksapel\w* tecavuz\w* ereksiyon\w* genelev\w* prezerva\w* testis\w* =çük\w* =kancık\w* =kancığ\w*
        porno\w* bastard\w* lezbo =dölü? =dölünü =zürriyetiz anal
        sakso bombok\w* =yavşa[kğ]\w* =seviş\w*""",
    "id": r"""bercinta kontol\w* \w*ngent\w* ngewe ewe dientot entot\w* titit zakar pelir itil puki\w* cukima\w* pantek
        tempik bokep tetek tetekn\w* toket pentil puting sange birahi mani sundal jalang bispak germo mucikari
        maho taik berak kentut anj(rit|ir) bangke kimak bego perkosa\w* \w*perkosa\w* (di|me|pe)?m?erkos\w*
        cabul mencabul\w* dicabuli pencabul\w* mesum seks(ual\w*)? sex senggama \w*setubuh\w* jembut ngaceng
        cokin negro kampang jancuk danc[ou]k bacot dubur haramja\w* orgasme masturbas\w* sodomi\w* bastard
        ereksi pelacur\w* persundal\w* colmek ngocok kontolnya silit jembot memekn\w* anus anal sperma\w*
        bangsatn\w* anjingn\w* jablai tolol\w* goblog bencongn\w* sexual
        seksi coli""",
    "ru": r"""пенис\w* фаллос\w* клитор\w* мошон\w* влагалищ\w* вагин\w* вульв\w* анальн\w* анал анала анале аналу аналом
        анус\w* эрекц\w* эроти\w* эроген\w* оргазм\w* сперм\w* эякул\w* мастурб\w* онани\w* порн\w* бордел\w*
        сутенер\w* секс секса сексе сексу сексом сексуал\w* сексапил\w* сексопат\w* соити\w* совокупл\w*
        презерв\w* кондом\w* вибратор\w* инцест\w* содом\w* сос(ок|ки|ков|ком|кам|ками|ках) стриптиз\w* либидо
        пукн\w* нацмен\w* извращен(ец|ц\w*) гомосек\w* \w*жоп\w* \w*говн\w* срак\w* срач\w* перд(е|у|я|и)\w*
        елда\w* целк[аиуе] целкой сучон\w* сучен(ок|ыш)\w* шмар\w* лярв\w* сношат\w* узкоглаз\w* азер азеры
        азеров азера хохлуш\w* зоофил\w* некрофил\w* куннил\w* феляц\w* миньет\w* лобков\w* лобок лобка лобке
        лобку лобком блят\w* шалав\w*
        отсос\w*
        фетиш\w* уретр(а|ы|у|е|ой) жиголо топлес ареол\w*""",
    "uk": r"""пеніс\w* фалос\w* фалічн\w* клітор\w* мошон\w* піхв\w* вагін\w* вульв\w* анальн\w* анал анала аналу аналі
        аналом анус\w* ерекц\w* ероти\w* ероген\w* оргазм\w* сперм\w* еякул\w* мастурб\w* онані\w* порн\w*
        бордел\w* сутенер\w* повій секс сексу сексі сексом сексуал\w* злягат\w* зляган\w* презерв\w* кондом\w*
        вібратор\w* інцест\w* содом\w* сос(ок|ки|ків|ком|кам|ками|ках) стриптиз\w* лібідо пукн\w*
        збочен(ець|ц\w*) гомосек\w* \w*жоп\w* г[іо]вн\w* срак\w* срач\w* перд(і|е|у|я|и)\w* сучон\w*
        сучен(я|ят\w*) шмара шмари шмару шмарою шмарі вузькоок\w* зоофіл\w* некрофіл\w* кунілін\w* феляц\w*
        лобков\w* лобок лобка лобку лобком
        збочен\w*
        фетиш\w* уретр(а|и|у|і|ою) жиголо топлес ареол\w*""",
}

# Ordinary words the roots catch.
KEEP = {
    "en": """nudie nudies slaggy areole areoles areolate copula copular peniston pervis shitake shito shittim spermine""",
    "es": """caguama caguamas peñista peñistas""",
    "pt": """cagarra cagarras cágado cágados mijo""",
    "ca": """pixi""",
    "it": """caggia caggiano caggio cagion cagiona cagione cagioni cagionò checché cunta cunti cunto inculca
        inculchi inculcò penisola penisole rincula rinculo""",
    "fr": """anales calisson foutou pissette""",
    "de": """geilo sussex""",
    "nl": """kutter pissebed pist piste pisten""",
    "pl": """łodzik łodziki""",
    "sv": """pissmyra sexuddig""",
    "nb": """alfaen epikk sofaen sofaene spikk spikker spikket""",
    "hu": """falusi falusiak hűséggel kolbász kolbászt""",
    "tr": """cunta siklet""",
}

# Places whose name is one of these words and nothing else (the names of real
# places that only look like one, like Lesbos and Slutsk, stay).
PLACE_NAMES = set("""coon culo nigg puta puto shag spic wank ashit bitch cocks dicks dildo labia minge neger negra
    negro semen shart squaw nipple vagina bitches buggery negrito mulatto mulatos dildokey knobhead bigass bigdick rape raper wigger pedo dyke dykes hooker spik kinky
    jackass homo beaner bimbo dick crapmats""".split())

BAD = {code: {x for w in ws.split() for x in (w, fold(w))} for code, ws in SWEARS.items()}


def _union(roots):
    return re.compile("|".join(f"(?:{r})" for r in roots) or "(?!)")


def _compile(code):
    roots = _ROOTS[code].split()
    if code in STEMS:
        return _union(roots), _union([])
    roots += _COMMON.split()
    plain = [r for r in roots if not r.startswith("=")]
    # (a root with an accent of its own is matched as written too)
    exact = [r.lstrip("=") for r in roots if r.startswith("=") or not r.isascii()]
    return _union(plain), _union(exact)


_FORMS = {code: _compile(code) for code in _ROOTS}
_KEEP = {code: set(ws.split()) for code, ws in KEEP.items()}


def is_swear(code, word):
    if code in STEMS:
        word = word.replace("ё", "е")
        return bool(STEMS[code].fullmatch(word) or _FORMS[code][0].fullmatch(word))
    if word in _KEEP.get(code, ()):
        return False
    bad = BAD.get(code, ())
    if word in bad or fold(word) in bad:
        return True
    plain, exact = _FORMS.get(code, (_union([]), _union([])))
    return bool(plain.fullmatch(fold(word)) or exact.fullmatch(word))


# The endings of each language, to find the forms of a swear word the roots miss.
_ENDINGS = {
    "en": """s es y ie ies ier iest ed er ers ing in ish al ly a z o""",
    "es": """s es o a os as e en an ar ado ada ados adas ito ita itos itas on ones azo azos ero era eo ear""",
    "pt": """s es o a os as e em am ar ado ada ados adas inho inha ao oes ona eiro eira ou ei""",
    "ca": """s es a e o i en in ar at ats ada ades et eta ets etes er era ers ot""",
    "it": """o a i e are ato ata ati ate ano ino etto etta etti ette one oni ona ella azzo azzi""",
    "fr": """s e es er ee ees ez ent ait ais ant eur eurs euse euses ons era ard arde ards asse""",
    "ro": """a e i ul ului ele elor ii le ei uri ar at ata ate""",
    "de": """e en er es em n s st t te ten ter chen erei ig ige""",
    "nl": """e en je jes er ers t te ten d ende end s ig ige erij""",
    "sv": """a ar an ade at as or en et er s ig igt iga orna arna erna ande ad""",
    "da": """e en er et ene erne ede te s ende ig ige""",
    "nb": """e en er et a ene ede te s ing ende ig ige""",
    "pl": """a y e i o om ami ach ow em u ie ek ka ki ku ko kiem kom ik iem owy owa owe ny na ne nie ac al ala aly
        ali alo aja am asz any ana ane anie ania""",
    "cs": """a y e i o u em ou um am ami ach ech ek ka ky ku ko kou ik ny na ne ni at al ala ali aly alo aji am as
        an ana ane any ani""",
    "hu": """k ok ak ek t ot at et a e i ja je ban ben ba be nak nek ra re s os as es ik ni""",
    "tr": """i u in un e a de da den dan ler lar im um mek mak me ma ti di""",
    "id": """an nya ku mu i kan""",
    "ru": """а у е ы и о я ю й ов ом ем ой ей ам ям ах ях ами ями ка ки ку ке кой ок ек ый ая ое ые ых ым ого ому
        ную ть л ла ли ло ет ут ит ят""",
    "uk": """а у е и і о я ю й ів ом ем ою ею ам ям ах ях ами ями ка ки ку ці кою ок ек ий ого ому им их ть в ла ли
        ло є ть ить ать""",
}


def _stems(code, word):
    """[word] without its accents and doubled letters, whole and less each ending."""
    word = word.replace("ё", "е") if code in STEMS else fold(word)
    word = re.sub(r"(.)\1+", r"\1", word)
    ends = _ENDINGS[code].split()
    return {word} | {word[: -len(e)] for e in ends if word.endswith(e) and len(word) - len(e) >= 4}


def missed():
    """The words in play that look like a form of a swear word (crappy, once crap
    is out), or hold one of six letters or more, and that nobody has looked at:
    those that are ordinary words are in LOOKED_AT."""
    seen = {}
    for line in LOOKED_AT.read_text(encoding="utf-8").split("\n"):
        code, _, words = line.partition(":")
        seen.setdefault(code, set()).update(words.split())
    out = {}
    for code in _ENDINGS:
        lines = (WORDS / f"{code}.txt").read_text(encoding="utf-8").split("\n")
        words = [l.split("\t")[0] for l in lines if l]
        bad = {w for w in words if is_swear(code, w)}
        bad |= {w for w in SWEARS.get(code, "").split() if len(w) >= 4}
        stems = {s for w in bad for s in _stems(code, w)}
        plain = {w if code in STEMS else fold(w) for w in bad if len(w) >= 6}

        def compound(w):
            w = w if code in STEMS else fold(w)
            return any(w[i:j] in plain for i in range(len(w)) for j in range(i + 6, len(w) + 1))

        found = [
            w for w in words
            if w not in bad and w not in seen.get(code, ()) and (_stems(code, w) & stems or compound(w))
        ]
        if found:
            out[code] = found
    return out


def out_of_play():
    """The words of each list that are swear words, with SWEARS itself (which no
    list has), and under "places" the names of places."""
    out = {}
    for e in json.loads((WORDS / "languages.json").read_text(encoding="utf-8")):
        code = e["code"]
        lines = (WORDS / f"{code}.txt").read_text(encoding="utf-8").split("\n")
        words = {w for w in (l.split("\t")[0] for l in lines) if w and is_swear(code, w)}
        out[code] = sorted(words | {w for w in SWEARS.get(code, "").split() if 4 <= len(w) <= 8})
    places = {l.split("\t")[0] for l in PLACES.read_text(encoding="utf-8").split("\n")}
    out["places"] = sorted(places & PLACE_NAMES)
    return out


def dart(words):
    lines = [
        "// GENERATED by tools/swears.py: do not edit by hand.",
        "",
        "/// The swear words, slurs, vulgar and sexual words of each language, and under",
        "/// `places` the places named like one. They are no guesses and no answers (see",
        "/// retired_words.dart). One string each, words apart by a",
        "/// space: ask [swearWords] or [isSwear].",
        "const _swearWords = <String, String>{",
    ]
    for code, ws in words.items():
        lines.append(f"  '{code}':")
        row = ""
        rows = []
        for w in ws:
            if row and len(row) + len(w) + 1 > 70:
                rows.append(row)
                row = ""
            row += w + " "
        rows.append(row.rstrip())
        lines += [f"      '{r}'" for r in rows]
        lines[-1] += ","
    lines += [
        "};",
        "",
        "final _sets = <String, Set<String>>{};",
        "",
        "/// The words of the language [code] (or of the `places`) that are out of play.",
        "Set<String> swearWords(String code) =>",
        "    _sets[code] ??= {...?_swearWords[code]?.split(' ')};",
        "",
        "/// Whether [word] is one of [swearWords] of [code].",
        "bool isSwear(String code, String word) => swearWords(code).contains(word);",
    ]
    return "\n".join(lines) + "\n"


def main():
    words = out_of_play()
    text = dart(words)
    if "--check" in sys.argv[1:]:
        if not DART.exists() or DART.read_text(encoding="utf-8") != text:
            sys.exit("lib/swear_words.dart is stale: run python tools/swears.py")
        forms = missed()
        if forms:
            sys.exit(f"these look like forms of a swear word, take them out or list them: {forms}")
        return
    DART.write_text(text, encoding="utf-8")
    print({code: len(ws) for code, ws in words.items()}, file=sys.stderr)


if __name__ == "__main__":
    main()
