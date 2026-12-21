# Banc d'essai de la vision : à exécuter par Guy

1. Mets 30 photos dans `banc_essai/photos/` (JPEG, PNG ou WebP). Le dossier est ignoré par git. Varie : frigo plein, frigo presque vide, garde-manger, sac d'épicerie, mauvaise lumière, produits d'épicerie africaine. Aucun visage, aucun document.
2. Copie `attendus.example.json` en `attendus.json` et écris, pour chaque photo, les ids des ingrédients vraiment visibles (`docs/SEED_DATA.md`).
3. `cd functions && npm run banc` vérifie les fichiers, sans rien dépenser.
4. `GEMINI_API_KEY=… npm run banc -- --confirmer` lance les 30 appels payants.

Réussi si F1 ≥ 0,80. Le détail par photo est dans `banc_essai/resultats/`.
