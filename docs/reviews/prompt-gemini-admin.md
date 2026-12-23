# Prompt pour Gemini : relire le plan de l'espace admin

Copie tout ce qui suit dans Gemini (CLI ouvert dans `05_Dev/apps/app-cuisine`).

---

Tu es relecteur d'architecture senior (Flutter + Firebase). Lis `docs/ADMIN_PLAN.md`, puis vérifie-le contre le code réel : `firestore.rules`, `functions/src/quota.ts`, `functions/src/traiterCandidature.ts`, `functions/src/common.ts`, `lib/app/guard.dart`, `lib/features/admin/`, `lib/features/auth/domain/session.dart`, `lib/core/firebase/feature_flags.dart`, `docs/ARCHITECTURE.md`, `docs/SECURITY_RULES.md`. Ne modifie aucun fichier.

Réponds en français, en moins de 500 mots :

1. Failles de sécurité ou de cohérence des données, par ordre de gravité.
2. Erreurs factuelles du plan par rapport au code.
3. Ce qui manque ou est en trop pour un MVP.
4. Verdict : valider tel quel, valider avec corrections (liste), ou refaire.
