#!/usr/bin/env bash
# Baut "FuFF Tools.app" (Universal: Apple Silicon + Intel, ab macOS 14) inkl. FFmpeg und ORF-Vorlagen.
# Läuft auf GitHub Actions (macOS mit Xcode 26). Lokal geht es genauso, wenn Xcode 26 installiert ist.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="FuFF Tools"
EXE="FuFFSuite"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
VERSION="${VERSION:-0.1.0}"
BUILD="${BUILD:-$VERSION}"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/ffmpeg"

echo "==> Swift-Code kompilieren"
# Je Architektur einzeln bauen und dann zusammenfügen
# (der gemeinsame Mehr-Architektur-Build stolpert über das CLI-Ziel von WhisperKit)
swift build -c release --arch arm64
swift build -c release --arch x86_64
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"
BIN_X86="$(swift build -c release --arch x86_64 --show-bin-path)"
mkdir -p "$BUILD_DIR/bin"
lipo -create "$BIN_DIR/$EXE" "$BIN_X86/$EXE" -output "$BUILD_DIR/bin/$EXE"
lipo -info "$BUILD_DIR/bin/$EXE"

echo "==> FFmpeg herunterladen (statische Builds von ffmpeg.martin-riedl.de) – für FuFF Convert"
for tool in ffmpeg ffprobe; do
  for arch in arm64 amd64; do
    curl -fsSL --retry 4 -o "$BUILD_DIR/ffmpeg/$tool-$arch.zip" \
      "https://ffmpeg.martin-riedl.de/redirect/latest/macos/$arch/release/$tool.zip"
    mkdir -p "$BUILD_DIR/ffmpeg/$arch"
    unzip -o -q "$BUILD_DIR/ffmpeg/$tool-$arch.zip" -d "$BUILD_DIR/ffmpeg/$arch"
  done
  lipo -create "$BUILD_DIR/ffmpeg/arm64/$tool" "$BUILD_DIR/ffmpeg/amd64/$tool" -output "$BUILD_DIR/ffmpeg/$tool"
  chmod +x "$BUILD_DIR/ffmpeg/$tool"
done

echo "==> App-Paket zusammenbauen"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BUILD_DIR/bin/$EXE" "$APP/Contents/MacOS/$EXE"
# Ressourcen-Bundles der Bibliotheken (z. B. WhisperKit) mitkopieren
find "$BIN_DIR" -maxdepth 1 -name "*.bundle" -exec cp -R {} "$APP/Contents/Resources/" \;
cp "$BUILD_DIR/ffmpeg/ffmpeg" "$BUILD_DIR/ffmpeg/ffprobe" "$APP/Contents/Resources/"
cp Resources/ORF_AKMliste_Vorlage.xlsx "$APP/Contents/Resources/"
cp Resources/Logo.png "$APP/Contents/Resources/SuiteLogo.png"
for icon in Resources/Icons/*.png; do
  cp "$icon" "$APP/Contents/Resources/Tool-$(basename "$icon")"
done
sed -e "s/__VERSION__/$VERSION/g" -e "s/__BUILD__/$BUILD/g" Resources/Info.plist > "$APP/Contents/Info.plist"

echo "==> App-Icon erzeugen"
ICONSET="$BUILD_DIR/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

if [ -n "${SIGN_IDENTITY:-}" ]; then
  # Developer ID: mit Hardened Runtime und Zeitstempel, damit Apple die App beglaubigen kann
  echo "==> Signieren mit Developer ID"
  for tool in ffmpeg ffprobe; do
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP/Contents/Resources/$tool"
  done
  codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$APP"
  codesign --verify --strict --verbose=2 "$APP"
else
  echo "==> Ad-hoc signieren (nötig, damit es auf Apple Silicon startet)"
  codesign --force --sign - "$APP/Contents/Resources/ffmpeg"
  codesign --force --sign - "$APP/Contents/Resources/ffprobe"
  codesign --force --deep --sign - "$APP"
fi

echo "==> ZIP erstellen"
ditto -c -k --keepParent "$APP" "$BUILD_DIR/FuFF-Tools.zip"
echo "Fertig: $BUILD_DIR/FuFF-Tools.zip"
