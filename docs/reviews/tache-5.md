# Relecture : tache-5

Relecteur : Claude (Gemini non connecté).

| Gravité | Point | Suite |
| --- | --- | --- |
| critique | Le minuteur ne sonnait pas sur téléphone : le son système utilisé y est muet. | corrigé : son embarqué, testé |
| important | Une recette corrigée par sa cuisinière disparaissait en pleine cuisson. | corrigé : la recette ouverte est gardée, testé |
| important | Hors ligne, chaque écriture bloquait l'écran. | corrigé : l'écran continue après 6 s, Firestore envoie plus tard |
| important | Une fiche malformée aurait pu faire échouer tout le calcul des plats. | corrigé : écartée, testé |
| important | L'écran d'une recette devenait inutilisable si « Ma cuisine » ne se chargeait pas. | corrigé : la fiche reste lisible |
| mineur | L'attribution des substituts est gloutonne : rarement, une autre répartition donnerait un meilleur score. | accepté |
| mineur | L'écran peut s'éteindre pendant la cuisson ; pas de notification si l'app est fermée. | accepté pour le MVP |
