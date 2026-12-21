# Relecture : tache-1

Relecteur : Claude (Gemini non connecté).

| Gravité | Point | Suite |
| --- | --- | --- |
| critique | Sans fichier Firebase natif, le SDK Crashlytics d'Android arrête l'app au démarrage (identifiant de compilation absent). | corrigé : exigence retirée seulement quand le fichier manque ; app lancée sur l'émulateur Android |
| important | Une version de production sans configuration aurait visé l'émulateur en silence. | corrigé : refus au démarrage, testé |
| important | Le trafic HTTP non chiffré ne doit pas être permis en production. | autorisé seulement dans le manifeste *debug* ; sur iOS, réseau local seulement |
| mineur | Avec l'émulateur, Crashlytics tente quand même de joindre Google avec une fausse clé. | sans effet, accepté |
