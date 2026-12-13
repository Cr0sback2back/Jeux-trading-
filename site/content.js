// Contenu pédagogique : descriptions, leçons, lexique, quiz, trophées.
window.CONTENT = {};

CONTENT.descriptions = {
  "^FCHI": "Les 40 plus grosses entreprises cotées à la Bourse de Paris. C'est le thermomètre de l'économie française.",
  "^GSPC": "Les 500 plus grandes entreprises américaines. C'est l'indice le plus suivi au monde.",
  "^IXIC": "Toutes les entreprises cotées sur le NASDAQ, la bourse américaine des valeurs technologiques.",
  "^NDX": "Les 100 plus grosses entreprises non financières du NASDAQ : Apple, Microsoft, Nvidia…",
  "^DJI": "Le plus vieil indice américain (1896) : 30 grandes entreprises historiques des États-Unis.",
  "^GDAXI": "Les 40 plus grandes entreprises allemandes (Siemens, SAP, Volkswagen…).",
  "^STOXX50E": "Les 50 plus grandes entreprises de la zone euro.",
  "^FTSE": "Les 100 plus grosses entreprises cotées à Londres.",
  "^N225": "Les 225 grandes entreprises de la Bourse de Tokyo (Toyota, Sony, Nintendo…).",
  "MC.PA": "Numéro 1 mondial du luxe : Louis Vuitton, Dior, Moët & Chandon, Sephora…",
  "TTE.PA": "Géant français du pétrole, du gaz et de plus en plus de l'électricité.",
  "OR.PA": "Numéro 1 mondial des cosmétiques : L'Oréal Paris, Garnier, Maybelline, Lancôme…",
  "RMS.PA": "Maison de luxe française célèbre pour ses sacs Birkin et ses carrés de soie.",
  "AIR.PA": "Constructeur européen d'avions, grand rival de l'américain Boeing.",
  "SAN.PA": "Grand laboratoire pharmaceutique français (médicaments, vaccins).",
  "BNP.PA": "La plus grande banque française et l'une des plus grandes d'Europe.",
  "SU.PA": "Spécialiste des équipements électriques et de la gestion de l'énergie.",
  "AI.PA": "Leader mondial des gaz pour l'industrie et la santé (oxygène, hydrogène…).",
  "SAF.PA": "Fabricant de moteurs d'avions et d'équipements aéronautiques.",
  "KER.PA": "Groupe de luxe propriétaire de Gucci, Saint Laurent, Balenciaga.",
  "DG.PA": "Géant du BTP et des concessions (autoroutes, aéroports).",
  "GLE.PA": "Grande banque française.",
  "RNO.PA": "Constructeur automobile français (Renault, Dacia, Alpine).",
  "STLAP.PA": "Constructeur auto né de la fusion PSA–Fiat Chrysler (Peugeot, Citroën, Jeep, Fiat…).",
  "ORA.PA": "Opérateur télécom historique français (mobile, box internet).",
  "CA.PA": "Géant français de la grande distribution (supermarchés).",
  "UBI.PA": "Éditeur français de jeux vidéo (Assassin's Creed, Far Cry, Rayman…).",
  "AAPL": "iPhone, Mac, AirPods… L'une des entreprises les plus chères du monde.",
  "MSFT": "Windows, Office, Xbox, le cloud Azure et un gros investisseur dans l'IA.",
  "NVDA": "Fabricant de puces graphiques, devenu incontournable pour l'intelligence artificielle.",
  "AMZN": "Numéro 1 du commerce en ligne et du cloud (AWS), aussi Prime Video.",
  "GOOGL": "Maison mère de Google, YouTube et Android.",
  "META": "Facebook, Instagram, WhatsApp et la réalité virtuelle (Quest).",
  "TSLA": "Voitures électriques, batteries et robots. Action très volatile !",
  "NFLX": "Le géant du streaming vidéo.",
  "AMD": "Fabricant de processeurs et de puces graphiques, rival d'Intel et Nvidia.",
  "DIS": "Disney, Pixar, Marvel, Star Wars, parcs d'attractions et Disney+.",
  "KO": "La marque de soda la plus célèbre du monde. Action réputée stable.",
  "NKE": "Numéro 1 mondial des articles de sport.",
  "JPM": "La plus grande banque américaine.",
  "BTC-EUR": "La première et la plus grosse crypto-monnaie. Très volatile, s'échange 24h/24 et 7j/7.",
  "ETH-EUR": "Deuxième crypto-monnaie, base de nombreuses applications (NFT, finance décentralisée).",
  "SOL-EUR": "Crypto-monnaie rapide et populaire. Encore plus risquée que le Bitcoin.",
};

CONTENT.lessons = [
  {
    id: "bourse", icon: "🏛️", title: "C'est quoi la bourse ?",
    body: `
<p>La <b>bourse</b>, c'est un grand marché où l'on achète et vend des morceaux d'entreprises, appelés <b>actions</b>.</p>
<p>Pourquoi ça existe ? Une entreprise qui veut grandir a besoin d'argent. Au lieu d'emprunter à une banque, elle peut <b>vendre des parts d'elle-même</b> au public : c'est l'<span class="term" data-term="Introduction en bourse">introduction en bourse</span>. Ensuite, ces parts s'échangent entre investisseurs tous les jours.</p>
<p>Les grandes bourses : <b>Euronext Paris</b> (France), le <b>NYSE</b> et le <b>NASDAQ</b> (New York), la bourse de <b>Tokyo</b>, de <b>Londres</b>…</p>
<p>Chaque bourse a des <b>horaires</b> : Paris ouvre de 9h à 17h30, New York de 15h30 à 22h (heure de Paris), du lundi au vendredi. Les crypto-monnaies, elles, s'échangent 24h/24.</p>`,
    key: "La bourse est un marché où l'on échange des parts d'entreprises. Elle a des horaires d'ouverture.",
  },
  {
    id: "action", icon: "📄", title: "Une action, c'est quoi ?",
    body: `
<p>Une <b>action</b> est un petit morceau d'une entreprise. Si Apple était une pizza géante coupée en 15 milliards de parts, une action serait une de ces parts.</p>
<p>Quand tu possèdes une action, tu es <b>actionnaire</b> : tu es (un tout petit peu) propriétaire de l'entreprise. Tu peux gagner de l'argent de deux façons :</p>
<ul>
<li><b>La <span class="term" data-term="Plus-value">plus-value</span></b> : tu revends l'action plus cher que tu ne l'as achetée.</li>
<li><b>Les <span class="term" data-term="Dividende">dividendes</span></b> : certaines entreprises reversent une partie de leurs bénéfices à leurs actionnaires chaque année.</li>
</ul>
<p>Mais attention : si l'entreprise va mal, le prix de l'action baisse, et tu peux perdre une partie (voire la totalité) de ton argent.</p>
<p>La valeur totale d'une entreprise en bourse s'appelle la <span class="term" data-term="Capitalisation">capitalisation</span> = prix d'une action × nombre d'actions.</p>`,
    key: "Une action = un morceau d'entreprise. On gagne grâce à la hausse du prix et aux dividendes.",
  },
  {
    id: "indices", icon: "📊", title: "Les indices : CAC 40, Dow Jones, NASDAQ…",
    body: `
<p>Un <b>indice boursier</b> est une sorte de « moyenne » qui mesure la santé d'un groupe d'entreprises. C'est le thermomètre d'un marché.</p>
<ul>
<li><b>CAC 40</b> : les 40 plus grosses entreprises de la Bourse de Paris (LVMH, TotalEnergies, Airbus…).</li>
<li><b>S&amp;P 500</b> : les 500 plus grandes entreprises américaines. L'indice de référence mondial.</li>
<li><b>Dow Jones</b> : 30 grandes entreprises américaines historiques. Le plus vieil indice (1896).</li>
<li><b>NASDAQ</b> : la bourse des entreprises technologiques (Apple, Nvidia, Microsoft…).</li>
</ul>
<p>Quand on entend « le CAC 40 a pris 1 % aujourd'hui », ça veut dire qu'en moyenne, les grandes entreprises françaises ont gagné 1 % de valeur.</p>
<p>Dans la vraie vie, on peut « acheter un indice » grâce à un <span class="term" data-term="ETF">ETF</span>, un produit qui copie l'indice. Dans ce jeu, tu peux acheter directement les indices (1 point d'indice = 1 € ou 1 $), <b>ou chacune des entreprises qui les composent</b> : les 40 du CAC 40, les 30 du Dow Jones et les 100 du NASDAQ 100. Ouvre la fiche d'un indice pour voir sa composition.</p>`,
    key: "Un indice mesure l'évolution d'un groupe d'entreprises. Acheter un indice = se diversifier d'un coup.",
  },
  {
    id: "prix", icon: "⚖️", title: "Pourquoi les prix bougent ?",
    body: `
<p>Le prix d'une action est fixé par l'<b>offre et la demande</b>, exactement comme pour des baskets en édition limitée :</p>
<ul>
<li>Beaucoup de gens veulent acheter → le prix <b class="up">monte</b>.</li>
<li>Beaucoup de gens veulent vendre → le prix <b class="down">baisse</b>.</li>
</ul>
<p>Qu'est-ce qui donne envie d'acheter ou de vendre ?</p>
<ul>
<li><b>Les résultats de l'entreprise</b> : bénéfices, ventes, nouveaux produits.</li>
<li><b>L'actualité</b> : un scandale, un nouveau PDG, une innovation, une guerre…</li>
<li><b>L'économie</b> : chômage, inflation, croissance.</li>
<li><b>Les <span class="term" data-term="Taux d'intérêt">taux d'intérêt</span></b> des banques centrales : quand ils montent, la bourse a souvent tendance à baisser.</li>
<li><b>La psychologie</b> : la peur et l'euphorie font souvent exagérer les mouvements.</li>
</ul>
<p>Personne ne peut prédire à coup sûr le prix de demain. Méfie-toi de ceux qui prétendent le contraire !</p>`,
    key: "Prix = offre et demande. Résultats, actualité, économie et émotions font bouger les cours.",
  },
  {
    id: "gagner", icon: "💶", title: "Acheter, vendre, gagner ou perdre",
    body: `
<p>Le principe de base : <b>acheter bas, revendre haut</b>.</p>
<p><b>Exemple :</b> tu achètes 10 actions Airbus à 150 €, soit 1 500 €. Quelques mois plus tard, Airbus vaut 165 €.</p>
<ul>
<li>Tes actions valent maintenant 10 × 165 = 1 650 €.</li>
<li>Ton gain est de 150 €, soit <b class="up">+10 %</b>.</li>
</ul>
<p>Tant que tu n'as pas vendu, c'est une <span class="term" data-term="Plus-value latente">plus-value latente</span> (« sur le papier »). Elle devient <b>réelle</b> quand tu vends.</p>
<p><b>Attention aux pourcentages :</b> si une action perd 50 %, il faut qu'elle gagne <b>100 %</b> pour revenir à son prix de départ ! (100 € → 50 € → il faut doubler pour revenir à 100 €.)</p>
<p>Le <span class="term" data-term="PRU">PRU</span> (prix de revient unitaire) est le prix moyen auquel tu as acheté tes actions. Le jeu le calcule pour toi.</p>`,
    key: "Gain = (prix de vente − prix d'achat) × quantité. Une perte de 50 % demande +100 % pour être effacée.",
  },
  {
    id: "ordres", icon: "📝", title: "Les types d'ordres",
    body: `
<p>Pour acheter ou vendre, on passe un <b>ordre</b>. Il en existe plusieurs sortes, et tu peux toutes les utiliser dans le jeu :</p>
<ul>
<li><b>Ordre au marché</b> : « J'achète tout de suite, au prix actuel. » Simple et rapide.</li>
<li><b>Ordre à cours limité</b> : « J'achète seulement si le prix descend à X € » (ou « je vends seulement si le prix monte à X € »). Tu contrôles ton prix, mais l'ordre peut ne jamais s'exécuter.</li>
<li><b>Stop-loss</b> (« stop de protection ») : « Vends automatiquement si le prix tombe sous X €. » Ça sert à <b>limiter tes pertes</b> si ça tourne mal.</li>
</ul>
<p>Si le marché est fermé quand tu passes un ordre au marché, il sera exécuté à la réouverture, au premier prix disponible.</p>`,
    key: "Au marché = tout de suite. Limite = à ton prix. Stop-loss = filet de sécurité contre les grosses pertes.",
  },
  {
    id: "risque", icon: "🛡️", title: "Le risque et la diversification",
    body: `
<p>En bourse, <b>risque et rendement vont ensemble</b> : plus on peut gagner, plus on peut perdre.</p>
<p>La <span class="term" data-term="Volatilité">volatilité</span> mesure à quel point un prix fait le yo-yo. Coca-Cola bouge peu ; Tesla ou le Bitcoin peuvent prendre ou perdre 10 % en une journée.</p>
<p>La règle d'or : <b>ne pas mettre tous ses œufs dans le même panier</b>. C'est la <span class="term" data-term="Diversification">diversification</span> :</p>
<ul>
<li>Plusieurs entreprises plutôt qu'une seule.</li>
<li>Plusieurs secteurs (tech, luxe, énergie, santé…).</li>
<li>Plusieurs pays (France, USA, Japon…).</li>
</ul>
<p>Si une entreprise s'effondre, les autres amortissent le choc. Regarde le camembert dans « Mon portefeuille » pour voir si tu es bien diversifié !</p>`,
    key: "Plus de rendement possible = plus de risque. Diversifie pour réduire le risque.",
  },
  {
    id: "devises", icon: "💱", title: "Acheter à l'étranger : les devises",
    body: `
<p>Les actions américaines (Apple, Tesla…) sont cotées en <b>dollars ($)</b>. Pour les acheter avec des euros, il faut convertir ton argent au <span class="term" data-term="Taux de change">taux de change</span> du moment.</p>
<p>Conséquence : ton gain dépend <b>aussi</b> du dollar !</p>
<ul>
<li>Si Apple monte de 5 % mais que le dollar baisse de 5 % face à l'euro, ton gain en euros est… à peu près nul.</li>
<li>À l'inverse, si le dollar monte, tu gagnes un bonus.</li>
</ul>
<p>Dans le jeu, tout est automatiquement converti en euros au taux du jour : tu verras donc cet effet sur tes positions américaines.</p>`,
    key: "Une action étrangère = risque sur l'action + risque sur la devise.",
  },
  {
    id: "frais", icon: "🧾", title: "Les frais et les impôts",
    body: `
<p>Dans la vraie vie, chaque achat ou vente coûte des <span class="term" data-term="Frais de courtage">frais de courtage</span>, payés à ton <span class="term" data-term="Courtier">courtier</span> (la banque ou l'appli qui passe tes ordres). Faire beaucoup d'allers-retours, c'est payer beaucoup de frais !</p>
<p>Par défaut, le jeu applique des frais réalistes de <b>0,1 % par ordre (minimum 1 €)</b>. Tu peux les désactiver dans les réglages.</p>
<p><b>Les impôts en France :</b> les gains en bourse sont imposés (autour de 30 %, la « flat tax »). Il existe des enveloppes avantageuses :</p>
<ul>
<li>Le <span class="term" data-term="PEA">PEA</span> (Plan d'Épargne en Actions) : pour les actions européennes, presque pas d'impôt sur le revenu après 5 ans.</li>
<li>Le <b>compte-titres</b> : tout est autorisé, mais imposé normalement.</li>
</ul>
<p>On peut ouvrir un PEA dès 18 ans.</p>`,
    key: "Les frais et les impôts mangent une partie des gains : évite de trop acheter/vendre.",
  },
  {
    id: "graphique", icon: "📈", title: "Lire un graphique",
    body: `
<p>Un graphique boursier montre le prix dans le temps. Quelques réflexes :</p>
<ul>
<li><b>Change la période</b> (1 jour, 1 mois, 1 an) : une action peut baisser aujourd'hui tout en ayant pris 30 % sur l'année.</li>
<li><b>La tendance</b> : sur plusieurs mois, le prix monte-t-il (tendance haussière), baisse-t-il (baissière) ou stagne-t-il ?</li>
<li><b>La variation du jour</b> se calcule par rapport à la <span class="term" data-term="Clôture">clôture</span> de la veille.</li>
<li>Les <b>plus hauts / plus bas</b> sur 1 an donnent une idée de l'amplitude des mouvements.</li>
</ul>
<p>Mais attention : <b>le passé ne prédit pas l'avenir</b>. Une action qui a beaucoup monté n'est pas obligée de continuer.</p>`,
    key: "Regarde plusieurs périodes. Le passé ne garantit jamais l'avenir.",
  },
  {
    id: "longterme", icon: "🌱", title: "Investir sur le long terme",
    body: `
<p>Il y a deux grandes approches :</p>
<ul>
<li><b>Le trading (spéculation)</b> : acheter et vendre souvent pour profiter des petites variations. Très difficile : la grande majorité des traders particuliers perdent de l'argent.</li>
<li><b>L'investissement long terme</b> : acheter des entreprises (ou des indices) et les garder des années.</li>
</ul>
<p>Historiquement, le S&amp;P 500 a rapporté en moyenne autour de 7 à 10 % par an sur longue période, malgré des krachs (2008, 2020…).</p>
<p>Le secret des investisseurs : les <span class="term" data-term="Intérêts composés">intérêts composés</span>. Tes gains produisent à leur tour des gains. 1 000 € qui rapportent 7 % par an deviennent environ <b>2 000 € en 10 ans</b> et <b>7 600 € en 30 ans</b>, sans rien ajouter !</p>`,
    key: "Le temps est ton meilleur allié : les intérêts composés font boule de neige.",
  },
  {
    id: "pieges", icon: "⚠️", title: "Les pièges des débutants",
    body: `
<ul>
<li><b>Tout miser sur une seule action</b> → pas de diversification, risque énorme.</li>
<li><b>Le <span class="term" data-term="FOMO">FOMO</span></b> (peur de rater le train) : acheter une action parce qu'elle a déjà explosé et que tout le monde en parle… souvent juste avant qu'elle redescende.</li>
<li><b>Paniquer et tout vendre</b> lors d'une baisse : c'est souvent vendre au pire moment.</li>
<li><b>Investir de l'argent dont on a besoin</b> : on ne place en bourse que de l'argent qu'on peut laisser plusieurs années.</li>
<li><b>Les arnaques</b> : « influenceurs » qui promettent de devenir riche vite, formations hors de prix, plateformes non autorisées. Vérifie toujours sur la liste noire de l'<span class="term" data-term="AMF">AMF</span>.</li>
</ul>
<p>Si c'est trop beau pour être vrai, c'est que c'est faux.</p>`,
    key: "Pas de FOMO, pas de panique, pas d'argent dont tu as besoin, et méfiance face aux promesses de gains rapides.",
  },
  {
    id: "crypto", icon: "🪙", title: "Et les crypto-monnaies ?",
    body: `
<p>Le <b>Bitcoin</b>, l'<b>Ethereum</b> ou <b>Solana</b> sont des monnaies numériques qui ne dépendent d'aucune banque ni d'aucun État.</p>
<p>Différences avec les actions :</p>
<ul>
<li>Une crypto <b>n'est pas une entreprise</b> : pas de bénéfices, pas de dividendes. Son prix dépend uniquement de la confiance et de la demande.</li>
<li>Elles s'échangent <b>24h/24, 7j/7</b>.</li>
<li>Elles sont <b>extrêmement volatiles</b> : des baisses de 50 à 80 % sont déjà arrivées plusieurs fois.</li>
</ul>
<p>Beaucoup d'investisseurs n'y mettent qu'une petite partie de leur argent, ou pas du tout.</p>`,
    key: "Les cryptos sont très risquées : pas d'entreprise derrière, des chutes violentes possibles.",
  },
];

CONTENT.glossary = {
  "Action": "Un morceau du capital d'une entreprise. L'acheter fait de toi un actionnaire.",
  "Actionnaire": "Personne qui possède des actions d'une entreprise.",
  "AMF": "Autorité des Marchés Financiers : le gendarme de la bourse en France. Elle publie une liste noire des sites frauduleux.",
  "Capitalisation": "Valeur totale d'une entreprise en bourse = prix d'une action × nombre d'actions.",
  "Clôture": "Dernier prix d'une action à la fermeture de la bourse.",
  "Courtier": "L'intermédiaire (banque, appli) qui passe tes ordres en bourse. On dit aussi « broker ».",
  "Diversification": "Répartir son argent sur plusieurs placements pour réduire le risque.",
  "Dividende": "Part des bénéfices qu'une entreprise reverse à ses actionnaires.",
  "ETF": "Fonds qui copie un indice (ex : un ETF CAC 40). Permet d'acheter tout un indice en une fois.",
  "FOMO": "« Fear Of Missing Out » : la peur de rater une opportunité, qui pousse à acheter trop tard.",
  "Frais de courtage": "Commission payée au courtier à chaque achat ou vente.",
  "Indice": "Mesure de l'évolution d'un groupe d'actions (CAC 40, S&P 500…).",
  "Intérêts composés": "Quand tes gains rapportent à leur tour des gains : effet boule de neige.",
  "Introduction en bourse": "Moment où une entreprise met ses actions en vente au public pour la première fois (IPO).",
  "Krach": "Chute brutale et massive des cours de la bourse.",
  "Ordre au marché": "Ordre exécuté immédiatement au prix actuel.",
  "Ordre limite": "Ordre exécuté seulement si le prix atteint le niveau que tu as choisi.",
  "PEA": "Plan d'Épargne en Actions : compte avec avantages fiscaux pour investir en actions européennes.",
  "Plus-value": "Gain réalisé en revendant plus cher qu'on a acheté. L'inverse est une moins-value.",
  "Plus-value latente": "Gain « sur le papier », tant que tu n'as pas vendu.",
  "Portefeuille": "L'ensemble de tes placements et de ton argent disponible.",
  "Position": "Un placement que tu détiens (ex : 10 actions Apple).",
  "PRU": "Prix de Revient Unitaire : le prix moyen auquel tu as acheté une action (frais inclus).",
  "Stop-loss": "Ordre de vente automatique si le prix descend sous un seuil, pour limiter les pertes.",
  "Taux de change": "Prix d'une monnaie dans une autre (ex : 1 € = 1,10 $).",
  "Taux d'intérêt": "Prix de l'argent emprunté. Fixé en partie par les banques centrales (BCE, Fed).",
  "Tendance": "Direction générale d'un prix sur une période : haussière, baissière ou neutre.",
  "Volatilité": "Ampleur des variations d'un prix. Forte volatilité = gros mouvements = plus de risque.",
};

CONTENT.quiz = [
  { q: "Que représente une action ?", a: ["Un prêt fait à l'État", "Un morceau d'une entreprise", "Un compte en banque", "Une crypto-monnaie"], c: 1, e: "Une action est une part du capital d'une entreprise." },
  { q: "Que mesure le CAC 40 ?", a: ["Les 40 plus grandes entreprises de la Bourse de Paris", "Le prix de 40 matières premières", "Les 40 entreprises les plus anciennes du monde", "Le taux d'intérêt en France"], c: 0, e: "Le CAC 40 regroupe les 40 plus grosses capitalisations de Paris." },
  { q: "Beaucoup plus d'acheteurs que de vendeurs sur une action : que fait son prix ?", a: ["Il baisse", "Il monte", "Il ne bouge pas", "La bourse ferme"], c: 1, e: "Offre et demande : plus de demande que d'offre = prix en hausse." },
  { q: "Une action perd 50 %. Combien doit-elle gagner pour revenir à son prix de départ ?", a: ["+50 %", "+75 %", "+100 %", "+25 %"], c: 2, e: "100 € → 50 €. Pour revenir à 100 €, il faut doubler : +100 %." },
  { q: "À quoi sert un stop-loss ?", a: ["À acheter moins cher", "À limiter ses pertes", "À recevoir des dividendes", "À éviter les impôts"], c: 1, e: "Le stop-loss vend automatiquement si le prix passe sous un seuil." },
  { q: "Qu'est-ce que la diversification ?", a: ["Acheter une seule action très rentable", "Répartir son argent sur plusieurs placements", "Changer de courtier souvent", "Vendre dès qu'on gagne 1 %"], c: 1, e: "Ne pas mettre tous ses œufs dans le même panier." },
  { q: "Tu achètes Apple (en dollars). Apple ne bouge pas mais le dollar baisse face à l'euro. En euros, tu…", a: ["Gagnes de l'argent", "Perds de l'argent", "Ne gagnes ni ne perds", "Reçois un dividende"], c: 1, e: "Tes dollars valent moins d'euros : c'est le risque de change." },
  { q: "Un dividende, c'est…", a: ["Une taxe sur les actions", "Une part des bénéfices versée aux actionnaires", "Les frais du courtier", "Une division d'action"], c: 1, e: "Les entreprises rentables peuvent reverser une partie de leurs bénéfices." },
  { q: "Quand la Bourse de Paris est-elle ouverte ?", a: ["24h/24", "De 9h à 17h30 en semaine", "De 15h30 à 22h", "Seulement le week-end"], c: 1, e: "Euronext Paris : 9h–17h30 du lundi au vendredi." },
  { q: "Qu'est-ce qu'un ordre à cours limité ?", a: ["Un ordre exécuté seulement à ton prix (ou mieux)", "Un ordre limité à 10 actions", "Un ordre interdit en France", "Un ordre qui expire en 1 minute"], c: 0, e: "Tu fixes le prix maximal d'achat ou minimal de vente." },
  { q: "Que veut dire FOMO ?", a: ["Une technique de trading gagnante", "La peur de rater une opportunité", "Un indice américain", "Un type de dividende"], c: 1, e: "Fear Of Missing Out : acheter par peur de rater le train, souvent trop tard." },
  { q: "1 000 € placés à 7 % par an pendant 10 ans deviennent environ…", a: ["1 070 €", "1 700 €", "2 000 €", "7 000 €"], c: 2, e: "Grâce aux intérêts composés, le capital double environ tous les 10 ans à 7 %." },
  { q: "Quel placement est le plus volatil en général ?", a: ["Le Bitcoin", "Le livret A", "L'indice S&P 500", "Une action Coca-Cola"], c: 0, e: "Les cryptos peuvent bouger de plus de 10 % par jour." },
  { q: "Un influenceur promet +50 % par mois garanti. Que fais-tu ?", a: ["J'investis tout", "J'emprunte pour investir plus", "Je fuis : c'est sûrement une arnaque", "Je partage le lien"], c: 2, e: "Aucun placement honnête ne garantit de tels gains. Vérifie la liste noire de l'AMF." },
  { q: "Qu'est-ce que le PRU ?", a: ["Le prix moyen auquel tu as acheté une action", "Le prix maximal de l'année", "Un impôt", "Le nom d'une bourse"], c: 0, e: "Prix de Revient Unitaire, frais inclus." },
];

CONTENT.tips = [
  "Le passé ne prédit pas l'avenir : une action qui a beaucoup monté peut aussi baisser.",
  "Diversifie : plusieurs entreprises, plusieurs secteurs, plusieurs pays.",
  "Les frais s'additionnent vite si tu achètes et vends tout le temps.",
  "Un stop-loss peut te protéger d'une grosse perte.",
  "Ne cède pas au FOMO : si tout le monde en parle, il est peut-être déjà trop tard.",
  "Les marchés américains ouvrent à 15h30 (heure de Paris).",
  "Une perte de 50 % demande un gain de 100 % pour être effacée.",
  "Le temps est l'allié de l'investisseur grâce aux intérêts composés.",
  "Avant d'acheter, demande-toi : est-ce que je comprends ce que fait cette entreprise ?",
  "Les cryptos s'échangent même le week-end : pratique pour tester le jeu à toute heure !",
];

// ---------- Actualités : catégories d'informations ----------
CONTENT.tags = {
  resultats: { ic: "📊", n: "Résultats", e: "L'entreprise publie ses ventes et ses bénéfices. Si c'est mieux que ce que les investisseurs attendaient, le cours monte souvent ; si c'est moins bien, il baisse. C'est la surprise qui compte, pas le chiffre lui-même !" },
  dividende: { ic: "💶", n: "Dividende", e: "Un dividende plus élevé ou un rachat d'actions rendent l'action plus attractive : en général, plutôt bon pour le cours." },
  operation: { ic: "🤝", n: "Rachat / fusion", e: "Quand une entreprise est rachetée, son cours bondit souvent (l'acheteur paie plus cher). L'acheteur, lui, baisse parfois car il dépense beaucoup d'argent." },
  taux: { ic: "🏦", n: "Taux d'intérêt", e: "Quand la BCE ou la Fed montent leurs taux, emprunter coûte plus cher et l'épargne rapporte plus : la bourse a tendance à baisser. Quand ils baissent, c'est l'inverse." },
  inflation: { ic: "🛒", n: "Inflation", e: "Une inflation plus forte que prévu fait craindre une hausse des taux : souvent négatif pour la bourse. Une inflation qui ralentit rassure." },
  emploi: { ic: "👷", n: "Emploi", e: "Les chiffres de l'emploi montrent la santé de l'économie. Des suppressions de postes dans une entreprise peuvent faire monter son cours (économies) ou baisser (difficultés)." },
  justice: { ic: "⚖️", n: "Justice / amende", e: "Une enquête, un procès ou une amende créent de l'incertitude : le cours baisse souvent, surtout si la somme est importante." },
  analyste: { ic: "🔍", n: "Avis d'analyste", e: "Des banques donnent leur avis (acheter, vendre) et un « objectif de cours ». Un relèvement fait souvent monter le cours sur le moment… mais les analystes se trompent aussi !" },
  energie: { ic: "🛢️", n: "Énergie", e: "Le prix du pétrole et du gaz fait bouger les compagnies pétrolières (TotalEnergies, Chevron) mais aussi les compagnies aériennes et l'inflation." },
  geopolitique: { ic: "🌍", n: "Géopolitique", e: "Guerres, élections ou droits de douane créent de l'incertitude. Les marchés détestent l'incertitude : ça provoque souvent des baisses." },
  produit: { ic: "🚀", n: "Contrat / produit", e: "Un gros contrat, une commande ou un nouveau produit peuvent annoncer de futures ventes : plutôt positif pour le cours." },
  ia: { ic: "🤖", n: "Intelligence artificielle", e: "L'IA est le grand thème de la bourse en ce moment : les annonces autour des puces et de l'IA font beaucoup bouger les valeurs technologiques." },
};

// ---------- Calendrier des grands rendez-vous ----------
// Dates officielles : BCE (ecb.europa.eu) et Fed (federalreserve.gov). Heures de Paris.
CONTENT.events = [
  ...["2026-12-17", "2027-02-04", "2027-03-18", "2027-04-29", "2027-06-10", "2027-07-22", "2027-09-09", "2027-10-28", "2027-12-16"]
    .map((d) => ({ d, h: "14:15", type: "bce", t: "Décision de la BCE sur les taux", ic: "🇪🇺" })),
  ...["2027-01-27", "2027-03-17", "2027-04-28", "2027-06-09", "2027-07-28", "2027-09-15"]
    .map((d) => ({ d, h: "20:00", type: "fed", t: "Décision de la Fed sur les taux", ic: "🇺🇸" })),
];
CONTENT.eventHelp = {
  bce: "La Banque centrale européenne fixe le taux d'intérêt de la zone euro. Une baisse des taux aide souvent la bourse (CAC 40, DAX), une hausse la freine. Les marchés bougent beaucoup ce jour-là, surtout pendant la conférence de presse.",
  fed: "La Réserve fédérale américaine fixe les taux aux États-Unis. C'est l'événement le plus surveillé au monde : il fait bouger Wall Street, le dollar… et donc aussi la bourse de Paris.",
  emploi: "Chaque mois, les États-Unis publient le nombre d'emplois créés. Trop fort, ça fait craindre des taux élevés ; trop faible, ça fait craindre un ralentissement. Grosse journée pour les marchés à 14h30.",
  resultats: "L'entreprise va publier ses résultats (ventes, bénéfices). Le cours peut bouger fortement, dans un sens ou dans l'autre, selon que les chiffres battent ou non les attentes.",
};

CONTENT.lessons.splice(4, 0, {
  id: "infos", icon: "📰", title: "Les infos qui font bouger les cours",
  body: `
<p>Les prix bougent quand <b>une information change ce que les investisseurs pensent d'une entreprise</b>. Mais attention au piège : le marché réagit à la <b>surprise</b>, pas à la nouvelle elle-même.</p>
<p><b>Exemple :</b> une entreprise annonce +20 % de bénéfices. Bonne nouvelle ? Si les investisseurs attendaient +30 %, le cours… <b class="down">baisse</b> ! Ce qui était attendu est « déjà dans les prix ».</p>
<p>Les grandes familles d'infos :</p>
<ul>
<li>📊 <b>Les résultats</b> des entreprises (tous les 3 ou 6 mois).</li>
<li>🏦 <b>Les décisions des banques centrales</b> (BCE, Fed) sur les <span class="term" data-term="Taux d'intérêt">taux d'intérêt</span>.</li>
<li>🛒 <b>Les chiffres de l'économie</b> : inflation, emploi, croissance.</li>
<li>🤝 <b>Les opérations</b> : rachats, fusions, gros contrats.</li>
<li>🌍 <b>La géopolitique</b> : guerres, élections, droits de douane.</li>
</ul>
<p>Dans l'onglet <b>📰 Actus</b>, tu trouves le calendrier des prochains rendez-vous et les dernières infos, chacune avec une étiquette qui explique son effet habituel.</p>
<p><b>Règle d'or :</b> quand tu lis une info, elle est déjà connue de milliers de professionnels qui ont réagi en quelques secondes. Ne te précipite pas : demande-toi si ça change vraiment l'avenir de l'entreprise.</p>`,
  key: "Le marché réagit à la surprise par rapport aux attentes. Une info connue est déjà « dans les prix ».",
});
CONTENT.quiz.push({ q: "Une entreprise annonce +20 % de bénéfices, mais les investisseurs attendaient +30 %. Que fait probablement son cours ?", a: ["Il monte fortement", "Il baisse", "Il ne bouge pas", "La bourse ferme"], c: 1, e: "Le marché réagit à la surprise : c'est moins bien que prévu, donc le cours baisse souvent." });
CONTENT.glossary["Banque centrale"] = "Institution qui gère la monnaie d'un pays ou d'une zone et fixe les taux d'intérêt : la BCE pour l'euro, la Fed pour le dollar.";
CONTENT.glossary["Publication de résultats"] = "Moment où une entreprise dévoile ses ventes et bénéfices, en général tous les trimestres. Le cours bouge souvent beaucoup ce jour-là.";

// ---- Ordres avancés, vente à découvert, dividendes, mode rétro (déc. 2026) ----
CONTENT.lessons.splice(CONTENT.lessons.findIndex((l) => l.id === "ordres") + 1, 0, {
  id: "decouvert", icon: "📉", title: "Parier à la baisse et protéger ses gains",
  body: `
<p>En bourse, on peut aussi gagner quand un prix <b>baisse</b>. C'est la <span class="term" data-term="Vente à découvert">vente à découvert</span> :</p>
<ol>
<li>Tu <b>empruntes</b> des actions (le courtier te les prête) et tu les vends tout de suite, par exemple à 100 €.</li>
<li>Plus tard, tu dois les <b>racheter</b> pour les rendre.</li>
<li>Si le prix est tombé à 80 €, tu rachètes moins cher : tu gagnes 20 € par action. S'il est monté à 130 €, tu perds 30 €.</li>
</ol>
<p>⚠️ <b>C'est risqué</b> : ton gain est limité (un prix ne descend pas sous 0), mais ta perte ne l'est pas (un prix peut doubler, tripler…). C'est pourquoi le courtier rachète d'office si ça tourne trop mal : c'est l'<span class="term" data-term="Appel de marge">appel de marge</span>. Et si l'entreprise verse un dividende pendant ce temps, c'est <b>toi</b> qui le paies au prêteur.</p>
<p>Dans le jeu : bouton <b>« 📉 À découvert »</b> dans la fiche d'une action, puis <b>« Racheter »</b> pour clôturer. Au total, tu peux parier à la baisse jusqu'à la valeur de ton portefeuille, et le rachat est forcé si le prix monte de 50 %.</p>
<p><b>Le stop suiveur</b> (« trailing stop ») est un stop-loss malin : tu choisis un écart, par exemple 5 %. Si l'action monte de 100 € à 120 €, ton seuil de vente monte avec elle, de 95 € à 114 €. Si ensuite elle redescend à 114 €, tu vends automatiquement et tu gardes l'essentiel de ton gain.</p>`,
  key: "Vente à découvert = gagner à la baisse, mais perte potentiellement illimitée. Stop suiveur = protéger ses gains sans limiter la hausse.",
});
CONTENT.lessons.splice(CONTENT.lessons.findIndex((l) => l.id === "longterme") + 1, 0, {
  id: "dividendes", icon: "💶", title: "Les dividendes : être payé pour attendre",
  body: `
<p>Quand une entreprise fait des bénéfices, elle peut en reverser une partie à ses actionnaires : c'est le <span class="term" data-term="Dividende">dividende</span>. Par exemple, TotalEnergies verse environ 3 € par action et par an, en plusieurs fois.</p>
<p>Pour le toucher, il faut posséder l'action <b>la veille</b> de la <span class="term" data-term="Date de détachement">date de détachement</span>. Ce jour-là, le prix de l'action baisse à peu près du montant du dividende : l'argent sort de l'entreprise pour aller dans ta poche. Acheter juste avant pour revendre juste après ne rapporte donc rien !</p>
<p>Le <span class="term" data-term="Rendement du dividende">rendement</span> compare le dividende au prix : 3 € pour une action à 60 € = 5 % par an. Les entreprises solides (énergie, banques, assurances…) versent souvent beaucoup ; les jeunes entreprises de la tech, rarement, car elles réinvestissent tout pour grandir.</p>
<p>Sur le long terme, <b>réinvestir ses dividendes</b> fait une énorme différence grâce aux intérêts composés : une bonne partie de la performance de la bourse vient d'eux.</p>
<p>Dans le jeu, les vrais dividendes sont versés automatiquement sur ton argent disponible le jour du détachement (dans la vraie vie, l'argent arrive quelques jours plus tard).</p>`,
  key: "Un dividende = une part des bénéfices versée aux actionnaires. Il faut détenir l'action la veille du détachement.",
});
Object.assign(CONTENT.glossary, {
  "Vente à découvert": "Vendre des actions empruntées en espérant les racheter moins cher plus tard. On gagne si le prix baisse, on perd s'il monte, et la perte n'a pas de limite.",
  "Appel de marge": "Quand un pari (comme une vente à découvert) perd trop, le courtier demande de remettre de l'argent ou ferme la position d'office. Dans le jeu : rachat forcé si le prix monte de 50 %.",
  "Stop suiveur": "Stop-loss qui monte automatiquement avec le prix. Il vend si le prix recule d'un certain pourcentage depuis son plus haut.",
  "Date de détachement": "Le jour où le dividende est « détaché » de l'action : il faut posséder l'action la veille pour le toucher. Ce jour-là, le prix baisse d'autant.",
  "Rendement du dividende": "Dividendes versés sur un an divisés par le prix de l'action. Ex : 3 € de dividende pour une action à 60 € = 5 %.",
  "Krach": "Chute très forte et très rapide de la bourse, souvent due à la panique (1929, 1987, 2008, mars 2020…).",
  "Bulle": "Quand les prix montent bien au-delà de ce que valent vraiment les entreprises, portés par l'euphorie. Elle finit souvent par éclater.",
});
CONTENT.quiz.push(
  { q: "Tu vends à découvert une action à 50 €. Elle monte à 60 € et tu la rachètes. Combien as-tu gagné ou perdu ?", a: ["+10 € par action", "−10 € par action", "0 €", "+60 € par action"], c: 1, e: "À découvert, tu gagnes quand le prix baisse. Ici il a monté de 10 € : tu rachètes plus cher que tu as vendu, donc tu perds 10 € par action." },
  { q: "Pour toucher un dividende, que faut-il ?", a: ["Acheter l'action le jour du versement", "Posséder l'action la veille du détachement", "Avoir l'action depuis au moins un an", "Le demander à l'entreprise"], c: 1, e: "Il suffit de posséder l'action la veille de la date de détachement. Mais attention : le prix baisse d'autant ce jour-là." },
  { q: "En mars 2020, le CAC 40 a perdu près de 40 % en un mois. Où était-il un an plus tard ?", a: ["Encore plus bas", "Revenu à peu près à son niveau d'avant la crise", "À zéro", "Il avait doublé"], c: 1, e: "Après le krach du Covid, la bourse a rebondi très vite. Ceux qui ont vendu dans la panique au plus bas ont raté la remontée. Essaie le mode ⏳ Rétro pour le vivre !" },
);
