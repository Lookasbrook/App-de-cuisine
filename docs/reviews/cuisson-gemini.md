# Mode cuisine : revue de Gemini et tri (22 décembre 2026)

Deux passes : l'une a « cuisiné » trois recettes avec les mains sales, l'autre a attaqué le plan prévu. Ce sont des avis, pas des ordres.

## Fait

| Constat | Réponse |
| --- | --- |
| Les minuteurs meurent écran verrouillé ou app fermée | Ils sonnent dans tous ces cas ; vérifié sur Pixel 8 et iPhone 18 Pro, en mode silencieux |
| Un seul tintement, puis plus rien | Sonnerie d'une minute, canal d'alarme, « Sonné il y a 4 min » ensuite |
| Un retour accidentel efface tout | Rien n'est perdu : carte « Reprendre » sur l'accueil, minuteurs compris |
| La croix supprime un minuteur en un faux toucher | Confirmation si le minuteur tourne encore |
| Minuteurs anonymes, sans rallonge, sans lien | Début de l'étape écrit, « +1 min », toucher la barre ramène à l'étape |
| Quantité cachée quand un ingrédient sert plusieurs fois | « 300 g en tout » |
| « Pendant ce temps, cuis le riz » lu trop tard | Aperçu de l'étape suivante, deux lignes |
| La voix ne dit pas les quantités, muette en silencieux sur iPhone | Quantités lues, unités prononcées, son réglé |
| « Bon appétit » garde l'écran allumé, sans retour | Écran libéré, bouton « Retour » |
| « Bon à savoir », ustensiles et allergies absents de la cuisson | Dans la feuille des ingrédients |
| Session à lier au compte ; recette modifiée entre-temps | Fait ; l'étape est ramenée dans les limites |

## Adapté

- **Mise en place** : pas d'écran obligatoire, un bouton à l'étape 1 et des cases à cocher.
- **Mains libres** : Gemini se contredit (une passe la réclame, l'autre veut la retirer). Gardé : une seule écoute après chaque lecture, activée par la personne.

## Refusé

- **Alarme exacte Android** (`SCHEDULE_EXACT_ALARM`) : autorisation cachée dans les réglages ; le service au premier plan n'en a pas besoin.
- **Demander « Quitter la cuisson ? »** : inutile, sortir ne perd plus rien.
- **Copie complète de la recette sur le téléphone** : une recette retirée peut l'être pour une erreur ; mieux vaut ne pas la remontrer.
- **Appui long sur « Question »** pour dicter : geste invisible, que personne ne trouverait.

## Reste ouvert

- Commande vocale : testée avec un faux micro seulement, pas dans une vraie cuisine.
- Pendant une question, la feuille cache la barre d'un minuteur ; il sonne quand même.
- Après un redémarrage du téléphone, un minuteur Android ne repart pas tout seul.

## Essai sur iPhone 18 Pro (22 décembre 2026)

Joué par un robot XCUITest gardé hors du dépôt : recette, ingrédients cochés, cinq étapes, minuteur demandé par une question, reprise, fin. L'alarme a sonné à l'heure avec l'app quittée, fermée, ouverte, et le téléphone verrouillé. Défaut trouvé et corrigé : le message de l'alarme était vert foncé sur noir ; il est maintenant mangue.
