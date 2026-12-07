# GrosOrteil

**La fiche de combat RP de la Compagnie Infortune, dans World of Warcraft.**

GrosOrteil s’adresse aux rôlistes qui jouent des combats narratifs, en petit groupe ou en raid. Gérez les conséquences d’un tour sur votre fiche et consultez l’état des autres participants équipés de l’addon, sans quitter le jeu.

## Ce que permet l’addon

- **Gérer votre fiche** : PV, ressources de classe, armures et esquive. Appliquez dégâts, soins et effets, puis retrouvez le résultat dans le journal. Vous pouvez annuler ou rétablir vos actions.
- **Suivre le groupe** : consultez les fiches des participants équipés de GrosOrteil et le compteur de dégâts et de soins. Le panneau permet aussi de proposer un soin à un autre personnage.
- **Préparer vos scènes** : configurez vos affixes et votre grimoire, gérez un familier et choisissez quelles montures ont une fiche RP. Une monture utilisée uniquement pour se déplacer ne crée pas de fiche.
- **Noter vos blessures RP** : le carnet FleshWound intégré associe des notes privées et illustrées aux zones du corps.
- **Se repérer et échanger** : estimez une distance lorsque WoW fournit les données nécessaires et, si vous le souhaitez, activez les indicateurs de saisie. **Total RP 3** est facultatif : GrosOrteil peut compléter ses infobulles sans en avoir besoin pour fonctionner.

## Installer et démarrer

1. Téléchargez le fichier `GrosOrteil-vX.Y.Z.zip` dans les [Releases](https://github.com/ElRapt/GrosOrteil/releases), s’il y est publié. Sinon, ouvrez la dernière exécution réussie du [workflow d’empaquetage](https://github.com/ElRapt/GrosOrteil/actions/workflows/package.yml) : son artefact contient le ZIP d’installation.
2. Extrayez le ZIP d’installation dans le dossier `Interface/AddOns` de votre client WoW. Le fichier `GrosOrteil.toc` doit se trouver dans `Interface/AddOns/GrosOrteil/`.
3. En jeu, tapez **`/go`** pour ouvrir votre fiche. **`/go raid`** ouvre le panneau de groupe et **`/go help`** liste les commandes.

## Documentation

- [Guide d’utilisation](docs/guide-utilisation.md) : montures RP, affixes, Cambuse, bouclier de mana et indicateurs de saisie.
- [Tests et vérifications en jeu](tests/README.md) : procédures de test et limites du calcul de distance.
- [Publication d’une version](docs/publication.md) : jeton CurseForge et tags Git.
