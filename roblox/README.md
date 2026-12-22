# 🎮 BourseLab sur Roblox

La version Roblox du jeu, avec les mêmes règles et les mêmes vrais prix que le site
(elle lit les fichiers publiés par https://cr0sback2back.github.io/Jeux-trading-/).

- `src/server` : garde les parties, lit les prix, vérifie chaque ordre, sauvegarde et tient le classement.
- `src/client` : l'interface (7 onglets et la fiche d'un actif).
- `src/shared` : les règles du jeu et les leçons. `Content.luau` est généré depuis `site/content.js` :
  `node tools/generate_content.mjs`.

## Fabriquer le fichier de jeu

Avec [Rojo](https://rojo.space) : `rojo build -o BourseLab.rbxl`, puis ouvrir `BourseLab.rbxl` dans Roblox Studio.

## Tester sans Roblox Studio

Avec [Lune](https://lune-org.github.io/docs) :

```
python ../tests/fake_data.py /tmp/data
lune run tests/run.luau BourseLab.rbxl /tmp/data regles       # ou sauvegarde, ordinateur, telephone, paysage
```

Ajouter un dossier à la fin enregistre les écrans ; `node tests/render.mjs <dossier>` les dessine en images.
Le faux Roblox ne remplace pas un essai dans Studio.

## Différences avec le site

- Le compte Roblox remplace les profils, les comptes en ligne et les codes de sauvegarde.
- Le classement est séparé de celui du site.
- Pas de lien vers les articles : Roblox interdit les liens externes. Les titres passent par le filtre de texte de
  Roblox, et la politique et les conflits sont retirés.
- Alertes dans le jeu seulement, pas de notifications.
