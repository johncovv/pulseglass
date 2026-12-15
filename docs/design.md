# PulseGlass — Design

Data: 2026-12-04 · Status: aguardando revisão

## 1. Objetivo

App nativo de macOS para acompanhar, em tempo real e com impacto quase zero
na performance, a saúde do Mac: bateria (ciclos e saúde), temperaturas,
CPU, GPU, memória, disco e rede. Visual Liquid Glass (macOS 26+), seguindo o
tema claro/escuro do sistema. Substitui os plugins `memoria.30s.sh` e
`temperatura.30s.sh` do SwiftBar.

Uso pessoal: Mac Apple Silicon (hoje um M5 Pro), sem App Store. Isso permite
ler sensores por APIs privadas (SMC / IOHID) e rodar sem sandbox.

### Critérios de sucesso

- Média de CPU do processo **< 0,5 %** com 4 itens na menu bar e 3 widgets
  visíveis, medida por 60 s com `top -l`; RSS **< 60 MB**.
- Atualização visível a cada 1–5 s (nunca minutos).
- Nenhuma dependência externa: só Swift, SwiftUI, AppKit, IOKit e libc.

### Fora de escopo (v1)

WidgetKit/Central de Notificações, App Store, Intel, widget de script estilo
SwiftBar, alertas/notificações, histórico persistido em disco, IOReport.

## 2. Estrutura do projeto

Swift Package puro (sem `.xcodeproj`, abre no Xcode pelo `Package.swift`):

```
pulseglass/
├─ Package.swift                 macOS 26, Swift 6
├─ Sources/
│  ├─ PulseCore/                 lógica sem UI, testável
│  │  ├─ Collectors/             um arquivo por domínio
│  │  ├─ Models/                 structs de leitura (Sendable, Equatable)
│  │  ├─ Sampler.swift
│  │  └─ MetricsStore.swift
│  └─ PulseGlass/                executável (AppKit + SwiftUI)
│     ├─ App/                    entry point, AppDelegate, LSUIElement
│     ├─ MenuBar/
│     ├─ Panel/
│     ├─ Widgets/
│     ├─ Settings/
│     └─ DesignSystem/           componentes glass reutilizáveis
├─ Tests/PulseCoreTests/
├─ scripts/bundle.sh             swift build -c release → PulseGlass.app (assinatura ad-hoc)
├─ scripts/release.sh            versão nova: release no GitHub + cask do Homebrew
├─ docs/design.md                este documento
└─ README.md                     instalação e uso
```

## 3. Coleta de dados (PulseCore)

Contrato comum:

```swift
protocol Collector: Sendable {
    associatedtype Reading: Sendable & Equatable
    mutating func sample(at: ContinuousClock.Instant) -> Reading?
}
```

Coletores que dependem de deltas (CPU, disco, rede) guardam a amostra
anterior e devolvem `nil` na primeira chamada. Toda a matemática (deltas,
taxas, overflow, decodificação) fica em funções puras, testadas com dados
de exemplo.

| Coletor | Fonte | Saída |
|---|---|---|
| CPU | `host_processor_info` (ticks por núcleo) + `sysctl hw.perflevelN.{name,logicalcpu}` | % total, % por cluster com o nome vindo do sistema (ex.: "Super", "Performance"), % por núcleo |
| Memória | `host_statistics64(HOST_VM_INFO64)`, `sysctl vm.swapusage`, `kern.memorystatus_vm_pressure_level` | usada (app+wired+comprimida, igual ao Monitor de Atividade), total, pressão (normal/aviso/crítica), swap |
| GPU | IORegistry `IOAccelerator` → `PerformanceStatistics["Device Utilization %"]` | % de uso |
| Sensores | SMC (`AppleSMC`, chaves `T*` tipo `flt `, `F*Ac` das ventoinhas) com fallback para IOHID (`kIOHIDEventTypeTemperature`) | temperaturas agrupadas (CPU, GPU, SoC, SSD, Bateria) com média/máximo por grupo; rpm das ventoinhas |
| Bateria | IORegistry `AppleSmartBattery` | ciclos, saúde (`AppleRawMaxCapacity / DesignCapacity`), %, carregando?, tempo restante, watts do sistema (`PowerTelemetryData.SystemPowerIn`), watts do carregador |
| Disco | IORegistry `IOBlockStorageDriver.Statistics` + `URLResourceValues.volumeAvailableCapacityForImportantUsage` | leitura/escrita em B/s, livre/total |
| Rede | `sysctl NET_RT_IFLIST2` (`if_data64`, sem estouro de 32 bits), ignorando loopback | download/upload em B/s, total da sessão |

**Descoberta de sensores:** as chaves SMC mudam a cada chip. O coletor
enumera as chaves `T*` na primeira execução e as classifica com uma tabela
de prefixos conhecidos (ex.: `Tp`/`Te` → CPU, `Tg` → GPU, `TB` → Bateria,
`TH` → SSD). Leituras fora de 1–130 °C são descartadas. Se não houver
nenhuma chave SMC válida, usa IOHID, onde os nomes de serviço ("PMU tdie",
"NAND", "gas gauge") são classificados da mesma forma. A tabela fica num
arquivo único, fácil de ajustar.

### Sampler

- Um único `Task` com `ContinuousClock` dispara a cada 1 s e roda, em cada
  tique, apenas os coletores que estão **em uso** e cujo intervalo venceu.
- "Em uso" = alguma superfície visível (item da menu bar, painel aberto ou
  widget com `occlusionState.contains(.visible)`) depende daquela métrica.
- Intervalos padrão (editáveis): CPU/GPU/Rede 2 s · Sensores 3 s ·
  Memória/Disco 5 s · Bateria 30 s. Com o painel aberto, tudo cai para 1 s
  (bateria fica em 10 s).
- A coleta roda fora da main thread. O resultado é publicado no
  `MetricsStore` na main actor, uma vez por tique.

### MetricsStore

`@Observable @MainActor`. Guarda a leitura atual de cada domínio e um
histórico em anel de 60 pontos para os sparklines. A UI só lê dele.

## 4. Interface

### Princípios visuais

- Liquid Glass nativo: `glassEffect(_:in:)`, `GlassEffectContainer`,
  `.buttonStyle(.glass)`. Nada de blur simulado.
- Claro/escuro automático (o glass se adapta sozinho). Cores de destaque só
  para estado: verde/âmbar/vermelho por limiar (temperatura, pressão de
  memória, saúde da bateria).
- Números em `.monospacedDigit()` para não "pular" ao atualizar. SF Symbols
  para os ícones.
- Gráficos: sparkline desenhado com `Path` num `Canvas` (sem Swift Charts,
  que é mais pesado para 60 pontos redesenhados a cada segundo).

### Menu bar — itens separados

- Um `NSStatusItem` por métrica habilitada: CPU, GPU, Memória, Temperatura,
  Bateria, Rede, Disco. Padrão: CPU, Memória, Temperatura e Bateria.
- Conteúdo de cada item = SF Symbol + valor curto (ex.: `cpu 18%`,
  `52°`, `⚡6`). Atualizado via `button.attributedTitle`, sem SwiftUI na
  barra (é o caminho mais barato).
- Clique abre um painel glass (NSPanel não ativador, ancorado no item) com
  o detalhe daquela métrica: sparkline, sub-métricas e, no rodapé, botões
  "Widgets…" e "Ajustes…". Fecha ao clicar fora ou com Esc.

### Widgets próprios

- Cada widget é um `NSPanel` sem borda, transparente, com conteúdo SwiftUI
  em glass, nos tamanhos P (1 métrica), M (2–3 métricas) e G (painel
  completo).
- Camada configurável **por widget**:
  - *Desktop*: nível logo acima dos ícones da mesa, atrás de todas as
    janelas.
  - *Flutuante*: nível `.floating`, por cima das janelas.
  - Ambos aparecem em todos os Spaces (`canJoinAllSpaces`, `stationary`).
- Interação: por padrão os widgets deixam o clique passar
  (`ignoresMouseEvents`). Um **Modo edição** (ligado pela menu bar ou pelos
  Ajustes) torna os widgets arrastáveis e mostra os botões de remover e
  configurar. Isso evita pedir permissão de Acessibilidade para monitorar o
  teclado.
- Posição, tamanho, camada e métricas de cada widget são salvos em
  `UserDefaults`, e cada um fica vinculado à tela em que foi posicionado.
- Widget coberto (occlusion) não pede coleta e não redesenha.

### Ajustes

Uma janela SwiftUI com abas:
- **Menu bar:** quais itens aparecem e em que ordem.
- **Widgets:** adicionar/remover; tamanho, camada e métricas de cada um.
- **Coleta:** intervalos por domínio.
- **Geral:** abrir ao iniciar sessão (`SMAppService.mainApp`) e unidade de
  temperatura.

## 5. Erros e casos-limite

- Fonte indisponível (sem bateria, chave SMC ausente, GPU sem estatística)
  → o coletor devolve leitura vazia, a UI mostra "—" e esconde a métrica do
  seletor. Nada de crash nem de alerta.
- Contadores que voltam (reboot da interface de rede, disco ejetado) → o
  delta negativo é descartado e a base é reiniciada.
- Troca de monitores → widgets cuja tela sumiu vão para a tela principal,
  mantendo a posição relativa.
- Erros de IOKit são registrados com `os.Logger` (subsystem
  `dev.pulseglass`) e não aparecem ao usuário.

## 6. Testes e verificação

- **Unitários (Swift Testing, em `PulseCoreTests`):** matemática de CPU por
  ticks, cálculo de memória, saúde da bateria, conversão de bytes de SMC
  (`flt `, `fpe2`, `ui8`/`ui16`), classificação de sensores por prefixo,
  taxas de rede e disco com estouro e reset, agenda do Sampler (quem roda em
  cada tique).
- **Smoke tests de hardware** (marcados para pular quando não houver
  sensores): cada coletor devolve valores plausíveis nesta máquina.
- **Orçamento de performance:** script `scripts/perf-check.sh` mede a CPU
  média e o RSS do app por 60 s e falha acima das metas do §1.
- **Manual:** claro/escuro, camadas desktop/flutuante, modo edição,
  múltiplos monitores.

## 7. Entrega

- Repositório `pulseglass` no GitHub (privado), na branch `main`.
- `ci.yml` com `swift build` e `swift test` em `macos-latest`, disparado só
  manualmente (`workflow_dispatch`), por falta de créditos de Actions.
- `docs/wiki/` com: Visão geral, Instalação/Build, Arquitetura, Sensores
  (como ajustar a tabela de chaves), Performance.

## 8. Revisão (2026-12-04, após teste com o usuário)

- **Widgets removidos.** WidgetKit não atualiza em segundos (o sistema decide quando redesenhar, com
  intervalos de minutos), e janelas próprias imitando widget foram rejeitadas pelo usuário. O app
  fica só com menu bar + popovers. Removidos: §4 "Widgets próprios", `WidgetConfig`/`WidgetPlacement`
  e a aba Widgets dos Ajustes.
- **Visual "Siri" (iOS/macOS 27).** Popovers sempre escuros (independente do tema do sistema), cartões em
  vidro escurecido (`glassEffect(.regular.tint(.black…))`) para não pegar a cor do conteúdo atrás,
  e um contorno luminoso multicolorido (laranja → rosa → roxo → azul → ciano) no cartão principal,
  girando devagar só enquanto o popover está aberto.
- Desvios já aplicados na implementação: sem fallback IOHID (SMC funciona no M5 Pro), consumo do
  sistema via `PowerTelemetryData.SystemLoad`, painel de detalhe como `NSPopover`.

## 9. Revisão (2026-12-11): visual atual, detalhamentos, ferramentas e Espaço em Disco

Substitui o visual "Siri" do §8 e o mínimo de macOS do §2.

- **Plataforma:** macOS 14+, Apple Silicon. Público geral: nada depende do Mac do autor; cada recurso detecta o que existe
  (bateria, ventoinhas, clusters de CPU, ferramentas de desenvolvimento, backups do iPhone).
- **Menu bar:** um único item (ícone + valor por métrica escolhida; padrão CPU e Memória). O clique abre um `NSMenu` nativo
  com o painel em SwiftUI por cima do fundo do próprio menu: sem fundo pintado, cards quase transparentes, cor só nos anéis e
  barras (gradiente por recurso; laranja/vermelho acima do limite). Intervalos de coleta fixos.
- **Detalhamento por app** (clique em CPU, GPU, Memória ou Disco): lista com rolagem, somada por app, coletada só enquanto
  aberta (`proc_pid_rusage`; GPU pelo IORegistry). Memória mostra apps com 300 MB ou mais. Sair/Forçar saída com confirmação.
- **Ferramentas do menu:** teste de rede (`networkQuality`), esvaziar Lixo (pelo Finder), limpar caches (apps conhecidos e,
  se existirem, caches de desenvolvimento; cache de app aberto fica de fora).
- **Espaço em Disco** (janela própria, aberta pelo bloco Disco): nada roda até "Analisar". Varredura com `fts` em paralelo por
  pasta, hardlinks contados uma vez, ~20 MB de memória; pula `~/Library/Containers`, `Group Containers` e `Mobile Documents`
  para não disparar pedidos de permissão. Visão geral por categoria, recomendações por detecção (downloads antigos, apps sem uso
  há 3 meses, backups do iPhone, caches, Lixo), mapa de bolhas com modos Navegar/Selecionar e seleção entre pastas.
- **Remoção:** sempre passa por revisão em grupos (caixa por item e por grupo). Padrão mover para o Lixo; "Apagar de vez" é
  escolha explícita, com aviso quando há arquivos pessoais e segunda confirmação (só libera após "Entendo que não dá para
  desfazer"; Cancelar é o padrão). `RemovalPolicy`: só dentro da pasta pessoal ou apps inteiros em /Applications; pastas
  padrão, `~/Library` (exceto caches conhecidos e backups) e a biblioteca do Fotos são só leitura.
