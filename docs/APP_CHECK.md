# App Check

Prouve au serveur que l'appel vient de notre app. Exigé par toutes les fonctions appelables.

## Versions de développement

Une app installée par câble ne peut pas être reconnue par Google ou Apple : elle présente un jeton de test.

- `APP_CHECK_DEBUG_TOKEN` dans `config/dev.json` (ignoré par git), enregistré dans la console Firebase, App Check, sous le nom « Dev builds » pour Android, iOS et web.
- C'est un secret : il est lisible dans l'APK. Ne donne une version de développement qu'à des personnes de confiance. S'il fuit, supprime-le dans la console et crée-en un autre.
- L'app refuse de démarrer si la configuration `prod` en contient un.

## Avant les stores (pas encore fait)

1. **Android** : relier l'app à Play Integrity dans la console App Check, avec l'empreinte SHA-256 de la clé de signature de Google Play.
2. **iPhone** : enregistrer App Attest et DeviceCheck dans la console App Check, puis ajouter la capacité App Attest dans Xcode.
3. **Web** (espace des cuisinières) : créer une clé reCAPTCHA et l'ajouter à `_activateAppCheck` (`firebase_bootstrap.dart`). Sans elle, les fonctions refusent la version web publiée.
4. Déployer les fonctions **après** avoir publié une app qui envoie App Check : les anciennes versions seraient refusées.
