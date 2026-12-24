# Paiements : mettre Ribo+ en vente

Tant que ces étapes ne sont pas faites, l'app marche : l'écran d'abonnement montre des prix d'exemple, le dit, et rien ne peut être acheté.

## Avant de commencer

1. **Choisir l'identifiant définitif de l'app.** Il vaut `com.example.appcuisine` (iPhone et Android), refusé par les magasins, et il ne se change plus après la création des produits. Le changer oblige à refaire les apps Firebase et la configuration App Check.
2. **Contrats.** App Store Connect › Accords : signer « Apps payantes », avec banque et impôts. Play Console : créer le profil de paiement. Sans eux, les produits restent invisibles.
3. **Deux pages web** : conditions d'utilisation et politique de confidentialité. Mettre leurs adresses dans `TERMS_URL` et `PRIVACY_URL`. Exigées par les deux magasins.
4. Xcode › Runner › Signing & Capabilities : ajouter **In-App Purchase**.

## 1. Créer les deux abonnements

| | Mensuel | Annuel |
| --- | --- | --- |
| Identifiant | `ribo_plus_monthly` | `ribo_plus_annual` |
| Prix (Canada) | 4,99 $ | 39,99 $ |
| Essai gratuit | 7 jours | 7 jours |

- **App Store Connect** › ton app › Abonnements : créer un groupe « Ribo+ », puis les deux abonnements. Dans chacun : durée, prix, nom en français et en anglais, capture de l'écran d'abonnement. Offre de lancement : « Gratuit », 1 semaine, nouveaux abonnés.
- **Play Console** › ton app › Monétiser › Abonnements : créer les deux. Dans chacun : un forfait de base **à renouvellement automatique**, puis une offre « essai gratuit », 7 jours, pour les nouveaux clients. Activer le forfait et l'offre. Il faut avoir envoyé une première version de l'app (test interne).

## 2. RevenueCat

1. Créer un projet sur `app.revenuecat.com`, puis y ajouter l'app App Store et l'app Play Store. RevenueCat guide pour les accès (clé d'achat intégré Apple, compte de service Google). Google peut prendre un jour ou deux pour valider l'accès.
2. **Products** : importer les produits des deux magasins.
3. **Entitlements** : créer `ribo_plus` et y attacher **tous** les produits. Un produit oublié est payé sans rien ouvrir.
4. **Offerings** : `default`, avec un paquet **Annual** et un paquet **Monthly**. Le marquer comme offre actuelle.
5. **API keys** : copier les deux clés **publiques** dans `config/dev.json` (et `config/prod.json`), qui ne vont jamais dans git :

```json
"REVENUECAT_IOS_KEY": "appl_…",
"REVENUECAT_ANDROID_KEY": "goog_…",
"TERMS_URL": "https://…",
"PRIVACY_URL": "https://…"
```

Jamais la clé `sk_…` : l'app refuse de démarrer avec elle.

6. Reconstruire l'app avec `--dart-define-from-file=config/dev.json`. Un rechargement à chaud ne suffit pas.

## 3. Webhook : prévenir notre serveur

C'est lui qui lève les limites de l'IA. **Poser le secret avant de déployer** : sans lui, le déploiement s'arrête.

```bash
openssl rand -hex 32
firebase functions:secrets:set REVENUECAT_WEBHOOK_SECRET --project dev
firebase deploy --only functions --project dev
```

La première commande crée le secret, la deuxième demande de le coller. Moins de 24 caractères : tout est refusé.

RevenueCat › Integrations › Webhooks :

- **URL** : celle affichée à la fin du déploiement, de la forme `https://northamerica-northeast1-app-cuisine-dev-4c96.cloudfunctions.net/webhookRevenueCat`
- **Authorization header** : `Bearer ` suivi du secret, avec le mot `Bearer` et l'espace
- **Événements** : tous, achats de test compris

Puis « Send test event » : la réponse doit être `200`, avec `ignore` (l'événement de test ne vise personne). `401` : le secret ou le mot `Bearer` ne correspond pas.

## 4. Essayer

- **iPhone** : App Store Connect › Utilisateurs et accès › Sandbox : créer un compte de test, puis s'y connecter dans les réglages développeur du téléphone.
- **Android** : Play Console › Test de licence : ajouter le compte Google, puis installer l'app depuis le test interne.

À vérifier :

1. L'écran montre les prix du magasin, sans la note « Aperçu ».
2. Après un achat, le Profil affiche « Ribo+ actif » et `users/{uid}.abonnement.actif` vaut `true` dans Firestore.
3. Réinstaller l'app, puis « Restaurer mes achats » : Ribo+ revient.
4. Annuler dans le magasin : l'accès reste jusqu'à la fin de la période, puis s'arrête.

## Bon à savoir

- Limites par jour : `functions/src/quota.ts`. Les changer oblige à corriger la phrase « jusqu'à 100 questions et 30 photos par jour » de l'écran d'abonnement.
- Admins et cuisinières ont toujours Ribo+, sans payer.
- Supprimer son compte n'annule pas l'abonnement : seul le magasin peut le faire, et l'app le dit.
- Quelqu'un qui supprime son compte, puis en recrée un et restaure ses achats, voit Ribo+ tout de suite dans l'app. Le serveur peut attendre le prochain renouvellement pour relever ses limites.
