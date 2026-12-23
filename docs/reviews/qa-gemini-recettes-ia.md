# QA de Gemini sur les recettes, l'IA et les photos (22 décembre 2026)

Gemini a relu quatre lots : les 36 recettes, le serveur, l'app et les captures d'écran. 54 remarques. Chacune a été vérifiée dans le code avant d'être corrigée ou refusée.

## Corrigé

**Sécurité alimentaire**
- Une allergie, un régime ou un aliment à éviter annoncé dans la recherche : plus aucun plat, achat ni remplacement dans la même réponse, et la phrase ne les promet plus. Ces actions passent avant les autres.
- Notes des cuisinières : ce sont des textes libres, qu'aucune liste de mots ne peut garantir. Une personne qui a une allergie, un régime ou un aliment à éviter n'en reçoit donc aucune ; la fiche et les remplacements vérifiés répondent. À revoir si les notes portent un jour la liste de leurs ingrédients.
- Haricots secs : jeter l'eau, rincer, 10 minutes de gros bouillons. Manioc : épluché, sans la fibre, bien cuit.
- Le conseil avant publication ne se contente plus de la température du four : il cherche celle au centre.

**Quantités**
- Fractions, fourchettes, tasses, « l » : recalculées. « 50 g par personne » : laissé tel quel. Même arrondi dans la liste et dans les étapes (2,25 litres).
- Le filtre contre les recettes écrites par le modèle voit aussi « 200 g flour », les litres, les livres et les listes à puces.

**Recettes** : sel jamais cité (harira, huevos rancheros, chana masala), piment jamais cité (riz gras, tô, tacos, et le kedjenou, trouvé par le nouveau test), solution sans mixeur (5 fiches), sel du tajine, 45 minutes pour le bœuf du riz gras, gingembre du phở en un morceau, « soumbala (nététou) », « Pour le garder une heure », « lime » partout.

**App**
- Une allergie confirmée après une carte de remplacement perdait son « Ajouté ».
- Deuxième photo : ce qui a été décoché le reste, rien n'est coché hors de vue, et le nombre d'aliments en plus est dit.
- Minuteur demandé à l'IA : attaché à l'étape citée, durée exacte, un seul par toucher ; celui de l'étape reste disponible.
- Éditeur : le titre et l'astuce déjà écrits ne sont plus remplacés par la mise en fiche ; plus d'erreur si on quitte pendant l'enregistrement.
- Une étape sans anglais est calculée et lue en français.
- Fiche : titre « Ingrédients », pas d'avertissement de cuisson sur le guacamole, « Où les acheter », heure plus lisible sur la photo. Bouton d'envoi éteint quand le champ est vide. Coche sur les choix, et plus seulement une couleur.

## Refusé, et pourquoi

| Proposition | Raison |
| --- | --- |
| Donner un dosage pour chaque remplacement | L'IA n'invente aucune quantité. Seule une cuisinière peut l'ajouter. |
| Blanchir le manioc amer | Celui vendu ici est le doux ; « épluché, bien cuit » suffit. |
| Exiger un mixeur pour 5 plats | Cela les cacherait à ceux qui n'en ont pas. Un geste à la main est donné à la place. |
| Garder l'anglais quand le français change | Les deux ne diraient plus la même chose, températures comprises. |
| Réduire les couleurs d'accent, rapetisser l'accroche | C'est la charte de l'app ; Guy ne veut pas d'une nouvelle interface. |
| « 6 à acheter » contre 7 lignes | La 7e est marquée « optionnel ». |
| Fermer la liste des préférences dans les règles | La taille et les types sont déjà limités. Un ancien champ bloquerait l'enregistrement d'un compte. |
| Interdire une nouvelle candidature après une acceptation | Voulu : une cuisinière peut proposer un deuxième pays. |
| Expliquer « ↻ », souligner « Signaler une erreur » | Le premier a une infobulle ; le second est volontairement discret. |

## En attente

Photo du tajine kefta et images du sel et du yogourt : quota d'images de Gemini.
