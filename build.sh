#!/usr/bin/env bash
# Compile Lucarne.app (macOS 13 ou plus récent).
#
#   ./build.sh               → build/Lucarne.app pour l'architecture du Mac
#   ./build.sh --universal   → binaire Apple Silicon + Intel
#   ./build.sh --install     → copie dans /Applications et lance l'app
#   ./build.sh --dmg         → crée aussi build/Lucarne-version.dmg (glisser-déposer dans Applications)
#
# Seuls les « Command Line Tools » sont nécessaires : xcode-select --install
set -euo pipefail
cd "$(dirname "$0")"

APP_NAME="Lucarne"
BUNDLE_ID="local.lucarne.app"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
UNIVERSAL=0
INSTALL=0
DMG=0

for arg in "$@"; do
  case "$arg" in
    --universal) UNIVERSAL=1 ;;
    --install) INSTALL=1 ;;
    --dmg) DMG=1 ;;
    *) echo "Option inconnue : $arg" >&2; exit 1 ;;
  esac
done

if ! xcrun --sdk macosx --find swiftc >/dev/null 2>&1; then
  echo "swiftc introuvable. Installe les outils avec : xcode-select --install" >&2
  exit 1
fi

compile() { # $1 = architecture, $2 = fichier de sortie
  xcrun --sdk macosx swiftc -O -swift-version 5 \
    -target "$1-apple-macos13.0" \
    -module-name "$APP_NAME" \
    -o "$2" \
    Sources/Lucarne/*.swift
}

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if [[ $UNIVERSAL == 1 ]]; then
  echo "→ Compilation arm64 + x86_64…"
  compile arm64 "$BUILD_DIR/$APP_NAME-arm64"
  compile x86_64 "$BUILD_DIR/$APP_NAME-x86_64"
  lipo -create -output "$APP/Contents/MacOS/$APP_NAME" \
    "$BUILD_DIR/$APP_NAME-arm64" "$BUILD_DIR/$APP_NAME-x86_64"
  rm -f "$BUILD_DIR/$APP_NAME-arm64" "$BUILD_DIR/$APP_NAME-x86_64"
else
  echo "→ Compilation $(uname -m)…"
  compile "$(uname -m)" "$APP/Contents/MacOS/$APP_NAME"
fi

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Les fichiers téléchargés (zip, AirDrop…) portent des attributs étendus que codesign refuse
xattr -cr "$APP"
codesign --force --sign - --identifier "$BUNDLE_ID" "$APP"
echo "✓ $APP"

if [[ $DMG == 1 ]]; then
  ./Scripts/make-dmg.sh
fi

if [[ $INSTALL == 1 ]]; then
  pkill -x "$APP_NAME" 2>/dev/null || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  touch "/Applications/$APP_NAME.app" # rafraîchit l'icône dans le Finder
  # La signature ad hoc change à chaque compilation : macOS invaliderait l'ancienne
  # autorisations (Accessibilité, Enregistrement de l'écran). On les remet à zéro pour que l'app les redemande proprement.
  tccutil reset Accessibility "$BUNDLE_ID" >/dev/null 2>&1 || true
  tccutil reset ScreenCapture "$BUNDLE_ID" >/dev/null 2>&1 || true
  open "/Applications/$APP_NAME.app"
  echo "✓ Installé dans /Applications et lancé"
fi
