<img src="assets/pulseglass-appicon-256.png" width="128" alt="Ícone do PulseGlass">

# PulseGlass

Monitor do Mac na barra de menus: CPU, GPU, memória, temperaturas, ventoinhas, bateria, disco e rede.
Na janela do app, a tela de Processamento mostra o uso de cada núcleo no último minuto (mapa de calor)
e os apps e processos que mais usam CPU, memória, GPU e disco. Também tem ferramentas para liberar espaço (análise do disco, Lixo, caches de apps e de desenvolvimento)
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

Para atualizar: `brew upgrade --cask pulseglass`. Pelo Homebrew o app abre direto, sem o aviso
do macOS descrito abaixo.

Sem Homebrew: baixe o `PulseGlass-x.y.z.zip` da [última versão](https://github.com/johncovv/pulseglass/releases/latest),
descompacte, arraste o **PulseGlass** para a pasta **Aplicativos** e libere a primeira abertura como
explicado em [Aviso do macOS na primeira abertura](#aviso-do-macos-na-primeira-abertura).

O ícone aparece na barra de menus (não no Dock). Clique nele para ver os detalhes.

## Aviso do macOS na primeira abertura

### Por quê

O PulseGlass é um projeto pessoal e não é assinado nem notarizado pela Apple (isso exige a conta
paga de desenvolvedor). Para todo app nessa situação baixado da internet, o macOS mostra
"A Apple não pôde verificar se o PulseGlass está livre de malware" e não abre de primeira.
Não quer dizer que o app tenha algum problema, só que a Apple não o analisou. O código está todo
aqui no repositório para quem quiser conferir.

Pelo Homebrew esse aviso não aparece: o cask tira do app a marca de "baixado da internet" ao
instalar, que é o que faz o macOS pedir a verificação.

### Como liberar (uma vez só)

1. Abra o PulseGlass pela pasta **Aplicativos**. No aviso, clique em **OK** (não em Mover para o Lixo).
2. Abra **Ajustes do Sistema › Privacidade e Segurança** e role até a seção **Segurança**.
3. Ao lado de "O PulseGlass foi bloqueado…", clique em **Abrir Mesmo Assim**.
4. Confirme com a senha ou o Touch ID e clique em **Abrir**.

Depois disso o macOS lembra da escolha e o app abre normalmente. A cada versão nova baixada pelo zip
o aviso volta uma vez.

Pelo Terminal, no lugar dos passos acima:

```sh
xattr -dr com.apple.quarantine /Applications/PulseGlass.app
```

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
scripts/icons.sh --render       # depois de editar assets/pulseglass-appicon.svg (precisa do Chrome)
scripts/release.sh 0.2.0        # publica a versão: tag, release no GitHub e cask do Homebrew
```

A arquitetura está em [docs/design.md](docs/design.md).

## Licença

[MIT](LICENSE)
