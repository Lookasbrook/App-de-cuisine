#!/bin/bash
# Toutes les vérifications : analyse, tests Flutter, TypeScript, tests serveur, tests dans l'émulateur.
set -euo pipefail
cd "$(dirname "$0")/.."

# Sur certains Mac, la surveillance de fichiers (fseventsd) se fige et bloque l'analyseur Dart sans fin.
# L'analyse n'en a pas besoin : on lui en retire l'accès.
no_watch() {
  if [[ "$(uname)" == Darwin ]]; then
    sandbox-exec -p '(version 1)(allow default)(deny mach-lookup (global-name "com.apple.FSEvents"))' "$@"
  else
    "$@"
  fi
}

no_watch flutter analyze
flutter test
cd functions
[[ -d node_modules ]] || npm ci
npm run typecheck
npm run test:unit
npm run test:emulator
