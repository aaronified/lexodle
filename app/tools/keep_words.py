"""Words the spelling dictionary of a language lacks and that stay answers all
the same, by language code: newer words everyone knows (ramen, selfie, podcast),
and ordinary words and forms the dictionary misses (sawn, poenget, pinguin).

Picked by hand (not by a native speaker) from the words build_undrawn.py does
not find in the dictionaries, among the 3,600 commonest of each length. What is
not in here is a misspelling (untill, tambien), a sound or respelling of chat
(bruh, jaja), a word of another language, a name, an abbreviation, or a word few
would know. All of them stay guesses. German words with ss for ß are left out, French words
in the spelling of 1990 and with oe for œ are kept, and so are the Spanish forms
with vos, the Valencian spellings and the well known loans that are played by
their plain spelling (cafe in German: see lib/plain_spellings.dart).
"""
KEEP = {
    "en": """
        prix carb tiki mojo vlog miso cigs meds desi chai chia repo soya dojo luxe juju noob tele roti puja
        guac sesh soju yuzu acai soba peds pedi yoyo oryx sibs stim prez orca maki toon noir foci dyad nori
        udon kata haka raja lakh croc puri haji perp pyro lipo deco mech auld olde cava zoot brio boba dosa
        evac sawn mown hewn boho muon sera loch gifs doms diss dyno muds hoar nock chav nett
        cyber ebook pinky ramen donut snuck homie merch haute femme aunty lakhs vedic apnea primo sutra pooja
        crocs amped golem lapis ronin legos redox biome agora bento codec lidar crore sheik orcas gipsy hoppy
        elven glebe modus mecha caddy clays comms annum hallo outro boson
        gamers crypto repost pharma ebooks undead hitman improv chakra crores sensei yakuza reflux looney
        ligand seater doggie
        telecom matchup hotline webpage mixtape fanbase hotspot roadmap spinoff dwarves genomic pitbull rollout
        subunit dubstep shifter muppets natured
        gameplay lockdown rockstar starship eurozone frontman focussed seatbelt preorder takedown graphene
        supercar wishlist hardline hotspots realtors facelift scalable matchups
        """,
    "es": """
        link mail mini like gays cool spam look pack apps yoga pibe piba chau ring poli bots surf spot mall gore
        afro pool hits folk funk host nerd pony soya jeep judo vato kiwi tofu sake emos vení andá dejá decí poné
        tené hacé mirá salí soul riff smog bife loft chía foie güey yeti aloe snob fans info geek rack pins bóer
        tutú tisú sari zulo ñora ñapa urdú ragú cañí jipi lulo suní
        tenés sabés podés hacés creés volvé ponés quero click posts pibes stock shock trans email tweet short
        jeans links sushi troll lobby mouse remix rally ébola indie likes retro bacon match intro coach scout
        staff spray tests drone samba gamer skate twist cholo tarot tifón jumbo osito chava spots chili derbi
        arepa boxer packs tecno queer ticos grial nerds ramen ebook kayak póker nylon chelo emoji gulag yihad
        kanji kebab palta fórum banjo haiku reiki botox dandy facho input nipón sioux pádel snack cocoa inuit
        koala coupé menso zasca riffs órale cuate golem chido pucho chela tamal fiaca curul usina mamás pelín
        mails seudo narco finde nomás depre bacán funky heavy ponme burgo tambo huaca otomí ojito
        online querés status tablet trolls decime dejame ponele ponete fijate dejate hacelo hacete andate decile
        gatito banana diesel hacker laptop narcos zombie banner laburo cosita reggae rating ticket fernet apache
        solito olimpo selfie golazo cajita mamita karate hetero postea carita emails remake picnic resort yogurt
        papito añitos palito sketch gatita shorts bancar gaming buffet bolita salame mantra troika patito niñita
        sprint webcam ojitos hackeo slogan cardio sensei aymara jockey chabón cowboy guagua pensás broker futsal
        puzzle findes quórum solita cookie clóset monzón tweets scouts runner cherry hobbit
        ranking hashtag premium podcast puntaje bitcoin zombies western cositas hackers fitness spoiler vámonos
        selfies gatitos running tickets hackear cosplay gourmet laburar negarlo viejito playboy postear blogger
        collage prepago malware tamales básquet samurai bolitas callate quedate manager
        hardware chavismo chavista magazine cannabis bullying abuelita quilombo folklore shopping amiguito
        hardcore pingüino genocida thriller youtuber hablarlo milanesa hashtags posteado cardiaco olvidate
        acordate
        """,
    "fr": """
        oeil oeuf aout gout cout voeu véto dino nait ainé gite ilot végé yoyo yéyé dine diné urdu
        coeur soeur plait voeux oeufs boeuf coute noeud diner muscu dispo gouts brulé brule email aprèm anniv
        flute ainée ainés crédo couté couts gouté goute soule soulé abime abimé aigüe emoji gaité voute nacho
        pasta rhino tonic visio impec
        oeuvre chaine soeurs maitre coeurs choeur noeuds couter gouter traine bruler restau emails assoir
        connait oeuvres weekend chaines trainer fraiche popcorn pinata rosti traitre maitres télécom boitier
        surement apparait entraine maitrise paraitre entrainé shooting
        """,
    "de": """
        mega pink fake spar lern sorg folg rauf ciao juhu miau peng rosé firm jeck gaga baff leak woke opak kaki
        jein assi cafe olle firn patt hehr hasch pfui nanu moin zack gell renn quak hops oute
        gibts gehts sowas sorry rüber draus solar stick poste clean merci rockt basta queer viral outen hippe
        tough pinke rappt outet urbar vulgo khaki lunar pennt dalli modal rural toppt alaaf faken kifft kiffe
        depri quert plopp maile valid tunen dolle haten penne fetzt hypen poppt liken drill laich perdu trara
        igitt zacke reute darob beize mimte style hehre crepe cafes
        crepes
        postet psycho hetero servus autsch labern labert checkt checke rocken toppen pennen kiffen vertan cringe
        hoppla retour herrje
        premium checken shoppen hipster pinkeln gezockt wurscht abzocke chillen knackig googlen mundtot getaggt
        bisserl genützt weiters eiscafe
        gepostet wellness streamen gecheckt härteste ausklang geblitzt mitnimmt
        """,
    "it": """
        spam soia naja moka soul meme vudù iglù zulù miso sakè babà naïf quad plié rosé shot tivù wifi gufa
        brand share trash break kebab combo asset emoji jihad coupé tacos bongo haiku cameo rasta biker retrò
        tight fatwa hijab puffo puffi fuffa silos crick zozzi zozzo kappa mufti rabbi dalli
        social volley living router webcam avatar runner outfit movida techno voodoo boomer cyborg cringe brunch
        mojito sfottò ciaone addice boiate indios pusher bomber
        welfare blogger voucher playoff casting malware gourmet
        wireless notebook chattare
        """,
    "pt": """
        post tour chef hits fake apps shot geek loop vibe folk quiz vlog pets emos yeti feta smog raps kilt flat
        dodô ovni bets bots
        posts likes indie drone poker karma troll gamer rugby twist crush queer jihad sedan trend boxer delay
        gloss kombi blush token buggy emoji blend nacho timer donut halal tweet vlogs busão latte gulag refri
        kanji hijab ramen shape kebab chefs flats geeks loops funks bikes tours hashi amish shots ovnis intro
        tweets rapper banner drones teaser tablet hetero cookie burger expert sensei remake sniper trolls webcam
        buffet hobbit selfie plugin closet sprint gamers troika chakra haters vegano barman bypass reboot brandy
        dharma pixels thread
        website podcast hashtag reality fitness rappers display glitter resorts tablets desktop banners hackear
        malware selfies experts cupcake cookies blogger bitcoin spoiler camping cluster déficit fashion
        feedback websites hashtags playlist delivery youtuber podcasts thriller playoffs startups firewall
        blackout cherokee
        """,
    "nl": """
        vibe woke skyr tsja yaks hike
        sjiek appèl binge allez
        hierzo ghetto tikkie dharma touren facade pinata
        facades
        startup
        smoothie etcetera blackout
        """,
    "pl": """
        hejt fejk hype shot wrap apka apki apkę apek dron zonk diss lajk fejm
        event korpo tweet puree
        selfie
        hashtag content bitcoin
        hardcore smartfon
        """,
    "sv": """
        mail taco meme rave yeti biom jute ojdå ajdå niob bäsk glin odal säll agen kelt
        date gigg alun bisp odöd älga sejd snip nåjd toft
        musli creme crepe crepes
        sorry jasså admin drott batch ojsan stunt hyper
        mailet mailen tweets
        persona scooter jajamen tweeten
        """,
    "da": """
        anime tight
        hetero
        sclerose
        """,
    "nb": """
        noen roen taco poet doen skoa unga spot jepp boer tuja bøll
        poeng troen broen skoen broer duoen eksen hijab chill røyka burka nikab salsa uroen vegan pixel bobil
        stena æraen næret bolla ufoer
        temaet sofaen naboen naboer temaer datoen logoen skoene boende datoer kinoen poeten dataen beboer zombie
        laptop kinoer logoer trioen lounge broene tacoen poeter chille euroen chatte buffet fagdag
        poenget videoen firmaet videoer bloggen kontoen klimaet naboene dataene radioen samboer beboere firmaer
        operaen tempoet poenger temaene skalaen arenaen arenaer dramaet pizzaen popcorn kontoer muffins poetisk
        mammaen mottoet villaen pappaen radioer datoene veganer vegansk pianoet pastaen zombier bobilen kinoene
        tsunami musical
        risikoen kameraet bachelor poengene bloggere kameraer beboerne studioet agendaen videoene skjemaet
        israelsk valutaen firmaene valutaer islamist kasinoet komitéen risikoer skjemaer kasinoer parmesan
        kontoene laptopen veganere faktaene samboere hobbiten lacrosse studioer romvesen
        """,
    "tr": """
        blog spam chat trip saga diva port wiki köri maço sela âşık hâle âlem âlim âdet âmin kâfi kârı kâse dâhi
        dinî ilmî
        camii valla ninja story level zombi incil tweet drone donör koala önsöz emoji rapçi şınav tanga millî
        resmî dâhil hâkim kâğıt imkân hâlde inkâr mekân hâlen lâkin tabiî kâmil nikâh kârlı kâfir edebî âlemi
        ebedî maddî bekâr
        online hibrit selfie sensör işgücü öğeler mevkii hikâye mahkûm rüzgâr askerî tarihî dükkân siyasî
        işadamı sanayii altyazı karaoke hükümet şikâyet
        internet eşcinsel karayolu havayolu yasadışı yurtdışı depresif modifiye manipüle aktivist muzdarip
        imkânsız hikâyeyi
        """,
    "ro": """
        slim punk soul zeta zulu cash ciao
        party story twist chips chili sushi joint jihad remix satin swing largo dronă geacă
        single living rating ranger tumoră
        country playboy leasing mustang karaoke
        training shopping espresso catering
        """,
    "cs": """
        lajk supr halt kámo afro miso rodě
        musli rally týpek sorry pokec oukej teďka brodě
        dokáží
        """,
    "id": """
        sabu cumi giok
        pasca kanak panda lumba salad sushi panca rasis gamer sprei hyang luwak struk remot toner bagel bento
        jutek namai faqih
        dugaan lewati asupan ayolah segitu baikan bukaan cucian tutupi sereal yogurt warkop punyai dikaji shogun
        komika katana dikata merona cuitan benahi buzzer dalami nastar kripto siomay
        sarapan seputar lupakan pecinta posting kerjaan diklaim dikasih amankan dilepas matikan rumahan sebagus
        butiran diulang printer pebalap dipikir sepekan terekam orderan terluar dicerna disebar candaan namakan
        barokah tertata dicoret terukur puaskan colokan artikan sedarah tujukan disekap hasutan rilisan memfoto
        diracun lalapan diorder bertato ratakan webinar berizin pinguin pesohor janjian
        lewatkan kalahkan berbahan berisiko aktifkan batubara kritikan terjawab hasilkan dikritik berbayar
        hadirkan kesiapan mangrove tuliskan gratisan hiduplah parkiran beritahu biasakan dipindah melambat
        keseruan percepat berpasir ditindak hidrolik disuntik sistemik masuklah berendam utarakan intisari
        sepintar rektorat perbesar disayang simbolik cekungan turunlah dirasuki penampil berdegup blusukan
        pesepeda linimasa wajibkan penjawab
        """,
    "hu": """
        őket évet éven chip ágon övet ívet
        nekem neked téged néven téren tagok jogok edzés céget húgom soron sorok távon orrom karib rakás párom
        károk párok chips magok karon karok korok borok jogon jégen elven inget sávok húrok cégen vetés bárok
        sumér
        nekünk nektek tagjai nyáron általa design tervet hangok korunk szívet hangon tágabb lángok szöget drogok
        script
        világon titeket könyvet nyelven határon anyagok nyelvet virágok tanárok károkat jogokat általuk bútorok
        általam udvaron méteren papíron határok motorok sztárok újságok kontakt haverok rovarok táborok tömeget
        világok lovagok ésszerű műsorok papírok tagokat viharok emberen sorokat
        magyarok országok szöveget boldogan egységet tengeren összeget hangokat polgárok boldogok hátulról
        gazdagok csomagok pendrive világunk gazdagon bolgárok vámpírok vietnami általunk nagyfokú sorokban
        végtagok jogokkal karokkal barbárok előleget
        """,
    "ca": """
        guai xulo xula vore ofés
        vosté entés mercé pagés encés xules xulos
        anglés permés víking cinqué véncer promés estrés
        interés francés vivenda víkings japonés sorprés
        aquestos conéixer tuitejar aragonés vivendes
        """,
}
_KEEP = {code: set(ws.split()) for code, ws in KEEP.items()}


def is_kept(code, word):
    return word in _KEEP.get(code, ())
