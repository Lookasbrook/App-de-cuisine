# Relecture : tache-2

Relecteur : Claude (Gemini non connecté).

| Gravité | Point | Suite |
| --- | --- | --- |
| critique | La redirection seule ne protège rien : un client modifié peut lire Firestore sans passer par l'écran. | les règles et chaque fonction revérifient le rôle (tâche 3) |
| important | Le paramètre `de` de la connexion pouvait renvoyer vers un autre site. | corrigé : chemins internes seulement, testé |
| important | L'écran protégé pouvait apparaître un instant pendant le chargement des rôles. | corrigé : écran d'attente, testé |
| important | Un retrait de rôle laissait l'écran ouvert. | corrigé : rôle écouté en direct, testé |
| mineur | L'inscription révèle qu'un courriel est déjà pris. | accepté : nécessaire à l'utilisateur ; activer la protection contre l'énumération dans la console |
