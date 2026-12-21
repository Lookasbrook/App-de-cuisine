#!/bin/bash
# Installe les fichiers Firebase natifs d'un environnement : tool/use_env.sh dev|prod
# Sources attendues (ignorées par git) : config/<env>/google-services.json et config/<env>/GoogleService-Info.plist
set -euo pipefail
cd "$(dirname "$0")/.."
env="${1:-}"
[[ "$env" == dev || "$env" == prod ]] || { echo "Usage : tool/use_env.sh dev|prod" >&2; exit 1; }
for f in google-services.json GoogleService-Info.plist; do
  [[ -f "config/$env/$f" ]] || { echo "Manque config/$env/$f (console Firebase, paramètres du projet)." >&2; exit 1; }
done
cp "config/$env/google-services.json" android/app/google-services.json
cp "config/$env/GoogleService-Info.plist" ios/Runner/GoogleService-Info.plist
echo "Fichiers natifs : $env. Lance l'app avec --dart-define-from-file=config/$env.json"
