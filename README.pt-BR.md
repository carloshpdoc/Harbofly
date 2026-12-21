# Harbofly

[![Featured on Awesome Mac](https://awesome.re/mentioned-badge.svg)](https://github.com/jaywcjlove/awesome-mac)

🇧🇷 Português · [🇺🇸 English](README.md)

> **A limpeza de disco feita pra quem programa.** Recupere 20-100 GB de node_modules, Docker, Gradle, Xcode e caches de build, com segurança. → [harbofly.app](https://harbofly.app)

App de barra de menu pro macOS que **descobre sozinho** o que está ocupando seu disco e deixa você limpar com um clique, sem configurar path nenhum.

Desde a 2.0 ele tem duas caras: um **painel rápido na barra de menu** (espaço livre, "liberar X GB com segurança" num clique, processos de dev ainda rodando, limpeza automática) e uma **janela larga** com barra lateral (Limpeza, Mapa, Duplicatas, Apps, Início, Em execução, Histórico e Ajustes), em que cada item mostra o caminho inteiro e as ações seguras ficam num painel ao lado da lista.

Nasceu de uma dor real: um Mac de dev iOS/Android acumula dezenas de GB em build artifacts e caches (`build/`, `.build/`, `node_modules/`, `DerivedData`, caches de SPM/Homebrew/Yarn/pip…) que ninguém lembra de limpar. O Harbofly varre esses lugares automaticamente, mostra quanto dá pra recuperar e organiza por nível de risco, e, por padrão, **manda tudo pra Lixeira** (dá pra restaurar).

Grátis · Open source · Notarizado pela Apple · Foco em privacidade (analytics anônimo, sem conta, sem dado pessoal).

<p align="center">
  <img src="Assets/screenshot-map-pt.png" width="820" alt="Aba Mapa do Harbofly: gráfico em anéis com o que cada pasta ocupa, colorido pelo que é seguro limpar" />
</p>
<p align="center">
  <sub>O <b>Mapa</b>: o que ocupa seu espaço e o que disso é seguro limpar. Mais em <a href="https://harbofly.app">harbofly.app</a></sub>
</p>

<p align="center">
  <img src="Assets/screenshot-watch-pt.png" width="820" alt="Aba Limpeza do Harbofly com uma pasta observada que cresceu 12,4 GB em 6 dias" />
</p>
<p align="center">
  <sub><b>Pastas observadas</b>: escolha uma pasta e veja quanto ela mudou na semana. A limpeza não a apaga.</sub>
</p>

<p align="center">
  <img src="Assets/screenshot-stale.png" width="470" alt="Detecção de projeto parado: 5 meses sem atividade, com aviso de mudanças não commitadas ou não enviadas" />
</p>
<p align="center">
  <sub>Ele sabe quais projetos você abandonou — e avisa se ainda têm trabalho não pushado.</sub>
</p>

## Featured

Listado no **[Awesome Mac](https://github.com/jaywcjlove/awesome-mac)**, o diretório curado dos melhores apps de macOS, e compartilhado pelo mantenedor [@jaywcjlove](https://twitter.com/jaywcjlove). Descrito por lá como *"um app de barra de menu que descobre sozinho e libera o espaço que artefatos e caches de build de dev ocupam."*

## Instalação

```bash
brew install --cask carloshpdoc/tap/harbofly
```

Ou baixe o `.dmg` notarizado em **[harbofly.app](https://harbofly.app)**.

## CLI

O binário do app também é um CLI — a instalação via Homebrew expõe o comando `harbofly`:

```bash
harbofly scan                # lista caches/artifacts com tamanho e tier de risco
harbofly scan --json         # saída pra máquina
harbofly clean --dry-run     # prévia do que a limpeza segura mandaria pra Lixeira
harbofly clean               # manda todos os itens 🟢 seguros pra Lixeira
harbofly clean --stale-only  # só artifacts de projetos parados há 90+ dias

harbofly volumes             # todo disco conectado, com tamanho, livre e selos
harbofly index /Volumes/T7   # o que há nele: cobertura, espaço, por pasta/extensão/tamanho
harbofly compare /Volumes/T7 # o que já existe em outro disco, o que repete aqui
                             #   dentro, e o que só existe aqui
harbofly compare /Volumes/T7 --subtrees   # pastas duplicadas por inteiro
harbofly compare /Volumes/T7 --apply      # remove só o que foi provado existir em outro lugar

harbofly processes           # processos de dev que ficaram rodando (só leitura)
harbofly roots               # pastas de projeto onde procura artifacts de build
harbofly map                 # o que ocupa espaço na sua home, pasta por pasta
harbofly map ~/Library --depth 3
harbofly map /               # o disco inteiro: sistema, apps, outras contas
```

O CLI só toca no tier 🟢 seguro e sempre passa pela Lixeira.
O `compare` recusa volume só-leitura, de rede e de Time Machine, e avisa quando o
disco não tem Lixeira (ali a remoção não tem volta).
Instalou pelo DMG? Rode `/Applications/Harbofly.app/Contents/MacOS/Harbofly scan`.

## Features

- **Auto-discovery**: acha sozinho suas pastas de projeto (`~/Development` e qualquer pasta da sua home que tenha projetos, com o nome que for: `~/Projects`, `~/code`, `~/AndroidStudioProjects`…; dá pra acrescentar ou tirar pastas em **Adicionar pastas de projetos…**) e procura nelas artifacts de build de 20+ stacks — `node_modules`, `.build`, `target` (Rust/Maven/SBT), `.gradle`, `.dart_tool`, `vendor` (Go/PHP), `bin`/`obj` (.NET), `_build` (Elixir), `.terraform`, `.godot`, `zig-out` e mais (nomes genéricos só contam com o arquivo-marcador do ecossistema ao lado, então suas pastas nunca são tocadas; o `target` do Rust também é reconhecido pela etiqueta que o próprio Cargo grava nele, mesmo no fundo de um monorepo ou sem `Cargo.toml` ao lado), mais 25+ locais de cache conhecidos — package managers (npm, pnpm, Bun, Gradle, Maven, Cargo, Go, Flutter, pip, uv, CocoaPods, Homebrew…), editores (VS Code, Cursor, JetBrains) e **ferramentas de IA** (pesos de modelo do Ollama, Hugging Face, LM Studio). Zero config de path.
- **Mapa do seu espaço (gráfico de pizza)**: a aba **Mapa** mede a sua pasta pessoal (e as pastas de temporários: a do macOS, onde um cache do Cursor chegou a 45 GB num Mac, e o `/tmp`) e desenha em anéis em volta do centro: cada fatia é uma pasta ou arquivo, do tamanho do espaço que ocupa de verdade no disco. A cor diz o que o Harbofly sabe dela: 🟢 seguro de limpar, 🟡 cuidado, 🔵 informativo, cinza para os seus arquivos; uma pasta com itens conhecidos dentro puxa para a cor deles na proporção, então do centro dá para ver onde está o espaço recuperável. Passe o mouse numa fatia para ver nome, tamanho e fatia do todo; clique para entrar, clique no centro para voltar. **Revelar no Finder** abre a pasta com o item selecionado, e **Ver na limpeza** leva aos itens correspondentes. O mapa nunca apaga nada. Pastas do iCloud e de provedores de nuvem não são abertas (listar pode baixar arquivos ou travar), e dados de outros apps só são medidos com Acesso Total ao Disco (sem ele o macOS pede permissão); as duas aparecem como não medidas, com o motivo. Toda conta fecha (pastas + arquivos + links + ilegíveis + erros = itens visitados).
  - **Sua pasta ou o disco inteiro**: uma chave no alto do Mapa troca da sua home para o **disco inteiro**. Entram o que fica fora da home (apps, `/Library`, `/private`, o Homebrew em `/opt`, outras contas), o volume do macOS (selado e só de leitura), a memória virtual, os outros volumes do sistema e uma fatia **Não deu para ler**: o que o disco diz que usa e o Harbofly não conseguiu abrir (outras contas, áreas protegidas do sistema, iCloud, snapshots do Time Machine). As fatias somam o que o disco usa de verdade. O disco inteiro não é medido a partir do `/`: no macOS o volume do sistema e o de dados enxergam as mesmas pastas duas vezes (firmlinks), então o mapa percorre o volume de dados pasta por pasta. Pastas e arquivos que estão só no iCloud são lidos sem baixar, e Mesa, Documentos e Downloads esperam o pedido de permissão do macOS em vez de serem abandonados depois de 15 segundos.
  - **Clones do APFS contam uma vez**: um arquivo clonado divide os blocos com as cópias, mas a contagem de blocos dá o arquivo inteiro para cada cópia. O mapa conta a parte que é só de cada arquivo mais a fatia dele no que é dividido, então as cópias não inflam o total. Num Mac, 39 cópias do Chrome esquecidas em `/var/folders` pareciam 63,5 GB e ocupavam no máximo 7 GB.
- **Todo disco que você conecta**: uma janela **Discos** redimensionável lista cada volume montado — HD externo, pen drive, cartão — com o espaço livre dele, e lê o disco para mostrar onde está o volume de dados, por pasta, por extensão e por tamanho. Depois compara um disco com os outros e separa em três: o que **já existe em outro disco** (provado byte a byte, então liberar aqui não perde nada), o que **repete dentro do próprio disco**, e o que **só existe ali** — a parte que uma migração tem de levar, não apagar. Pasta duplicada por inteiro vira uma linha só, porque em disco de backup a duplicata é a árvore, não o arquivo. E toda conta fecha: lidos + fora da conta + com erro = visitados, com o motivo de cada um, para que "não achei nada" nunca possa ser um bug calado.
- **DerivedData por projeto**: a pasta de build de cada projeto Xcode aparece separada, resolvida pro workspace dono.
- **Detecção de projetos parados**: projeto sem atividade há 90+ dias ganha selo — e alerta vermelho se tiver **trabalho não commitado ou não pushado** (lido do git local, 100% offline).
- **Auto-clean (opt-in, grátis)**: deixa o Harbofly fazer a faxina sozinho — **no fim do dia**, no começo do dia, ao fechar o Xcode, toda semana ou com disco baixo. Você escolhe o escopo (caches de ferramentas → projetos parados → tudo 🟢) e o mínimo. Só itens 🟢 seguros, sempre pela Lixeira, com notificação e histórico. Depois de algumas limpezas manuais, ele oferece assumir isso num toque. A automação que outros limpadores trancam num plano **Pro** pago — aqui é de graça.
- **Simuladores, um ou vários**: apague simuladores indisponíveis em 1 clique, ou expanda o CoreSimulator numa lista por simulador — cada um com seu tamanho — e apague só os que você escolher (`simctl delete`, confirmação em dois passos). Também lista os **runtimes de simulador** (as imagens do iOS, que ficam fora daquela pasta e podem ocupar mais que os próprios simuladores) com tamanho, quantos simuladores dependem de cada um e o último uso, pra achar e apagar o runtime nunca usado. Também limpa os **XCTestDevices**, os clones descartáveis que os testes em paralelo / xcodebuildmcp acumulam.
- **Desinstalador com "última vez usado"**: lista os apps instalados com a pegada completa (bundle + todos os resíduos que ele espalha) e **quando cada app foi aberto pela última vez** — os que você não toca há meses sobem. Ordena por tamanho, uso, fabricante ou categoria, busca por nome e desinstala (pra Lixeira, restaurável).
- **Gerenciador de itens de inicialização**: veja o que sobe sozinho no login e em segundo plano (Docker, updaters, agentes…) e **desative o excesso** — reversível (o agente é movido de lado, não apagado; reative quando quiser). Daemons de sistema/root aparecem só-leitura.
- **Idade em cada item**: cada cache/artifact mostra há quanto tempo não é tocado — dá pra ver de relance o que está abandonado.
- **Worktrees git, inclusive as que agentes de IA deixam pra trás**: toda worktree ligada a um repo em `~/Development` (as `.claude/worktrees` do Claude Code também), cada uma um checkout inteiro que ocupa GBs em silêncio. As sem mudanças podem ser removidas com `git worktree remove` (nunca forçado; a branch fica no repo e você recebe os comandos pra trazer de volta); as travadas e as com arquivos pendentes aparecem com o motivo. Lembrete semanal opcional de worktrees paradas, e remoção automática opt-in dentro do auto-clean.
- **Busca e ordenação** nas listas de limpeza e de apps; as seções da limpeza podem ser recolhidas e reordenadas arrastando.
- **Espaço purgeável do macOS, explicado**: mostra quanto os snapshots do Time Machine e caches de sistema ocupam — o clássico "apaguei 20 GB e o Finder não mostra" — e quantos snapshots locais existem e de quando é o mais antigo.
- **Liberar o tier seguro em um clique**: depois do scan, uma faixa mostra quanto o tier 🟢 libera e abre a confirmação de sempre.
- **Versões antigas de agentes de IA**: Claude Code, Cursor agent (o do terminal e o que o app Cursor instala para si) e Codex guardam uma cópia de cada versão que instalam. O Harbofly oferece as antigas, mantendo a versão ativa, a mais nova e qualquer versão que um processo aberto ainda usa.
- **Runtimes superados**: Node, Python e outros runtimes instalados via nvm, mise, pyenv ou uv que uma versão mais nova da mesma série substituiu (🟡: um projeto pode estar fixado na antiga; versão do pyenv com virtualenvs nunca é oferecida).
- **Atualizações de apps que ficaram pra trás**: instaladores baixados de apps Electron/Squirrel (`*.ShipIt`, `*-updater` em `~/Library/Caches`).
- **Application Support por app**: a pasta grande aparece separada por app, e pastas sem app instalado correspondente são marcadas como possível sobra (só leitura).
- **Duplicados sem apagar**: além de mandar cópias pra Lixeira, o buscador de duplicados pode transformar uma cópia num **clone APFS** do original — os dois arquivos ficam, o disco guarda os dados uma vez só. O conteúdo é reconferido byte a byte logo antes da troca, e a cópia mantém permissões, etiquetas e datas. Arquivos que estão só no iCloud (Mesa e Documentos com "Otimizar armazenamento") ficam de fora: não ocupam este disco, e ler para comparar faria o macOS baixá-los. Erro de leitura nunca conta como "idêntico". Logo antes de cada cópia sair (para a Lixeira ou de vez), o Harbofly confere de novo que o original ainda está lá e que os dois arquivos continuam iguais byte a byte; a busca pode ser de dias atrás, e a cópia que não passa fica onde está.
- **Sobras de dev em execução (aba "Em execução")**: dev servers e servidores MCP cujo terminal já fechou, sessões de agente de IA abertas há dias, daemons do Gradle/Kotlin ociosos e simuladores ligados, agrupados por projeto com a memória real (como no Monitor de Atividade: o processo mais os filhos dele). A linha mostra quanto é do próprio processo e expande para listar os filhos por nome, com a memória de cada um; quase sempre são os servidores MCP que a sessão abriu. Encerrar pede pro processo sair normalmente; só órfão de verdade sem porta aberta sai com um clique, o resto confirma antes e mostra a porta.
- **Seu ano no Harbofly**: um resumo do ano (GB liberados, ritmo, maior limpeza, maior vilão, quando você usa, o que a limpeza automática fez, seu perfil de dev) com imagem pra compartilhar. Abre pela aba Histórico em dezembro e janeiro.
- **Hibernar projetos parados**: a pasta de build (ex.: `node_modules`) de um projeto parado há 90+ dias pode virar um .zip guardado pelo app, e o original só vai pra Lixeira depois do zip conferido (mesma contagem de arquivos e CRC de cada entrada). Restaurar no Histórico devolve tudo igual, nunca por cima de uma pasta que voltou nesse meio-tempo.
- **Previsão de disco cheio**: com medidas de espaço livre guardadas só no seu Mac, o Histórico mostra em quantos dias o disco chega ao limite do alerta no ritmo atual; o cabeçalho e uma notificação antecipada avisam quando estiver perto.
- **Scan mais rápido**: as etapas do scan rodam em paralelo (de 40 s para 11 s no Mac do mantenedor), o cabeçalho mostra quantas faltam, e um scan lento não é mais dado como concluído enquanto ainda trabalha.
- **Sobras nas pastas temporárias**: builds, saídas de teste e sessões antigas deixadas no `/tmp` e no seu `$TMPDIR`, paradas há um dia ou mais, aparecem com o que são e há quanto tempo estão paradas. Inclui o cache que o Cursor Agent cria para cada sessão em `cursor-sandbox-cache` e depois abandona (chegou a 45 GB num Mac). Pastas de build do Xcode, runners de teste, caches de compilação de runtime e caches abandonados do sandbox do Cursor parados há 3 dias ou mais contam como seguros, então a limpeza automática e a rápida pegam; resultados de teste, sessões antigas e o que não se reconhece sempre esperam por você. Nada que um programa ainda tenha aberto, nada com socket ou repositório git dentro (inclusive repo bare, com qualquer nome); vão sempre para a Lixeira e são conferidas de novo item a item na hora, arquivos abertos inclusive.
- **O que é novo desde a última vez**: itens que apareceram desde a última vez que você viu a lista ganham o selo **Novo**, e um grupo recolhido abre sozinho quando tem um. Fica só no seu Mac.
- **7 idiomas**: Português, English, Español, Français, Deutsch, 中文, 한국어 — com troca instantânea.
- **Feedback in-app**: bug ou ideia vai direto pro mantenedor, sem precisar de conta. Logo depois de uma limpeza o app pergunta "Achou o que esperava?", e o mesmo link fica nos Ajustes.
- **Barra de disco** no topo com cor por pressão: verde → laranja (<20%) → **vermelho (<10%)**.
- **"Recuperável: X GB"**: soma do que dá pra limpar agora.
- **Tiers de risco:**
  - 🟢 **Seguro**: regenera sozinho no próximo build.
  - 🟡 **Cuidado**: recria, mas custa (recompilar do zero, re-baixar símbolos de device).
  - 🔵 **Informativo**: pastas grandes que ele mostra só pra você saber onde o espaço está, mas **nunca apaga** (CoreSimulator, Application Support, Downloads e pastas de 1 GB ou mais que o git ignora dentro de um projeto e não são um build conhecido: logs, downloads, datasets).
  - 🟣 **Observadas**: pastas que você escolhe em **Observar pasta…** (ou em **Observar** num item informativo). Ficam numa seção própria, com o tamanho e quanto mudou na semana. A limpeza recusa apagar a pasta observada ou algo que a contenha; a automática e o `harbofly clean` também pulam o que está dentro.
- **Vai pra Lixeira por padrão**: dá pra restaurar. **Excluir de vez** existe, mas é opt-in e você confirma antes.
- **Cada item mostra** nome, caminho completo e o que é.
- **"Selecionar seguros"** marca o tier seguro inteiro de uma vez.
- **Notificação de disco baixo**: avisa quando o livre cai abaixo do limite que você escolher (5/10/15/20%).
- **Rescan automático** a cada 30 min + botão manual.
- **Auto-update** via [Sparkle](https://sparkle-project.org): avisa quando sai uma versão nova (dá pra desligar).

## Segurança

Como é uma ferramenta que apaga arquivo, ela foi feita pra ser confiável:

- **Padrão = Lixeira** (restaurável); nada perigoso vem pré-selecionado; confirmação antes de qualquer exclusão.
- **Open source de ponta a ponta**: dá pra auditar exatamente o que sai da sua máquina. O Harbofly envia só estatísticas de uso anônimas e agregadas (eventos, GB recuperados, categorias de cache, nomes das pastas de caches grandes que ele ainda não reconhece, mais infos não-identificáveis do device: modelo do Mac, versão do macOS, idioma, país e tema) pra aprender o que melhorar. É sempre ligado (sem opção de desligar) e nunca inclui e-mail, nome, caminhos ou nomes de projeto; as categorias de cache passam por uma lista de nomes genéricos permitidos. Sem conta, sem login. O que sai está todo em `Sources/Harbofly/Analytics.swift`.
- **Assinado com Developer ID + notarizado** pela Apple; **build provenance (SLSA)** em cada release, verificável com `gh attestation verify Harbofly.dmg --repo carloshpdoc/Harbofly`.

## O que ele varre

**Pastas de projeto** (`~/Development` mais as achadas sozinhas ou acrescentadas por você; `harbofly roots` lista todas), profundidade até 3:
`build`, `.build`, `node_modules`, `Pods`, `DerivedData` e as outras stacks acima, tudo classificado como 🟢 Seguro. O `target` do Cargo é procurado até a profundidade 6.

**`~/Library`** (alvos conhecidos):

| Path | Tier | O que é |
|------|------|---------|
| `Developer/Xcode/DerivedData` | 🟢 | Intermediários de build do Xcode |
| `Developer/XcodeBuildMCP/workspaces` | 🟢 | Workspaces do XcodeBuildMCP |
| `Caches/org.swift.swiftpm` | 🟢 | Cache do Swift Package Manager |
| `Caches/Homebrew` | 🟢 | Downloads do Homebrew |
| `Caches/Yarn` | 🟢 | Cache do Yarn |
| `Caches/pip` | 🟢 | Cache do pip |
| `Developer/Xcode/iOS DeviceSupport` | 🟡 | Símbolos de devices (recria ao conectar iPhone) |
| `Caches/ms-playwright` | 🟡 | Browsers baixados pelo Playwright |
| `Caches/Google` | 🟡 | Cache do Google/Chrome |
| `Caches/*.ShipIt`, `Caches/*-updater` | 🟢 | Atualizações baixadas de apps (Electron/Squirrel) |
| `Containers/com.apple.CoreDevice.CoreDeviceService/…/AppInstallationBinaryDeltas` | 🟢 | Pacotes de instalação incremental do Xcode em device (só aparece com Acesso Total ao Disco) |
| `Developer/Toolchains-disabled` | 🟡 | Toolchains do Xcode que você desativou |
| `Application Support/Claude/vm_bundles` | 🟡 | Imagem da máquina virtual do Claude Desktop |
| `~/.local/share/claude/versions`, `cursor-agent/versions` (também a cópia do app Cursor), `~/.codex/…/releases` | 🟢 | Versões antigas de agentes de IA (não a ativa, a mais nova ou as em uso) |
| `~/.nvm`, `~/.local/share/mise`, `~/.pyenv`, `~/.local/share/uv/python` | 🟡 | Versões de runtime superadas na mesma série |

**Informativo (só leitura, nunca apaga):** `Library/Developer/CoreSimulator`, `Library/Application Support`, `Downloads` e pastas de 1 GB ou mais ignoradas pelo git nos seus projetos.

Itens abaixo de 10 MB são ignorados pra reduzir ruído. Os alvos ficam em `scanDevelopment()`, `scanLibrary()` e `scanInfo()` no `Sources/Harbofly/App.swift`, fáceis de ajustar.

## Requisitos

- macOS 14+ (Sonoma)
- Apple Silicon
- Swift 6 (toolchain do Xcode)

## Build & Run

```bash
# Gera Harbofly.app assinado e mostra onde ficou
./make-app.sh

# Abre o app (ícone aparece na barra de menu)
open Harbofly.app
```

Para distribuir fora da Mac App Store (assina com Developer ID, notariza, "staple" e monta o `.dmg` estilizado):

```bash
# requer SIGN_ID, ASC_KEY_ID e ASC_ISSUER_ID no ambiente + a .p8 em ~/.appstoreconnect/private_keys/
./make-dmg.sh   # produz Harbofly.dmg pronto pra distribuir
```

Releases oficiais saem por **GitHub Actions** ao dar push numa tag `vX.Y.Z`: build + notarização + build provenance + `.dmg` + appcast do Sparkle + bump automático do cask no tap.

Durante o desenvolvimento:

```bash
xcrun swift build            # debug
xcrun swift run              # roda direto (sem .app; Sparkle fica inerte)
xcrun swift build -c release # release
```

## Versão

- SemVer user-facing no arquivo `VERSION` (fonte única).
- Build number monotônico = nº de commits (`git rev-list --count HEAD`).

## Estrutura

```
Harbofly/
├── Package.swift                 # SwiftPM (macOS 14+) + dependência do Sparkle
├── Sources/Harbofly/App.swift    # app inteiro: scanner + UI (nome de exibição em AppInfo.name)
├── Assets/                       # arte do ícone (HarboflyIcon.png) + Harbofly.icns
├── VERSION                       # SemVer user-facing
├── appcast.xml                   # feed de update do Sparkle (gerado no release)
├── make-app.sh                   # monta o Harbofly.app (embute + assina o Sparkle)
├── make-dmg.sh                   # assina (Developer ID) + notariza + monta o .dmg
├── make-icon.sh                  # gera o .icns a partir da arte
├── .github/workflows/release.yml # CI de release (tag v* → build/notariza/appcast/cask)
├── SETUP-SPARKLE.md              # como configurar as chaves do auto-update
└── README.md
```

## Auto-update (Sparkle)

O app checa um appcast assinado (EdDSA) e oferece a atualização. Fica **inerte** até as chaves serem configuradas, ver [`SETUP-SPARKLE.md`](SETUP-SPARKLE.md). Quem instala via Homebrew atualiza com `brew upgrade`.

## Roadmap e como contribuir

O próximo planejado é uma **extensão para Raycast e Atalhos da Apple**. O roadmap público fica
em [harbofly.app/#roadmap](https://harbofly.app/#roadmap).

Quer ajudar? Comece por uma issue: as marcadas com
[`help wanted`](https://github.com/carloshpdoc/Harbofly/issues?q=is%3Aissue+is%3Aopen+label%3A%22help+wanted%22)
estão abertas para quem quiser contribuir, e para qualquer outra coisa abra uma issue antes,
para combinarmos o caminho. Leia o [CONTRIBUTING.md](CONTRIBUTING.md) e, se um agente de IA
escreve código por você, o [AGENTS.md](AGENTS.md) (onde fica cada coisa, as regras de
segurança e privacidade, como testar).

## Licença

[GPL-3.0](LICENSE). Você pode usar, estudar, modificar e redistribuir o Harbofly; qualquer fork distribuído precisa continuar aberto sob a mesma licença.
