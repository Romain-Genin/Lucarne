#!/usr/bin/env bash
# Crée build/Lucarne-<version>.dmg : une fenêtre avec l'app et un raccourci vers Applications,
# à installer par glisser-déposer. À lancer après ./build.sh (ou via ./build.sh --dmg).
#
# Mise en page soignée (fond, position des icônes) si create-dmg est installé :
#   brew install create-dmg
# Sinon, DMG simple avec les deux mêmes éléments.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="Lucarne"
APP="build/$APP_NAME.app"
if [[ ! -d "$APP" ]]; then
  echo "Compile d'abord l'app : ./build.sh" >&2
  exit 1
fi

VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
DMG="build/$APP_NAME-$VERSION.dmg"

# Dossier temporaire contenant uniquement l'app, supprimé à la fin
STAGE=$(mktemp -d "${TMPDIR:-/tmp}/dmg.XXXXXX")
cleanup() { [[ -d "$STAGE" ]] && rm -r "$STAGE"; }
trap cleanup EXIT
cp -R "$APP" "$STAGE/"
[[ -f "$DMG" ]] && rm "$DMG"

plain_dmg() {
  ln -sf /Applications "$STAGE/Applications"
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
}

if command -v create-dmg >/dev/null 2>&1; then
  BACKGROUND="Resources/dmg/background.png"
  if command -v tiffutil >/dev/null 2>&1; then
    # Fond net sur écran Retina : PNG 1x et 2x réunis dans un TIFF
    tiffutil -cathidpicheck Resources/dmg/background.png Resources/dmg/background@2x.png \
      -out build/dmg-background.tiff >/dev/null 2>&1 && BACKGROUND="build/dmg-background.tiff"
  fi
  if ! create-dmg \
      --volname "$APP_NAME" \
      --volicon "Resources/AppIcon.icns" \
      --background "$BACKGROUND" \
      --window-pos 200 120 \
      --window-size 660 400 \
      --icon-size 128 \
      --text-size 13 \
      --icon "$APP_NAME.app" 165 200 \
      --hide-extension "$APP_NAME.app" \
      --app-drop-link 495 200 \
      "$DMG" "$STAGE"; then
    echo "Mise en page Finder impossible : DMG simple." >&2
    [[ -f "$DMG" ]] && rm "$DMG"
    plain_dmg
  fi
else
  plain_dmg
fi

echo "✓ $DMG"
