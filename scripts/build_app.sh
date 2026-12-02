#!/usr/bin/env bash
# Baut "FuFF Suite.app" (Apple Silicon) inkl. FFmpeg und ORF-Vorlagen.
# Läuft auf GitHub Actions (macOS mit Xcode 26). Lokal geht es genauso, wenn Xcode 26 installiert ist.
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="FuFF Suite"
EXE="FuFFSuite"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
VERSION="${VERSION:-0.1.0}"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/ffmpeg"

echo "==> Swift-Code kompilieren"
swift build -c release --arch arm64
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"

echo "==> FFmpeg herunterladen (statische Builds von ffmpeg.martin-riedl.de) – für FuFF Convert"
for tool in ffmpeg ffprobe; do
  curl -fsSL --retry 4 -o "$BUILD_DIR/ffmpeg/$tool.zip" \
    "https://ffmpeg.martin-riedl.de/redirect/latest/macos/arm64/release/$tool.zip"
  unzip -o -q "$BUILD_DIR/ffmpeg/$tool.zip" -d "$BUILD_DIR/ffmpeg"
  chmod +x "$BUILD_DIR/ffmpeg/$tool"
done

echo "==> App-Paket zusammenbauen"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/$EXE" "$APP/Contents/MacOS/$EXE"
# Ressourcen-Bundles der Bibliotheken (z. B. WhisperKit) mitkopieren
find "$BIN_DIR" -maxdepth 1 -name "*.bundle" -exec cp -R {} "$APP/Contents/Resources/" \;
cp "$BUILD_DIR/ffmpeg/ffmpeg" "$BUILD_DIR/ffmpeg/ffprobe" "$APP/Contents/Resources/"
cp Resources/ORF_AKMliste_Vorlage.xlsx "$APP/Contents/Resources/"
for icon in Resources/Icons/*.png; do
  cp "$icon" "$APP/Contents/Resources/Tool-$(basename "$icon")"
done
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"

echo "==> App-Icon erzeugen"
ICONSET="$BUILD_DIR/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) Resources/AppIcon.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

echo "==> Ad-hoc signieren (nötig, damit es auf Apple Silicon startet)"
codesign --force --sign - "$APP/Contents/Resources/ffmpeg"
codesign --force --sign - "$APP/Contents/Resources/ffprobe"
codesign --force --deep --sign - "$APP"

echo "==> ZIP erstellen"
ditto -c -k --keepParent "$APP" "$BUILD_DIR/FuFF-Suite.zip"
echo "Fertig: $BUILD_DIR/FuFF-Suite.zip"
