# 📈 BourseLab — le jeu de trading virtuel

Apprends la bourse en jouant avec **10 000 € virtuels** et les **vrais prix** des marchés :
CAC 40, NASDAQ, Dow Jones, S&P 500, DAX, actions françaises et américaines, cryptos…

👉 **Jouer : https://cr0sback2back.github.io/Jeux-trading-/**

## Ce qu'il y a dans le jeu

- 🌍 **Marchés** : 9 indices, toutes les actions du CAC 40 (40), du Dow Jones (30) et du NASDAQ 100 (100), Ubisoft et 3 cryptos, avec graphiques (1 jour → 1 an).
- 💼 **Portefeuille** : valeur totale, gains et pertes, courbe d'évolution, répartition et conseils de diversification.
- 📝 **Ordres** : au marché, à cours limité et stop-loss, comme chez un vrai courtier. Historique complet.
- 🎓 **Apprendre** : 13 leçons courtes, un quiz de 15 questions, un lexique et un simulateur d'intérêts composés.
- 🏆 **Trophées** à débloquer, et frais de courtage réalistes (désactivables).

La partie est sauvegardée dans le navigateur (sur l'appareil utilisé).

🎮 Une **version Roblox** du jeu se trouve dans [`roblox/`](roblox/README.md).

## Comment ça marche (pour les curieux)

- `site/` contient le jeu (HTML, CSS, JavaScript, sans rien à installer).
- `scripts/fetch-prices.mjs` télécharge les prix depuis Yahoo Finance (gratuit, sans clé).
- `.github/workflows/site.yml` : GitHub lance ce script toutes les 10 minutes en semaine
  (toutes les 30 minutes le week-end) et republie le site. Les prix ont donc un retard
  d'environ 10 à 20 minutes sur le marché réel.

### Réglage à faire une seule fois

Dans le dépôt GitHub : **Settings → Pages → Build and deployment → Source : « GitHub Actions »**.

### Bon à savoir

GitHub met en pause les tâches automatiques d'un dépôt public s'il n'y a eu aucune activité
pendant 60 jours. Si les prix ne bougent plus, va dans l'onglet **Actions**, choisis
« Mettre à jour les prix et publier le jeu » et clique sur **Enable workflow** / **Run workflow**.

*Jeu éducatif : aucun argent réel, et rien ici n'est un conseil en investissement.*

## 👥 Plusieurs joueurs

- **Sur un même appareil** : bouton 👤 en haut à droite → « Ajouter un joueur ». Chaque joueur a sa propre partie.
- **Comptes en ligne + classement** (facultatif, gratuit avec [Supabase](https://supabase.com)) :
  1. Crée un projet Supabase (région Europe, offre gratuite).
  2. Dans **SQL Editor**, colle le contenu de [`supabase/setup.sql`](supabase/setup.sql) puis clique sur **Run**.
  3. Dans **Authentication → Sign In / Providers → Email**, désactive **Confirm email**.
  4. Copie l'**URL du projet** et la **clé publique** (anon / publishable) dans [`site/config.js`](site/config.js).
