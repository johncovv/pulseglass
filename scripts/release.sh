#!/bin/bash
# Publica uma versão: scripts/release.sh 0.2.0
# Testa, gera o app, cria a tag e a release no GitHub com o zip e atualiza o cask no tap do Homebrew.
set -euo pipefail
cd "$(dirname "$0")/.."
REPO=johncovv/pulseglass
TAP=johncovv/homebrew-tap
VERSION=${1:?uso: scripts/release.sh 0.2.0}
TAG="v$VERSION"

fail() { echo "Erro: $*" >&2; exit 1; }
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "versão inválida: $VERSION (use 1.2.3)"
[[ "$(git branch --show-current)" == main ]] || fail "rode na main"
[[ -z "$(git status --porcelain)" ]] || fail "há mudanças não commitadas"
git fetch -q origin main --tags
[[ "$(git rev-parse HEAD)" == "$(git rev-parse origin/main)" ]] || fail "a main local difere da origin/main (faça push/pull antes)"
! git rev-parse -q --verify "refs/tags/$TAG" >/dev/null || fail "a tag $TAG já existe"

swift test
VERSION="$VERSION" scripts/bundle.sh
ZIP="build/PulseGlass-$VERSION.zip"
rm -f "$ZIP"
# ditto preserva a assinatura e os atributos do bundle (o `zip` comum não).
ditto -c -k --keepParent build/PulseGlass.app "$ZIP"
SHA=$(shasum -a 256 "$ZIP" | cut -d' ' -f1)

git tag -a "$TAG" -m "PulseGlass $VERSION"
git push -q origin "$TAG"
gh release create "$TAG" "$ZIP" --repo "$REPO" --title "PulseGlass $VERSION" --generate-notes --notes "$(cat <<NOTES
## Instalar

\`\`\`sh
brew install --cask johncovv/tap/pulseglass
\`\`\`

Já instalado? \`brew upgrade --cask pulseglass\`. Sem Homebrew: baixe o zip abaixo e veja [como liberar a primeira abertura no macOS](https://github.com/$REPO#aviso-do-macos-na-primeira-abertura).

Requer Mac com chip Apple (M1 ou mais novo) e macOS 14 ou mais novo.
NOTES
)"

TAP_DIR=$(mktemp -d)
trap 'rm -rf "$TAP_DIR"' EXIT
gh repo clone "$TAP" "$TAP_DIR" -- -q
mkdir -p "$TAP_DIR/Casks"
cat > "$TAP_DIR/Casks/pulseglass.rb" <<CASK
cask "pulseglass" do
  version "$VERSION"
  sha256 "$SHA"

  url "https://github.com/$REPO/releases/download/v#{version}/PulseGlass-#{version}.zip"
  name "PulseGlass"
  desc "Monitor de sistema na barra de menus com ferramentas para liberar espaço"
  homepage "https://github.com/$REPO"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on arch: :arm64
  depends_on macos: :sonoma

  app "PulseGlass.app"

  # O app não é notarizado pela Apple: sem isto o macOS bloqueia a primeira abertura.
  preflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "PulseGlass.app"],
                          chdir: ".", writable_paths: ["PulseGlass.app"]
  end

  uninstall quit: "dev.pulseglass.app"

  zap trash: "~/Library/Preferences/dev.pulseglass.app.plist"
end
CASK
brew style --cask "$TAP_DIR/Casks/pulseglass.rb" || fail "o cask não passou no brew style (a release já foi criada; corrija e publique o tap à mão)"
git -C "$TAP_DIR" add Casks/pulseglass.rb
git -C "$TAP_DIR" commit -q -m "pulseglass $VERSION"
git -C "$TAP_DIR" push -q

echo "Publicado: https://github.com/$REPO/releases/tag/$TAG"
echo "Instalar:  brew install --cask johncovv/tap/pulseglass"
