# Relecture globale

Relecture adverse faite par Claude, pas par Gemini (CLI non connecté).

| Gravité | Point | Suite |
|---|---|---|
| critique | Sur Android, aucune Cloud Function ne répondait avec les émulateurs : la fausse clé n'avait pas le bon format. Les tests ne le voyaient pas. | corrigé, vérifié sur l'émulateur Android |
| important | Les erreurs techniques étaient avalées sans trace. | corrigé : écrites dans la console. Elles ne partent pas dans Crashlytics. |
| important | Après l'installation ou la liste, le bouton retour manquait. | corrigé, testé |
| important | Les limites d'appels IA sont par compte : créer plusieurs comptes les contourne. | ouvert : App Check et alerte de budget avant la bêta |
| important | Suppression de compte absente, exigée par Apple. | ouvert : hors sprint 1 |
| mineur | `proposerPlats` relit toutes les recettes et les 150 ingrédients à chaque appel. | accepté : à revoir quand il y aura des centaines de recettes |
