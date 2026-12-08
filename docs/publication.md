# Publier une version de GrosOrteil

1. Dans CurseForge Authors, créez un [jeton d’envoi](https://support.curseforge.com/support/solutions/articles/9000197321). Dans le dépôt GitHub, ajoutez-le dans **Settings → Secrets and variables → Actions → New repository secret**, sous le nom `CURSEFORGE_API_TOKEN`. Ne l’inscrivez ni dans le dépôt ni dans les journaux.
2. Sur un commit de `main`, mettez à jour `## Version` dans `GrosOrteil.toc`. `## Interface` détermine la version Retail (par exemple, `120107` devient `12.1.7`). Le workflow récupère son identifiant numérique exact dans le catalogue CurseForge. Sans correspondance Retail unique, l’envoi est bloqué et le ZIP reste disponible.
3. Créez et poussez un **nouveau** tag `vX.Y.Z` assorti à la version du TOC. Le texte d’un tag annoté devient le changelog CurseForge. Exemple si la version du TOC est `2.7.1` :

   ```sh
   git tag -a v2.7.1 -m "Résumé des changements"
   git push origin refs/tags/v2.7.1
   ```

GitHub Actions teste et empaquette ce commit, conserve le ZIP comme artefact, puis le soumet au [projet Gros Orteil (1491792)](https://www.curseforge.com/wow/addons/gros-orteil). Les PR, pushes sans tag et releases GitHub ne déclenchent pas cet envoi. Sans jeton, seul l’artefact GitHub est créé. Un identifiant de fichier dans le journal indique une soumission acceptée, pas nécessairement une publication immédiate.

Le workflow ne renvoie pas le fichier lors d’une relance. Si l’envoi échoue ou reste incertain, vérifiez d’abord les fichiers dans CurseForge Authors. Si la version n’y est pas présente, ouvrez l’archive téléchargée depuis Actions et envoyez uniquement le ZIP `GrosOrteil-vX.Y.Z.zip` qu’elle contient, sans déplacer ni recréer le tag. L’archive extérieure n’est pas installable : seul le ZIP intérieur contient `GrosOrteil/GrosOrteil.toc`.
