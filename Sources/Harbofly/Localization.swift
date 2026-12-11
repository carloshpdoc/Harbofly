import Foundation

/// Idioma da UI. Segue o `Prefs.language`: "pt"/"en"/"es"/"fr"/"de"/"zh" forçam
/// o idioma; qualquer outro valor ("system"/nil) segue o Mac (cai pra inglês
/// quando o sistema está num idioma não suportado).
enum Lang {
    case pt, en, es, fr, de, zh, ko

    static var current: Lang {
        switch UserDefaults.standard.string(forKey: Prefs.language) {
        case "pt": return .pt
        case "en": return .en
        case "es": return .es
        case "fr": return .fr
        case "de": return .de
        case "zh": return .zh
        case "ko": return .ko
        default:
            switch Locale.current.language.languageCode?.identifier {
            case "pt": return .pt
            case "es": return .es
            case "fr": return .fr
            case "de": return .de
            case "zh": return .zh
            case "ko": return .ko
            default: return .en
            }
        }
    }
}

/// Strings da UI, sempre no idioma corrente. É computado (não constante) pra
/// refletir a troca manual de idioma na hora: as Views que têm
/// `@AppStorage(Prefs.language)` re-renderizam e leem o valor novo daqui.
var L10n: L { L(lang: .current) }

/// Strings da UI — mesma ideia do content.ts do site: um ponto único com todas
/// as línguas, escolhido por `Lang.current`. PT e EN são obrigatórios; os demais
/// caem pro inglês quando faltarem. Números, bytes e datas já saem localizados
/// por ByteCountFormatter/Locale.
struct L {
    let lang: Lang
    private func s(_ pt: String, _ en: String,
                   es: String? = nil, fr: String? = nil, de: String? = nil, zh: String? = nil, ko: String? = nil) -> String {
        switch lang {
        case .pt: return pt
        case .en: return en
        case .es: return es ?? en
        case .fr: return fr ?? en
        case .de: return de ?? en
        case .zh: return zh ?? en
        case .ko: return ko ?? en
        }
    }

    // MARK: comum
    var cancel: String { s("Cancelar", "Cancel", es: "Cancelar", fr: "Annuler", de: "Abbrechen", zh: "取消", ko: "취소") }
    var close: String { s("Fechar", "Close", es: "Cerrar", fr: "Fermer", de: "Schließen", zh: "关闭", ko: "닫기") }
    var quit: String { s("Sair", "Quit", es: "Salir", fr: "Quitter", de: "Beenden", zh: "退出", ko: "종료") }
    var rescan: String { s("Rescan", "Rescan", es: "Reescanear", fr: "Réanalyser", de: "Neu scannen", zh: "重新扫描", ko: "다시 스캔") }

    // MARK: descrições dos alvos (scanner)
    var devArtifact: String { s("Artifact de build, regenera no próximo build", "Build artifact, regenerates on the next build", es: "Artefacto de build, se regenera en el próximo build", fr: "Artefact de build, régénéré à la prochaine compilation", de: "Build-Artefakt, wird beim nächsten Build neu erzeugt", zh: "构建产物，下次构建时会自动重新生成", ko: "빌드 산출물, 다음 빌드 시 다시 생성됨") }
    var xcodeDerived: String { s("Intermediários de build do Xcode", "Xcode build intermediates", es: "Intermedios de build de Xcode", fr: "Fichiers intermédiaires de build Xcode", de: "Xcode-Build-Zwischendateien", zh: "Xcode 构建中间文件", ko: "Xcode 빌드 중간 파일") }
    var iosDeviceSupport: String { s("Símbolos de devices, recria ao conectar o iPhone", "Device symbols, recreated when you connect an iPhone", es: "Símbolos de dispositivos, se recrean al conectar el iPhone", fr: "Symboles d'appareils, recréés à la connexion de l'iPhone", de: "Geräte-Symbole, werden beim Verbinden des iPhones neu erstellt", zh: "设备符号，连接 iPhone 时会重新生成", ko: "기기 심볼, iPhone을 연결하면 다시 생성됨") }
    var xcodeBuildMCP: String { s("Workspaces do XcodeBuildMCP", "XcodeBuildMCP workspaces", es: "Workspaces de XcodeBuildMCP", fr: "Espaces de travail XcodeBuildMCP", de: "XcodeBuildMCP-Workspaces", zh: "XcodeBuildMCP 工作区", ko: "XcodeBuildMCP 작업 공간") }
    var xctestDevices: String { s("Simuladores efêmeros de testes (xcodebuild/MCP); regeneram no próximo run", "Ephemeral test simulators (xcodebuild/MCP); regenerated on the next run", es: "Simuladores de prueba efímeros (xcodebuild/MCP); se regeneran en la próxima ejecución", fr: "Simulateurs de test éphémères (xcodebuild/MCP) ; régénérés à la prochaine exécution", de: "Kurzlebige Test-Simulatoren (xcodebuild/MCP); werden beim nächsten Lauf neu erzeugt", zh: "临时测试模拟器（xcodebuild/MCP）；下次运行时会重新生成", ko: "임시 테스트 시뮬레이터(xcodebuild/MCP); 다음 실행 시 다시 생성됨") }
    var swiftpmCache: String { s("Cache do Swift Package Manager", "Swift Package Manager cache", es: "Caché de Swift Package Manager", fr: "Cache de Swift Package Manager", de: "Swift-Package-Manager-Cache", zh: "Swift Package Manager 缓存", ko: "Swift Package Manager 캐시") }
    var homebrewCache: String { s("Downloads do Homebrew", "Homebrew downloads", es: "Descargas de Homebrew", fr: "Téléchargements Homebrew", de: "Homebrew-Downloads", zh: "Homebrew 下载缓存", ko: "Homebrew 다운로드") }
    var yarnCache: String { s("Cache do Yarn", "Yarn cache", es: "Caché de Yarn", fr: "Cache Yarn", de: "Yarn-Cache", zh: "Yarn 缓存", ko: "Yarn 캐시") }
    var playwrightCache: String { s("Browsers baixados pelo Playwright", "Browsers downloaded by Playwright", es: "Navegadores descargados por Playwright", fr: "Navigateurs téléchargés par Playwright", de: "Von Playwright heruntergeladene Browser", zh: "Playwright 下载的浏览器", ko: "Playwright가 다운로드한 브라우저") }
    var pipCache: String { s("Cache do pip", "pip cache", es: "Caché de pip", fr: "Cache pip", de: "pip-Cache", zh: "pip 缓存", ko: "pip 캐시") }
    var googleCache: String { s("Cache do Google/Chrome", "Google/Chrome cache", es: "Caché de Google/Chrome", fr: "Cache Google/Chrome", de: "Google/Chrome-Cache", zh: "Google/Chrome 缓存", ko: "Google/Chrome 캐시") }
    var coreSimulatorDetail: String { s("Simuladores do Xcode: apague devices velhos pelo Xcode ou `xcrun simctl delete unavailable`", "Xcode simulators: delete old devices in Xcode or `xcrun simctl delete unavailable`", es: "Simuladores de Xcode: borra dispositivos viejos desde Xcode o con `xcrun simctl delete unavailable`", fr: "Simulateurs Xcode : supprimez les anciens appareils dans Xcode ou via `xcrun simctl delete unavailable`", de: "Xcode-Simulatoren: alte Geräte in Xcode löschen oder per `xcrun simctl delete unavailable`", zh: "Xcode 模拟器：在 Xcode 中删除旧设备，或运行 `xcrun simctl delete unavailable`", ko: "Xcode 시뮬레이터: Xcode에서 오래된 기기를 삭제하거나 `xcrun simctl delete unavailable` 실행") }
    var appSupportDetail: String { s("Dados de apps instalados: revise pelo Finder, não apague às cegas", "Installed app data: review in Finder, don't delete blindly", es: "Datos de apps instaladas: revísalos en el Finder, no borres a ciegas", fr: "Données des apps installées : vérifiez dans le Finder, ne supprimez pas à l'aveugle", de: "Daten installierter Apps: im Finder prüfen, nicht blind löschen", zh: "已装应用的数据：请在访达中检查，不要盲目删除", ko: "설치된 앱 데이터: Finder(파인더)에서 확인하고, 무작정 삭제하지 마세요") }
    var downloadsDetail: String { s("Sua pasta de downloads: revise e limpe manualmente pelo Finder", "Your downloads folder: review and clean manually in Finder", es: "Tu carpeta de descargas: revísala y límpiala manualmente en el Finder", fr: "Votre dossier Téléchargements : vérifiez et nettoyez manuellement dans le Finder", de: "Dein Downloads-Ordner: manuell im Finder prüfen und aufräumen", zh: "你的下载文件夹：请在访达中自行检查和清理", ko: "다운로드 폴더: Finder(파인더)에서 직접 확인하고 정리하세요") }
    var documentsDetail: String { s("Seus documentos: revise e limpe manualmente pelo Finder", "Your documents: review and clean manually in Finder", es: "Tus documentos: revísalos y límpialos manualmente en el Finder", fr: "Vos documents : vérifiez et nettoyez manuellement dans le Finder", de: "Deine Dokumente: manuell im Finder prüfen und aufräumen", zh: "你的文稿文件夹：请在访达中自行检查和清理", ko: "문서 폴더: Finder(파인더)에서 직접 확인하고 정리하세요") }
    var desktopDetail: String { s("Sua Mesa: revise e limpe manualmente pelo Finder", "Your Desktop: review and clean manually in Finder", es: "Tu escritorio: revísalo y límpialo manualmente en el Finder", fr: "Votre bureau : vérifiez et nettoyez manuellement dans le Finder", de: "Dein Schreibtisch: manuell im Finder prüfen und aufräumen", zh: "你的桌面：请在访达中自行检查和清理", ko: "데스크탑: Finder(파인더)에서 직접 확인하고 정리하세요") }
    var pkgCache: String { s("Cache de pacotes, baixa de novo quando precisar", "Package cache, re-downloaded on demand", es: "Caché de paquetes, se vuelve a descargar cuando haga falta", fr: "Cache de paquets, retéléchargé au besoin", de: "Paket-Cache, wird bei Bedarf neu geladen", zh: "包缓存，需要时会重新下载", ko: "패키지 캐시, 필요할 때 다시 다운로드됨") }
    var depsCache: String { s("Dependências baixadas — o próximo build baixa tudo de novo", "Downloaded dependencies — the next build re-downloads everything", es: "Dependencias descargadas — el próximo build lo vuelve a descargar todo", fr: "Dépendances téléchargées — le prochain build retélécharge tout", de: "Heruntergeladene Abhängigkeiten — der nächste Build lädt alles neu", zh: "已下载的依赖——下次构建会重新下载", ko: "다운로드된 의존성 — 다음 빌드에서 전부 다시 다운로드됨") }
    var appUpdaterCache: String { s("Atualização já baixada de um app; ele baixa de novo se precisar", "An app's already-downloaded update; it re-downloads if needed", es: "Actualización ya descargada de una app; la vuelve a descargar si hace falta", fr: "Mise à jour déjà téléchargée d'une app ; retéléchargée au besoin", de: "Bereits geladenes Update einer App; wird bei Bedarf neu geladen", zh: "应用已下载的更新包，需要时会重新下载", ko: "앱이 이미 내려받은 업데이트, 필요하면 다시 다운로드됨") }
    var agentOldVersion: String { s("Versão antiga do agente, fora de uso. A versão ativa e a mais nova não são tocadas.", "Old agent version, not in use. The active and the newest versions are never touched.", es: "Versión antigua del agente, sin uso. La activa y la más nueva nunca se tocan.", fr: "Ancienne version de l'agent, inutilisée. La version active et la plus récente ne sont jamais touchées.", de: "Alte Agent-Version, nicht in Gebrauch. Aktive und neueste Version bleiben unangetastet.", zh: "旧版代理，未在使用。当前使用的版本和最新版本不会被动。", ko: "사용하지 않는 이전 에이전트 버전. 사용 중인 버전과 최신 버전은 건드리지 않습니다.") }
    var runtimeOldVersion: String { s("Versão antiga de runtime", "Old runtime version", es: "Versión antigua de runtime", fr: "Ancienne version de runtime", de: "Alte Runtime-Version", zh: "旧版运行时", ko: "이전 런타임 버전") }
    func runtimeOldVersionDetail(newer: String) -> String { s("Há uma mais nova da mesma série (\(newer)). Projeto fixado nesta versão precisa reinstalá-la.", "A newer one in the same series is installed (\(newer)). A project pinned to this version will need to reinstall it.", es: "Hay una más nueva de la misma serie (\(newer)). Un proyecto fijado en esta versión tendrá que reinstalarla.", fr: "Une version plus récente de la même série est installée (\(newer)). Un projet figé sur celle-ci devra la réinstaller.", de: "Eine neuere derselben Reihe ist installiert (\(newer)). Ein darauf festgelegtes Projekt muss sie neu installieren.", zh: "已安装同系列的更新版本（\(newer)）。固定使用此版本的项目需要重新安装。", ko: "같은 시리즈의 최신 버전이 설치되어 있습니다(\(newer)). 이 버전에 고정된 프로젝트는 다시 설치해야 합니다.") }
    var xcodeInstallDeltas: String { s("Pacotes incrementais que o Xcode guarda ao instalar apps no iPhone/iPad. O próximo install é completo, depois volta a ser incremental.", "Incremental packages Xcode keeps when installing apps on iPhone/iPad. The next install is a full one, then incremental again.", es: "Paquetes incrementales que Xcode guarda al instalar apps en iPhone/iPad. La próxima instalación es completa y luego vuelve a ser incremental.", fr: "Paquets incrémentaux qu'Xcode garde en installant des apps sur iPhone/iPad. La prochaine installation est complète, puis de nouveau incrémentale.", de: "Inkrementelle Pakete, die Xcode beim Installieren auf iPhone/iPad behält. Die nächste Installation ist vollständig, danach wieder inkrementell.", zh: "Xcode 向 iPhone/iPad 安装应用时保留的增量包。下次安装为完整安装，之后恢复增量。", ko: "Xcode가 iPhone/iPad에 앱을 설치할 때 보관하는 증분 패키지. 다음 설치는 전체 설치이고 이후 다시 증분됩니다.") }
    var toolchainsDisabled: String { s("Toolchains do Xcode que você desativou. Só apague se não for reativá-las.", "Xcode toolchains you disabled. Only delete them if you won't turn them back on.", es: "Toolchains de Xcode que desactivaste. Bórralas solo si no vas a reactivarlas.", fr: "Toolchains Xcode que vous avez désactivées. Ne les supprimez que si vous ne les réactiverez pas.", de: "Von dir deaktivierte Xcode-Toolchains. Nur löschen, wenn du sie nicht wieder aktivierst.", zh: "你已停用的 Xcode 工具链。只有不打算再启用时才删除。", ko: "비활성화한 Xcode 툴체인. 다시 켜지 않을 때만 삭제하세요.") }
    var claudeVMBundles: String { s("Imagem da máquina virtual do Claude Desktop. Volta a ser baixada (vários GB) quando você usar o recurso. Feche o Claude antes.", "Claude Desktop's virtual machine image. It is downloaded again (several GB) the next time you use the feature. Quit Claude first.", es: "Imagen de la máquina virtual de Claude Desktop. Se vuelve a descargar (varios GB) al usar la función. Cierra Claude antes.", fr: "Image de la machine virtuelle de Claude Desktop. Elle est retéléchargée (plusieurs Go) à la prochaine utilisation. Quittez Claude avant.", de: "VM-Image von Claude Desktop. Wird bei der nächsten Nutzung erneut geladen (mehrere GB). Claude vorher beenden.", zh: "Claude Desktop 的虚拟机镜像。下次使用该功能时会重新下载（数 GB）。请先退出 Claude。", ko: "Claude Desktop 가상 머신 이미지. 다음에 기능을 쓰면 다시 내려받습니다(수 GB). 먼저 Claude를 종료하세요.") }
    var appSupportMaybeLeftover: String { s("Nenhum app instalado com esse nome: pode ser sobra de um app desinstalado. Confira no Finder antes de apagar.", "No installed app with this name: it may be left over from an uninstalled app. Check in Finder before deleting.", es: "Ninguna app instalada con este nombre: puede ser un resto de una app desinstalada. Revísalo en el Finder antes de borrar.", fr: "Aucune app installée de ce nom : peut-être un reste d'app désinstallée. Vérifiez dans le Finder avant de supprimer.", de: "Keine installierte App mit diesem Namen: evtl. Rest einer deinstallierten App. Vor dem Löschen im Finder prüfen.", zh: "没有同名的已安装应用：可能是已卸载应用的残留。删除前请在访达中确认。", ko: "이 이름의 설치된 앱이 없습니다. 삭제한 앱의 잔여물일 수 있으니 지우기 전에 Finder에서 확인하세요.") }
    var appSupportRest: String { s("Demais pastas de Application Support, cada uma com menos de 500 MB", "Other Application Support folders, each under 500 MB", es: "Resto de carpetas de Application Support, cada una con menos de 500 MB", fr: "Autres dossiers d'Application Support, chacun sous 500 Mo", de: "Übrige Application-Support-Ordner, jeweils unter 500 MB", zh: "其余 Application Support 文件夹，每个小于 500 MB", ko: "나머지 Application Support 폴더(각각 500MB 미만)") }
    func snapshotsNote(count: Int, oldest: String) -> String { s("Agora: \(count) snapshot(s) local(is) do Time Machine, o mais antigo \(oldest).", "Right now: \(count) local Time Machine snapshot(s), the oldest from \(oldest).", es: "Ahora: \(count) snapshot(s) local(es) de Time Machine, el más antiguo \(oldest).", fr: "Actuellement : \(count) snapshot(s) Time Machine local(aux), le plus ancien \(oldest).", de: "Aktuell: \(count) lokale(r) Time-Machine-Snapshot(s), der älteste \(oldest).", zh: "当前：\(count) 个本地 Time Machine 快照，最早的在\(oldest)。", ko: "현재 로컬 Time Machine 스냅샷 \(count)개, 가장 오래된 것은 \(oldest).") }
    var editorCache: String { s("Cache do editor, regenera ao abrir", "Editor cache, regenerates on launch", es: "Caché del editor, se regenera al abrirlo", fr: "Cache de l'éditeur, régénéré à l'ouverture", de: "Editor-Cache, wird beim Öffnen neu erzeugt", zh: "编辑器缓存，打开时会重新生成", ko: "에디터 캐시, 실행 시 다시 생성됨") }
    var compilerCache: String { s("Cache de compilação, refeito nos próximos builds (mais lentos na primeira vez)", "Compiler cache, rebuilt on the next builds (slower the first time)", es: "Caché de compilación, se rehace en los próximos builds (más lentos la primera vez)", fr: "Cache de compilation, reconstruit aux prochains builds (plus lents la première fois)", de: "Compiler-Cache, wird bei den nächsten Builds neu aufgebaut (beim ersten Mal langsamer)", zh: "编译缓存，下次构建时重建（首次会较慢）", ko: "컴파일 캐시, 다음 빌드에서 다시 만들어집니다(처음엔 느림)") }
    var appLogs: String { s("Logs antigos da ferramenta, não fazem falta pra ela funcionar", "Old tool logs, not needed for it to work", es: "Registros antiguos de la herramienta, no hacen falta para que funcione", fr: "Anciens journaux de l'outil, inutiles à son fonctionnement", de: "Alte Protokolle des Tools, für den Betrieb nicht nötig", zh: "工具的旧日志，运行不需要", ko: "도구의 오래된 로그, 동작에는 필요 없음") }
    var browserCache: String { s("Cache do navegador, refeito ao navegar. Feche o navegador antes de limpar", "Browser cache, rebuilt as you browse. Quit the browser before cleaning", es: "Caché del navegador, se rehace al navegar. Cierra el navegador antes de limpiar", fr: "Cache du navigateur, reconstruit en naviguant. Quittez le navigateur avant de nettoyer", de: "Browser-Cache, wird beim Surfen neu aufgebaut. Browser vor dem Bereinigen beenden", zh: "浏览器缓存，浏览时会重建。清理前请先退出浏览器", ko: "브라우저 캐시, 탐색하면 다시 만들어집니다. 정리 전에 브라우저를 종료하세요") }
    var spotifyCache: String { s("Cache do Spotify. Pode incluir músicas baixadas pra ouvir offline: limpar faz baixar de novo. Feche o Spotify antes", "Spotify cache. May include songs downloaded for offline listening: cleaning means downloading them again. Quit Spotify first", es: "Caché de Spotify. Puede incluir canciones descargadas para escuchar sin conexión: limpiar obliga a descargarlas de nuevo. Cierra Spotify antes", fr: "Cache de Spotify. Peut contenir des titres téléchargés pour l'écoute hors ligne : nettoyer oblige à les retélécharger. Quittez Spotify avant", de: "Spotify-Cache. Kann für Offline-Hören geladene Songs enthalten: Bereinigen heißt neu laden. Spotify vorher beenden", zh: "Spotify 缓存。可能包含为离线收听下载的歌曲：清理后需要重新下载。请先退出 Spotify", ko: "Spotify 캐시. 오프라인 재생용으로 받은 곡이 포함될 수 있어 정리하면 다시 받아야 합니다. 먼저 Spotify를 종료하세요") }
    var poetryCache: String { s("Cache e virtualenvs do Poetry: os projetos voltam com poetry install, e pacotes instalados à mão no venv se perdem", "Poetry cache and virtualenvs: projects come back with poetry install; packages installed by hand in a venv are lost", es: "Caché y virtualenvs de Poetry: los proyectos vuelven con poetry install; se pierden los paquetes instalados a mano en el venv", fr: "Cache et virtualenvs de Poetry : les projets reviennent avec poetry install ; les paquets installés à la main dans un venv sont perdus", de: "Poetry-Cache und Virtualenvs: Projekte kommen mit poetry install zurück; manuell im venv installierte Pakete gehen verloren", zh: "Poetry 缓存和虚拟环境：项目可用 poetry install 恢复，在 venv 里手动安装的包会丢失", ko: "Poetry 캐시와 가상환경: 프로젝트는 poetry install로 복구되지만 venv에 직접 설치한 패키지는 사라집니다") }
    var jetbrainsCache: String { s("Índices e caches dos IDEs JetBrains, re-indexa ao abrir os projetos", "JetBrains IDE indexes and caches, re-indexed when you open projects", es: "Índices y cachés de los IDE de JetBrains, se reindexan al abrir los proyectos", fr: "Index et caches des IDE JetBrains, réindexés à l'ouverture des projets", de: "Indizes und Caches der JetBrains-IDEs, werden beim Öffnen der Projekte neu erstellt", zh: "JetBrains IDE 的索引和缓存，打开项目时会重新建立索引", ko: "JetBrains IDE 인덱스 및 캐시, 프로젝트를 열면 다시 인덱싱됨") }
    var aiModels: String { s("Modelos de IA baixados — apagar exige baixar de novo (podem ser dezenas de GB)", "Downloaded AI models — deleting means re-downloading (can be tens of GB)", es: "Modelos de IA descargados — borrarlos implica descargarlos de nuevo (pueden ser decenas de GB)", fr: "Modèles d'IA téléchargés — les supprimer oblige à les retélécharger (parfois des dizaines de Go)", de: "Heruntergeladene KI-Modelle — Löschen erfordert erneutes Herunterladen (können Dutzende GB sein)", zh: "已下载的 AI 模型——删除后需要重新下载（可能有几十 GB）", ko: "다운로드된 AI 모델 — 삭제하면 다시 다운로드해야 함(수십 GB일 수 있음)") }
    var xcodeArchives: String { s("Builds arquivados com dSYMs — apagar perde a simbolização de versões já publicadas", "Archived builds with dSYMs — deleting loses symbolication for shipped versions", es: "Builds archivados con dSYMs — borrarlos pierde la simbolización de versiones ya publicadas", fr: "Builds archivés avec dSYMs — les supprimer fait perdre la symbolication des versions publiées", de: "Archivierte Builds mit dSYMs — Löschen verliert die Symbolication veröffentlichter Versionen", zh: "含 dSYM 的归档构建——删除后已发布的版本将无法进行符号化", ko: "dSYM이 포함된 아카이브 빌드 — 삭제하면 이미 배포된 버전의 심볼화가 사라짐") }
    var purgeableLabel: String { s("Espaço purgeável do macOS", "macOS purgeable space", es: "Espacio purgable de macOS", fr: "Espace purgeable de macOS", de: "Bereinigbarer macOS-Speicher", zh: "macOS 可清除空间", ko: "macOS 정리 가능 공간") }
    var purgeableDetail: String { s("Snapshots do Time Machine e caches do sistema que o macOS libera sozinho quando falta espaço. É por isso que o livre do Finder difere daqui — não precisa apagar na mão.", "Time Machine snapshots and system caches macOS frees on its own when space runs low. That's why Finder's free space differs from here — no need to delete anything manually.", es: "Snapshots de Time Machine y cachés del sistema que macOS libera solo cuando falta espacio. Por eso el espacio libre del Finder difiere de este — no hace falta borrar nada a mano.", fr: "Snapshots Time Machine et caches système que macOS libère tout seul quand l'espace manque. C'est pourquoi l'espace libre du Finder diffère d'ici — rien à supprimer à la main.", de: "Time-Machine-Snapshots und System-Caches, die macOS bei Platzmangel selbst freigibt. Deshalb weicht der freie Speicher im Finder hiervon ab — manuelles Löschen ist unnötig.", zh: "Time Machine 快照和系统缓存，macOS 会在空间不足时自动释放。这就是访达显示的可用空间与此处不同的原因——无需手动删除。", ko: "공간이 부족하면 macOS가 알아서 비우는 Time Machine 스냅샷과 시스템 캐시입니다. 그래서 Finder(파인더)의 여유 공간이 여기와 다릅니다 — 직접 삭제할 필요 없습니다.") }
    var dockerLabel: String { s("Docker (não usado)", "Docker (unused)", es: "Docker (sin uso)", fr: "Docker (inutilisé)", de: "Docker (ungenutzt)", zh: "Docker（未使用）", ko: "Docker(미사용)") }
    var dockerDetail: String { s("Imagens, containers e build cache do Docker sem uso. Prune irreversível, não passa pela Lixeira.", "Unused Docker images, containers and build cache. Prune is irreversible, it does not go through the Trash.", es: "Imágenes, contenedores y caché de build de Docker sin uso. El prune es irreversible, no pasa por la Papelera.", fr: "Images, conteneurs et cache de build Docker inutilisés. Le prune est irréversible, il ne passe pas par la Corbeille.", de: "Ungenutzte Docker-Images, -Container und Build-Cache. Prune ist unumkehrbar und landet nicht im Papierkorb.", zh: "未使用的 Docker 镜像、容器和构建缓存。Prune 不可撤销，不会经过废纸篓。", ko: "사용하지 않는 Docker 이미지, 컨테이너, 빌드 캐시. Prune은 되돌릴 수 없으며, 휴지통을 거치지 않습니다.") }
    var dockerStoppedLabel: String { s("Docker (engine desligado)", "Docker (engine off)", es: "Docker (engine apagado)", fr: "Docker (moteur arrêté)", de: "Docker (Engine aus)", zh: "Docker（引擎未运行）", ko: "Docker(엔진 꺼짐)") }
    var dockerStoppedDetail: String { s("Disk image do Docker. Ligue o engine pra ver e recuperar o espaço não usado.", "Docker disk image. Start the engine to see and reclaim unused space.", es: "Disk image de Docker. Enciende el engine para ver y recuperar el espacio sin uso.", fr: "Image disque Docker. Démarrez le moteur pour voir et récupérer l'espace inutilisé.", de: "Docker-Disk-Image. Engine starten, um ungenutzten Speicher zu sehen und freizugeben.", zh: "Docker 磁盘镜像。启动引擎即可查看并回收未使用的空间。", ko: "Docker 디스크 이미지. 엔진을 켜면 미사용 공간을 확인하고 회수할 수 있습니다.") }
    var dockerPruneNote: String { s("O Docker é limpo via prune (irreversível), independente da opção acima.", "Docker is cleaned via prune (irreversible), regardless of the option above.", es: "Docker se limpia con prune (irreversible), sin importar la opción de arriba.", fr: "Docker est nettoyé via prune (irréversible), quelle que soit l'option ci-dessus.", de: "Docker wird per Prune bereinigt (unumkehrbar), unabhängig von der Option oben.", zh: "Docker 通过 prune 清理（不可撤销），与上面的选项无关。", ko: "Docker는 위 옵션과 관계없이 prune으로 정리됩니다(되돌릴 수 없음).") }
    var gitGCNote: String { s("Repos Git são recompactados com `git gc` (não vão pra Lixeira), independente da opção acima — seguro, mantém todos os commits.", "Git repos are recompacted with `git gc` (not moved to Trash), regardless of the option above — safe, keeps all commits.", es: "Los repos de Git se recompactan con `git gc` (no van a la Papelera), sin importar la opción de arriba — seguro, conserva todos los commits.", fr: "Les dépôts Git sont recompactés avec `git gc` (pas de mise à la Corbeille), quelle que soit l'option ci-dessus — sûr, conserve tous les commits.", de: "Git-Repos werden mit `git gc` neu gepackt (nicht in den Papierkorb), unabhängig von der Option oben — sicher, behält alle Commits.", zh: "Git 仓库通过 `git gc` 重新压缩（不进废纸篓），与上面的选项无关——安全，保留所有提交。", ko: "Git 저장소는 위 옵션과 관계없이 `git gc`로 다시 압축됩니다(휴지통으로 이동하지 않음) — 안전하며 모든 커밋을 보존합니다.") }

    var androidSdkImages: String { s("Imagens de sistema do emulador Android — rebaixáveis pelo SDK Manager", "Android emulator system images — re-downloadable from the SDK Manager", es: "Imágenes de sistema del emulador de Android — se pueden volver a descargar desde el SDK Manager", fr: "Images système de l'émulateur Android — retéléchargeables depuis le SDK Manager", de: "Android-Emulator-Systemabbilder — über den SDK Manager erneut herunterladbar", zh: "Android 模拟器系统镜像——可从 SDK Manager 重新下载", ko: "Android 에뮬레이터 시스템 이미지 — SDK Manager에서 다시 다운로드 가능") }
    var androidAvd: String { s("Emuladores Android (AVDs) — apagar zera o estado e os dados do emulador", "Android Virtual Devices (AVDs) — deleting wipes the emulator's data and state", es: "Dispositivos virtuales de Android (AVD) — borrarlos elimina los datos y el estado del emulador", fr: "Appareils virtuels Android (AVD) — les supprimer efface les données et l'état de l'émulateur", de: "Android-Emulatoren (AVDs) — Löschen setzt Daten und Status des Emulators zurück", zh: "Android 虚拟设备（AVD）——删除会清除模拟器的数据和状态", ko: "Android 가상 기기(AVD) — 삭제하면 에뮬레이터의 데이터와 상태가 지워짐") }
    var strayGitLabel: String { s("Repositório Git perdido na Home (~/.git)", "Stray Git repo in your Home (~/.git)", es: "Repositorio Git perdido en tu carpeta personal (~/.git)", fr: "Dépôt Git égaré dans votre dossier personnel (~/.git)", de: "Verirrtes Git-Repository im Home-Ordner (~/.git)", zh: "主目录中的游离 Git 仓库（~/.git）", ko: "홈 폴더에 잘못 생긴 Git 저장소(~/.git)") }
    var strayGitDetail: String { s("Um `git init/add` acidental na sua Home pode inchar pra dezenas de GB. Revise com `git --git-dir=~/.git status`; se for lixo, apague `~/.git` no Terminal. O app nunca mexe em repositórios.", "An accidental `git init/add` in your Home can balloon to tens of GB. Review with `git --git-dir=~/.git status`; if it's junk, delete `~/.git` in Terminal. The app never touches repositories.", es: "Un `git init/add` accidental en tu carpeta personal puede inflarse a decenas de GB. Revísalo con `git --git-dir=~/.git status`; si es basura, borra `~/.git` en la Terminal. La app nunca toca repositorios.", fr: "Un `git init/add` accidentel dans votre dossier personnel peut gonfler à des dizaines de Go. Vérifiez avec `git --git-dir=~/.git status` ; si c'est inutile, supprimez `~/.git` dans le Terminal. L'app ne touche jamais aux dépôts.", de: "Ein versehentliches `git init/add` im Home-Ordner kann auf Dutzende GB anwachsen. Prüfe mit `git --git-dir=~/.git status`; wenn es Müll ist, lösche `~/.git` im Terminal. Die App fasst Repositorys nie an.", zh: "在主目录中误运行 `git init/add` 可能膨胀到数十 GB。用 `git --git-dir=~/.git status` 检查；若是垃圾，在终端删除 `~/.git`。应用绝不触碰仓库。", ko: "홈 폴더에서 실수로 `git init/add`를 하면 수십 GB까지 불어날 수 있습니다. `git --git-dir=~/.git status`로 확인하고, 필요 없으면 터미널에서 `~/.git`을 삭제하세요. 이 앱은 저장소를 절대 건드리지 않습니다.") }

    var deviceSupportOld: String { s("Build antigo de DeviceSupport — a versão mais nova foi mantida; esta recria se você reconectar um device nela", "Old DeviceSupport build — the newest version was kept; this one recreates if you reconnect a device on it", es: "Build antiguo de DeviceSupport — se mantuvo la versión más nueva; este se recrea si reconectas un dispositivo con ella", fr: "Ancien build DeviceSupport — la version la plus récente a été conservée ; celui-ci se recrée si vous reconnectez un appareil dessus", de: "Alter DeviceSupport-Build — die neueste Version wurde behalten; dieser wird neu erstellt, wenn du ein Gerät damit verbindest", zh: "旧的 DeviceSupport 版本——已保留最新版；重新连接对应版本的设备时会再次生成", ko: "오래된 DeviceSupport 빌드 — 최신 버전은 유지됨; 해당 버전의 기기를 다시 연결하면 이 항목은 다시 생성됨") }
    var orphanLeftover: String { s("Sobra de um app que você não tem mais instalado — pode remover", "Leftover from an app you no longer have installed — safe to remove", es: "Restos de una app que ya no tienes instalada — se puede eliminar", fr: "Résidus d'une app que vous n'avez plus installée — supprimable", de: "Überbleibsel einer nicht mehr installierten App — kann entfernt werden", zh: "已卸载应用的残留文件——可以删除", ko: "더 이상 설치되어 있지 않은 앱의 잔여 파일 — 삭제해도 안전함") }
    var worktreeRemovable: String { s("Worktree sem mudanças. Remover apaga a pasta (checkout e caches de build) com `git worktree remove` e mantém a branch no repo", "Worktree with no changes. Removing deletes the folder (checkout and build caches) with `git worktree remove` and keeps the branch in the repo", es: "Worktree sin cambios. Quitarlo borra la carpeta (checkout y cachés de build) con `git worktree remove` y mantiene la rama en el repo", fr: "Worktree sans modifications. Le retirer supprime le dossier (checkout et caches de build) avec `git worktree remove` et garde la branche dans le dépôt", de: "Worktree ohne Änderungen. Entfernen löscht den Ordner (Checkout und Build-Caches) mit `git worktree remove` und behält den Branch im Repo", zh: "没有更改的 worktree。移除会用 `git worktree remove` 删除文件夹（检出和构建缓存），分支保留在仓库中", ko: "변경 사항이 없는 worktree. 제거하면 `git worktree remove`로 폴더(체크아웃과 빌드 캐시)를 지우고 브랜치는 저장소에 남깁니다") }
    var worktreeDirty: String { s("Worktree com mudanças ou arquivos não commitados: o Harbofly não remove. Commite ou descarte antes", "Worktree with uncommitted changes or files: Harbofly won't remove it. Commit or discard them first", es: "Worktree con cambios o archivos sin commit: Harbofly no lo quita. Haz commit o descártalos antes", fr: "Worktree avec des modifications ou fichiers non commités : Harbofly ne le retire pas. Commitez ou annulez-les d'abord", de: "Worktree mit nicht committeten Änderungen oder Dateien: Harbofly entfernt ihn nicht. Erst committen oder verwerfen", zh: "worktree 有未提交的更改或文件：Harbofly 不会移除。请先提交或丢弃", ko: "커밋하지 않은 변경 사항이나 파일이 있는 worktree: Harbofly는 제거하지 않습니다. 먼저 커밋하거나 버리세요") }
    var worktreeDetached: String { s("Worktree sem branch (HEAD solto): o Harbofly não remove, porque commits feitos nela poderiam se perder", "Worktree without a branch (detached HEAD): Harbofly won't remove it, since commits made in it could be lost", es: "Worktree sin rama (HEAD separado): Harbofly no lo quita, porque los commits hechos en él podrían perderse", fr: "Worktree sans branche (HEAD détaché) : Harbofly ne le retire pas, car des commits faits dedans pourraient être perdus", de: "Worktree ohne Branch (detached HEAD): Harbofly entfernt ihn nicht, da darin gemachte Commits verloren gehen könnten", zh: "没有分支的 worktree（游离 HEAD）：Harbofly 不会移除，因为在其中的提交可能丢失", ko: "브랜치가 없는 worktree(분리된 HEAD): 그 안의 커밋이 사라질 수 있어 Harbofly는 제거하지 않습니다") }
    var worktreeUnknown: String { s("Não deu pra ler o estado desta worktree, então o Harbofly não remove", "Couldn't read this worktree's status, so Harbofly won't remove it", es: "No se pudo leer el estado de este worktree, así que Harbofly no lo quita", fr: "Impossible de lire l'état de ce worktree, donc Harbofly ne le retire pas", de: "Status dieses Worktrees nicht lesbar, daher entfernt Harbofly ihn nicht", zh: "无法读取此 worktree 的状态，因此 Harbofly 不会移除", ko: "이 worktree의 상태를 읽을 수 없어 Harbofly는 제거하지 않습니다") }
    var worktreePruneDetail: String { s("Registros de worktrees cuja pasta já foi apagada. `git worktree prune` limpa só o registro; não libera espaço", "Records of worktrees whose folder is already gone. `git worktree prune` clears only the record; it frees no space", es: "Registros de worktrees cuya carpeta ya se borró. `git worktree prune` limpia solo el registro; no libera espacio", fr: "Entrées de worktrees dont le dossier a déjà été supprimé. `git worktree prune` nettoie seulement l'entrée ; ne libère pas d'espace", de: "Einträge von Worktrees, deren Ordner schon gelöscht ist. `git worktree prune` entfernt nur den Eintrag; gibt keinen Platz frei", zh: "文件夹已被删除的 worktree 记录。`git worktree prune` 只清理记录，不释放空间", ko: "폴더가 이미 지워진 worktree 기록. `git worktree prune`은 기록만 정리하며 공간은 확보되지 않습니다") }
    var worktreeBranchPushed: String { s("Branch no remoto", "Branch is on the remote", es: "Rama en el remoto", fr: "Branche sur le dépôt distant", de: "Branch ist auf dem Remote", zh: "分支已在远程", ko: "브랜치가 원격에 있음") }
    var worktreeStillThere: String { s("o git terminou, mas a pasta continua lá", "git finished, but the folder is still there", es: "git terminó, pero la carpeta sigue ahí", fr: "git a terminé, mais le dossier est toujours là", de: "git ist fertig, aber der Ordner ist noch da", zh: "git 已完成，但文件夹仍在", ko: "git은 끝났지만 폴더가 아직 남아 있음") }
    var worktreeRemoveNote: String { s("Worktrees são removidas com `git worktree remove`, sem forçar (não vão pra Lixeira). A branch fica no repo, e o git recusa se houver qualquer mudança.", "Worktrees are removed with `git worktree remove`, without forcing (they don't go to the Trash). The branch stays in the repo, and git refuses if there are any changes.", es: "Los worktrees se quitan con `git worktree remove`, sin forzar (no van a la Papelera). La rama queda en el repo, y git se niega si hay cualquier cambio.", fr: "Les worktrees sont retirés avec `git worktree remove`, sans forcer (ils ne vont pas à la Corbeille). La branche reste dans le dépôt, et git refuse s'il y a la moindre modification.", de: "Worktrees werden mit `git worktree remove` ohne Erzwingen entfernt (nicht in den Papierkorb). Der Branch bleibt im Repo, und git verweigert bei jeder Änderung.", zh: "worktree 用 `git worktree remove` 移除，不强制（不进废纸篓）。分支保留在仓库中，有任何更改 git 都会拒绝。", ko: "worktree는 강제 없이 `git worktree remove`로 제거됩니다(휴지통으로 가지 않음). 브랜치는 저장소에 남고, 변경 사항이 있으면 git이 거부합니다.") }
    var copyUndoCommands: String { s("Copiar comandos pra trazer de volta", "Copy commands to bring them back", es: "Copiar comandos para recuperarlos", fr: "Copier les commandes pour les restaurer", de: "Befehle zum Wiederherstellen kopieren", zh: "复制恢复命令", ko: "되돌리는 명령 복사") }
    func worktreeOrphansLabel(repo: String, n: Int) -> String { s("\(repo): registros órfãos de worktree: \(n)", "\(repo): orphaned worktree records: \(n)", es: "\(repo): registros huérfanos de worktree: \(n)", fr: "\(repo) : entrées de worktree orphelines : \(n)", de: "\(repo): verwaiste Worktree-Einträge: \(n)", zh: "\(repo)：孤立的 worktree 记录：\(n)", ko: "\(repo): 고아 worktree 기록: \(n)") }
    func worktreeLocalCommits(_ n: Int) -> String { s("Commits só locais: \(n) (ficam no repo)", "Local-only commits: \(n) (they stay in the repo)", es: "Commits solo locales: \(n) (quedan en el repo)", fr: "Commits locaux uniquement : \(n) (ils restent dans le dépôt)", de: "Nur lokale Commits: \(n) (bleiben im Repo)", zh: "仅本地提交：\(n)（保留在仓库中）", ko: "로컬 전용 커밋: \(n)(저장소에 남음)") }
    func worktreePending(_ path: String, isNew: Bool, more: Int) -> String {
        let extra = more > 0 ? " (+\(more))" : ""
        return isNew
            ? s("Arquivo novo: \(path)\(extra)", "New file: \(path)\(extra)", es: "Archivo nuevo: \(path)\(extra)", fr: "Nouveau fichier : \(path)\(extra)", de: "Neue Datei: \(path)\(extra)", zh: "新文件：\(path)\(extra)", ko: "새 파일: \(path)\(extra)")
            : s("Modificado: \(path)\(extra)", "Modified: \(path)\(extra)", es: "Modificado: \(path)\(extra)", fr: "Modifié : \(path)\(extra)", de: "Geändert: \(path)\(extra)", zh: "已修改：\(path)\(extra)", ko: "수정됨: \(path)\(extra)")
    }
    var simRuntimesHeader: String { s("Runtimes (imagens do iOS)", "Runtimes (iOS images)", es: "Runtimes (imágenes de iOS)", fr: "Runtimes (images iOS)", de: "Runtimes (iOS-Images)", zh: "运行时（iOS 镜像）", ko: "런타임(iOS 이미지)") }
    var simRuntimesOutside: String { s("Ficam fora da pasta acima: não entram no tamanho dela. Apagar um runtime deixa os simuladores dele inutilizáveis.", "They live outside the folder above, so they're not in its size. Deleting a runtime makes its simulators unusable.", es: "Están fuera de la carpeta de arriba: no cuentan en su tamaño. Borrar un runtime deja inutilizables sus simuladores.", fr: "Ils sont hors du dossier ci-dessus : non comptés dans sa taille. Supprimer un runtime rend ses simulateurs inutilisables.", de: "Liegen außerhalb des Ordners oben und zählen nicht zu seiner Größe. Ein Runtime zu löschen macht seine Simulatoren unbrauchbar.", zh: "位于上方文件夹之外，不计入其大小。删除运行时会让其模拟器无法使用。", ko: "위 폴더 밖에 있어 그 크기에 포함되지 않습니다. 런타임을 삭제하면 해당 시뮬레이터를 쓸 수 없게 됩니다.") }
    var simDevicesHeader: String { s("Simuladores (dentro da pasta acima)", "Simulators (inside the folder above)", es: "Simuladores (dentro de la carpeta de arriba)", fr: "Simulateurs (dans le dossier ci-dessus)", de: "Simulatoren (im Ordner oben)", zh: "模拟器（在上方文件夹内）", ko: "시뮬레이터(위 폴더 안)") }
    var runtimeNeverUsed: String { s("nunca usado", "never used", es: "nunca usado", fr: "jamais utilisé", de: "nie benutzt", zh: "从未使用", ko: "사용한 적 없음") }
    var runtimeInUse: String { s("em uso agora", "in use now", es: "en uso ahora", fr: "en cours d'utilisation", de: "gerade in Benutzung", zh: "正在使用", ko: "지금 사용 중") }
    var runtimeBuiltIn: String { s("vem com o Xcode, não dá pra apagar aqui", "ships with Xcode, can't be deleted here", es: "viene con Xcode, no se puede borrar aquí", fr: "fourni avec Xcode, non supprimable ici", de: "gehört zu Xcode, hier nicht löschbar", zh: "随 Xcode 附带，无法在此删除", ko: "Xcode에 포함되어 여기서 삭제할 수 없음") }
    func runtimeLastUsed(_ age: String) -> String { s("usado \(age)", "used \(age)", es: "usado \(age)", fr: "utilisé \(age)", de: "benutzt \(age)", zh: "上次使用 \(age)", ko: "마지막 사용 \(age)") }
    func runtimeDevices(_ n: Int) -> String { s("simuladores: \(n)", "simulators: \(n)", es: "simuladores: \(n)", fr: "simulateurs : \(n)", de: "Simulatoren: \(n)", zh: "模拟器：\(n)", ko: "시뮬레이터: \(n)") }
    func deleteSelectedRuntimes(count: Int, size: String) -> String { s("Apagar runtimes selecionados: \(count) (\(size))", "Delete selected runtimes: \(count) (\(size))", es: "Borrar runtimes seleccionados: \(count) (\(size))", fr: "Supprimer les runtimes sélectionnés : \(count) (\(size))", de: "Ausgewählte Runtimes löschen: \(count) (\(size))", zh: "删除所选运行时：\(count)（\(size)）", ko: "선택한 런타임 삭제: \(count)(\(size))") }
    func runtimeDeleteOrphansWarn(_ n: Int) -> String { s("Simuladores que ficam inutilizáveis: \(n). Depois apague-os em \"Apagar simuladores antigos\".", "Simulators that become unusable: \(n). Afterwards remove them with \"Delete old simulators\".", es: "Simuladores que quedan inutilizables: \(n). Luego bórralos en \"Borrar simuladores antiguos\".", fr: "Simulateurs qui deviennent inutilisables : \(n). Supprimez-les ensuite avec « Supprimer les anciens simulateurs ».", de: "Simulatoren, die unbrauchbar werden: \(n). Entferne sie danach mit „Alte Simulatoren löschen“.", zh: "将无法使用的模拟器：\(n)。之后用“删除旧模拟器”清理。", ko: "사용할 수 없게 되는 시뮬레이터: \(n). 이후 \"오래된 시뮬레이터 삭제\"로 지우세요.") }
    func runtimesDeleted(ok: Int, failed: Int, reason: String?) -> String {
        let why = reason.map { ": \($0)" } ?? ""
        return s("Runtimes apagados: \(ok). Falharam: \(failed)\(why)", "Runtimes deleted: \(ok). Failed: \(failed)\(why)", es: "Runtimes borrados: \(ok). Fallaron: \(failed)\(why)", fr: "Runtimes supprimés : \(ok). Échecs : \(failed)\(why)", de: "Gelöschte Runtimes: \(ok). Fehlgeschlagen: \(failed)\(why)", zh: "已删除运行时：\(ok)。失败：\(failed)\(why)", ko: "삭제된 런타임: \(ok). 실패: \(failed)\(why)")
    }
    func daysShort(_ n: Int) -> String {
        n == 1
            ? s("1 dia", "1 day", es: "1 día", fr: "1 jour", de: "1 Tag", zh: "1 天", ko: "1일")
            : s("\(n) dias", "\(n) days", es: "\(n) días", fr: "\(n) jours", de: "\(n) Tage", zh: "\(n) 天", ko: "\(n)일")
    }
    var worktreeReminderToggle: String { s("Lembrar de worktrees paradas há", "Remind me of worktrees idle for", es: "Recordarme worktrees inactivos hace", fr: "Me rappeler les worktrees inactifs depuis", de: "An Worktrees erinnern, ungenutzt seit", zh: "提醒闲置超过以下时间的 worktree", ko: "다음 기간 동안 쓰지 않은 worktree 알림") }
    var worktreeIdleHelp: String { s("Parada = sem mudanças pendentes, não travada e nenhum arquivo tocado nesse período. No máximo 1 aviso por semana, e só se somarem 1 GB ou mais.", "Idle = no pending changes, not locked, and no file touched in that period. At most one reminder a week, and only if they add up to 1 GB or more.", es: "Inactivo = sin cambios pendientes, sin bloqueo y ningún archivo tocado en ese período. Como máximo 1 aviso por semana, y solo si suman 1 GB o más.", fr: "Inactif = aucune modification en attente, non verrouillé et aucun fichier touché sur cette période. Au plus 1 rappel par semaine, et seulement s'ils totalisent 1 Go ou plus.", de: "Ungenutzt = keine offenen Änderungen, nicht gesperrt und in diesem Zeitraum keine Datei angefasst. Höchstens 1 Erinnerung pro Woche, und nur ab zusammen 1 GB.", zh: "闲置 = 没有待处理的更改、未锁定，且在此期间没有文件被修改。每周最多提醒 1 次，且合计需达到 1 GB 以上。", ko: "유휴 = 보류 중인 변경 없음, 잠기지 않음, 그 기간 동안 건드린 파일 없음. 일주일에 최대 1회, 합계 1GB 이상일 때만 알립니다.") }
    func worktreeReminderTitle(count: Int, size: String) -> String { s("Worktrees paradas: \(count) (\(size))", "Idle worktrees: \(count) (\(size))", es: "Worktrees inactivos: \(count) (\(size))", fr: "Worktrees inactifs : \(count) (\(size))", de: "Ungenutzte Worktrees: \(count) (\(size))", zh: "闲置的 worktree：\(count)（\(size)）", ko: "유휴 worktree: \(count)(\(size))") }
    func worktreeReminderBody(days: Int) -> String {
        let d = daysShort(days)
        return s("Sem mudanças e sem uso há \(d) ou mais. Remover mantém a branch no repo. Clique pra ver.", "No changes and unused for \(d) or more. Removing keeps the branch in the repo. Click to review.", es: "Sin cambios y sin uso hace \(d) o más. Quitarlos mantiene la rama en el repo. Haz clic para ver.", fr: "Sans modifications et inutilisés depuis \(d) ou plus. Les retirer garde la branche dans le dépôt. Cliquez pour voir.", de: "Ohne Änderungen und seit \(d) oder länger ungenutzt. Entfernen behält den Branch im Repo. Zum Ansehen klicken.", zh: "没有更改且已闲置 \(d) 或更久。移除会保留仓库中的分支。点击查看。", ko: "변경 없이 \(d) 이상 쓰지 않음. 제거해도 브랜치는 저장소에 남습니다. 눌러서 확인하세요.")
    }
    func autoCleanWorktreesToggle(days: Int) -> String {
        let d = daysShort(days)
        return s("Também remover worktrees paradas há \(d) ou mais", "Also remove worktrees idle for \(d) or more", es: "También quitar worktrees inactivos hace \(d) o más", fr: "Retirer aussi les worktrees inactifs depuis \(d) ou plus", de: "Auch Worktrees entfernen, die seit \(d) oder länger ungenutzt sind", zh: "同时移除闲置 \(d) 或更久的 worktree", ko: "\(d) 이상 쓰지 않은 worktree도 제거")
    }
    var autoCleanWorktreesHelp: String { s("Só as sem mudanças, não travadas, com a branch inteira no remoto e sem arquivo tocado no período. Saem com `git worktree remove` (sem forçar), não pela Lixeira; a branch fica no repo.", "Only those with no changes, not locked, with the whole branch on the remote and no file touched in the period. Removed with `git worktree remove` (no force), not via the Trash; the branch stays in the repo.", es: "Solo los sin cambios, sin bloqueo, con toda la rama en el remoto y sin archivos tocados en el período. Se quitan con `git worktree remove` (sin forzar), no por la Papelera; la rama queda en el repo.", fr: "Seulement ceux sans modifications, non verrouillés, avec toute la branche sur le distant et aucun fichier touché sur la période. Retirés avec `git worktree remove` (sans forcer), pas via la Corbeille ; la branche reste dans le dépôt.", de: "Nur solche ohne Änderungen, nicht gesperrt, mit dem ganzen Branch auf dem Remote und ohne angefasste Datei im Zeitraum. Entfernt mit `git worktree remove` (ohne Erzwingen), nicht über den Papierkorb; der Branch bleibt im Repo.", zh: "仅限没有更改、未锁定、整个分支已在远程且期间无文件改动的 worktree。用 `git worktree remove` 移除（不强制），不进废纸篓；分支保留在仓库中。", ko: "변경 없음, 잠기지 않음, 브랜치 전체가 원격에 있고 기간 중 건드린 파일이 없는 것만. 휴지통이 아닌 `git worktree remove`(강제 없음)로 제거하며 브랜치는 저장소에 남습니다.") }
    func worktreeRefused(_ reason: String) -> String { s("O git recusou: \(reason)", "git refused: \(reason)", es: "git se negó: \(reason)", fr: "git a refusé : \(reason)", de: "git hat abgelehnt: \(reason)", zh: "git 拒绝了：\(reason)", ko: "git이 거부함: \(reason)") }
    func worktreeUndoTitle(_ n: Int) -> String { s("Worktrees removidas: \(n). A branch de cada uma continua no repo.", "Worktrees removed: \(n). Each one's branch is still in the repo.", es: "Worktrees quitados: \(n). La rama de cada uno sigue en el repo.", fr: "Worktrees retirés : \(n). La branche de chacun reste dans le dépôt.", de: "Entfernte Worktrees: \(n). Der Branch von jedem ist noch im Repo.", zh: "已移除的 worktree：\(n)。各自的分支仍在仓库中。", ko: "제거된 worktree: \(n). 각 브랜치는 저장소에 그대로 있습니다.") }
    var worktreeLocked: String { s("Worktree em uso (travada, por exemplo por um agente rodando). Não remova enquanto estiver travada", "Worktree in use (locked, for example by a running agent). Don't remove it while it's locked", es: "Worktree en uso (bloqueado, por ejemplo por un agente en ejecución). No lo quites mientras esté bloqueado", fr: "Worktree en cours d'utilisation (verrouillé, par exemple par un agent actif). Ne le retirez pas tant qu'il est verrouillé", de: "Worktree in Benutzung (gesperrt, z. B. durch einen laufenden Agenten). Nicht entfernen, solange er gesperrt ist", zh: "worktree 正在使用（已锁定，例如被运行中的代理占用）。锁定期间不要删除", ko: "사용 중인 worktree(잠김, 예: 실행 중인 에이전트). 잠겨 있는 동안 제거하지 마세요") }
    var gitBloat: String { s("Repositório com .git inchado. Não apague (perde história) — rode `git gc` na pasta do projeto pra compactar", "Repo with a bloated .git. Don't delete it (loses history) — run `git gc` in the project folder to compact it", es: "Repo con .git inflado. No lo borres (pierdes el historial) — ejecuta `git gc` en la carpeta del proyecto para compactarlo", fr: "Dépôt avec un .git gonflé. Ne le supprimez pas (perte de l'historique) — lancez `git gc` dans le dossier du projet pour le compacter", de: "Repo mit aufgeblähtem .git. Nicht löschen (Historie geht verloren) — führe `git gc` im Projektordner aus, um es zu komprimieren", zh: "仓库的 .git 已膨胀。不要删除（会丢失历史）——在项目文件夹运行 `git gc` 压缩", ko: ".git이 비대해진 저장소. 삭제하지 마세요(이력이 사라짐) — 프로젝트 폴더에서 `git gc`를 실행해 압축하세요") }
    var gitGC: String { s("Histórico do Git recompactável (objetos soltos). O Harbofly roda `git gc` pra você — seguro, não perde commits.", "Git history can be recompacted (loose objects). Harbofly runs `git gc` for you — safe, keeps all commits.", es: "El historial de Git se puede recompactar (objetos sueltos). Harbofly ejecuta `git gc` por ti — seguro, conserva los commits.", fr: "L'historique Git peut être recompacté (objets détachés). Harbofly lance `git gc` pour vous — sûr, conserve les commits.", de: "Git-Historie lässt sich neu packen (lose Objekte). Harbofly führt `git gc` für dich aus — sicher, behält alle Commits.", zh: "Git 历史可重新压缩（松散对象）。Harbofly 替你运行 `git gc` — 安全，保留所有提交。", ko: "Git 이력을 다시 압축할 수 있습니다(느슨한 객체). Harbofly가 `git gc`를 실행합니다 — 안전하며 커밋을 모두 보존합니다.") }
    var bigFileDetail: String { s("Arquivo grande na sua pasta pessoal. O app não apaga arquivos seus — revele no Finder e decida", "Large file in your personal folder. The app doesn't delete your files — reveal it in Finder and decide", es: "Archivo grande en tu carpeta personal. La app no borra tus archivos — muéstralo en el Finder y decide", fr: "Gros fichier dans votre dossier personnel. L'app ne supprime pas vos fichiers — affichez-le dans le Finder et décidez", de: "Große Datei in deinem persönlichen Ordner. Die App löscht deine Dateien nicht — im Finder anzeigen und entscheiden", zh: "个人文件夹中的大文件。应用不会删除你的文件——在访达中显示并自行决定", ko: "개인 폴더에 있는 큰 파일. 이 앱은 사용자의 파일을 삭제하지 않습니다 — Finder(파인더)에서 표시해 직접 결정하세요") }
    var offloadDetail: String { s("Grande e parado há meses — candidato a mover pro SSD externo (você mantém, só não no interno). O app não move nada; revele no Finder e arraste.", "Large and untouched for months — a candidate to move to an external SSD (you keep it, just not on internal). The app moves nothing; reveal it in Finder and drag.", es: "Grande y sin tocar desde hace meses — candidato a mover a un SSD externo (lo conservas, pero no en el interno). La app no mueve nada; muéstralo en el Finder y arrástralo.", fr: "Gros et inchangé depuis des mois — candidat à déplacer vers un SSD externe (vous le gardez, mais pas en interne). L'app ne déplace rien ; affichez-le dans le Finder et glissez-le.", de: "Groß und seit Monaten unberührt — Kandidat zum Verschieben auf eine externe SSD (du behältst es, nur nicht intern). Die App verschiebt nichts; im Finder anzeigen und ziehen.", zh: "又大又数月未动——适合移到外置 SSD 的候选（你保留它，只是不放在内置盘）。应用不会移动任何东西；在访达中显示并拖走。", ko: "크고 수개월간 손대지 않은 파일 — 외장 SSD로 옮길 만한 후보입니다(삭제가 아니라 내장 디스크에서만 빼는 것). 이 앱은 아무것도 옮기지 않습니다; Finder(파인더)에서 표시해 끌어다 옮기세요.") }
    var orphanAppData: String { s("Dados de um app que você não tem mais instalado. Pode mandar pra Lixeira.", "Data from an app you no longer have installed. Safe to move to the Trash.", es: "Datos de una app que ya no tienes instalada. Puedes enviarla a la Papelera.", fr: "Données d'une app que vous n'avez plus installée. Peut aller à la Corbeille.", de: "Daten einer nicht mehr installierten App. Kann in den Papierkorb.", zh: "已卸载应用的数据。可以移到废纸篓。", ko: "더 이상 설치되어 있지 않은 앱의 데이터. 휴지통으로 옮겨도 안전합니다.") }
    var orphanContainer: String { s("Container de um app que você não tem mais instalado. O macOS protege containers — remova pelo Finder.", "Container from an app you no longer have installed. macOS protects containers — remove it via Finder.", es: "Contenedor de una app que ya no tienes instalada. macOS protege los contenedores — elimínalo desde el Finder.", fr: "Conteneur d'une app que vous n'avez plus installée. macOS protège les conteneurs — supprimez-le via le Finder.", de: "Container einer nicht mehr installierten App. macOS schützt Container — im Finder entfernen.", zh: "已卸载应用的容器。macOS 会保护容器——请在访达中删除。", ko: "더 이상 설치되어 있지 않은 앱의 컨테이너. macOS가 컨테이너를 보호합니다 — Finder(파인더)에서 삭제하세요.") }
    var unrecognizedCache: String { s("Cache grande que o \(AppInfo.name) ainda não reconhece. Confira no Finder antes; se for de uma ferramenta sua, dá pra esvaziar.", "A large cache \(AppInfo.name) doesn't recognize yet. Check it in Finder first; if it's from a tool you use, it's safe to empty.", es: "Un caché grande que \(AppInfo.name) aún no reconoce. Revísalo en el Finder; si es de una herramienta tuya, puedes vaciarlo.", fr: "Un gros cache que \(AppInfo.name) ne reconnaît pas encore. Vérifiez dans le Finder ; s'il vient d'un outil que vous utilisez, vous pouvez le vider.", de: "Ein großer Cache, den \(AppInfo.name) noch nicht kennt. Prüfe ihn im Finder; stammt er von einem deiner Tools, kannst du ihn leeren.", zh: "\(AppInfo.name) 尚未识别的大型缓存。请先在访达中查看；若来自你使用的工具，可以清空。", ko: "\(AppInfo.name)이(가) 아직 인식하지 못하는 큰 캐시입니다. 먼저 Finder(파인더)에서 확인하세요; 사용하는 도구의 것이라면 비워도 안전합니다.") }
    var vmDisk: String { s("Discos de máquina virtual — costumam ter dezenas de GB. Gerencie no Parallels/UTM/VMware; revele no Finder.", "Virtual machine disks — often tens of GB. Manage them in Parallels/UTM/VMware; reveal in Finder.", es: "Discos de máquina virtual — suelen ocupar decenas de GB. Gestiónalos en Parallels/UTM/VMware; muéstralos en el Finder.", fr: "Disques de machine virtuelle — souvent des dizaines de Go. Gérez-les dans Parallels/UTM/VMware ; affichez dans le Finder.", de: "Virtuelle-Maschine-Festplatten — oft Dutzende GB. Verwalte sie in Parallels/UTM/VMware; im Finder anzeigen.", zh: "虚拟机磁盘——通常有几十 GB。在 Parallels/UTM/VMware 中管理；在访达中显示。", ko: "가상 머신 디스크 — 보통 수십 GB. Parallels/UTM/VMware에서 관리하세요; Finder(파인더)에서 표시됩니다.") }
    var growthDetail: String { s("Cresceu desde a última medição — sinal de que está enchendo o disco. Confira antes que aperte.", "Grew since the last measurement — a sign it's filling your disk. Check it before it gets tight.", es: "Creció desde la última medición — señal de que está llenando el disco. Revísalo antes de que apriete.", fr: "A grossi depuis la dernière mesure — signe qu'il remplit votre disque. Vérifiez avant que ça coince.", de: "Seit der letzten Messung gewachsen — ein Zeichen, dass es die Platte füllt. Prüfe es, bevor es eng wird.", zh: "自上次测量以来在增长——磁盘正被悄悄填满的信号。趁还没吃紧时检查一下。", ko: "지난 측정 이후 커졌습니다 — 디스크를 채우고 있다는 신호입니다. 빠듯해지기 전에 확인하세요.") }
    func growthNew(name: String, size: String) -> String {
        s("⚠️ \(name) apareceu e já ocupa \(size)", "⚠️ \(name) appeared and already takes \(size)",
          es: "⚠️ \(name) apareció y ya ocupa \(size)", fr: "⚠️ \(name) est apparu et occupe déjà \(size)",
          de: "⚠️ \(name) ist aufgetaucht und belegt schon \(size)", zh: "⚠️ \(name) 新出现，已占用 \(size)", ko: "⚠️ \(name)이(가) 새로 나타나 벌써 \(size)를 차지함")
    }
    var growthBadgeNew: String { s("⚠️ Apareceu desde a última medição", "⚠️ Appeared since the last measurement", es: "⚠️ Apareció desde la última medición", fr: "⚠️ Apparu depuis la dernière mesure", de: "⚠️ Seit der letzten Messung aufgetaucht", zh: "⚠️ 自上次测量后新出现", ko: "⚠️ 지난 측정 이후 새로 나타남") }
    func growthBadgeGrew(size: String, days: Int) -> String {
        s("📈 Cresceu +\(size) em \(days) dias", "📈 Grew +\(size) in \(days) days",
          es: "📈 Creció +\(size) en \(days) días", fr: "📈 A grossi de +\(size) en \(days) jours",
          de: "📈 In \(days) Tagen um +\(size) gewachsen", zh: "📈 \(days) 天内增长 +\(size)", ko: "📈 \(days)일 동안 +\(size) 증가")
    }
    func growthAcross(n: Int, total: String) -> String {
        s("Soma de \(n) itens desta categoria (\(total) ao todo); o caminho abaixo é só o maior deles.",
          "Sum of \(n) items in this category (\(total) in total); the path below is just the largest.",
          es: "Suma de \(n) elementos de esta categoría (\(total) en total); la ruta de abajo es solo el mayor.",
          fr: "Somme de \(n) éléments de cette catégorie (\(total) au total) ; le chemin ci-dessous n'est que le plus gros.",
          de: "Summe von \(n) Einträgen dieser Kategorie (\(total) insgesamt); der Pfad unten ist nur der größte.",
          zh: "此类别 \(n) 项的总和（共 \(total)）；下方路径只是其中最大的一项。",
          ko: "이 범주 \(n)개 항목의 합계(총 \(total)); 아래 경로는 그중 가장 큰 것입니다.")
    }
    func growthGrew(name: String, size: String, days: Int) -> String {
        s("📈 \(name) cresceu +\(size) em \(days) dias", "📈 \(name) grew +\(size) in \(days) days",
          es: "📈 \(name) creció +\(size) en \(days) días", fr: "📈 \(name) a grossi de +\(size) en \(days) jours",
          de: "📈 \(name) ist in \(days) Tagen um +\(size) gewachsen", zh: "📈 \(name) 在 \(days) 天内增长了 +\(size)", ko: "📈 \(name)이(가) \(days)일 동안 +\(size) 증가함")
    }
    /// Nota personalizada no alerta de crescimento: você já limpou esta categoria
    /// N vezes antes → costuma ser seguro. Derivada do histórico local (CleanLog).
    func growthCleanedBefore(n: Int) -> String {
        s("Você já limpou isto \(n)× — costuma ser seguro.", "You've cleaned this \(n)× before — usually safe.",
          es: "Ya limpiaste esto \(n)× — suele ser seguro.", fr: "Vous avez déjà nettoyé ceci \(n)× — généralement sûr.",
          de: "Das hast du schon \(n)× bereinigt — meist sicher.", zh: "你已清理过这个 \(n) 次——通常是安全的。", ko: "이 항목을 이미 \(n)번 정리했습니다 — 대개 안전합니다.")
    }

    var trashLabel: String { s("Lixeira", "Trash", es: "Papelera", fr: "Corbeille", de: "Papierkorb", zh: "废纸篓", ko: "휴지통") }
    var trashDetail: String { s("Mandar pra Lixeira não libera espaço até esvaziar. Esvazie aqui pra recuperar de verdade — é irreversível.", "Moving to the Trash doesn't free space until you empty it. Empty it here to actually reclaim it — irreversible.", es: "Enviar a la Papelera no libera espacio hasta vaciarla. Vacíala aquí para recuperarlo de verdad — es irreversible.", fr: "Mettre à la Corbeille ne libère pas d'espace tant que vous ne la videz pas. Videz-la ici pour le récupérer vraiment — irréversible.", de: "In den Papierkorb verschieben gibt keinen Speicher frei, bis du ihn leerst. Leere ihn hier, um wirklich Platz zurückzugewinnen — unumkehrbar.", zh: "移到废纸篓不会释放空间，直到清空。在此清空才能真正回收——不可撤销。", ko: "휴지통으로 옮겨도 비우기 전에는 공간이 확보되지 않습니다. 실제로 회수하려면 여기서 비우세요 — 되돌릴 수 없습니다.") }
    var emptyTrash: String { s("Esvaziar Lixeira", "Empty Trash", es: "Vaciar Papelera", fr: "Vider la Corbeille", de: "Papierkorb leeren", zh: "清空废纸篓", ko: "휴지통 비우기") }
    var emptyTrashConfirm: String { s("Esvaziar de vez? (irreversível)", "Empty for good? (irreversible)", es: "¿Vaciar del todo? (irreversible)", fr: "Vider définitivement ?", de: "Endgültig leeren?", zh: "彻底清空？（不可恢复）", ko: "완전히 비울까요? (되돌릴 수 없음)") }
    func trashEmptied(_ size: String) -> String { s("Lixeira esvaziada — \(size) recuperados.", "Trash emptied — \(size) reclaimed.", es: "Papelera vaciada — \(size) recuperados.", fr: "Corbeille vidée — \(size) récupérés.", de: "Papierkorb geleert — \(size) freigegeben.", zh: "废纸篓已清空——回收了 \(size)。", ko: "휴지통을 비웠습니다 — \(size) 회수됨.") }
    var thinSnapshots: String { s("Recuperar espaço dos snapshots", "Reclaim snapshot space", es: "Recuperar espacio de snapshots", fr: "Récupérer l'espace des snapshots", de: "Snapshot-Speicher freigeben", zh: "回收快照空间", ko: "스냅샷 공간 회수") }
    var thinSnapshotsConfirm: String { s("Apagar snapshots locais? (pede senha)", "Delete local snapshots? (asks for password)", es: "¿Borrar snapshots locales? (pide contraseña)", fr: "Supprimer les snapshots locaux ? (mot de passe requis)", de: "Lokale Snapshots löschen? (fragt nach Passwort)", zh: "删除本地快照？（需要密码）", ko: "로컬 스냅샷을 삭제할까요? (비밀번호 필요)") }
    var deleteRuntimes: String { s("Apagar runtimes não usados", "Delete unused runtimes", es: "Borrar runtimes sin uso", fr: "Supprimer les runtimes inutilisés", de: "Ungenutzte Runtimes löschen", zh: "删除未使用的运行时", ko: "미사용 런타임 삭제") }
    var deleteRuntimesConfirm: String { s("Apagar de vez? (irreversível)", "Delete for good? (irreversible)", es: "¿Borrar del todo? (irreversible)", fr: "Supprimer définitivement ?", de: "Endgültig löschen?", zh: "彻底删除？（不可恢复）", ko: "완전히 삭제할까요? (되돌릴 수 없음)") }
    func runtimesDeleted(_ count: Int) -> String {
        s("\(count) runtime(s) não usado(s) apagado(s).", "Deleted \(count) unused runtime(s).",
          es: "Se borraron \(count) runtime(s) sin uso.", fr: "\(count) runtime(s) inutilisé(s) supprimé(s).",
          de: "\(count) ungenutzte(s) Runtime(s) gelöscht.", zh: "已删除 \(count) 个未使用的运行时。", ko: "미사용 런타임 \(count)개를 삭제했습니다.")
    }
    var runtimesNoneToDelete: String { s("Nenhum runtime parado há 30+ dias. Os em uso não são tocados.", "No runtimes unused for 30+ days. Ones in use are left untouched.", es: "Ningún runtime sin usar por 30+ días. Los que están en uso no se tocan.", fr: "Aucun runtime inutilisé depuis 30+ jours. Ceux utilisés ne sont pas touchés.", de: "Keine seit 30+ Tagen ungenutzten Runtimes. Genutzte bleiben unberührt.", zh: "没有超过 30 天未使用的运行时。使用中的不会被触碰。", ko: "30일 이상 미사용된 런타임이 없습니다. 사용 중인 것은 건드리지 않습니다.") }

    // MARK: hibernação
    var hibernateAction: String { s("Hibernar: compactar e guardar", "Hibernate: compress and store", es: "Hibernar: comprimir y guardar", fr: "Mettre en veille : compresser et stocker", de: "Ruhezustand: komprimieren und aufbewahren", zh: "休眠：压缩并保存", ko: "최대 절전: 압축해서 보관") }
    var hibernateHelp: String { s("Compacta esta pasta num .zip guardado pelo app e manda o original pra Lixeira. Restaurar no Histórico devolve tudo sem baixar de novo.", "Compresses this folder into a .zip kept by the app and moves the original to the Trash. Restore from History brings it all back without downloading again.", es: "Comprime esta carpeta en un .zip que guarda la app y envía el original a la Papelera. Restaurar desde Historial lo devuelve todo sin descargar de nuevo.", fr: "Compresse ce dossier dans un .zip conservé par l'app et place l'original dans la Corbeille. Restaurer depuis l'Historique remet tout sans retélécharger.", de: "Komprimiert diesen Ordner in ein .zip, das die App aufbewahrt, und legt das Original in den Papierkorb. Wiederherstellen im Verlauf bringt alles zurück, ohne neu zu laden.", zh: "把此文件夹压缩成由应用保存的 .zip，并把原文件夹移到废纸篓。在“历史”中恢复可原样还原，无需重新下载。", ko: "이 폴더를 앱이 보관하는 .zip으로 압축하고 원본은 휴지통으로 옮깁니다. 기록에서 복원하면 다시 받지 않고 그대로 돌아옵니다.") }
    var hibernating: String { s("Hibernando… (compactando e conferindo)", "Hibernating… (compressing and verifying)", es: "Hibernando… (comprimiendo y verificando)", fr: "Mise en veille… (compression et vérification)", de: "Ruhezustand… (komprimieren und prüfen)", zh: "休眠中…（压缩并校验）", ko: "최대 절전 중… (압축 및 확인)") }
    var hibernatedTitle: String { s("Hibernados", "Hibernated", es: "Hibernados", fr: "En veille", de: "Im Ruhezustand", zh: "已休眠", ko: "최대 절전됨") }
    func hibernatedSizes(original: String, archive: String) -> String {
        s("\(original) → \(archive) compactado", "\(original) → \(archive) compressed", es: "\(original) → \(archive) comprimido", fr: "\(original) → \(archive) compressé", de: "\(original) → \(archive) komprimiert", zh: "\(original) → 压缩后 \(archive)", ko: "\(original) → 압축 \(archive)")
    }
    var restoreAction: String { s("Restaurar", "Restore", es: "Restaurar", fr: "Restaurer", de: "Wiederherstellen", zh: "恢复", ko: "복원") }
    func hibernateFailed(_ reason: String) -> String { s("Não deu pra hibernar: \(reason). O original ficou onde estava.", "Couldn't hibernate: \(reason). The original stayed where it was.", es: "No se pudo hibernar: \(reason). El original quedó donde estaba.", fr: "Mise en veille impossible : \(reason). L'original est resté en place.", de: "Ruhezustand nicht möglich: \(reason). Das Original ist unverändert.", zh: "无法休眠：\(reason)。原文件夹保持不变。", ko: "최대 절전 실패: \(reason). 원본은 그대로입니다.") }
    func restoreFailed(_ reason: String) -> String { s("Não deu pra restaurar: \(reason). O .zip continua guardado.", "Couldn't restore: \(reason). The .zip is still stored.", es: "No se pudo restaurar: \(reason). El .zip sigue guardado.", fr: "Restauration impossible : \(reason). Le .zip est toujours conservé.", de: "Wiederherstellen nicht möglich: \(reason). Das .zip ist weiterhin gespeichert.", zh: "无法恢复：\(reason)。.zip 仍然保留。", ko: "복원 실패: \(reason). .zip은 그대로 보관됩니다.") }
    var hibernateDestinationExists: String { s("a pasta já existe de novo (ex.: depois de um npm install); renomeie ou apague antes", "the folder exists again (e.g. after an npm install); rename or remove it first", es: "la carpeta ya existe otra vez (p. ej., tras un npm install); renómbrala o bórrala antes", fr: "le dossier existe de nouveau (p. ex. après un npm install) ; renommez-le ou supprimez-le d'abord", de: "der Ordner existiert wieder (z. B. nach npm install); vorher umbenennen oder entfernen", zh: "文件夹已重新存在（例如执行过 npm install）；请先重命名或删除", ko: "폴더가 다시 생겼습니다(예: npm install 이후). 먼저 이름을 바꾸거나 지우세요") }
    var hibernateParentMissing: String { s("a pasta do projeto não existe mais", "the project folder no longer exists", es: "la carpeta del proyecto ya no existe", fr: "le dossier du projet n'existe plus", de: "der Projektordner existiert nicht mehr", zh: "项目文件夹已不存在", ko: "프로젝트 폴더가 더 이상 없습니다") }
    var hibernateArchiveMissing: String { s("o .zip guardado não foi encontrado", "the stored .zip was not found", es: "no se encontró el .zip guardado", fr: "le .zip conservé est introuvable", de: "das gespeicherte .zip wurde nicht gefunden", zh: "找不到保存的 .zip", ko: "보관된 .zip을 찾을 수 없습니다") }
    func hibernateMismatch(expected: Int, found: Int) -> String { s("a conferência falhou (\(found) de \(expected) arquivos)", "verification failed (\(found) of \(expected) files)", es: "la verificación falló (\(found) de \(expected) archivos)", fr: "la vérification a échoué (\(found) sur \(expected) fichiers)", de: "Prüfung fehlgeschlagen (\(found) von \(expected) Dateien)", zh: "校验失败（\(expected) 个文件中只有 \(found) 个）", ko: "확인 실패(\(expected)개 중 \(found)개 파일)") }
    var hibernateUnreadable: String { s("parte da pasta não pôde ser lida (permissão)", "part of the folder could not be read (permission)", es: "parte de la carpeta no se pudo leer (permiso)", fr: "une partie du dossier est illisible (autorisation)", de: "ein Teil des Ordners war nicht lesbar (Berechtigung)", zh: "文件夹的部分内容无法读取（权限）", ko: "폴더 일부를 읽을 수 없습니다(권한)") }
    func restoredArchiveKept(_ reason: String) -> String { s("Restaurado. O .zip não foi pra Lixeira (\(reason)) e continua na pasta do app.", "Restored. The .zip did not go to the Trash (\(reason)) and is still in the app's folder.", es: "Restaurado. El .zip no fue a la Papelera (\(reason)) y sigue en la carpeta de la app.", fr: "Restauré. Le .zip n'est pas allé dans la Corbeille (\(reason)) et reste dans le dossier de l'app.", de: "Wiederhergestellt. Das .zip kam nicht in den Papierkorb (\(reason)) und liegt weiter im App-Ordner.", zh: "已恢复。.zip 未能移到废纸篓（\(reason)），仍在应用文件夹中。", ko: "복원했습니다. .zip은 휴지통으로 가지 않았고(\(reason)) 앱 폴더에 남아 있습니다.") }
    var hibernateNotAFolder: String { s("não é uma pasta comum", "it is not a regular folder", es: "no es una carpeta común", fr: "ce n'est pas un dossier ordinaire", de: "kein normaler Ordner", zh: "不是普通文件夹", ko: "일반 폴더가 아닙니다") }

    // MARK: previsão de disco cheio
    func forecastFilling(days: Int, perWeek: String) -> String {
        s("No ritmo das últimas semanas (\(perWeek) a menos por semana), o disco chega ao limite do alerta em ~\(days) dias.",
          "At the pace of recent weeks (\(perWeek) less per week), the disk reaches the alert limit in ~\(days) days.",
          es: "Al ritmo de las últimas semanas (\(perWeek) menos por semana), el disco llega al límite de la alerta en ~\(days) días.",
          fr: "Au rythme des dernières semaines (\(perWeek) de moins par semaine), le disque atteint la limite d'alerte dans ~\(days) jours.",
          de: "Im Tempo der letzten Wochen (\(perWeek) weniger pro Woche) erreicht die Festplatte die Warngrenze in ~\(days) Tagen.",
          zh: "按最近几周的速度（每周减少 \(perWeek)），约 \(days) 天后磁盘将达到提醒阈值。",
          ko: "최근 몇 주의 속도(주당 \(perWeek) 감소)라면 약 \(days)일 후 디스크가 알림 한도에 도달합니다.")
    }
    var forecastStable: String { s("Espaço livre estável nas últimas semanas: sem previsão de disco cheio.", "Free space has been steady in recent weeks: no disk-full forecast.", es: "Espacio libre estable en las últimas semanas: sin previsión de disco lleno.", fr: "Espace libre stable ces dernières semaines : pas de prévision de disque plein.", de: "Freier Speicher in den letzten Wochen stabil: keine Voll-Prognose.", zh: "最近几周可用空间稳定：没有磁盘将满的预测。", ko: "최근 몇 주간 여유 공간이 안정적입니다: 디스크 가득 참 예측 없음.") }
    func forecastCollecting(days: Int) -> String {
        s("Previsão de disco cheio: medindo o espaço livre, pronta em ~\(days) dias.",
          "Disk-full forecast: measuring free space, ready in ~\(days) days.",
          es: "Previsión de disco lleno: midiendo el espacio libre, lista en ~\(days) días.",
          fr: "Prévision de disque plein : mesure de l'espace libre, prête dans ~\(days) jours.",
          de: "Voll-Prognose: freier Speicher wird gemessen, fertig in ~\(days) Tagen.",
          zh: "磁盘将满预测：正在测量可用空间，约 \(days) 天后可用。",
          ko: "디스크 가득 참 예측: 여유 공간 측정 중, 약 \(days)일 후 준비됩니다.")
    }
    func forecastHeader(days: Int) -> String {
        s("Neste ritmo, o disco chega ao limite em ~\(days) dias", "At this pace, the disk hits the limit in ~\(days) days",
          es: "A este ritmo, el disco llega al límite en ~\(days) días", fr: "À ce rythme, le disque atteint la limite dans ~\(days) jours",
          de: "In diesem Tempo erreicht die Festplatte die Grenze in ~\(days) Tagen", zh: "按此速度，约 \(days) 天后磁盘达到阈值",
          ko: "이 속도라면 약 \(days)일 후 디스크가 한도에 도달합니다")
    }
    var forecastNotifTitle: String { s("\(AppInfo.name): disco enchendo", "\(AppInfo.name): disk filling up", es: "\(AppInfo.name): el disco se está llenando", fr: "\(AppInfo.name) : le disque se remplit", de: "\(AppInfo.name): Festplatte füllt sich", zh: "\(AppInfo.name)：磁盘正在变满", ko: "\(AppInfo.name): 디스크가 차고 있습니다") }
    func forecastNotifBody(days: Int, perWeek: String) -> String {
        s("Neste ritmo (\(perWeek) por semana), faltam ~\(days) dias pro alerta de disco cheio. Abra o \(AppInfo.name) pra ver o que está crescendo.",
          "At this pace (\(perWeek) a week), ~\(days) days until the disk-full alert. Open \(AppInfo.name) to see what is growing.",
          es: "A este ritmo (\(perWeek) por semana), faltan ~\(days) días para la alerta de disco lleno. Abre \(AppInfo.name) para ver qué está creciendo.",
          fr: "À ce rythme (\(perWeek) par semaine), ~\(days) jours avant l'alerte de disque plein. Ouvrez \(AppInfo.name) pour voir ce qui grossit.",
          de: "In diesem Tempo (\(perWeek) pro Woche) noch ~\(days) Tage bis zur Voll-Warnung. Öffne \(AppInfo.name), um zu sehen, was wächst.",
          zh: "按此速度（每周 \(perWeek)），约 \(days) 天后会触发磁盘将满提醒。打开 \(AppInfo.name) 查看正在增长的内容。",
          ko: "이 속도(주당 \(perWeek))라면 약 \(days)일 후 디스크 가득 참 알림이 옵니다. \(AppInfo.name)을(를) 열어 무엇이 커지는지 확인하세요.")
    }

    // MARK: notificação de disco baixo
    var lowSpaceTitle: String { s("\(AppInfo.name): disco quase cheio", "\(AppInfo.name): disk almost full", es: "\(AppInfo.name): disco casi lleno", fr: "\(AppInfo.name) : disque presque plein", de: "\(AppInfo.name): Festplatte fast voll", zh: "\(AppInfo.name)：磁盘空间即将用完", ko: "\(AppInfo.name): 디스크가 거의 가득 참") }
    func lowSpaceBody(pct: Int, free: String) -> String {
        s("Só \(pct)% livre (\(free)). Abra o \(AppInfo.name) pra liberar espaço.",
          "Only \(pct)% free (\(free)). Open \(AppInfo.name) to free up space.",
          es: "Solo \(pct)% libre (\(free)). Abre \(AppInfo.name) para liberar espacio.",
          fr: "Seulement \(pct) % libres (\(free)). Ouvrez \(AppInfo.name) pour libérer de l'espace.",
          de: "Nur noch \(pct) % frei (\(free)). Öffne \(AppInfo.name), um Speicher freizugeben.",
          zh: "仅剩 \(pct)% 可用（\(free)）。打开 \(AppInfo.name) 释放空间。", ko: "\(pct)%만 남았습니다(\(free)). \(AppInfo.name)을(를) 열어 공간을 확보하세요.")
    }

    // MARK: confirmação de exclusão
    func confirmTitle(count: Int, size: String) -> String {
        let items = count == 1
            ? s("1 item", "1 item", es: "1 elemento", fr: "1 élément", de: "1 Element", zh: "1 个项目", ko: "항목 1개")
            : s("\(count) itens", "\(count) items", es: "\(count) elementos", fr: "\(count) éléments", de: "\(count) Elemente", zh: "\(count) 个项目", ko: "항목 \(count)개")
        return s("Excluir \(items) (\(size))?", "Delete \(items) (\(size))?",
                 es: "¿Eliminar \(items) (\(size))?", fr: "Supprimer \(items) (\(size)) ?",
                 de: "\(items) (\(size)) löschen?", zh: "删除 \(items)（\(size)）？", ko: "\(items)(\(size))을(를) 삭제할까요?")
    }
    var moveToTrash: String { s("Mover pra Lixeira", "Move to Trash", es: "Mover a la Papelera", fr: "Placer dans la Corbeille", de: "In den Papierkorb", zh: "移到废纸篓", ko: "휴지통으로 이동") }
    var deleteForever: String { s("Excluir de vez", "Delete permanently", es: "Eliminar definitivamente", fr: "Supprimer définitivement", de: "Endgültig löschen", zh: "彻底删除", ko: "영구 삭제") }
    var permanentExplainer: String { s("Exclusão permanente: libera o espaço na hora, sem passar pela Lixeira. Não dá pra desfazer.", "Permanent delete: frees the space right away, skipping the Trash. Can't be undone.", es: "Eliminación permanente: libera el espacio al instante, sin pasar por la Papelera. No se puede deshacer.", fr: "Suppression définitive : libère l'espace immédiatement, sans passer par la Corbeille. Irréversible.", de: "Endgültiges Löschen: gibt den Speicher sofort frei, ohne Papierkorb. Kann nicht rückgängig gemacht werden.", zh: "彻底删除：立即释放空间，不经过废纸篓。无法撤销。", ko: "영구 삭제: 휴지통을 거치지 않고 즉시 공간을 확보합니다. 되돌릴 수 없습니다.") }
    var cloneButton: String { s("Liberar sem apagar (clone APFS)", "Free space without deleting (APFS clone)", es: "Liberar sin borrar (clon APFS)", fr: "Libérer sans supprimer (clone APFS)", de: "Ohne Löschen freigeben (APFS-Klon)", zh: "不删除即释放（APFS 克隆）", ko: "삭제 없이 확보(APFS 클론)") }
    var cloneExplainer: String { s("Os arquivos continuam onde estão, com o mesmo conteúdo. O macOS passa a guardar os dados uma vez só. Se você editar uma das cópias depois, ela volta a ocupar espaço próprio. Feche antes os apps que estejam com esses arquivos abertos.", "Files stay where they are, with the same content. macOS stores the data only once. If you later edit one of the copies, it takes up its own space again. Quit any apps that have these files open first.", es: "Los archivos siguen donde están, con el mismo contenido. macOS guarda los datos una sola vez. Si luego editas una copia, vuelve a ocupar su propio espacio.", fr: "Les fichiers restent en place, avec le même contenu. macOS ne stocke les données qu'une fois. Si vous modifiez une copie ensuite, elle reprend sa propre place.", de: "Die Dateien bleiben, wo sie sind, mit gleichem Inhalt. macOS speichert die Daten nur einmal. Bearbeitest du später eine Kopie, belegt sie wieder eigenen Platz.", zh: "文件保留原位、内容不变，macOS 只存一份数据。之后若编辑其中一个副本，它会重新占用自己的空间。", ko: "파일은 그대로 같은 내용으로 남고, macOS는 데이터를 한 번만 저장합니다. 나중에 복사본을 수정하면 다시 따로 공간을 차지합니다.") }
    func cloneResult(cloned: Int, notCloned: Int, freed: String) -> String { s("\(cloned) cópia(s) viraram clone, \(freed) liberados (medido no disco). \(notCloned) ficaram como estavam.", "\(cloned) copies became clones, \(freed) freed (measured on disk). \(notCloned) were left as they were.", es: "\(cloned) copia(s) pasaron a clon, \(freed) liberados (medido en disco). \(notCloned) quedaron como estaban.", fr: "\(cloned) copie(s) devenues clones, \(freed) libérés (mesuré sur le disque). \(notCloned) laissées telles quelles.", de: "\(cloned) Kopie(n) wurden zu Klonen, \(freed) frei (auf der Platte gemessen). \(notCloned) blieben unverändert.", zh: "\(cloned) 个副本已转为克隆，释放 \(freed)（按磁盘实测）。\(notCloned) 个保持原样。", ko: "복사본 \(cloned)개를 클론으로 바꿔 \(freed) 확보(디스크 실측). \(notCloned)개는 그대로 둠.") }
    var trashExplainer: String { s("Vai pra Lixeira: dá pra recuperar, mas o espaço só é liberado ao esvaziar a Lixeira.", "Goes to the Trash: recoverable, but the space is only freed when you empty the Trash.", es: "Va a la Papelera: recuperable, pero el espacio solo se libera al vaciarla.", fr: "Va dans la Corbeille : récupérable, mais l'espace n'est libéré qu'en vidant la Corbeille.", de: "Wandert in den Papierkorb: wiederherstellbar, aber der Speicher wird erst beim Leeren frei.", zh: "移到废纸篓：可恢复，但只有清空废纸篓后才会释放空间。", ko: "휴지통으로 이동: 복구할 수 있지만, 휴지통을 비워야 공간이 확보됩니다.") }
    var deletePermanentlyBtn: String { s("Excluir permanentemente", "Delete permanently", es: "Eliminar permanentemente", fr: "Supprimer définitivement", de: "Endgültig löschen", zh: "永久删除", ko: "영구 삭제") }
    var xcodeRunningNote: String { s("O Xcode está aberto — feche antes de limpar caches dele pra não atrapalhar um build em andamento.", "Xcode is running — quit it before cleaning its caches so you don't disrupt an ongoing build.", es: "Xcode está abierto — ciérralo antes de limpiar sus cachés para no interrumpir un build en curso.", fr: "Xcode est ouvert — quittez-le avant de nettoyer ses caches pour ne pas perturber un build en cours.", de: "Xcode läuft — beende es vor dem Bereinigen seiner Caches, um keinen laufenden Build zu stören.", zh: "Xcode 正在运行——清理其缓存前请先退出，以免影响正在进行的构建。", ko: "Xcode가 실행 중입니다 — 진행 중인 빌드를 방해하지 않도록 캐시를 정리하기 전에 종료하세요.") }

    // MARK: overlay de apoio / conquista
    func recovered(_ size: String) -> String { s("Você recuperou \(size)!", "You recovered \(size)!", es: "¡Recuperaste \(size)!", fr: "Vous avez récupéré \(size) !", de: "Du hast \(size) freigegeben!", zh: "你释放了 \(size)！", ko: "\(size)를 확보했습니다!") }
    func trashed(_ size: String) -> String { s("\(size) mandados pra Lixeira!", "\(size) moved to the Trash!", es: "¡\(size) enviados a la Papelera!", fr: "\(size) placés dans la Corbeille !", de: "\(size) in den Papierkorb verschoben!", zh: "已将 \(size) 移到废纸篓！", ko: "\(size)를 휴지통으로 옮겼습니다!") }
    var thanks: String { s("Obrigado! 💙", "Thank you! 💙", es: "¡Gracias! 💙", fr: "Merci ! 💙", de: "Danke! 💙", zh: "谢谢！💙", ko: "감사합니다! 💙") }
    var share: String { s("Compartilhar", "Share", es: "Compartir", fr: "Partager", de: "Teilen", zh: "分享", ko: "공유") }
    var donateAsk: String { s("\(AppInfo.name) é grátis. Se te ajudou, me paga um café (R$2) pra apoiar o projeto 💙", "\(AppInfo.name) is free. If it helped, buy me a coffee (R$2) to support the project 💙", es: "\(AppInfo.name) es gratis. Si te ayudó, invítame a un café para apoyar el proyecto 💙", fr: "\(AppInfo.name) est gratuit. S'il vous a aidé, offrez-moi un café pour soutenir le projet 💙", de: "\(AppInfo.name) ist kostenlos. Wenn es dir geholfen hat, spendier mir einen Kaffee, um das Projekt zu unterstützen 💙", zh: "\(AppInfo.name) 是免费的。如果它帮到了你，请我喝杯咖啡来支持这个项目吧 💙", ko: "\(AppInfo.name)은(는) 무료입니다. 도움이 되었다면 커피 한 잔(R$2)으로 프로젝트를 응원해 주세요 💙") }
    var pixCopied: String { s("Chave PIX copiada!", "PIX key copied!", es: "¡Clave PIX copiada!", fr: "Clé PIX copiée !", de: "PIX-Schlüssel kopiert!", zh: "PIX 密钥已复制！", ko: "PIX 키를 복사했습니다!") }
    var copyPix: String { s("Copiar chave PIX (R$2)", "Copy PIX key (R$2)", es: "Copiar clave PIX", fr: "Copier la clé PIX", de: "PIX-Schlüssel kopieren", zh: "复制 PIX 密钥", ko: "PIX 키 복사 (R$2)") }
    var alreadySupported: String { s("Já apoiei ❤️", "Already supported ❤️", es: "Ya aporté ❤️", fr: "J'ai déjà soutenu ❤️", de: "Schon unterstützt ❤️", zh: "已支持 ❤️", ko: "이미 후원함 ❤️") }
    func totalFreed(_ size: String) -> String { s("No total, o \(AppInfo.name) já liberou \(size) pra você", "In total, \(AppInfo.name) has freed \(size) for you", es: "En total, \(AppInfo.name) ya liberó \(size) para ti", fr: "Au total, \(AppInfo.name) a déjà libéré \(size) pour vous", de: "Insgesamt hat \(AppInfo.name) schon \(size) für dich freigegeben", zh: "\(AppInfo.name) 总共已为你释放了 \(size)", ko: "\(AppInfo.name)이(가) 지금까지 총 \(size)를 확보해 드렸습니다") }
    var notNow: String { s("Agora não", "Not now", es: "Ahora no", fr: "Pas maintenant", de: "Jetzt nicht", zh: "暂时不用", ko: "나중에") }

    // MARK: header
    var openInWindow: String { s("Abrir em janela", "Open in a window", es: "Abrir en ventana", fr: "Ouvrir dans une fenêtre", de: "In Fenster öffnen", zh: "在窗口中打开", ko: "창으로 열기") }
    func freeOfTotal(free: String, total: String) -> String { s("\(free) livre de \(total)", "\(free) free of \(total)", es: "\(free) libres de \(total)", fr: "\(free) libres sur \(total)", de: "\(free) von \(total) frei", zh: "可用 \(free) / 共 \(total)", ko: "\(total) 중 \(free) 사용 가능") }
    func quickCleanTitle(_ size: String) -> String { s("\(size) podem ser liberados com segurança", "\(size) can be freed safely", es: "Se pueden liberar \(size) de forma segura", fr: "\(size) peuvent être libérés sans risque", de: "\(size) können sicher freigegeben werden", zh: "可以安全释放 \(size)", ko: "\(size)를 안전하게 확보할 수 있음") }
    var quickCleanSub: String { s("Caches e builds que se recriam sozinhos quando forem necessários.", "Caches and builds that recreate themselves when needed.", es: "Cachés y builds que se recrean solos cuando hacen falta.", fr: "Caches et builds qui se recréent d'eux-mêmes au besoin.", de: "Caches und Builds, die bei Bedarf von selbst neu entstehen.", zh: "需要时会自动重新生成的缓存和构建产物。", ko: "필요할 때 스스로 다시 생성되는 캐시와 빌드.") }
    func quickCleanButton(_ size: String) -> String { s("Liberar \(size)", "Free \(size)", es: "Liberar \(size)", fr: "Libérer \(size)", de: "\(size) freigeben", zh: "释放 \(size)", ko: "\(size) 확보") }
    func quickCleanShowList(_ n: Int) -> String { s("Ver o que sai (\(n) itens)", "See what gets removed (\(n) items)", es: "Ver qué se elimina (\(n) elementos)", fr: "Voir ce qui part (\(n) éléments)", de: "Ansehen, was entfernt wird (\(n) Elemente)", zh: "查看将移除的内容（\(n) 项）", ko: "삭제될 항목 보기(\(n)개)") }
    var quickCleanHideList: String { s("Ocultar lista", "Hide list", es: "Ocultar lista", fr: "Masquer la liste", de: "Liste ausblenden", zh: "隐藏列表", ko: "목록 숨기기") }
    func reclaimable(_ size: String) -> String { s("Recuperável: \(size)", "Recoverable: \(size)", es: "Recuperable: \(size)", fr: "Récupérable : \(size)", de: "Freigebbar: \(size)", zh: "可回收：\(size)", ko: "회수 가능: \(size)") }

    // MARK: lista
    var scanning: String { s("Escaneando…", "Scanning…", es: "Escaneando…", fr: "Analyse…", de: "Scanne…", zh: "扫描中…", ko: "스캔 중…") }
    func scanProgress(done: Int, total: Int) -> String {
        s("Verificando… \(done) de \(total) etapas", "Checking… \(done) of \(total) steps",
          es: "Verificando… \(done) de \(total) pasos", fr: "Vérification… \(done) sur \(total) étapes",
          de: "Prüfe… \(done) von \(total) Schritten", zh: "检查中…已完成 \(done)/\(total) 步",
          ko: "확인 중… \(total)단계 중 \(done)단계 완료")
    }
    func cleaningProgress(done: Int, total: Int) -> String {
        s("Limpando… \(done)/\(total)", "Cleaning… \(done)/\(total)",
          es: "Limpiando… \(done)/\(total)", fr: "Nettoyage… \(done)/\(total)",
          de: "Aufräumen… \(done)/\(total)", zh: "清理中… \(done)/\(total)", ko: "정리 중… \(done)/\(total)")
    }
    var nothingFound: String { s("Nada relevante encontrado 🎉", "Nothing relevant found 🎉", es: "No se encontró nada relevante 🎉", fr: "Rien de pertinent trouvé 🎉", de: "Nichts Relevantes gefunden 🎉", zh: "没有发现可清理的内容 🎉", ko: "정리할 만한 항목이 없습니다 🎉") }
    var tierSafe: String { s("🟢 Seguro: regenera sozinho", "🟢 Safe: regenerates itself", es: "🟢 Seguro: se regenera solo", fr: "🟢 Sûr : se régénère tout seul", de: "🟢 Sicher: regeneriert sich selbst", zh: "🟢 安全：会自动重新生成", ko: "🟢 안전: 스스로 다시 생성됨") }
    var tierCaution: String { s("🟡 Cuidado: recria, mas custa", "🟡 Caution: rebuilds, but costs", es: "🟡 Cuidado: se recrea, pero cuesta", fr: "🟡 Attention : se recrée, mais ça coûte", de: "🟡 Vorsicht: wird neu erstellt, kostet aber", zh: "🟡 谨慎：可重建，但有代价", ko: "🟡 주의: 다시 만들어지지만 비용이 듦") }
    var tierInfo: String { s("🔵 Informativo: só pra você saber (o app não apaga)", "🔵 Info: just so you know (the app doesn't delete)", es: "🔵 Informativo: solo para que lo sepas (la app no borra)", fr: "🔵 Info : juste pour information (l'app ne supprime pas)", de: "🔵 Info: nur zur Kenntnis (die App löscht nichts)", zh: "🔵 信息：仅供参考（应用不会删除）", ko: "🔵 참고: 알려드릴 뿐입니다(앱이 삭제하지 않음)") }
    var revealInFinder: String { s("Revelar no Finder", "Reveal in Finder", es: "Mostrar en el Finder", fr: "Afficher dans le Finder", de: "Im Finder zeigen", zh: "在访达中显示", ko: "Finder(파인더)에서 표시") }
    var deleteOldSims: String { s("Apagar simuladores antigos", "Delete old simulators", es: "Borrar simuladores antiguos", fr: "Supprimer les anciens simulateurs", de: "Alte Simulatoren löschen", zh: "删除旧模拟器", ko: "오래된 시뮬레이터 삭제") }
    var deleteOldSimsConfirm: String { s("Apagar de vez? (irreversível)", "Delete for good? (irreversible)", es: "¿Borrar del todo? (irreversible)", fr: "Supprimer définitivement ?", de: "Endgültig löschen?", zh: "彻底删除？（不可恢复）", ko: "완전히 삭제할까요? (되돌릴 수 없음)") }
    var simNoneToDelete: String { s("Nenhum simulador indisponível pra apagar. O espaço aqui é de simuladores em uso — gerencie-os no Xcode.", "No unavailable simulators to delete. The space here is from simulators in use — manage them in Xcode.", es: "No hay simuladores no disponibles que borrar. El espacio aquí es de simuladores en uso — gestiónalos en Xcode.", fr: "Aucun simulateur indisponible à supprimer. L'espace ici vient de simulateurs utilisés — gérez-les dans Xcode.", de: "Keine nicht verfügbaren Simulatoren zum Löschen. Der Speicher hier stammt von genutzten Simulatoren — verwalte sie in Xcode.", zh: "没有可删除的不可用模拟器。这里的空间来自正在使用的模拟器——请在 Xcode 中管理。", ko: "삭제할 사용 불가 시뮬레이터가 없습니다. 여기 공간은 사용 중인 시뮬레이터의 것입니다 — Xcode에서 관리하세요.") }
    func simDeleted(_ count: Int) -> String {
        s("\(count) simulador(es) indisponível(is) apagado(s).", "Deleted \(count) unavailable simulator(s).",
          es: "Se borraron \(count) simulador(es) no disponible(s).", fr: "\(count) simulateur(s) indisponible(s) supprimé(s).",
          de: "\(count) nicht verfügbare(r) Simulator(en) gelöscht.", zh: "已删除 \(count) 个不可用模拟器。", ko: "사용 불가 시뮬레이터 \(count)개를 삭제했습니다.")
    }
    var showSimulators: String { s("Simuladores", "Simulators", es: "Simuladores", fr: "Simulateurs", de: "Simulatoren", zh: "模拟器", ko: "시뮬레이터") }
    func deleteSelectedSims(count: Int, size: String) -> String {
        s("Apagar \(count) selecionado(s) (\(size))", "Delete \(count) selected (\(size))",
          es: "Borrar \(count) seleccionado(s) (\(size))", fr: "Supprimer \(count) sélectionné(s) (\(size))",
          de: "\(count) ausgewählte löschen (\(size))", zh: "删除选中的 \(count) 个（\(size)）", ko: "선택한 \(count)개 삭제 (\(size))")
    }
    var deleteSelectedSimsConfirm: String { s("Apagar de vez? (irreversível)", "Delete for good? (irreversible)", es: "¿Borrar del todo? (irreversible)", fr: "Supprimer définitivement ?", de: "Endgültig löschen?", zh: "彻底删除？（不可恢复）", ko: "완전히 삭제할까요? (되돌릴 수 없음)") }
    func simsDeleted(_ count: Int) -> String {
        s("\(count) simulador(es) apagado(s).", "Deleted \(count) simulator(s).",
          es: "Se borraron \(count) simulador(es).", fr: "\(count) simulateur(s) supprimé(s).",
          de: "\(count) Simulator(en) gelöscht.", zh: "已删除 \(count) 个模拟器。", ko: "시뮬레이터 \(count)개를 삭제했습니다.")
    }

    // MARK: projetos parados (staleness)
    func staleProject(days: Int) -> String {
        let months = days / 30
        if months >= 2 {
            return s("Projeto parado há \(months) meses", "Project idle for \(months) months",
                     es: "Proyecto inactivo desde hace \(months) meses", fr: "Projet inactif depuis \(months) mois",
                     de: "Projekt seit \(months) Monaten inaktiv", zh: "项目已闲置 \(months) 个月", ko: "\(months)개월간 방치된 프로젝트")
        }
        return s("Projeto parado há \(days) dias", "Project idle for \(days) days",
                 es: "Proyecto inactivo desde hace \(days) días", fr: "Projet inactif depuis \(days) jours",
                 de: "Projekt seit \(days) Tagen inaktiv", zh: "项目已闲置 \(days) 天", ko: "\(days)일간 방치된 프로젝트")
    }
    var selectStale: String { s("Parados", "Stale", es: "Inactivos", fr: "Inactifs", de: "Inaktive", zh: "闲置项", ko: "방치됨") }
    var selectStaleHelp: String { s("Artifacts de projetos sem atividade (git/arquivos) há 90+ dias", "Artifacts from projects with no activity (git/files) in 90+ days", es: "Artefactos de proyectos sin actividad (git/archivos) desde hace 90+ días", fr: "Artefacts de projets sans activité (git/fichiers) depuis 90+ jours", de: "Artefakte von Projekten ohne Aktivität (Git/Dateien) seit 90+ Tagen", zh: "来自 90 天以上无活动（git/文件）项目的产物", ko: "90일 이상 활동(git/파일)이 없는 프로젝트의 산출물") }
    var unsavedWorkNote: String { s("Tem mudanças não commitadas ou não enviadas ao remoto", "Has uncommitted or unpushed changes", es: "Tiene cambios sin commit o sin push", fr: "Contient des modifications non commitées ou non poussées", de: "Hat nicht committete oder nicht gepushte Änderungen", zh: "有未提交或未推送的更改", ko: "커밋하지 않았거나 푸시하지 않은 변경 사항이 있음") }

    // MARK: footer
    var selectLabel: String { s("Selecionar:", "Select:", es: "Seleccionar:", fr: "Sélectionner :", de: "Auswählen:", zh: "选择：", ko: "선택:") }
    var selectSafe: String { s("Seguros", "Safe", es: "Seguros", fr: "Sûrs", de: "Sichere", zh: "安全项", ko: "안전") }
    var selectSafeHelp: String { s("Seleciona tudo do tier 🟢 seguro (regenera sozinho)", "Selects everything in the 🟢 safe tier (regenerates itself)", es: "Selecciona todo el nivel 🟢 seguro (se regenera solo)", fr: "Sélectionne tout le niveau 🟢 sûr (se régénère tout seul)", de: "Wählt alles der Stufe 🟢 sicher aus (regeneriert sich selbst)", zh: "选择所有 🟢 安全项（会自动重新生成）", ko: "🟢 안전 등급 항목을 모두 선택(스스로 다시 생성됨)") }
    var clearSelection: String { s("Limpar seleção", "Clear selection", es: "Limpiar selección", fr: "Effacer la sélection", de: "Auswahl aufheben", zh: "清除选择", ko: "선택 해제") }
    var delete: String { s("Excluir", "Delete", es: "Eliminar", fr: "Supprimer", de: "Löschen", zh: "删除", ko: "삭제") }
    func deleteWithSize(_ size: String) -> String { s("Excluir (\(size))", "Delete (\(size))", es: "Eliminar (\(size))", fr: "Supprimer (\(size))", de: "Löschen (\(size))", zh: "删除（\(size)）", ko: "삭제 (\(size))") }
    func updatedAt(_ time: String) -> String { s("Atualizado \(time)", "Updated \(time)", es: "Actualizado \(time)", fr: "Mis à jour à \(time)", de: "Aktualisiert \(time)", zh: "更新于 \(time)", ko: "업데이트: \(time)") }
    var notifyBelow: String { s("Avisar quando o disco livre cair abaixo de", "Warn when free disk drops below", es: "Avisar cuando el espacio libre baje de", fr: "Prévenir si l'espace libre passe sous", de: "Warnen bei freiem Speicher unter", zh: "当可用空间低于此值时提醒", ko: "여유 공간이 다음 값 아래로 떨어지면 알림") }
    var autoUpdateToggle: String { s("Buscar atualizações automaticamente", "Check for updates automatically", es: "Buscar actualizaciones automáticamente", fr: "Rechercher les mises à jour automatiquement", de: "Automatisch nach Updates suchen", zh: "自动检查更新", ko: "자동으로 업데이트 확인") }

    // MARK: auto-clean
    var autoCleanToggle: String { s("Limpar seguros automaticamente", "Auto-clean safe items", es: "Limpiar seguros automáticamente", fr: "Nettoyage auto des éléments sûrs", de: "Sichere automatisch bereinigen", zh: "自动清理安全项", ko: "안전 항목 자동 정리") }
    var autoCleanXcode: String { s("Ao fechar o Xcode", "When Xcode quits", es: "Al cerrar Xcode", fr: "À la fermeture de Xcode", de: "Beim Beenden von Xcode", zh: "退出 Xcode 时", ko: "Xcode 종료 시") }
    var autoCleanEndOfDay: String { s("No fim do dia", "At the end of the day", es: "Al final del día", fr: "En fin de journée", de: "Am Ende des Tages", zh: "在一天结束时", ko: "하루 끝에") }
    var autoCleanStartOfDay: String { s("No começo do dia", "At the start of the day", es: "Al comenzar el día", fr: "En début de journée", de: "Zu Beginn des Tages", zh: "在一天开始时", ko: "하루 시작에") }
    var autoCleanWeekly: String { s("Toda semana", "Every week", es: "Cada semana", fr: "Chaque semaine", de: "Jede Woche", zh: "每周", ko: "매주") }
    var autoCleanNote: String { s("Só itens 🟢 seguros, sempre pra Lixeira. Seu código-fonte nunca é tocado.", "Only 🟢 safe items, always to the Trash. Your source code is never touched.", es: "Solo elementos 🟢 seguros, siempre a la Papelera. Tu código fuente nunca se toca.", fr: "Uniquement les éléments 🟢 sûrs, toujours vers la Corbeille. Votre code source n'est jamais touché.", de: "Nur 🟢 sichere Elemente, immer in den Papierkorb. Dein Quellcode wird nie angetastet.", zh: "只清理 🟢 安全项，始终移到废纸篓。绝不触碰你的源代码。", ko: "🟢 안전 항목만, 항상 휴지통으로. 소스 코드는 절대 건드리지 않습니다.") }
    var autoCleanWhenLabel: String { s("Quando:", "When:", es: "Cuándo:", fr: "Quand :", de: "Wann:", zh: "时机：", ko: "시점:") }
    var autoCleanScopeLabel: String { s("O quê:", "What:", es: "Qué:", fr: "Quoi :", de: "Was:", zh: "范围：", ko: "대상:") }
    var autoCleanMinLabel: String { s("Mínimo:", "Minimum:", es: "Mínimo:", fr: "Minimum :", de: "Minimum:", zh: "下限：", ko: "최소:") }
    var autoCleanLowDisk: String { s("Quando o disco ficar baixo", "When disk runs low", es: "Cuando quede poco disco", fr: "Quand le disque est presque plein", de: "Wenn der Speicher knapp wird", zh: "磁盘空间不足时", ko: "디스크 공간이 부족할 때") }
    var autoCleanScopeCaches: String { s("Só caches de ferramentas", "Tool caches only", es: "Solo cachés de herramientas", fr: "Caches d'outils seulement", de: "Nur Tool-Caches", zh: "仅工具缓存", ko: "도구 캐시만") }
    var autoCleanScopeAll: String { s("Caches + projetos parados", "Caches + idle projects", es: "Cachés + proyectos inactivos", fr: "Caches + projets inactifs", de: "Caches + inaktive Projekte", zh: "缓存 + 闲置项目", ko: "캐시 + 방치된 프로젝트") }
    var autoCleanScopeMax: String { s("Tudo 🟢 (com DerivedData ativo)", "Everything 🟢 (incl. active DerivedData)", es: "Todo 🟢 (con DerivedData activo)", fr: "Tout 🟢 (avec DerivedData actif)", de: "Alles 🟢 (inkl. aktivem DerivedData)", zh: "全部 🟢（含活跃项目的 DerivedData）", ko: "🟢 전체(활성 DerivedData 포함)") }
    func autoCleanLast(date: String, size: String, count: Int) -> String {
        s("Última: \(date) — \(size) (\(count) itens)", "Last: \(date) — \(size) (\(count) items)",
          es: "Última: \(date) — \(size) (\(count) elementos)", fr: "Dernier : \(date) — \(size) (\(count) éléments)",
          de: "Zuletzt: \(date) — \(size) (\(count) Elemente)", zh: "上次：\(date) — \(size)（\(count) 个项目）", ko: "마지막: \(date) — \(size)(\(count)개 항목)")
    }
    var autoCleanNever: String { s("Ainda não limpou nada sozinho", "Hasn't cleaned anything on its own yet", es: "Aún no limpió nada por su cuenta", fr: "N'a encore rien nettoyé tout seul", de: "Hat noch nichts von selbst bereinigt", zh: "还没有自动清理过任何内容", ko: "아직 스스로 정리한 적이 없습니다") }
    var autoCleanNotifTitle: String { s("\(AppInfo.name): limpeza automática", "\(AppInfo.name): auto-clean", es: "\(AppInfo.name): limpieza automática", fr: "\(AppInfo.name) : nettoyage automatique", de: "\(AppInfo.name): automatische Bereinigung", zh: "\(AppInfo.name)：自动清理", ko: "\(AppInfo.name): 자동 정리") }
    func autoCleanNotifBody(size: String, count: Int) -> String {
        s("\(count) itens (\(size)) foram pra Lixeira.", "\(count) items (\(size)) went to the Trash.",
          es: "\(count) elementos (\(size)) fueron a la Papelera.", fr: "\(count) éléments (\(size)) placés dans la Corbeille.",
          de: "\(count) Elemente (\(size)) wurden in den Papierkorb verschoben.", zh: "已将 \(count) 个项目（\(size)）移到废纸篓。", ko: "항목 \(count)개(\(size))를 휴지통으로 옮겼습니다.")
    }
    var checkNow: String { s("Buscar agora", "Check now", es: "Buscar ahora", fr: "Vérifier maintenant", de: "Jetzt suchen", zh: "立即检查", ko: "지금 확인") }

    // MARK: oferta proativa de auto-clean
    func autoOfferTitle(count: Int) -> String {
        s("Você já limpou \(count) vezes 🧹", "You've cleaned up \(count) times 🧹",
          es: "Ya limpiaste \(count) veces 🧹", fr: "Vous avez nettoyé \(count) fois 🧹",
          de: "Du hast schon \(count)-mal aufgeräumt 🧹", zh: "你已经手动清理了 \(count) 次 🧹", ko: "지금까지 \(count)번 정리했습니다 🧹")
    }
    var autoOfferBody: String { s("Quer que o \(AppInfo.name) faça essa faxina sozinho, no fim de cada dia? Só caches 🟢 seguros, sempre pra Lixeira. Você desliga quando quiser.", "Want \(AppInfo.name) to do this cleanup on its own, at the end of each day? Only 🟢 safe caches, always to the Trash. Turn it off whenever you like.", es: "¿Quieres que \(AppInfo.name) haga esta limpieza solo, al final de cada día? Solo cachés 🟢 seguros, siempre a la Papelera. Lo apagas cuando quieras.", fr: "Vous voulez que \(AppInfo.name) fasse ce nettoyage tout seul, en fin de journée ? Uniquement les caches 🟢 sûrs, toujours vers la Corbeille. Désactivable à tout moment.", de: "Soll \(AppInfo.name) das am Ende jedes Tages von selbst erledigen? Nur 🟢 sichere Caches, immer in den Papierkorb. Jederzeit abschaltbar.", zh: "要不要让 \(AppInfo.name) 在每天结束时自动完成这项清理？只清理 🟢 安全缓存，始终进废纸篓。随时可关闭。", ko: "\(AppInfo.name)이(가) 매일 하루 끝에 이 정리를 알아서 해드릴까요? 🟢 안전 캐시만, 항상 휴지통으로. 언제든 끌 수 있습니다.") }
    var autoOfferYes: String { s("Sim, cuida disso pra mim", "Yes, handle it for me", es: "Sí, encárgate por mí", fr: "Oui, occupe-t'en pour moi", de: "Ja, übernimm das für mich", zh: "好，帮我自动处理", ko: "네, 알아서 처리해 주세요") }
    var openAtLogin: String { s("Abrir no login", "Open at login", es: "Abrir al iniciar sesión", fr: "Ouvrir à la connexion", de: "Beim Anmelden öffnen", zh: "登录时打开", ko: "로그인 시 열기") }
    var supportCta: String { s("Apoiar ☕", "Support ☕", es: "Apoyar ☕", fr: "Soutenir ☕", de: "Unterstützen ☕", zh: "支持 ☕", ko: "후원 ☕") }
    var languageLabel: String { s("Idioma", "Language", es: "Idioma", fr: "Langue", de: "Sprache", zh: "语言", ko: "언어") }
    var langSystem: String { s("Sistema", "System", es: "Sistema", fr: "Système", de: "System", zh: "跟随系统", ko: "시스템") }

    // MARK: feedback
    var feedbackCta: String { s("Fala com o dev", "Talk to the dev", es: "Habla con el dev", fr: "Parle au dev", de: "Schreib dem Dev", zh: "找开发者聊聊", ko: "개발자에게 말하기") }
    var feedbackTitle: String { s("Fala com o dev", "Talk to the dev", es: "Habla con el dev", fr: "Parle au dev", de: "Schreib dem Dev", zh: "找开发者聊聊", ko: "개발자에게 말하기") }
    var feedbackSubtitle: String { s("Bug, ideia ou sugestão — vai direto pro criador do app.", "Bug, idea or suggestion — goes straight to the app's creator.", es: "Bug, idea o sugerencia — va directo al creador de la app.", fr: "Bug, idée ou suggestion — envoyé directement au créateur de l'app.", de: "Bug, Idee oder Vorschlag — geht direkt an den Entwickler der App.", zh: "Bug、想法或建议——直接发送给应用的开发者。", ko: "버그, 아이디어, 제안 — 앱 제작자에게 바로 전달됩니다.") }
    var feedbackTypeBug: String { s("Bug", "Bug", es: "Fallo", fr: "Bug", de: "Fehler", zh: "问题", ko: "버그") }
    var feedbackTypeIdea: String { s("Ideia", "Idea", es: "Idea", fr: "Idée", de: "Idee", zh: "想法", ko: "아이디어") }
    var feedbackTypeOther: String { s("Outro", "Other", es: "Otro", fr: "Autre", de: "Sonstiges", zh: "其他", ko: "기타") }
    var feedbackContactPlaceholder: String { s("Email pra resposta (opcional)", "Email for a reply (optional)", es: "Email para respuesta (opcional)", fr: "E-mail pour une réponse (facultatif)", de: "E-Mail für Antwort (optional)", zh: "回复邮箱（选填）", ko: "답장 받을 이메일(선택)") }
    var feedbackSend: String { s("Enviar", "Send", es: "Enviar", fr: "Envoyer", de: "Senden", zh: "发送", ko: "보내기") }
    var feedbackSending: String { s("Enviando…", "Sending…", es: "Enviando…", fr: "Envoi…", de: "Wird gesendet…", zh: "发送中…", ko: "보내는 중…") }
    var feedbackThanks: String { s("Recebido! Obrigado 💙", "Received! Thank you 💙", es: "¡Recibido! Gracias 💙", fr: "Bien reçu ! Merci 💙", de: "Angekommen! Danke 💙", zh: "已收到！谢谢 💙", ko: "접수되었습니다! 감사합니다 💙") }
    var feedbackError: String { s("Não deu pra enviar. Confere a internet e tenta de novo?", "Couldn't send. Check your connection and try again?", es: "No se pudo enviar. Revisa tu conexión e inténtalo de nuevo.", fr: "Échec de l'envoi. Vérifiez votre connexion et réessayez.", de: "Senden fehlgeschlagen. Verbindung prüfen und erneut versuchen?", zh: "发送失败。请检查网络后重试。", ko: "보내지 못했습니다. 인터넷 연결을 확인하고 다시 시도해 주세요.") }
    var feedbackPrivacyNote: String { s("Enviado junto: versão do app e do macOS. Nada mais.", "Sent along: app and macOS version. Nothing else.", es: "Se envía junto: versión de la app y de macOS. Nada más.", fr: "Envoyé avec : version de l'app et de macOS. Rien d'autre.", de: "Mitgesendet: App- und macOS-Version. Sonst nichts.", zh: "随同发送：应用和 macOS 版本，仅此而已。", ko: "함께 전송됨: 앱 및 macOS 버전. 그 외에는 없습니다.") }

    // MARK: card de compartilhamento
    var shareCardVerb: String { s("Recuperei", "Recovered", es: "Recuperé", fr: "J'ai récupéré", de: "Ich habe", zh: "我释放了", ko: "확보함") }
    var shareCardTail: String { s("de espaço no meu Mac com o Harbofly 🗑️", "of space on my Mac with Harbofly 🗑️", es: "de espacio en mi Mac con Harbofly 🗑️", fr: "d'espace sur mon Mac avec Harbofly 🗑️", de: "auf meinem Mac freigegeben — mit Harbofly 🗑️", zh: "的 Mac 磁盘空间 — 用 Harbofly 🗑️", ko: "의 Mac 저장 공간 — Harbofly로 🗑️") }
    func shareText(_ size: String) -> String {
        s("Recuperei \(size) de espaço no meu Mac com o Harbofly 🗑️ https://harbofly.app",
          "Recovered \(size) of space on my Mac with Harbofly 🗑️ https://harbofly.app",
          es: "Recuperé \(size) de espacio en mi Mac con Harbofly 🗑️ https://harbofly.app",
          fr: "J'ai récupéré \(size) d'espace sur mon Mac avec Harbofly 🗑️ https://harbofly.app",
          de: "Ich habe mit Harbofly \(size) Speicherplatz auf meinem Mac freigegeben 🗑️ https://harbofly.app",
          zh: "我用 Harbofly 释放了 \(size) 的 Mac 磁盘空间 🗑️ https://harbofly.app", ko: "Harbofly로 내 Mac에서 \(size)의 공간을 확보했어요 🗑️ https://harbofly.app")
    }

    // MARK: histórico / recap
    var paneStats: String { s("Histórico", "History", es: "Historial", fr: "Historique", de: "Verlauf", zh: "历史", ko: "기록") }
    var paneStartup: String { s("Início", "Startup", es: "Inicio", fr: "Démarrage", de: "Start", zh: "启动", ko: "시작") }
    var startupIntro: String { s("O que abre sozinho no seu login e em segundo plano (Docker, updaters, agentes…). Desativar tira do próximo login — não apaga, dá pra reativar.", "What launches on its own at login and in the background (Docker, updaters, agents…). Disabling removes it from the next login — it isn't deleted, you can re-enable it.", es: "Lo que se abre solo al iniciar sesión y en segundo plano (Docker, actualizadores, agentes…). Desactivar lo quita del próximo inicio — no lo borra, puedes reactivarlo.", fr: "Ce qui se lance seul à l'ouverture de session et en arrière-plan (Docker, updaters, agents…). Désactiver l'enlève du prochain démarrage — ce n'est pas supprimé, réactivable.", de: "Was beim Login und im Hintergrund von selbst startet (Docker, Updater, Agenten…). Deaktivieren nimmt es vom nächsten Login — nicht gelöscht, reaktivierbar.", zh: "登录时和后台自动启动的项目（Docker、更新程序、代理…）。停用会从下次登录移除——不会删除，可重新启用。", ko: "로그인 시와 백그라운드에서 자동 실행되는 항목(Docker, 업데이터, 에이전트…). 비활성화하면 다음 로그인에서 제외 — 삭제가 아니라 다시 켤 수 있습니다.") }
    var startupScan: String { s("Ver itens de inicialização", "Scan startup items", es: "Ver ítems de inicio", fr: "Analyser le démarrage", de: "Startobjekte scannen", zh: "扫描启动项", ko: "시작 항목 검사") }
    var startupUserGroup: String { s("Abrem no seu login", "Open at your login", es: "Se abren en tu inicio", fr: "S'ouvrent à votre session", de: "Öffnen bei deinem Login", zh: "在你登录时启动", ko: "로그인 시 실행") }
    var startupSystemGroup: String { s("Do sistema (só leitura)", "System (read-only)", es: "Del sistema (solo lectura)", fr: "Système (lecture seule)", de: "System (schreibgeschützt)", zh: "系统（只读）", ko: "시스템 (읽기 전용)") }
    var startupDisabled: String { s("Desativado", "Disabled", es: "Desactivado", fr: "Désactivé", de: "Deaktiviert", zh: "已停用", ko: "비활성화됨") }
    var statsEmpty: String { s("Nada por aqui ainda. Faça sua primeira limpeza e volte pra ver suas estatísticas 📊", "Nothing here yet. Run your first cleanup and come back for your stats 📊", es: "Aún no hay nada. Haz tu primera limpieza y vuelve para ver tus estadísticas 📊", fr: "Rien ici pour l'instant. Lancez votre premier nettoyage et revenez voir vos statistiques 📊", de: "Noch nichts hier. Räume zum ersten Mal auf und schau dann wieder vorbei 📊", zh: "这里还没有内容。先清理一次，再回来查看你的统计数据 📊", ko: "아직 아무것도 없습니다. 첫 정리를 하고 다시 와서 통계를 확인하세요 📊") }
    func statsRecoveredSince(_ date: String) -> String { s("recuperados desde \(date)", "recovered since \(date)", es: "recuperados desde \(date)", fr: "récupérés depuis le \(date)", de: "freigegeben seit \(date)", zh: "自 \(date) 起已释放", ko: "\(date)부터 확보함") }
    var statsRecoveredSoFar: String { s("recuperados até hoje", "recovered so far", es: "recuperados hasta hoy", fr: "récupérés à ce jour", de: "bisher freigegeben", zh: "累计已释放", ko: "지금까지 확보함") }
    func moneyLine(_ usd: String) -> String { s("💸 ≈ \(usd) em upgrades de SSD da Apple que você não precisou comprar", "💸 ≈ \(usd) worth of Apple SSD upgrades you didn't have to buy", es: "💸 ≈ \(usd) en ampliaciones de SSD de Apple que no tuviste que comprar", fr: "💸 ≈ \(usd) de stockage SSD Apple que vous n'avez pas eu à acheter", de: "💸 ≈ \(usd) an Apple-SSD-Upgrades, die du nicht kaufen musstest", zh: "💸 ≈ 帮你省下了相当于 \(usd) 的 Apple SSD 升级费用", ko: "💸 ≈ 사지 않아도 된 Apple SSD 업그레이드 \(usd)어치") }
    func moneyFootnoteDated(_ price: String, _ month: String) -> String { s("No preço de tabela da Apple (\(month)): \(price) por 512 GB de upgrade.", "At Apple's list price (\(month)): \(price) per 512 GB upgrade.", es: "Al precio oficial de Apple (\(month)): \(price) por cada 512 GB de ampliación.", fr: "Au tarif officiel d'Apple (\(month)) : \(price) par palier de 512 Go.", de: "Zum offiziellen Apple-Preis (\(month)): \(price) pro 512-GB-Upgrade.", zh: "按 Apple 官方价格（\(month)）：每 512 GB 升级 \(price)。", ko: "Apple 정가 기준(\(month)): 512 GB 업그레이드당 \(price).") }
    func moneyFootnote(_ price: String) -> String { s("No preço de tabela da Apple: \(price) por 512 GB de upgrade.", "At Apple's list price: \(price) per 512 GB upgrade.", es: "Al precio oficial de Apple: \(price) por cada 512 GB de ampliación.", fr: "Au tarif officiel d'Apple : \(price) par palier de 512 Go.", de: "Zum offiziellen Apple-Preis: \(price) pro 512-GB-Upgrade.", zh: "按 Apple 官方价格：每 512 GB 升级 \(price)。", ko: "Apple 정가 기준: 512 GB 업그레이드당 \(price).") }
    func eqMovies(_ n: Int) -> String { s("🎬 Dá \(n) filmes em 4K", "🎬 That's \(n) 4K movies", es: "🎬 Equivale a \(n) películas en 4K", fr: "🎬 Soit \(n) films en 4K", de: "🎬 Das sind \(n) 4K-Filme", zh: "🎬 约等于 \(n) 部 4K 电影", ko: "🎬 4K 영화 \(n)편 분량") }
    func eqPhotos(_ n: String) -> String { s("📸 Dá \(n) fotos", "📸 That's \(n) photos", es: "📸 Equivale a \(n) fotos", fr: "📸 Soit \(n) photos", de: "📸 Das sind \(n) Fotos", zh: "📸 约等于 \(n) 张照片", ko: "📸 사진 \(n)장 분량") }
    var statsCleans: String { s("Limpezas", "Cleanups", es: "Limpiezas", fr: "Nettoyages", de: "Bereinigungen", zh: "清理次数", ko: "정리 횟수") }
    var statsBiggest: String { s("Maior limpeza", "Biggest cleanup", es: "Mayor limpieza", fr: "Plus gros nettoyage", de: "Größte Bereinigung", zh: "最大一次清理", ko: "최대 정리") }
    var statsLast30d: String { s("Últimos 30 dias", "Last 30 days", es: "Últimos 30 días", fr: "30 derniers jours", de: "Letzte 30 Tage", zh: "最近 30 天", ko: "최근 30일") }
    var statsTopVillain: String { s("Maior vilão", "Top offender", es: "Mayor culpable", fr: "Principal coupable", de: "Größter Übeltäter", zh: "头号元凶", ko: "최대 유발 항목") }
    var statsChartTitle: String { s("Últimas 12 semanas", "Last 12 weeks", es: "Últimas 12 semanas", fr: "12 dernières semaines", de: "Letzte 12 Wochen", zh: "最近 12 周", ko: "최근 12주") }
    var shareRecap: String { s("Compartilhar recap", "Share recap", es: "Compartir resumen", fr: "Partager le récap", de: "Recap teilen", zh: "分享战绩", ko: "요약 공유") }
    func recapMoneyShort(_ usd: String) -> String { s("≈ \(usd) em SSD da Apple 💸", "≈ \(usd) in Apple SSD 💸", es: "≈ \(usd) en SSD de Apple 💸", fr: "≈ \(usd) de SSD Apple 💸", de: "≈ \(usd) an Apple-SSD 💸", zh: "≈ 省下 \(usd) 的 Apple SSD 💸", ko: "≈ Apple SSD \(usd)어치 💸") }
    func recapCardFooter(count: Int, villain: String) -> String {
        let cleans = count == 1
            ? s("1 limpeza", "1 cleanup", es: "1 limpieza", fr: "1 nettoyage", de: "1 Bereinigung", zh: "1 次清理", ko: "정리 1회")
            : s("\(count) limpezas", "\(count) cleanups", es: "\(count) limpiezas", fr: "\(count) nettoyages", de: "\(count) Bereinigungen", zh: "\(count) 次清理", ko: "정리 \(count)회")
        if villain.isEmpty { return cleans }
        return s("\(cleans) · maior vilão: \(villain)", "\(cleans) · top offender: \(villain)",
                 es: "\(cleans) · mayor culpable: \(villain)", fr: "\(cleans) · principal coupable : \(villain)",
                 de: "\(cleans) · größter Übeltäter: \(villain)", zh: "\(cleans) · 头号元凶：\(villain)", ko: "\(cleans) · 최대 유발 항목: \(villain)")
    }
    func recapShareText(size: String, usd: String) -> String {
        s("O Harbofly já recuperou \(size) no meu Mac — ≈ \(usd) que a Apple cobraria em SSD 💸 https://harbofly.app",
          "Harbofly has recovered \(size) on my Mac — ≈ \(usd) Apple would charge for that SSD 💸 https://harbofly.app",
          es: "Harbofly ya recuperó \(size) en mi Mac — ≈ \(usd) que Apple cobraría por ese SSD 💸 https://harbofly.app",
          fr: "Harbofly a déjà récupéré \(size) sur mon Mac — ≈ \(usd) qu'Apple facturerait pour ce SSD 💸 https://harbofly.app",
          de: "Harbofly hat auf meinem Mac schon \(size) freigegeben — ≈ \(usd), die Apple für diese SSD verlangen würde 💸 https://harbofly.app",
          zh: "Harbofly 已在我的 Mac 上释放了 \(size)——约等于 Apple 会收取的 \(usd) SSD 费用 💸 https://harbofly.app", ko: "Harbofly가 내 Mac에서 \(size)를 확보했어요 — Apple이 그 SSD에 매길 \(usd) 상당 💸 https://harbofly.app")
    }

    // MARK: resumo do ano
    /// Locale do idioma da UI (nomes de mês e dia da semana no resumo do ano).
    var locale: Locale {
        switch lang {
        case .pt: return Locale(identifier: "pt_BR")
        case .en: return Locale(identifier: "en_US")
        case .es: return Locale(identifier: "es")
        case .fr: return Locale(identifier: "fr")
        case .de: return Locale(identifier: "de")
        case .zh: return Locale(identifier: "zh_Hans")
        case .ko: return Locale(identifier: "ko")
        }
    }
    func recapTitle(_ year: Int) -> String { s("Seu \(year) no Harbofly", "Your \(year) on Harbofly", es: "Tu \(year) en Harbofly", fr: "Votre \(year) avec Harbofly", de: "Dein \(year) mit Harbofly", zh: "你的 \(year) Harbofly 年度回顾", ko: "Harbofly와 함께한 \(year)") }
    func recapReady(_ year: Int) -> String { s("Seu \(year) no Harbofly está pronto", "Your \(year) on Harbofly is ready", es: "Tu \(year) en Harbofly está listo", fr: "Votre \(year) avec Harbofly est prêt", de: "Dein \(year) mit Harbofly ist fertig", zh: "你的 \(year) Harbofly 年度回顾已生成", ko: "Harbofly와 함께한 \(year) 요약이 준비됐어요") }
    var recapOpen: String { s("Ver", "View", es: "Ver", fr: "Voir", de: "Ansehen", zh: "查看", ko: "보기") }
    var recapNext: String { s("Próximo", "Next", es: "Siguiente", fr: "Suivant", de: "Weiter", zh: "下一页", ko: "다음") }
    var recapBack: String { s("Voltar", "Back", es: "Atrás", fr: "Retour", de: "Zurück", zh: "上一页", ko: "이전") }
    var recapFreed: String { s("liberados no seu Mac este ano", "freed on your Mac this year", es: "liberados en tu Mac este año", fr: "libérés sur votre Mac cette année", de: "dieses Jahr auf deinem Mac freigegeben", zh: "今年在你的 Mac 上释放", ko: "올해 Mac에서 확보한 공간") }
    func recapHistoryStarts(_ date: String) -> String { s("Seu histórico começa em \(date).", "Your history starts on \(date).", es: "Tu historial empieza el \(date).", fr: "Votre historique commence le \(date).", de: "Dein Verlauf beginnt am \(date).", zh: "你的记录从 \(date) 开始。", ko: "기록은 \(date)부터 시작돼요.") }
    var recapRhythmTitle: String { s("Seu ritmo", "Your rhythm", es: "Tu ritmo", fr: "Votre rythme", de: "Dein Rhythmus", zh: "你的节奏", ko: "나의 리듬") }
    func recapRhythm(count: Int, days: Int) -> String { s("\(count) limpezas em \(days) dias diferentes", "\(count) cleanups on \(days) different days", es: "\(count) limpiezas en \(days) días distintos", fr: "\(count) nettoyages sur \(days) jours différents", de: "\(count) Bereinigungen an \(days) verschiedenen Tagen", zh: "\(days) 天里清理了 \(count) 次", ko: "\(days)일 동안 \(count)번 정리") }
    func recapTopMonth(_ month: String) -> String { s("Mês mais forte: \(month)", "Biggest month: \(month)", es: "Mes más fuerte: \(month)", fr: "Mois record : \(month)", de: "Stärkster Monat: \(month)", zh: "清理最多的月份：\(month)", ko: "가장 많이 정리한 달: \(month)") }
    func recapBiggestOn(_ date: String) -> String { s("em \(date)", "on \(date)", es: "el \(date)", fr: "le \(date)", de: "am \(date)", zh: "于 \(date)", ko: "\(date)") }
    var recapVillainTitle: String { s("Maior vilão do ano", "Top offender of the year", es: "Mayor culpable del año", fr: "Principal coupable de l'année", de: "Größter Übeltäter des Jahres", zh: "年度头号元凶", ko: "올해 최대 유발 항목") }
    var recapWhenTitle: String { s("Quando você usa o Harbofly", "When you use Harbofly", es: "Cuándo usas Harbofly", fr: "Quand vous utilisez Harbofly", de: "Wann du Harbofly nutzt", zh: "你什么时候用 Harbofly", ko: "Harbofly를 쓰는 때") }
    func recapBucket(_ b: YearRecap.HourBucket) -> String {
        switch b {
        case .morning: return s("de manhã", "in the morning", es: "por la mañana", fr: "le matin", de: "morgens", zh: "上午", ko: "오전에")
        case .afternoon: return s("à tarde", "in the afternoon", es: "por la tarde", fr: "l'après-midi", de: "nachmittags", zh: "下午", ko: "오후에")
        case .evening: return s("à noite", "in the evening", es: "por la noche", fr: "le soir", de: "abends", zh: "晚上", ko: "저녁에")
        case .night: return s("de madrugada", "late at night", es: "de madrugada", fr: "tard dans la nuit", de: "spät in der Nacht", zh: "深夜", ko: "늦은 밤에")
        }
    }
    var recapAutoTitle: String { s("A limpeza automática trabalhou por você", "Auto-clean worked for you", es: "La limpieza automática trabajó por ti", fr: "Le nettoyage auto a travaillé pour vous", de: "Die Auto-Bereinigung hat für dich gearbeitet", zh: "自动清理替你干活", ko: "자동 정리가 대신 일했어요") }
    func recapAuto(count: Int, size: String) -> String { s("\(count) vezes, \(size) sem você clicar", "\(count) times, \(size) without a click", es: "\(count) veces, \(size) sin un clic", fr: "\(count) fois, \(size) sans un clic", de: "\(count)-mal, \(size) ohne einen Klick", zh: "\(count) 次，\(size)，无需点击", ko: "\(count)번, 클릭 없이 \(size)") }
    var recapProfileTitle: String { s("Seu perfil", "Your profile", es: "Tu perfil", fr: "Votre profil", de: "Dein Profil", zh: "你的类型", ko: "나의 유형") }
    func recapProfile(_ p: YearRecap.Profile) -> String {
        switch p {
        case .apple: return s("Dev Apple: Xcode e simuladores dominaram seu disco", "Apple dev: Xcode and simulators ruled your disk", es: "Dev Apple: Xcode y los simuladores dominaron tu disco", fr: "Dev Apple : Xcode et les simulateurs ont dominé votre disque", de: "Apple-Dev: Xcode und Simulatoren beherrschten deine Platte", zh: "Apple 开发者：Xcode 和模拟器占满了你的磁盘", ko: "Apple 개발자: Xcode와 시뮬레이터가 디스크를 차지했어요")
        case .web: return s("Dev web: node_modules e pacotes JS dominaram seu disco", "Web dev: node_modules and JS packages ruled your disk", es: "Dev web: node_modules y los paquetes JS dominaron tu disco", fr: "Dev web : node_modules et les paquets JS ont dominé votre disque", de: "Web-Dev: node_modules und JS-Pakete beherrschten deine Platte", zh: "Web 开发者：node_modules 和 JS 包占满了你的磁盘", ko: "웹 개발자: node_modules와 JS 패키지가 디스크를 차지했어요")
        case .ai: return s("Dev de IA: agentes e modelos dominaram seu disco", "AI dev: agents and models ruled your disk", es: "Dev de IA: agentes y modelos dominaron tu disco", fr: "Dev IA : agents et modèles ont dominé votre disque", de: "KI-Dev: Agenten und Modelle beherrschten deine Platte", zh: "AI 开发者：智能体和模型占满了你的磁盘", ko: "AI 개발자: 에이전트와 모델이 디스크를 차지했어요")
        case .general: return s("Dev generalista: um pouco de tudo no seu disco", "Generalist dev: a bit of everything on your disk", es: "Dev generalista: un poco de todo en tu disco", fr: "Dev polyvalent : un peu de tout sur votre disque", de: "Generalist: von allem etwas auf deiner Platte", zh: "全栈开发者：磁盘里什么都有一点", ko: "제너럴리스트: 디스크에 조금씩 다 있어요")
        }
    }
    var recapShareMine: String { s("Compartilhar meu ano", "Share my year", es: "Compartir mi año", fr: "Partager mon année", de: "Mein Jahr teilen", zh: "分享我的年度回顾", ko: "나의 한 해 공유") }
    func recapYearShareText(year: Int, size: String) -> String {
        s("Meu \(year) no Harbofly: \(size) liberados no Mac 🗑️ https://harbofly.app",
          "My \(year) on Harbofly: \(size) freed on my Mac 🗑️ https://harbofly.app",
          es: "Mi \(year) en Harbofly: \(size) liberados en mi Mac 🗑️ https://harbofly.app",
          fr: "Mon \(year) avec Harbofly : \(size) libérés sur mon Mac 🗑️ https://harbofly.app",
          de: "Mein \(year) mit Harbofly: \(size) auf meinem Mac freigegeben 🗑️ https://harbofly.app",
          zh: "我的 \(year) Harbofly：在 Mac 上释放了 \(size) 🗑️ https://harbofly.app",
          ko: "Harbofly와 함께한 나의 \(year): Mac에서 \(size) 확보 🗑️ https://harbofly.app")
    }

    // MARK: em execução (sobras de dev)
    var paneProcesses: String { s("Em execução", "Running", es: "En ejecución", fr: "En cours", de: "Laufend", zh: "运行中", ko: "실행 중") }
    var procIntro: String { s("Processos de dev que ficaram rodando: servidores cujo terminal já fechou, sessões de agente esquecidas, daemons de build e simuladores ligados. Encerrar pede para o processo sair normalmente.", "Dev processes left running: servers whose terminal already closed, forgotten agent sessions, build daemons and booted simulators. Stopping asks the process to quit normally.", es: "Procesos de desarrollo que siguen corriendo: servidores cuya terminal ya se cerró, sesiones de agentes olvidadas, daemons de build y simuladores encendidos. Detener le pide al proceso que salga normalmente.", fr: "Processus de dev restés actifs : serveurs dont le terminal est fermé, sessions d'agent oubliées, daemons de build et simulateurs allumés. Arrêter demande au processus de quitter normalement.", de: "Dev-Prozesse, die weiterlaufen: Server, deren Terminal schon zu ist, vergessene Agent-Sitzungen, Build-Daemons und laufende Simulatoren. Beenden bittet den Prozess, sich normal zu schließen.", zh: "仍在运行的开发进程：终端已关闭的服务器、被遗忘的智能体会话、构建守护进程和已启动的模拟器。停止会请求进程正常退出。", ko: "계속 실행 중인 개발 프로세스: 터미널이 이미 닫힌 서버, 잊힌 에이전트 세션, 빌드 데몬, 켜진 시뮬레이터. 중지는 프로세스에 정상 종료를 요청합니다.") }
    var procNothing: String { s("Nenhuma sobra de dev rodando 🎉", "No leftover dev processes running 🎉", es: "No hay procesos de desarrollo sobrantes 🎉", fr: "Aucun processus de dev oublié 🎉", de: "Keine übrig gebliebenen Dev-Prozesse 🎉", zh: "没有残留的开发进程 🎉", ko: "남아 있는 개발 프로세스가 없어요 🎉") }
    var procSafeGroup: String { s("Órfãos: ninguém mais controla", "Orphans: nothing controls them anymore", es: "Huérfanos: ya nadie los controla", fr: "Orphelins : plus rien ne les contrôle", de: "Verwaist: nichts steuert sie mehr", zh: "孤儿进程：已无人控制", ko: "고아 프로세스: 더 이상 제어하는 곳 없음") }
    var procCautionGroup: String { s("Podem estar em uso", "Might be in use", es: "Pueden estar en uso", fr: "Peut-être en cours d'utilisation", de: "Möglicherweise in Benutzung", zh: "可能正在使用", ko: "사용 중일 수 있음") }
    var procStop: String { s("Encerrar", "Stop", es: "Detener", fr: "Arrêter", de: "Beenden", zh: "停止", ko: "중지") }
    var procShutdown: String { s("Desligar", "Shut down", es: "Apagar", fr: "Éteindre", de: "Herunterfahren", zh: "关闭", ko: "종료") }
    var procForce: String { s("Forçar", "Force quit", es: "Forzar", fr: "Forcer", de: "Erzwingen", zh: "强制退出", ko: "강제 종료") }
    func procStopAllSafe(_ n: Int) -> String { s("Encerrar os \(n) órfãos", "Stop all \(n) orphans", es: "Detener los \(n) huérfanos", fr: "Arrêter les \(n) orphelins", de: "Alle \(n) verwaisten beenden", zh: "停止全部 \(n) 个孤儿进程", ko: "고아 프로세스 \(n)개 모두 중지") }
    func procAge(_ t: String) -> String { s("há \(t)", "for \(t)", es: "hace \(t)", fr: "depuis \(t)", de: "seit \(t)", zh: "已运行 \(t)", ko: "\(t)째") }
    func procKind(_ k: DevProcesses.Kind) -> String {
        switch k {
        case .orphanServer: return s("servidor sem terminal", "server without a terminal", es: "servidor sin terminal", fr: "serveur sans terminal", de: "Server ohne Terminal", zh: "无终端的服务器", ko: "터미널 없는 서버")
        case .orphanAgentHelper: return s("MCP sem agente", "MCP without an agent", es: "MCP sin agente", fr: "MCP sans agent", de: "MCP ohne Agent", zh: "无智能体的 MCP", ko: "에이전트 없는 MCP")
        case .agentSession: return s("sessão de agente", "agent session", es: "sesión de agente", fr: "session d'agent", de: "Agent-Sitzung", zh: "智能体会话", ko: "에이전트 세션")
        case .buildDaemon: return s("daemon de build", "build daemon", es: "daemon de build", fr: "daemon de build", de: "Build-Daemon", zh: "构建守护进程", ko: "빌드 데몬")
        case .simulator: return s("simulador ligado", "booted simulator", es: "simulador encendido", fr: "simulateur allumé", de: "laufender Simulator", zh: "已启动的模拟器", ko: "켜진 시뮬레이터")
        }
    }
    func procStopTitle(_ t: String) -> String { s("Encerrar \(t)?", "Stop \(t)?", es: "¿Detener \(t)?", fr: "Arrêter \(t) ?", de: "\(t) beenden?", zh: "停止 \(t)？", ko: "\(t)을(를) 중지할까요?") }
    func procWarning(_ k: DevProcesses.Kind) -> String {
        switch k {
        case .agentSession: return s("A conversa fica salva e pode ser retomada (no Claude Code, com claude --resume). O que ela abriu sai junto, inclusive comandos que ainda estejam rodando.", "The conversation is saved and can be resumed (in Claude Code, with claude --resume). Everything it started stops too, including commands still running.", es: "La conversación queda guardada y se puede retomar (en Claude Code, con claude --resume). Todo lo que abrió se detiene también, incluso comandos en curso.", fr: "La conversation est enregistrée et peut être reprise (dans Claude Code, avec claude --resume). Tout ce qu'elle a lancé s'arrête aussi, y compris les commandes en cours.", de: "Die Unterhaltung bleibt gespeichert und lässt sich fortsetzen (in Claude Code mit claude --resume). Alles, was sie gestartet hat, wird mit beendet, auch laufende Befehle.", zh: "对话已保存，可以恢复（Claude Code 中使用 claude --resume）。它启动的所有内容（包括仍在运行的命令）也会一起停止。", ko: "대화는 저장되어 이어서 할 수 있어요(Claude Code에서는 claude --resume). 실행 중인 명령을 포함해 세션이 시작한 모든 것이 함께 종료됩니다.")
        case .buildDaemon: return s("Se houver um build rodando agora, ele falha. O daemon sobe de novo sozinho no próximo build.", "If a build is running right now, it fails. The daemon starts again by itself on the next build.", es: "Si hay un build en curso, falla. El daemon vuelve a arrancar solo en el próximo build.", fr: "Si un build est en cours, il échoue. Le daemon redémarre seul au prochain build.", de: "Läuft gerade ein Build, schlägt er fehl. Der Daemon startet beim nächsten Build von selbst neu.", zh: "如果此刻有构建在运行，它会失败。下次构建时守护进程会自动重新启动。", ko: "지금 빌드가 실행 중이면 실패합니다. 데몬은 다음 빌드 때 자동으로 다시 시작돼요.")
        case .simulator: return s("O app que estiver rodando no simulador é fechado.", "Any app running in the simulator is closed.", es: "La app que esté corriendo en el simulador se cierra.", fr: "L'app en cours dans le simulateur est fermée.", de: "Die im Simulator laufende App wird geschlossen.", zh: "模拟器中正在运行的应用会被关闭。", ko: "시뮬레이터에서 실행 중인 앱이 닫힙니다.")
        case .orphanServer, .orphanAgentHelper: return s("O terminal que abriu este processo já fechou.", "The terminal that started this process is already closed.", es: "La terminal que abrió este proceso ya se cerró.", fr: "Le terminal qui a lancé ce processus est déjà fermé.", de: "Das Terminal, das diesen Prozess gestartet hat, ist schon geschlossen.", zh: "启动此进程的终端已关闭。", ko: "이 프로세스를 시작한 터미널은 이미 닫혔어요.")
        }
    }
    func procForceTitle(_ t: String) -> String { s("\(t) não saiu. Forçar?", "\(t) didn't quit. Force it?", es: "\(t) no salió. ¿Forzar?", fr: "\(t) ne s'est pas arrêté. Forcer ?", de: "\(t) hat sich nicht beendet. Erzwingen?", zh: "\(t) 未退出。强制退出？", ko: "\(t)이(가) 종료되지 않았어요. 강제 종료할까요?") }
    var procFailed: String { s("Não consegui encerrar. Tente de novo ou use o Monitor de Atividade.", "Couldn't stop it. Try again or use Activity Monitor.", es: "No pude detenerlo. Inténtalo de nuevo o usa el Monitor de Actividad.", fr: "Impossible de l'arrêter. Réessayez ou utilisez le Moniteur d'activité.", de: "Konnte nicht beendet werden. Versuch es erneut oder nutze die Aktivitätsanzeige.", zh: "无法停止。请重试或使用“活动监视器”。", ko: "중지하지 못했어요. 다시 시도하거나 활성 상태 보기를 사용하세요.") }
    func procPortsInUse(_ ports: String) -> String { s("Ainda escuta em \(ports): se você abre isso no navegador, ele para de responder.", "Still listening on \(ports): if you open it in a browser, it will stop responding.", es: "Sigue escuchando en \(ports): si lo abres en el navegador, dejará de responder.", fr: "Écoute encore sur \(ports) : si vous l'ouvrez dans un navigateur, il ne répondra plus.", de: "Lauscht noch auf \(ports): Wenn du das im Browser öffnest, antwortet es nicht mehr.", zh: "仍在监听 \(ports)：如果你在浏览器中打开它，它将停止响应。", ko: "아직 \(ports)에서 대기 중: 브라우저에서 열고 있다면 응답이 멈춥니다.") }
    func procAlsoStops(_ list: String) -> String { s("Saem junto: \(list)", "Also stops: \(list)", es: "También se detienen: \(list)", fr: "S'arrêtent aussi : \(list)", de: "Wird mit beendet: \(list)", zh: "一并停止：\(list)", ko: "함께 중지: \(list)") }
    var procForceWarning: String { s("Forçar encerra na hora, sem dar chance de salvar nada.", "Force quitting ends it immediately, with no chance to save anything.", es: "Forzar lo cierra al instante, sin oportunidad de guardar nada.", fr: "Forcer l'arrête immédiatement, sans possibilité d'enregistrer.", de: "Erzwingen beendet sofort, ohne Möglichkeit zu speichern.", zh: "强制退出会立即结束，无法保存任何内容。", ko: "강제 종료는 저장할 기회 없이 즉시 끝냅니다.") }

    // MARK: conta opcional
    var accTitle: String { s("Sincronizar entre Macs (opcional)", "Sync across Macs (optional)", es: "Sincronizar entre Macs (opcional)", fr: "Synchroniser entre Mac (facultatif)", de: "Zwischen Macs synchronisieren (optional)", zh: "在多台 Mac 间同步（可选）", ko: "여러 Mac 간 동기화(선택)") }
    var accPitch: String { s("O Harbofly continua funcionando 100% sem conta. Com conta, o histórico e o resumo do ano somam todos os seus Macs.", "Harbofly keeps working 100% without an account. With one, your history and year recap add up all your Macs.", es: "Harbofly sigue funcionando 100% sin cuenta. Con cuenta, el historial y el resumen del año suman todos tus Macs.", fr: "Harbofly fonctionne à 100 % sans compte. Avec un compte, l'historique et le récap de l'année cumulent tous vos Mac.", de: "Harbofly funktioniert weiterhin zu 100 % ohne Konto. Mit Konto fassen Verlauf und Jahresrückblick alle deine Macs zusammen.", zh: "Harbofly 无需账号也能 100% 使用。登录后，历史和年度回顾会汇总你所有的 Mac。", ko: "Harbofly는 계정 없이도 100% 작동합니다. 계정이 있으면 기록과 연간 요약이 모든 Mac을 합산합니다.") }
    var accWhatSyncs: String { s("O que sobe: data, tamanho, quantidade e categoria de cada limpeza, e o modelo do Mac. Nunca caminhos, nomes de pastas, de projetos ou do computador.", "What syncs: date, size, count and category of each cleanup, plus the Mac model. Never paths, folder, project or computer names.", es: "Qué se sube: fecha, tamaño, cantidad y categoría de cada limpieza, y el modelo del Mac. Nunca rutas ni nombres de carpetas, proyectos o del equipo.", fr: "Ce qui est envoyé : date, taille, nombre et catégorie de chaque nettoyage, et le modèle du Mac. Jamais de chemins ni de noms de dossiers, de projets ou de l'ordinateur.", de: "Was synchronisiert wird: Datum, Größe, Anzahl und Kategorie jeder Bereinigung sowie das Mac-Modell. Nie Pfade, Ordner-, Projekt- oder Computernamen.", zh: "同步内容：每次清理的日期、大小、数量和类别，以及 Mac 型号。绝不包含路径、文件夹、项目或电脑名称。", ko: "동기화 항목: 각 정리의 날짜, 크기, 개수, 카테고리와 Mac 모델. 경로, 폴더·프로젝트·컴퓨터 이름은 절대 포함되지 않습니다.") }
    var accEmailPlaceholder: String { s("seu@email.com", "you@email.com", es: "tu@email.com", fr: "vous@email.com", de: "du@email.com", zh: "you@email.com", ko: "you@email.com") }
    var accSendCode: String { s("Enviar código", "Send code", es: "Enviar código", fr: "Envoyer le code", de: "Code senden", zh: "发送验证码", ko: "코드 보내기") }
    var accMarketing: String { s("Quero receber novidades do Harbofly por e-mail", "Email me Harbofly news", es: "Quiero recibir novedades de Harbofly por e-mail", fr: "Recevoir les nouveautés de Harbofly par e-mail", de: "Harbofly-Neuigkeiten per E-Mail erhalten", zh: "通过邮件接收 Harbofly 新闻", ko: "Harbofly 소식을 이메일로 받기") }
    func accCodeSent(_ email: String) -> String { s("Enviamos um código de 6 dígitos para \(email).", "We sent a 6-digit code to \(email).", es: "Enviamos un código de 6 dígitos a \(email).", fr: "Nous avons envoyé un code à 6 chiffres à \(email).", de: "Wir haben einen 6-stelligen Code an \(email) gesendet.", zh: "我们已向 \(email) 发送 6 位验证码。", ko: "\(email)(으)로 6자리 코드를 보냈어요.") }
    var accSignIn: String { s("Entrar", "Sign in", es: "Entrar", fr: "Se connecter", de: "Anmelden", zh: "登录", ko: "로그인") }
    var accChangeEmail: String { s("Trocar e-mail", "Change email", es: "Cambiar e-mail", fr: "Changer d'e-mail", de: "E-Mail ändern", zh: "更换邮箱", ko: "이메일 변경") }
    func accSignedInAs(_ email: String) -> String { s("Conectado como \(email)", "Signed in as \(email)", es: "Conectado como \(email)", fr: "Connecté en tant que \(email)", de: "Angemeldet als \(email)", zh: "已登录：\(email)", ko: "\(email)(으)로 로그인됨") }
    func accSyncedAt(_ t: String) -> String { s("Sincronizado às \(t)", "Synced at \(t)", es: "Sincronizado a las \(t)", fr: "Synchronisé à \(t)", de: "Synchronisiert um \(t)", zh: "\(t) 已同步", ko: "\(t)에 동기화됨") }
    var accNotSynced: String { s("Ainda não sincronizado", "Not synced yet", es: "Aún no sincronizado", fr: "Pas encore synchronisé", de: "Noch nicht synchronisiert", zh: "尚未同步", ko: "아직 동기화되지 않음") }
    var accSyncNow: String { s("Sincronizar agora", "Sync now", es: "Sincronizar ahora", fr: "Synchroniser", de: "Jetzt synchronisieren", zh: "立即同步", ko: "지금 동기화") }
    var accExport: String { s("Exportar meus dados", "Export my data", es: "Exportar mis datos", fr: "Exporter mes données", de: "Meine Daten exportieren", zh: "导出我的数据", ko: "내 데이터 내보내기") }
    var accSignOut: String { s("Sair", "Sign out", es: "Salir", fr: "Se déconnecter", de: "Abmelden", zh: "退出登录", ko: "로그아웃") }
    var accDelete: String { s("Excluir conta", "Delete account", es: "Eliminar cuenta", fr: "Supprimer le compte", de: "Konto löschen", zh: "删除账号", ko: "계정 삭제") }
    var accDeleteWarning: String { s("Apaga a conta e o histórico guardado nela, de todos os Macs. O histórico local deste Mac continua aqui. Não dá para desfazer.", "Deletes the account and the history stored in it, from all Macs. This Mac's local history stays here. This can't be undone.", es: "Borra la cuenta y el historial guardado en ella, de todos los Macs. El historial local de este Mac se queda. No se puede deshacer.", fr: "Supprime le compte et l'historique qui y est stocké, pour tous les Mac. L'historique local de ce Mac reste ici. Action irréversible.", de: "Löscht das Konto und den darin gespeicherten Verlauf aller Macs. Der lokale Verlauf dieses Macs bleibt erhalten. Nicht rückgängig zu machen.", zh: "删除账号及其中保存的所有 Mac 的历史。此 Mac 的本地历史会保留。此操作无法撤销。", ko: "계정과 그 안에 저장된 모든 Mac의 기록을 삭제합니다. 이 Mac의 로컬 기록은 남습니다. 되돌릴 수 없습니다.") }
    var accDeleteConfirm: String { s("Excluir de vez", "Delete permanently", es: "Eliminar definitivamente", fr: "Supprimer définitivement", de: "Endgültig löschen", zh: "永久删除", ko: "영구 삭제") }
    var accErrEmail: String { s("Confira o e-mail digitado.", "Check the email you typed.", es: "Revisa el e-mail que escribiste.", fr: "Vérifiez l'adresse saisie.", de: "Prüfe die eingegebene E-Mail.", zh: "请检查输入的邮箱。", ko: "입력한 이메일을 확인하세요.") }
    var accErrCode: String { s("Código inválido ou expirado. Peça outro.", "Invalid or expired code. Request a new one.", es: "Código inválido o vencido. Pide otro.", fr: "Code invalide ou expiré. Demandez-en un autre.", de: "Ungültiger oder abgelaufener Code. Fordere einen neuen an.", zh: "验证码无效或已过期，请重新获取。", ko: "코드가 잘못되었거나 만료됐어요. 새 코드를 요청하세요.") }
    var accErrRate: String { s("Muitas tentativas. Espere um minuto e tente de novo.", "Too many attempts. Wait a minute and try again.", es: "Demasiados intentos. Espera un minuto e inténtalo de nuevo.", fr: "Trop de tentatives. Attendez une minute et réessayez.", de: "Zu viele Versuche. Warte eine Minute und versuch es erneut.", zh: "尝试次数过多，请稍等一分钟再试。", ko: "시도가 너무 많아요. 1분 후 다시 시도하세요.") }
    var accErrNetwork: String { s("Sem conexão com o servidor agora. O app segue funcionando; tento de novo depois.", "Can't reach the server right now. The app keeps working; I'll try again later.", es: "Sin conexión con el servidor ahora. La app sigue funcionando; lo intento más tarde.", fr: "Serveur injoignable pour le moment. L'app continue de fonctionner ; nouvel essai plus tard.", de: "Server gerade nicht erreichbar. Die App funktioniert weiter; ich versuche es später erneut.", zh: "暂时无法连接服务器。应用仍可正常使用，稍后会重试。", ko: "지금은 서버에 연결할 수 없어요. 앱은 계속 작동하며 나중에 다시 시도합니다.") }

    // MARK: duplicatas
    var paneCleaner: String { s("Limpeza", "Cleanup", es: "Limpieza", fr: "Nettoyage", de: "Aufräumen", zh: "清理", ko: "정리") }
    var paneDuplicates: String { s("Duplicatas", "Duplicates", es: "Duplicados", fr: "Doublons", de: "Duplikate", zh: "重复文件", ko: "중복 파일") }
    var paneUninstall: String { s("Apps", "Apps", es: "Apps", fr: "Apps", de: "Apps", zh: "应用", ko: "앱") }
    var uninstallIntro: String { s("Desinstala o app + todos os resíduos (Application Support, Containers, caches, prefs…) que arrastar pro lixo deixa pra trás. Tudo vai pra Lixeira — dá pra restaurar.", "Uninstall the app + every leftover (Application Support, Containers, caches, prefs…) that dragging to the Trash leaves behind. Everything goes to the Trash — recoverable.", es: "Desinstala la app + todos los restos (Application Support, Containers, cachés, prefs…) que arrastrar a la Papelera deja atrás. Todo va a la Papelera — recuperable.", fr: "Désinstalle l'app + tous les résidus (Application Support, Containers, caches, prefs…) que la mise à la Corbeille laisse. Tout va à la Corbeille — récupérable.", de: "Deinstalliert die App + alle Überbleibsel (Application Support, Containers, Caches, Prefs…), die das Wegwerfen zurücklässt. Alles in den Papierkorb — wiederherstellbar.", zh: "卸载应用 + 拖到废纸篓会遗留的所有残留（Application Support、Containers、缓存、偏好…）。全部进废纸篓——可恢复。", ko: "앱과 함께, 휴지통에 끌어다 놓아도 남는 모든 잔여물(Application Support, Containers, 캐시, 환경설정…)을 제거합니다. 모두 휴지통으로 이동 — 복구 가능합니다.") }
    var uninstallScan: String { s("Escanear apps instalados", "Scan installed apps", es: "Escanear apps instaladas", fr: "Analyser les apps installées", de: "Installierte Apps scannen", zh: "扫描已安装应用", ko: "설치된 앱 스캔") }
    var uninstallLeftovers: String { s("resíduos", "leftovers", es: "restos", fr: "résidus", de: "Reste", zh: "残留", ko: "잔여물") }
    var sortBy: String { s("Ordenar", "Sort", es: "Ordenar", fr: "Trier", de: "Sortieren", zh: "排序", ko: "정렬") }
    var moveUp: String { s("Mover pra cima", "Move up", es: "Mover arriba", fr: "Monter", de: "Nach oben", zh: "上移", ko: "위로 이동") }
    var moveDown: String { s("Mover pra baixo", "Move down", es: "Mover abajo", fr: "Descendre", de: "Nach unten", zh: "下移", ko: "아래로 이동") }
    var dragToReorder: String { s("Arraste pra reordenar as seções", "Drag to reorder the sections", es: "Arrastra para reordenar las secciones", fr: "Faites glisser pour réordonner les sections", de: "Ziehen, um die Abschnitte neu zu ordnen", zh: "拖动以重新排列分组", ko: "드래그해 섹션 순서 변경") }
    var sortOldest: String { s("Mais antigo", "Oldest", es: "Más antiguo", fr: "Plus ancien", de: "Älteste", zh: "最旧", ko: "오래된 순") }
    var sortName: String { s("Nome", "Name", es: "Nombre", fr: "Nom", de: "Name", zh: "名称", ko: "이름") }
    var sortSize: String { s("Tamanho", "Size", es: "Tamaño", fr: "Taille", de: "Größe", zh: "大小", ko: "크기") }
    var sortLastUsed: String { s("Última vez usado", "Last used", es: "Último uso", fr: "Dernière utilisation", de: "Zuletzt benutzt", zh: "最近使用", ko: "마지막 사용") }
    var sortVendor: String { s("Fabricante", "Vendor", es: "Fabricante", fr: "Éditeur", de: "Hersteller", zh: "厂商", ko: "제조사") }
    var sortCategory: String { s("Categoria", "Category", es: "Categoría", fr: "Catégorie", de: "Kategorie", zh: "类别", ko: "카테고리") }
    var neverOpened: String { s("Nunca aberto", "Never opened", es: "Nunca abierto", fr: "Jamais ouvert", de: "Nie geöffnet", zh: "从未打开", ko: "열린 적 없음") }
    var searchApps: String { s("Buscar", "Search", es: "Buscar", fr: "Rechercher", de: "Suchen", zh: "搜索", ko: "검색") }
    func lastUsedAgo(_ ago: String) -> String { s("Usado \(ago)", "Used \(ago)", es: "Usado \(ago)", fr: "Utilisé \(ago)", de: "Benutzt \(ago)", zh: "使用于\(ago)", ko: "\(ago) 사용") }
    func uninstallSelected(_ size: String) -> String { s("Desinstalar (\(size))", "Uninstall (\(size))", es: "Desinstalar (\(size))", fr: "Désinstaller (\(size))", de: "Deinstallieren (\(size))", zh: "卸载（\(size)）", ko: "제거 (\(size))") }
    func uninstallConfirm(count: Int, size: String) -> String {
        let apps = count == 1
            ? s("1 app", "1 app", es: "1 app", fr: "1 app", de: "1 App", zh: "1 个应用", ko: "앱 1개")
            : s("\(count) apps", "\(count) apps", es: "\(count) apps", fr: "\(count) apps", de: "\(count) Apps", zh: "\(count) 个应用", ko: "앱 \(count)개")
        return s("Desinstalar \(apps) (\(size))?", "Uninstall \(apps) (\(size))?",
                 es: "¿Desinstalar \(apps) (\(size))?", fr: "Désinstaller \(apps) (\(size)) ?",
                 de: "\(apps) (\(size)) deinstallieren?", zh: "卸载 \(apps)（\(size)）？", ko: "\(apps)(\(size))을(를) 제거할까요?")
    }
    var uninstallConfirmNote: String { s("O app e seus resíduos vão pra Lixeira. Se algo estiver em uso, restaure da Lixeira.", "The app and its leftovers go to the Trash. If something was in use, restore it from the Trash.", es: "La app y sus restos van a la Papelera. Si algo estaba en uso, restáuralo desde la Papelera.", fr: "L'app et ses résidus vont à la Corbeille. Si quelque chose était utilisé, restaurez-le depuis la Corbeille.", de: "Die App und ihre Reste wandern in den Papierkorb. Falls etwas in Benutzung war, aus dem Papierkorb wiederherstellen.", zh: "应用及其残留会进废纸篓。若有正在使用的，可从废纸篓恢复。", ko: "앱과 그 잔여물이 휴지통으로 이동합니다. 사용 중인 것이 있었다면 휴지통에서 복구하세요.") }
    var dupTitle: String { s("Arquivos duplicados", "Duplicate files", es: "Archivos duplicados", fr: "Fichiers en double", de: "Doppelte Dateien", zh: "重复文件", ko: "중복 파일") }
    var dupIntro: String { s("Escolha pastas e procure cópias idênticas — mesmo conteúdo, verificado byte a byte. Nada é apagado sem você confirmar.", "Pick folders and find identical copies — same content, verified byte for byte. Nothing is deleted without your confirmation.", es: "Elige carpetas y busca copias idénticas — mismo contenido, verificado byte a byte. Nada se borra sin tu confirmación.", fr: "Choisissez des dossiers et trouvez les copies identiques — même contenu, vérifié octet par octet. Rien n'est supprimé sans votre confirmation.", de: "Wähle Ordner und finde identische Kopien — gleicher Inhalt, Byte für Byte geprüft. Nichts wird ohne deine Bestätigung gelöscht.", zh: "选择文件夹并查找完全相同的副本——内容一致，逐字节校验。未经你确认不会删除任何内容。", ko: "폴더를 선택해 완전히 동일한 사본을 찾습니다 — 내용이 같고 바이트 단위로 검증됩니다. 확인 없이는 아무것도 삭제되지 않습니다.") }
    var dupEmpty: String { s("Nenhuma duplicata encontrada 🎉", "No duplicates found 🎉", es: "No se encontraron duplicados 🎉", fr: "Aucun doublon trouvé 🎉", de: "Keine Duplikate gefunden 🎉", zh: "未发现重复文件 🎉", ko: "중복 파일이 없습니다 🎉") }
    var dupFind: String { s("Procurar duplicatas", "Find duplicates", es: "Buscar duplicados", fr: "Chercher les doublons", de: "Duplikate suchen", zh: "查找重复文件", ko: "중복 찾기") }
    var dupAddFolder: String { s("Adicionar pasta", "Add folder", es: "Añadir carpeta", fr: "Ajouter un dossier", de: "Ordner hinzufügen", zh: "添加文件夹", ko: "폴더 추가") }
    var dupRemoveFolder: String { s("Remover pasta", "Remove folder", es: "Quitar carpeta", fr: "Retirer le dossier", de: "Ordner entfernen", zh: "移除文件夹", ko: "폴더 제거") }
    var dupKeep: String { s("Original", "Original", es: "Original", fr: "Original", de: "Original", zh: "原件", ko: "원본") }
    var dupKeepWhy: String { s("Cópia que fica — nunca é apagada.", "The copy that stays — never deleted.", es: "La copia que se queda — nunca se borra.", fr: "La copie conservée — jamais supprimée.", de: "Die Kopie, die bleibt — wird nie gelöscht.", zh: "保留的副本——永不删除。", ko: "남겨지는 사본 — 절대 삭제되지 않습니다.") }
    var dupSelectAll: String { s("Todas as cópias", "All copies", es: "Todas las copias", fr: "Toutes les copies", de: "Alle Kopien", zh: "所有副本", ko: "모든 사본") }
    var dupSelectAllHelp: String { s("Seleciona todas as cópias (o original de cada grupo fica de fora)", "Selects every copy (the original of each group is left out)", es: "Selecciona todas las copias (el original de cada grupo queda fuera)", fr: "Sélectionne toutes les copies (l'original de chaque groupe est exclu)", de: "Wählt alle Kopien aus (das Original jeder Gruppe bleibt außen vor)", zh: "选择所有副本（每组的原件除外）", ko: "모든 사본 선택(각 그룹의 원본은 제외)") }
    func dupGroupHeader(size: String, count: Int) -> String {
        s("\(size) × \(count) cópias", "\(size) × \(count) copies",
          es: "\(size) × \(count) copias", fr: "\(size) × \(count) copies",
          de: "\(size) × \(count) Kopien", zh: "\(size) × \(count) 份", ko: "\(size) × \(count)개 사본")
    }
    func dupReclaim(_ size: String) -> String { s("recupera \(size)", "reclaims \(size)", es: "recupera \(size)", fr: "récupère \(size)", de: "gibt \(size) frei", zh: "可回收 \(size)", ko: "\(size) 회수") }
    func dupConfirmTitle(count: Int, size: String) -> String {
        let copies = count == 1
            ? s("1 cópia", "1 copy", es: "1 copia", fr: "1 copie", de: "1 Kopie", zh: "1 份副本", ko: "사본 1개")
            : s("\(count) cópias", "\(count) copies", es: "\(count) copias", fr: "\(count) copies", de: "\(count) Kopien", zh: "\(count) 份副本", ko: "사본 \(count)개")
        return s("Excluir \(copies) (\(size))? O original de cada grupo é mantido.",
                 "Delete \(copies) (\(size))? The original of each group is kept.",
                 es: "¿Eliminar \(copies) (\(size))? El original de cada grupo se mantiene.",
                 fr: "Supprimer \(copies) (\(size)) ? L'original de chaque groupe est conservé.",
                 de: "\(copies) (\(size)) löschen? Das Original jeder Gruppe bleibt erhalten.",
                 zh: "删除 \(copies)（\(size)）？每组的原件将保留。", ko: "\(copies)(\(size))을(를) 삭제할까요? 각 그룹의 원본은 유지됩니다.")
    }
    var dupVerifiedNote: String { s("Comparação por conteúdo (SHA-256 + byte a byte), não por nome. O original de cada grupo nunca é apagado.", "Compared by content (SHA-256 + byte for byte), not by name. The original of each group is never deleted.", es: "Comparación por contenido (SHA-256 + byte a byte), no por nombre. El original de cada grupo nunca se borra.", fr: "Comparaison par contenu (SHA-256 + octet par octet), pas par nom. L'original de chaque groupe n'est jamais supprimé.", de: "Vergleich nach Inhalt (SHA-256 + Byte für Byte), nicht nach Name. Das Original jeder Gruppe wird nie gelöscht.", zh: "按内容比对（SHA-256 + 逐字节），而非按文件名。每组的原件永不删除。", ko: "이름이 아니라 내용으로 비교합니다(SHA-256 + 바이트 단위). 각 그룹의 원본은 절대 삭제되지 않습니다.") }
    // MARK: discos conectados
    var volumesTitle: String { s("Discos", "Disks", es: "Discos", fr: "Disques", de: "Datenträger", zh: "磁盘", ko: "디스크") }
    var volOpenWindow: String { s("Abrir Discos…", "Open Disks…", es: "Abrir Discos…", fr: "Ouvrir Disques…", de: "Datenträger öffnen…", zh: "打开磁盘…", ko: "디스크 열기…") }
    var volReload: String { s("Reler os discos montados", "Reload mounted disks", es: "Volver a leer los discos montados", fr: "Relire les disques montés", de: "Eingebundene Datenträger neu lesen", zh: "重新读取已挂载磁盘", ko: "마운트된 디스크 다시 읽기") }
    var volNoVolumes: String { s("Nenhum disco para mostrar. Conecte um HD externo ou pen drive.", "No disks to show. Plug in an external drive or a USB stick.", es: "Ningún disco que mostrar. Conecta un disco externo o un pendrive.", fr: "Aucun disque à afficher. Branchez un disque externe ou une clé USB.", de: "Keine Datenträger. Schließe eine externe Festplatte oder einen USB-Stick an.", zh: "没有可显示的磁盘。请接入外置硬盘或 U 盘。", ko: "표시할 디스크가 없습니다. 외장 드라이브나 USB를 연결하세요.") }
    var volPickOne: String { s("Escolha um disco à esquerda.", "Pick a disk on the left.", es: "Elige un disco a la izquierda.", fr: "Choisissez un disque à gauche.", de: "Wähle links einen Datenträger.", zh: "请在左侧选择一个磁盘。", ko: "왼쪽에서 디스크를 선택하세요.") }
    func volFreeOf(free: String, total: String) -> String {
        s("\(free) livres de \(total)", "\(free) free of \(total)", es: "\(free) libres de \(total)", fr: "\(free) libres sur \(total)", de: "\(free) frei von \(total)", zh: "\(total) 中剩余 \(free)", ko: "\(total) 중 \(free) 사용 가능")
    }

    // selos do disco
    var volBadgeBoot: String { s("sistema", "boot", es: "sistema", fr: "démarrage", de: "System", zh: "系统盘", ko: "시스템") }
    var volBadgeExternal: String { s("externo", "external", es: "externo", fr: "externe", de: "extern", zh: "外置", ko: "외장") }
    var volBadgeTimeMachine: String { s("Time Machine", "Time Machine", es: "Time Machine", fr: "Time Machine", de: "Time Machine", zh: "Time Machine", ko: "Time Machine") }
    var volBadgeNetwork: String { s("rede", "network", es: "red", fr: "réseau", de: "Netzwerk", zh: "网络", ko: "네트워크") }
    var volBadgeNoTrash: String { s("sem Lixeira", "no Trash", es: "sin Papelera", fr: "sans corbeille", de: "kein Papierkorb", zh: "无废纸篓", ko: "휴지통 없음") }
    var volBadgeProtected: String { s("protegido", "protected", es: "protegido", fr: "protégé", de: "geschützt", zh: "受保护", ko: "보호됨") }

    // modos e ações
    var volModeInventory: String { s("O que há aqui", "What's on it", es: "Qué hay aquí", fr: "Ce qu'il contient", de: "Was darauf ist", zh: "磁盘内容", ko: "디스크 내용") }
    var volModeCompare: String { s("Comparar com os outros", "Compare with the others", es: "Comparar con los demás", fr: "Comparer aux autres", de: "Mit den anderen vergleichen", zh: "与其他磁盘比较", ko: "다른 디스크와 비교") }
    var volRunIndex: String { s("Ler o disco", "Read the disk", es: "Leer el disco", fr: "Lire le disque", de: "Datenträger lesen", zh: "读取磁盘", ko: "디스크 읽기") }
    var volRunCompare: String { s("Comparar", "Compare", es: "Comparar", fr: "Comparer", de: "Vergleichen", zh: "比较", ko: "비교") }
    func volWalking(files: Int, bytes: String) -> String {
        let tail = bytes.isEmpty ? "" : " · \(bytes)"
        return s("Lendo o disco… \(files) arquivos\(tail)", "Reading the disk… \(files) files\(tail)", es: "Leyendo el disco… \(files) archivos\(tail)", fr: "Lecture du disque… \(files) fichiers\(tail)", de: "Datenträger wird gelesen… \(files) Dateien\(tail)", zh: "正在读取磁盘… \(files) 个文件\(tail)", ko: "디스크 읽는 중… 파일 \(files)개\(tail)")
    }

    // avisos
    var volProtectedNote: String { s("Disco protegido: só leitura, de rede ou destino de Time Machine. O Harbofly mede e mostra, mas não apaga nada aqui.", "Protected disk: read-only, network, or a Time Machine destination. Harbofly measures and shows it, but deletes nothing here.", es: "Disco protegido: solo lectura, de red o destino de Time Machine. Harbofly mide y muestra, pero no borra nada aquí.", fr: "Disque protégé : lecture seule, réseau ou destination Time Machine. Harbofly mesure et affiche, mais ne supprime rien ici.", de: "Geschützter Datenträger: nur Lesen, Netzwerk oder Time-Machine-Ziel. Harbofly misst und zeigt, löscht hier aber nichts.", zh: "受保护的磁盘：只读、网络或 Time Machine 备份目标。Harbofly 只测量和显示，不会在此删除任何内容。", ko: "보호된 디스크입니다: 읽기 전용, 네트워크 또는 Time Machine 대상. Harbofly는 측정하고 보여주기만 하며 여기서는 아무것도 삭제하지 않습니다.") }
    func volNoTrashNote(_ name: String) -> String {
        s("\(name) não tem Lixeira. Apagar aqui é definitivo — não há de onde restaurar.", "\(name) has no Trash. Deleting here is permanent — there is nothing to restore from.", es: "\(name) no tiene Papelera. Borrar aquí es definitivo: no hay desde dónde restaurar.", fr: "\(name) n'a pas de corbeille. Supprimer ici est définitif — rien à restaurer.", de: "\(name) hat keinen Papierkorb. Löschen ist hier endgültig — es gibt nichts zum Wiederherstellen.", zh: "\(name) 没有废纸篓。在此删除是永久性的——无法恢复。", ko: "\(name)에는 휴지통이 없습니다. 여기서 삭제하면 영구적이며 복원할 수 없습니다.")
    }
    func volSlackNote(_ size: String) -> String {
        s("Os arquivos ocupam \(size) a mais do que somam: são milhares de arquivos pequenos num disco de cluster grande (exFAT/FAT). O espaço que você recupera é o ocupado, não a soma.", "Files take up \(size) more than they add up to: thousands of small files on a large-cluster disk (exFAT/FAT). What you get back is the allocated size, not the sum.", es: "Los archivos ocupan \(size) más de lo que suman: miles de archivos pequeños en un disco de clúster grande (exFAT/FAT). Recuperas el espacio ocupado, no la suma.", fr: "Les fichiers occupent \(size) de plus que leur somme : des milliers de petits fichiers sur un disque à gros clusters (exFAT/FAT). Vous récupérez la taille allouée, pas la somme.", de: "Die Dateien belegen \(size) mehr als ihre Summe: tausende kleine Dateien auf einem Datenträger mit großen Clustern (exFAT/FAT). Zurück bekommst du den belegten Platz, nicht die Summe.", zh: "文件占用的空间比其大小之和多 \(size)：大簇磁盘（exFAT/FAT）上有数千个小文件。能释放的是已占用空间，而非大小之和。", ko: "파일이 합계보다 \(size) 더 차지합니다: 큰 클러스터 디스크(exFAT/FAT)에 작은 파일이 수천 개 있습니다. 회수되는 공간은 할당된 크기이며 합계가 아닙니다.")
    }
    func volMediaRiskNote(_ n: Int) -> String {
        s("\(n) arquivo(s) de foto ou vídeo ficariam com uma única cópia no mundo. Apagar aqui não perde nada hoje — e tira o segundo lugar onde eles existem.", "\(n) photo or video file(s) would be left with a single copy in the world. Deleting here loses nothing today — and removes the second place they exist.", es: "\(n) archivo(s) de foto o vídeo quedarían con una única copia en el mundo. Borrar aquí no pierde nada hoy, pero elimina el segundo lugar donde existen.", fr: "\(n) fichier(s) photo ou vidéo ne resteraient qu'en un seul exemplaire. Supprimer ici ne perd rien aujourd'hui — mais retire le second endroit où ils existent.", de: "\(n) Foto- oder Videodatei(en) hätten dann nur noch eine einzige Kopie. Das Löschen verliert heute nichts — nimmt aber den zweiten Ort weg, an dem sie existieren.", zh: "有 \(n) 个照片或视频文件将只剩下唯一一份副本。今天删除不会丢失任何内容——但会失去它们存在的第二个地方。", ko: "사진 또는 동영상 \(n)개가 세상에 단 하나의 사본만 남게 됩니다. 지금 삭제해도 잃는 것은 없지만, 그것들이 존재하는 두 번째 장소가 사라집니다.")
    }
    func volMismatchNote(_ n: Int) -> String {
        s("\(n) arquivo(s) tinham o mesmo SHA-256 e bytes diferentes. Isso não deveria acontecer: suspeite do disco ou do cabo antes de apagar qualquer coisa.", "\(n) file(s) had the same SHA-256 but different bytes. That should not happen: suspect the disk or the cable before deleting anything.", es: "\(n) archivo(s) tenían el mismo SHA-256 y bytes diferentes. Eso no debería ocurrir: sospecha del disco o del cable antes de borrar nada.", fr: "\(n) fichier(s) avaient le même SHA-256 mais des octets différents. Cela ne devrait pas arriver : soupçonnez le disque ou le câble avant de supprimer quoi que ce soit.", de: "\(n) Datei(en) hatten denselben SHA-256, aber andere Bytes. Das darf nicht passieren: verdächtige den Datenträger oder das Kabel, bevor du etwas löschst.", zh: "有 \(n) 个文件 SHA-256 相同但字节不同。这本不应发生：删除任何东西之前，先怀疑磁盘或数据线。", ko: "파일 \(n)개가 SHA-256은 같고 바이트는 달랐습니다. 일어나면 안 되는 일입니다: 무엇이든 삭제하기 전에 디스크나 케이블을 의심하세요.")
    }

    // cortes do inventário
    var volByFolder: String { s("Por pasta", "By folder", es: "Por carpeta", fr: "Par dossier", de: "Nach Ordner", zh: "按文件夹", ko: "폴더별") }
    var volByExtension: String { s("Por extensão", "By extension", es: "Por extensión", fr: "Par extension", de: "Nach Erweiterung", zh: "按扩展名", ko: "확장자별") }
    var volBySize: String { s("Por tamanho", "By size", es: "Por tamaño", fr: "Par taille", de: "Nach Größe", zh: "按大小", ko: "크기별") }
    var volServiceAreas: String { s("Áreas de serviço do disco", "Disk service areas", es: "Áreas de servicio del disco", fr: "Zones de service du disque", de: "Service-Bereiche des Datenträgers", zh: "磁盘系统区域", ko: "디스크 서비스 영역") }
    var volServiceAreasNote: String { s("Lixeira do Windows, índice do Spotlight e afins. Aparecem com tamanho e nunca entram em seleção: num disco meu, o $RECYCLE.BIN guardava 4,24 GB de trabalho que não existia em nenhum outro lugar.", "Windows Recycle Bin, Spotlight index and the like. They show their size and never enter a selection: on a disk of mine, $RECYCLE.BIN held 4.24 GB of work that existed nowhere else.", es: "Papelera de Windows, índice de Spotlight y similares. Muestran su tamaño y nunca entran en la selección: en un disco mío, $RECYCLE.BIN guardaba 4,24 GB de trabajo que no existía en ningún otro sitio.", fr: "Corbeille Windows, index Spotlight et similaires. Leur taille est affichée et elles n'entrent jamais dans une sélection : sur un de mes disques, $RECYCLE.BIN contenait 4,24 Go de travail qui n'existait nulle part ailleurs.", de: "Windows-Papierkorb, Spotlight-Index und Ähnliches. Sie zeigen ihre Größe und kommen nie in eine Auswahl: auf einem meiner Datenträger lagen im $RECYCLE.BIN 4,24 GB Arbeit, die es nirgends sonst gab.", zh: "Windows 回收站、Spotlight 索引之类。只显示大小，永不参与选择：我的一个磁盘上，$RECYCLE.BIN 里存着 4.24 GB 别处都没有的工作成果。", ko: "Windows 휴지통, Spotlight 색인 등입니다. 크기만 표시되고 선택에는 포함되지 않습니다: 제 디스크에서는 $RECYCLE.BIN에 다른 어디에도 없는 4.24 GB의 작업물이 있었습니다.") }
    var volInventoryIntro: String { s("Leia o disco para ver quanto cada pasta e cada tipo de arquivo ocupa — e quantos arquivos ficaram de fora da conta, com o motivo.", "Read the disk to see how much each folder and each file type takes — and how many files were left out of the count, with the reason.", es: "Lee el disco para ver cuánto ocupa cada carpeta y cada tipo de archivo, y cuántos archivos quedaron fuera de la cuenta, con el motivo.", fr: "Lisez le disque pour voir ce que prend chaque dossier et chaque type de fichier — et combien de fichiers sont restés hors du compte, avec la raison.", de: "Lies den Datenträger, um zu sehen, wie viel jeder Ordner und jeder Dateityp belegt — und wie viele Dateien aus der Rechnung fielen, mit Grund.", zh: "读取磁盘，查看每个文件夹和每种文件类型占用多少空间——以及有多少文件未计入，原因为何。", ko: "디스크를 읽어 각 폴더와 파일 종류가 차지하는 용량을, 그리고 집계에서 빠진 파일 수와 그 이유를 확인하세요.") }

    // células da barra de prova
    var volCellFiles: String { s("arquivos", "files", es: "archivos", fr: "fichiers", de: "Dateien", zh: "文件", ko: "파일") }
    var volCellSpace: String { s("ocupado", "allocated", es: "ocupado", fr: "occupé", de: "belegt", zh: "已占用", ko: "할당됨") }
    var volCellSkipped: String { s("fora da conta", "skipped", es: "fuera de la cuenta", fr: "écartés", de: "übersprungen", zh: "已跳过", ko: "제외됨") }
    var volCellErrors: String { s("erros", "errors", es: "errores", fr: "erreurs", de: "Fehler", zh: "错误", ko: "오류") }
    var volCellCoverage: String { s("cobertura", "coverage", es: "cobertura", fr: "couverture", de: "Abdeckung", zh: "覆盖", ko: "커버리지") }
    var volCellShared: String { s("já está em outro disco", "already on another disk", es: "ya está en otro disco", fr: "déjà sur un autre disque", de: "schon auf anderem Datenträger", zh: "已在其他磁盘", ko: "다른 디스크에 있음") }
    var volCellInternal: String { s("repetido aqui dentro", "repeated inside this one", es: "repetido aquí dentro", fr: "répété à l'intérieur", de: "hier drin wiederholt", zh: "本盘内重复", ko: "이 디스크 내 중복") }
    var volCellOnlyHere: String { s("só existe aqui", "only here", es: "solo existe aquí", fr: "seulement ici", de: "nur hier", zh: "仅存于此", ko: "여기에만 있음") }
    var volCoverageOK: String { s("fecha", "closes", es: "cuadra", fr: "exacte", de: "stimmt", zh: "吻合", ko: "일치") }
    var volCoverageFailed: String { s("NÃO FECHA", "FAILED", es: "NO CUADRA", fr: "ÉCHEC", de: "FEHLT", zh: "不吻合", ko: "불일치") }
    func volCoverageLine(indexed: Int, skipped: Int, errors: Int, visited: Int) -> String {
        s("\(indexed) contados + \(skipped) fora + \(errors) com erro = \(visited) visitados",
          "\(indexed) counted + \(skipped) skipped + \(errors) failed = \(visited) visited",
          es: "\(indexed) contados + \(skipped) fuera + \(errors) con error = \(visited) visitados",
          fr: "\(indexed) comptés + \(skipped) écartés + \(errors) en erreur = \(visited) visités",
          de: "\(indexed) gezählt + \(skipped) übersprungen + \(errors) fehlerhaft = \(visited) besucht",
          zh: "\(indexed) 已计入 + \(skipped) 已跳过 + \(errors) 出错 = \(visited) 已访问",
          ko: "\(indexed)개 집계 + \(skipped)개 제외 + \(errors)개 오류 = \(visited)개 방문")
    }
    /// Rótulo de um motivo de descarte (`SkipReason`/`IndexError`).
    func volSkipReason(_ key: String) -> String {
        switch key {
        case "appleDouble": return s("artefatos do macOS", "macOS artifacts", es: "artefactos de macOS", fr: "artefacts macOS", de: "macOS-Artefakte", zh: "macOS 残留文件", ko: "macOS 부산물")
        case "junk": return s("lixo", "junk", es: "basura", fr: "déchets", de: "Müll", zh: "杂项", ko: "잡동사니")
        case "symlink": return s("atalhos", "symlinks", es: "enlaces", fr: "liens", de: "Symlinks", zh: "符号链接", ko: "심볼릭 링크")
        case "package": return s("pacotes", "packages", es: "paquetes", fr: "paquets", de: "Pakete", zh: "程序包", ko: "패키지")
        case "tooSmall": return s("muito pequenos", "too small", es: "muy pequeños", fr: "trop petits", de: "zu klein", zh: "过小", ko: "너무 작음")
        case "volumeMetadata": return s("áreas de serviço", "service areas", es: "áreas de servicio", fr: "zones de service", de: "Service-Bereiche", zh: "系统区域", ko: "서비스 영역")
        case "stat": return s("sem permissão de leitura", "unreadable", es: "sin permiso de lectura", fr: "illisibles", de: "nicht lesbar", zh: "无法读取", ko: "읽을 수 없음")
        case "enumerator": return s("erro na varredura", "walk error", es: "error en el recorrido", fr: "erreur de parcours", de: "Fehler beim Durchlauf", zh: "遍历出错", ko: "탐색 오류")
        default: return key
        }
    }

    // comparação
    var volCompareIntro: String { s("Compare este disco com os outros montados para ver o que já existe em outro lugar, o que está repetido aqui dentro, e o que só existe aqui. Nada é apagado sem você confirmar.", "Compare this disk with the other mounted ones to see what already exists elsewhere, what repeats inside it, and what only exists here. Nothing is deleted without your confirmation.", es: "Compara este disco con los otros montados para ver qué ya existe en otro sitio, qué se repite aquí dentro y qué solo existe aquí. Nada se borra sin tu confirmación.", fr: "Comparez ce disque aux autres disques montés pour voir ce qui existe déjà ailleurs, ce qui se répète à l'intérieur, et ce qui n'existe qu'ici. Rien n'est supprimé sans votre confirmation.", de: "Vergleiche diesen Datenträger mit den anderen eingebundenen, um zu sehen, was schon woanders liegt, was sich hier drin wiederholt und was nur hier existiert. Nichts wird ohne deine Bestätigung gelöscht.", zh: "将此磁盘与其他已挂载磁盘比较，看看哪些内容别处已有、哪些在本盘内重复、哪些仅存于此。未经你确认不会删除任何内容。", ko: "이 디스크를 마운트된 다른 디스크와 비교해 다른 곳에 이미 있는 것, 이 디스크 안에서 중복된 것, 여기에만 있는 것을 확인하세요. 확인 없이는 아무것도 삭제되지 않습니다.") }
    var volVerifiedNote: String { s("Igualdade provada byte a byte entre os discos, não por nome nem por tamanho.", "Sameness proven byte for byte across the disks, not by name or size.", es: "Igualdad probada byte a byte entre los discos, no por nombre ni por tamaño.", fr: "Égalité prouvée octet par octet entre les disques, pas par nom ni par taille.", de: "Gleichheit Byte für Byte über die Datenträger bewiesen, nicht über Name oder Größe.", zh: "跨磁盘逐字节证明内容一致，而非按文件名或大小判断。", ko: "디스크 간 동일성을 이름이나 크기가 아니라 바이트 단위로 입증했습니다.") }
    func volSubtrees(_ n: Int, _ size: String) -> String {
        s("\(n) pasta(s) duplicada(s) por inteiro — \(size)", "\(n) folder(s) fully duplicated — \(size)", es: "\(n) carpeta(s) duplicada(s) por completo — \(size)", fr: "\(n) dossier(s) entièrement dupliqué(s) — \(size)", de: "\(n) Ordner vollständig doppelt — \(size)", zh: "\(n) 个文件夹完全重复——\(size)", ko: "폴더 \(n)개가 전체 중복 — \(size)")
    }
    var volShowInternal: String { s("incluir o que repete aqui dentro", "include what repeats inside", es: "incluir lo que se repite aquí dentro", fr: "inclure ce qui se répète ici", de: "auch hier drin Wiederholtes zeigen", zh: "包含本盘内的重复", ko: "이 디스크 내 중복 포함") }
    var volSearch: String { s("Buscar no caminho", "Search the path", es: "Buscar en la ruta", fr: "Rechercher dans le chemin", de: "Im Pfad suchen", zh: "搜索路径", ko: "경로 검색") }
    func volMinSize(_ mb: Int) -> String {
        mb == 0 ? s("todos os tamanhos", "any size", es: "todos los tamaños", fr: "toutes tailles", de: "jede Größe", zh: "全部大小", ko: "모든 크기")
                : s("a partir de \(mb) MB", "from \(mb) MB", es: "desde \(mb) MB", fr: "à partir de \(mb) Mo", de: "ab \(mb) MB", zh: "\(mb) MB 起", ko: "\(mb) MB 이상")
    }
    var volClearFilters: String { s("limpar filtros", "clear filters", es: "limpiar filtros", fr: "effacer les filtres", de: "Filter löschen", zh: "清除筛选", ko: "필터 지우기") }
    var volExportCSV: String { s("Exportar CSV", "Export CSV", es: "Exportar CSV", fr: "Exporter en CSV", de: "CSV exportieren", zh: "导出 CSV", ko: "CSV 내보내기") }
    var volBreakdown: String { s("Onde está o volume", "Where the bulk is", es: "Dónde está el volumen", fr: "Où se trouve le volume", de: "Wo die Masse liegt", zh: "空间分布", ko: "용량 분포") }
    var volNoExtension: String { s("(sem extensão)", "(no extension)", es: "(sin extensión)", fr: "(sans extension)", de: "(ohne Endung)", zh: "（无扩展名）", ko: "(확장자 없음)") }
    var volColPath: String { s("Caminho", "Path", es: "Ruta", fr: "Chemin", de: "Pfad", zh: "路径", ko: "경로") }
    var volColSize: String { s("Tamanho", "Size", es: "Tamaño", fr: "Taille", de: "Größe", zh: "大小", ko: "크기") }
    var volColCopies: String { s("Cópias", "Copies", es: "Copias", fr: "Copies", de: "Kopien", zh: "份数", ko: "사본") }
    var volColKeeper: String { s("Fica em", "Stays on", es: "Se queda en", fr: "Reste sur", de: "Bleibt auf", zh: "保留于", ko: "남는 위치") }
    var volColModified: String { s("Modificado", "Modified", es: "Modificado", fr: "Modifié", de: "Geändert", zh: "修改时间", ko: "수정") }
    var volRowAtRisk: String { s("Única outra cópia de uma foto ou vídeo.", "The only other copy of a photo or video.", es: "La única otra copia de una foto o vídeo.", fr: "La seule autre copie d'une photo ou vidéo.", de: "Die einzige weitere Kopie eines Fotos oder Videos.", zh: "某张照片或视频仅有的另一份副本。", ko: "사진 또는 동영상의 유일한 다른 사본입니다.") }
    func volRowCount(shown: Int, total: Int) -> String {
        shown == total ? s("\(total) arquivo(s)", "\(total) file(s)", es: "\(total) archivo(s)", fr: "\(total) fichier(s)", de: "\(total) Datei(en)", zh: "\(total) 个文件", ko: "파일 \(total)개")
                       : s("\(shown) de \(total) arquivo(s)", "\(shown) of \(total) file(s)", es: "\(shown) de \(total) archivo(s)", fr: "\(shown) sur \(total) fichier(s)", de: "\(shown) von \(total) Datei(en)", zh: "\(total) 个文件中的 \(shown) 个", ko: "파일 \(total)개 중 \(shown)개")
    }
    func volFilesCount(_ n: Int) -> String {
        s("\(n) arq.", "\(n) file(s)", es: "\(n) arch.", fr: "\(n) fich.", de: "\(n) Dat.", zh: "\(n) 个", ko: "\(n)개")
    }
    func volMoreRows(_ n: Int) -> String {
        s("+\(n) linhas", "+\(n) more", es: "+\(n) líneas", fr: "+\(n) lignes", de: "+\(n) weitere", zh: "还有 \(n) 行", ko: "\(n)개 더")
    }
    func volConfirmTitle(count: Int, size: String) -> String {
        s("Apagar \(count) arquivo(s) e liberar \(size)?", "Delete \(count) file(s) and free \(size)?", es: "¿Borrar \(count) archivo(s) y liberar \(size)?", fr: "Supprimer \(count) fichier(s) et libérer \(size) ?", de: "\(count) Datei(en) löschen und \(size) freigeben?", zh: "删除 \(count) 个文件并释放 \(size)？", ko: "파일 \(count)개를 삭제하고 \(size)를 확보할까요?")
    }
    func volConfirmRisk(_ n: Int) -> String {
        s("\(n) deles são a única outra cópia de uma foto ou vídeo.", "\(n) of them are the only other copy of a photo or video.", es: "\(n) de ellos son la única otra copia de una foto o vídeo.", fr: "\(n) d'entre eux sont la seule autre copie d'une photo ou vidéo.", de: "\(n) davon sind die einzige weitere Kopie eines Fotos oder Videos.", zh: "其中 \(n) 个是某张照片或视频仅有的另一份副本。", ko: "그중 \(n)개는 사진 또는 동영상의 유일한 다른 사본입니다.")
    }
    func volConfirmNoTrash(_ name: String) -> String {
        s("\(name) não tem Lixeira: a remoção é definitiva.", "\(name) has no Trash: removal is permanent.", es: "\(name) no tiene Papelera: la eliminación es definitiva.", fr: "\(name) n'a pas de corbeille : la suppression est définitive.", de: "\(name) hat keinen Papierkorb: das Entfernen ist endgültig.", zh: "\(name) 没有废纸篓：删除是永久性的。", ko: "\(name)에는 휴지통이 없습니다: 삭제는 영구적입니다.")
    }

    func dupPhaseText(_ phase: DupPhase) -> String {
        let body: String
        switch phase {
        case .listing:
            body = s("listando arquivos", "listing files", es: "listando archivos", fr: "liste des fichiers", de: "Dateien werden aufgelistet", zh: "正在列出文件", ko: "파일 목록 작성 중")
        case .comparing(let n):
            body = s("comparando as pontas de \(n) candidatos", "comparing the ends of \(n) candidates", es: "comparando los extremos de \(n) candidatos", fr: "comparaison des extrémités de \(n) candidats", de: "vergleiche die Enden von \(n) Kandidaten", zh: "正在比较 \(n) 个候选文件的首尾", ko: "후보 \(n)개의 양 끝 비교 중")
        case .hashing(let done, let total):
            body = s("verificando \(done)/\(total) arquivos por completo", "full-hashing \(done)/\(total) files", es: "verificando \(done)/\(total) archivos por completo", fr: "hachage complet de \(done)/\(total) fichiers", de: "vollständiges Hashen von \(done)/\(total) Dateien", zh: "正在完整校验 \(done)/\(total) 个文件", ko: "파일 \(done)/\(total)개 전체 해시 계산 중")
        case .verifying:
            body = s("conferindo byte a byte", "verifying byte for byte", es: "comprobando byte a byte", fr: "vérification octet par octet", de: "Byte-für-Byte-Prüfung", zh: "正在逐字节核对", ko: "바이트 단위로 검증 중")
        }
        return s("Etapa \(phase.step)/\(DupPhase.total) · \(body)…",
                 "Step \(phase.step)/\(DupPhase.total) · \(body)…",
                 es: "Paso \(phase.step)/\(DupPhase.total) · \(body)…",
                 fr: "Étape \(phase.step)/\(DupPhase.total) · \(body)…",
                 de: "Schritt \(phase.step)/\(DupPhase.total) · \(body)…",
                 zh: "第 \(phase.step)/\(DupPhase.total) 步 · \(body)…", ko: "\(phase.step)/\(DupPhase.total) 단계 · \(body)…")
    }
}
