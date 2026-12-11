#!/bin/bash
# Gera build/PulseGlass.app (release, assinatura ad-hoc). --install copia para ~/Applications.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product PulseGlass
APP=build/PulseGlass.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/PulseGlass" "$APP/Contents/MacOS/PulseGlass"
VERSION=$(git describe --tags --always 2>/dev/null || echo 0.1.0)
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
  <key>CFBundleLocalizations</key><array><string>pt-BR</string></array>
  <key>CFBundleIdentifier</key><string>dev.pulseglass.app</string>
  <key>CFBundleName</key><string>PulseGlass</string>
  <key>CFBundleExecutable</key><string>PulseGlass</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>O PulseGlass pede ao Finder para esvaziar o Lixo quando você usa a ferramenta Esvaziar Lixo.</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "OK: $APP"
if [[ "${1:-}" == "--install" ]]; then
  mkdir -p ~/Applications
  pkill -x PulseGlass 2>/dev/null || true
  rm -rf ~/Applications/PulseGlass.app && cp -R "$APP" ~/Applications/
  open ~/Applications/PulseGlass.app
  echo "Instalado e aberto: ~/Applications/PulseGlass.app"
fi
