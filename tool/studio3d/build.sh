#!/bin/sh
# Renders the kitchen and the appliance pictures into assets/ and lib/. Mac only (SceneKit), about ten minutes.
set -e
cd "$(dirname "$0")/../.."
W=${1:-$(mktemp -d)}
mkdir -p "$W/room" "$W/icons"
swiftc -O tool/studio3d/*.swift -o "$W/studio"
if [ -z "$PACK_ONLY" ]; then
  "$W/studio" room "$W/room" frames
  "$W/studio" room "$W/room" doors
  "$W/studio" room "$W/room" things micro_ondes grille_pain mixeur air_fryer mijoteuse riz_cuiseur autocuiseur robot
  "$W/studio" icons "$W/icons"
fi
MAP=lib/features/kitchen/ui/kitchen_room.g.dart
{ "$W/studio" room "$W/room" map; "$W/studio" room "$W/room" pack; } > "$MAP"
dart format "$MAP" > /dev/null
python3 tool/studio3d/export.py "$W"
