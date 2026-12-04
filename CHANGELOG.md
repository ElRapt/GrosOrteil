# Changelog

## 2.7.0

Changements depuis la [version 2.1.0](https://github.com/ElRapt/GrosOrteil/releases/tag/2.1.0).

### Jeu de rôle

- **Montures RP et Cambuse.** Les montures RP s'activent volontairement, peuvent partager la fiche du familier et s'affichent dans les infobulles avec TRP3. Une monture utilisée uniquement pour le déplacement ne crée pas de fiche et ne réduit pas l'esquive. Les affixes Cambuse couvrent les PV, l'attaque, l'esquive et la régénération. [#13](https://github.com/ElRapt/GrosOrteil/pull/13), [#22](https://github.com/ElRapt/GrosOrteil/pull/22)
- **Affixes personnalisés.** Effets multistatistiques, positifs ou négatifs, avec couleur et durée facultative, pour le personnage et le familier. L'infobulle précise la restitution des PV au retrait d'un malus de PV max. [#14](https://github.com/ElRapt/GrosOrteil/pull/14), [#23](https://github.com/ElRapt/GrosOrteil/pull/23)
- **Indicateurs de saisie facultatifs.** Sur les canaux pris en charge, le bouton *Saisie* permet d'indiquer qui écrit, sans transmettre les brouillons. La fonction est désactivée sans préférence enregistrée. [#11](https://github.com/ElRapt/GrosOrteil/pull/11), [#24](https://github.com/ElRapt/GrosOrteil/issues/24), [#25](https://github.com/ElRapt/GrosOrteil/pull/25)
- **Carnet de blessures FleshWound.** Le personnage peut consigner ses blessures par zone, avec un titre, une description facultative, une gravité et des états illustrés. Un bandage dans le popup GrosOrteil ouvre l’aperçu en lecture seule sur son propre personnage. Les notes ne sont pas partagées. [#18](https://github.com/ElRapt/GrosOrteil/issues/18), [#19](https://github.com/ElRapt/GrosOrteil/pull/19)

### Interface et correctifs

- Thèmes et couleurs personnalisables ; améliorations du grimoire et des profils d'attaque par portée. Le calculateur de distance et l'action *Pourcentage* permettent de gérer davantage d'actions RP ; un pourcentage négatif inflige des dégâts, un positif soigne. Les bordures droites des boutons compacts et larges restent visibles pendant le défilement. [#10](https://github.com/ElRapt/GrosOrteil/pull/10), [#26](https://github.com/ElRapt/GrosOrteil/issues/26), [#27](https://github.com/ElRapt/GrosOrteil/pull/27)
- Le bouclier de mana remplace l'armure au lieu de s'y ajouter. *Annuler / Rétablir* restaure les événements correspondants du journal de combat. [#16](https://github.com/ElRapt/GrosOrteil/issues/16), [#17](https://github.com/ElRapt/GrosOrteil/pull/17), [#21](https://github.com/ElRapt/GrosOrteil/pull/21)
- Synchronisation de groupe renforcée ; la suite de synchronisation raid tourne désormais en CI. [#20](https://github.com/ElRapt/GrosOrteil/pull/20)

### Installation et documentation

- Un tag versionné génère le ZIP installable dans les artefacts GitHub Actions. Le README présente l'addon ; le guide d'utilisation détaille les commandes et réglages. [#28](https://github.com/ElRapt/GrosOrteil/issues/28), [#29](https://github.com/ElRapt/GrosOrteil/pull/29), [#30](https://github.com/ElRapt/GrosOrteil/issues/30), [#31](https://github.com/ElRapt/GrosOrteil/pull/31)
