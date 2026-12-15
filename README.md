# PulseGlass

Monitor do Mac na barra de menus: CPU, GPU, memória, temperaturas, ventoinhas, bateria, disco e rede.
Também tem ferramentas para liberar espaço (análise do disco, Lixo, caches de apps e de desenvolvimento)
e um teste de velocidade da internet.

## Requisitos

- Mac com chip Apple (M1 ou mais novo). Não abre em Mac com Intel.
- macOS 14 (Sonoma) ou mais novo.

O app se adapta ao Mac em que está: sem bateria (Mac mini, Studio, iMac) a seção de bateria some;
sem ventoinha (MacBook Air) a linha de ventoinhas some e os alertas de temperatura consideram que o
Air trabalha mais quente; as temperaturas e os grupos de núcleos da CPU vêm do próprio chip.

## Instalar

Com o [Homebrew](https://brew.sh):

```sh
brew install --cask johncovv/tap/pulseglass
```

Para atualizar: `brew upgrade --cask pulseglass`.

<details>
<summary>Sem Homebrew</summary>

1. Baixe o `PulseGlass-x.y.z.zip` da [última versão](https://github.com/johncovv/pulseglass/releases/latest),
   descompacte e arraste o **PulseGlass** para a pasta **Aplicativos**.
2. Abra o PulseGlass pela pasta Aplicativos. Como o app não é da App Store, o macOS bloqueia na
   primeira vez ("A Apple não pôde verificar…"). Clique em **OK**.
3. Abra **Ajustes do Sistema › Privacidade e Segurança**, role até o fim e clique em
   **Abrir Mesmo Assim** ao lado do aviso do PulseGlass. Confirme com sua senha.

Ou, no lugar dos passos 2 e 3: `xattr -dr com.apple.quarantine /Applications/PulseGlass.app`

</details>

O ícone aparece na barra de menus (não no Dock). Clique nele para ver os detalhes.

## Permissões (opcionais)

- **Acesso Total ao Disco**: sem ele, Mail, Mensagens, Safari e backups do iPhone ficam fora da
  análise de espaço. O PulseGlass mostra o atalho para liberar na tela inicial.
- **Automação do Finder**: pedida na primeira vez que você usa "Esvaziar Lixo".
- **Abrir ao iniciar sessão**: liga e desliga na tela inicial ou nos Ajustes do app.

Ao instalar uma versão nova, o macOS pode pedir o Acesso Total ao Disco de novo.

## Sobre as ferramentas de limpeza

Nada é apagado sem você revisar a lista antes. Por padrão os itens vão para o Lixo; apagar de vez
pede uma segunda confirmação. Caches só são limpos com o app correspondente fechado, e pastas do
sistema, bibliotecas de Fotos/Música e apps abertos ficam protegidos.

## Desinstalar

```sh
brew uninstall --cask pulseglass        # --zap remove também os ajustes
```

Sem Homebrew: saia pelo menu do PulseGlass e apague o app da pasta Aplicativos.

## Para quem vai compilar

Precisa do Xcode 26 ou das Command Line Tools com Swift 6.2.

```sh
swift test                      # testes
scripts/bundle.sh --install     # gera e instala em ~/Applications
scripts/release.sh 0.2.0        # publica a versão: tag, release no GitHub e cask do Homebrew
```

A arquitetura está em [docs/design.md](docs/design.md).

## Licença

[MIT](LICENSE)
