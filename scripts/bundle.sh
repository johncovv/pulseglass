#!/bin/bash
# Gera build/PulseGlass.app (release, Apple Silicon, assinatura ad-hoc).
# --install copia para ~/Applications. A versão vem de VERSION (o release.sh passa) ou da última tag.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --arch arm64 --product PulseGlass
APP=build/PulseGlass.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # gerado por scripts/icons.sh
cp "$(swift build -c release --arch arm64 --show-bin-path)/PulseGlass" "$APP/Contents/MacOS/PulseGlass"
VERSION=${VERSION:-$(git describe --tags --abbrev=0 2>/dev/null | sed 's/^v//' || true)}
VERSION=${VERSION:-0.0.0}
BUILD=$(git rev-list --count HEAD 2>/dev/null || echo 1)
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
  <key>CFBundleLocalizations</key><array><string>pt-BR</string></array>
  <key>CFBundleIdentifier</key><string>dev.pulseglass.app</string>
  <key>CFBundleName</key><string>PulseGlass</string>
  <key>CFBundleExecutable</key><string>PulseGlass</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>O PulseGlass pede ao Finder para esvaziar o Lixo quando você usa a ferramenta Esvaziar Lixo.</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "OK: $APP ($VERSION, build $BUILD)"
if [[ "${1:-}" == "--install" ]]; then
  mkdir -p ~/Applications
  pkill -x PulseGlass 2>/dev/null || true
  rm -rf ~/Applications/PulseGlass.app && cp -R "$APP" ~/Applications/
  open ~/Applications/PulseGlass.app
  echo "Instalado e aberto: ~/Applications/PulseGlass.app"
fi
