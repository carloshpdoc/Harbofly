import Foundation

/// O que pode sair como `category` no analytics. Lista de permitidos: só nomes
/// genéricos que o próprio app conhece. Todo o resto vira um nome genérico.
///
/// Por que existe (medido no GA4 em 2026-12-09, 90 dias): sem filtro, a categoria
/// caía no nome da pasta e vazaram nomes de projetos e pastas pessoais (de
/// ~/.cache), bundle IDs de apps instalados e o modelo/versão do iPhone de cada
/// pessoa (iOS DeviceSupport). Isso contradiz a página de privacidade.
enum AnalyticsCategory {

    /// Nomes que o app cria (categoryOverride, scanners próprios, CleanLog).
    static let appLabels: Set<String> = [
        "DerivedData", "Docker", "git", "worktree", "AppUpdater", "ClaudeCode", "CursorAgent", "Codex",
        "vm_bundles", "AppInstallationBinaryDeltas", "Toolchains-disabled", "simulators", "simRuntimes",
        "duplicates", "duplicates_clone", "uninstall", "crossvolume", "XCTestDevices", "CoreSimulator",
        "iOS DeviceSupport", "DeviceSupport", "Trash", "snapshots", "purgeable",
        "TempClaude", "TempXcode", "TempTests", "TempRuntime", "TempLog", "TempOther",
        "TempCursor", "CursorAgentApp", "git_ignored", "watched",
    ]

    /// Ferramentas públicas que usam ~/.cache (padrão XDG). Curada à mão: nome
    /// fora daqui em ~/.cache pode ser de projeto pessoal.
    static let dotCacheTools: Set<String> = [
        "huggingface", "lm-studio", "pip", "uv", "puppeteer", "ms-playwright", "prisma", "torch",
        "whisper", "selenium", "chroma", "pre-commit", "kagglehub", "fontconfig", "gh", "opencode",
        "codex-runtimes", "github-copilot", "firebase", "tuist", "mongodb-binaries", "node",
        "chrome-devtools-mcp", "nvim", "bower", "act", "ty", "n8n", "expo-build-cache", "frida",
        "ccusage", "pnpm", "yarn", "deno", "bun", "go-build", "golangci-lint", "ruff", "mypy",
        "pypoetry", "poetry", "conda", "typescript", "electron", "electron-builder", "node-gyp",
        "Cypress", "cypress", "mise", "starship", "zig", "bazel", "turbo", "sccache", "helm",
        "docker", "jetbrains", "JetBrains", "ollama", "models",
    ]

    /// Todos os nomes aceitos como estão.
    static let known: Set<String> = {
        let library = DiskScanner.librarySpecs.map { ($0.0 as NSString).lastPathComponent }
        let names = DiskScanner.librarySpecs.map { $0.1 }
        return appLabels.union(dotCacheTools).union(DiskScanner.artifactNames)
            .union(library).union(names)
    }()

    /// Prefixo de categorias dinâmicas cujo sufixo é nome de ferramenta
    /// (runtime:nvm:node).
    static let runtimePrefix = "runtime:"

    static func sanitize(_ raw: String) -> String {
        if known.contains(raw) { return raw }
        if raw.hasPrefix(runtimePrefix) {
            // runtime:<gerenciador>:<ferramenta>: nomes de ferramentas públicas.
            let parts = raw.split(separator: ":").map(String.init)
            let ok = parts.count == 3 && parts[1...].allSatisfy {
                $0.count <= 20 && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
            }
            return ok ? raw : "runtime:other"
        }
        // Pasta de app em Application Support (appsupport:<App>) ou bundle id:
        // revela que app a pessoa tem.
        if raw.hasPrefix("appsupport:") { return "appsupport" }
        if isReverseDNS(raw) { return "app_data" }
        // iOS DeviceSupport: "iPhone16,1 27.0 (24A5390f)" / "16.6 (20G75) arm64e".
        if isDeviceSupport(raw) { return "DeviceSupport" }
        return "other"
    }

    static func isReverseDNS(_ s: String) -> Bool {
        let parts = s.split(separator: ".")
        guard parts.count >= 3, let first = parts.first else { return false }
        return first.count <= 6 && first.allSatisfy { $0.isLowercase || $0.isNumber }
    }

    static func isDeviceSupport(_ s: String) -> Bool {
        s.range(of: #"^(iPhone|iPad|iPod|Watch|AppleTV|RealityDevice)\d+,\d+ "#, options: .regularExpression) != nil
            || s.range(of: #"^\d+\.\d+(\.\d+)? \("#, options: .regularExpression) != nil
    }
}
