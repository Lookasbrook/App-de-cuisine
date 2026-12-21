#!/bin/bash
# Lance app-cuisine dans le navigateur, avec les émulateurs Firebase et les données de démo,
# pour les skills de design qui travaillent sur une adresse web (/design-review, /qa, Playwright).
# Usage : tool/ui_preview.sh            puis ouvrir http://127.0.0.1:5050
#         PORT=6060 tool/ui_preview.sh
# Comptes de démo (mot de passe demo-1234) : utilisateur@, quebec@, senegal@, admin@demo.test
# Pour le navigateur de gstack ($B) : Flutter web a besoin de WebGL, que gstack coupe par défaut sur Mac.
#   export GSTACK_DISABLE_GPU=off BROWSE_SESSION=cuisine   (même onglet d'une commande à l'autre)
#   $B viewport 412x915 && $B goto http://127.0.0.1:5050
# Rien ne sort de la machine : projet « demo- », aucun appel IA réel.
set -euo pipefail
cd "$(dirname "$0")/.."
PORT=${PORT:-5050}

(cd functions && npm run -s build)
firebase emulators:start --config firebase.json --project demo-app-cuisine \
  --only auth,firestore,storage,functions >/tmp/app-cuisine-emulators.log 2>&1 &
EMULATORS=$!
trap 'kill $EMULATORS 2>/dev/null || true' EXIT

until curl -s -o /dev/null http://127.0.0.1:8080/ && curl -s -o /dev/null http://127.0.0.1:9099/; do sleep 2; done
sleep 5
(cd functions && npm run -s seed:demo)

echo "App : http://127.0.0.1:$PORT  (journal des émulateurs : /tmp/app-cuisine-emulators.log)"
flutter run -d web-server --web-port "$PORT" --web-hostname 127.0.0.1
