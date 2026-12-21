# Relecture : tache-3

Relecteur : Claude (Gemini non connecté).

| Gravité | Point | Suite |
| --- | --- | --- |
| critique | Une ressource pouvait signer une recette du nom d'une autre personne. | corrigé (F6), testé |
| critique | Charger les données de départ sur un vrai projet aurait publié des recettes que personne n'a validées. | corrigé : brouillon forcé, projet à confirmer par son id, testé |
| important | L'émulateur Storage acceptait d'écraser une photo. | corrigé : `resource == null`, testé |
| important | Relancer le chargement aurait effacé les corrections d'une cuisinière. | corrigé : recettes et cuisines existantes jamais écrasées, testé |
| mineur | Les règles ne vérifient pas chaque élément d'une liste. | `parseRecipe` écarte les fiches malformées |
