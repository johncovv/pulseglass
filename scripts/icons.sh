#!/bin/bash
# Gera os ícones a partir de assets/pulseglass-appicon.svg.
#
# O macOS não tem conversor de SVG por linha de comando, então o PNG mestre de 1024 é renderizado
# pelo Chrome (headless, fundo transparente) e fica no repositório. Todo o resto sai dele com
# `sips` e `iconutil`, que vêm em qualquer Mac. Depois de editar o SVG, rode com --render.
#
# Uso: scripts/icons.sh [--render]
set -euo pipefail
cd "$(dirname "$0")/.."
SVG=assets/pulseglass-appicon.svg
MASTER=assets/pulseglass-appicon-1024.png

if [[ "${1:-}" == "--render" ]]; then
  CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  [[ -x "$CHROME" ]] || { echo "Erro: precisa do Google Chrome para renderizar o SVG" >&2; exit 1; }
  WORK=$(mktemp -d)
  trap 'rm -rf "$WORK"' EXIT
  cp "$SVG" "$WORK/icon.svg"
  printf '<!doctype html><style>html,body{margin:0;background:transparent}img{display:block;width:1024px;height:1024px}</style><img src="icon.svg">' > "$WORK/index.html"
  "$CHROME" --headless=new --disable-gpu --hide-scrollbars --force-device-scale-factor=1 \
    --default-background-color=00000000 --window-size=1024,1024 \
    --screenshot="$WORK/out.png" "file://$WORK/index.html" 2>/dev/null
  cp "$WORK/out.png" "$MASTER"
  echo "Renderizado: $MASTER"
fi

[[ -f "$MASTER" ]] || { echo "Erro: falta $MASTER (rode com --render)" >&2; exit 1; }

# Conjunto do macOS: 16 a 512 em 1x e 2x.
ICONSET=$(mktemp -d)/AppIcon.iconset
mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  sips -z $size $size "$MASTER" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) "$MASTER" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o assets/AppIcon.icns
rm -rf "$(dirname "$ICONSET")"

# PNG menor para o README e para quem precisar do ícone fora do app.
sips -z 256 256 "$MASTER" --out assets/pulseglass-appicon-256.png >/dev/null

echo "OK: assets/AppIcon.icns e assets/pulseglass-appicon-256.png"
