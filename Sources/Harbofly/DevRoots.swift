import Foundation

/// Pastas de projeto onde o scanner procura build artifacts.
///
/// Até a 1.18.3 era só `~/Development`. Um usuário guardava os projetos em outra
/// pasta (um projeto Rust com 44 GB de `target`) e o app não via nada. Agora:
/// - Detecta sozinho, sem ler nada de outros apps: pasta direto na home com pelo
///   menos 1 projeto dentro, pasta um nível abaixo com pelo menos 2, ou um
///   projeto solto direto na home. Projeto = pasta com `.git` ou arquivo de
///   projeto (`package.json`, `Cargo.toml`…). Medido em 2026-12-16 nesta
///   máquina: 0,04 s; achou ~/Development (61 projetos), ~/AndroidStudioProjects
///   e ~/tabtitle-demo.
/// - `~/Development` conta sempre que existir (era a pasta de todas as versões).
/// - O usuário acrescenta ou tira pastas nos ajustes.
/// Nunca detecta pasta protegida pelo macOS (Documentos, Mesa, Downloads: ler
/// lá dispara pedido de permissão), de nuvem (listar pode baixar ou travar, e
/// apagar se propaga) nem de outro volume (um servidor montado na home).
/// O usuário não pode acrescentar a home, nada acima dela, a Library nem pasta
/// escondida da home (~/.gradle, ~/.vscode: ferramentas, não projetos).
enum DevRoots {
    static let alwaysName = "Development"
    /// O que faz de uma pasta um projeto.
    static let markers = [
        ".git", "package.json", "Cargo.toml", "go.mod", "pyproject.toml", "requirements.txt", "Package.swift",
        "Podfile", "pom.xml", "build.gradle", "build.gradle.kts", "settings.gradle", "settings.gradle.kts",
        "Gemfile", "composer.json", "mix.exs", "pubspec.yaml", "deno.json", "build.zig", "stack.yaml",
        "CMakeLists.txt", "project.godot",
    ]
    /// Pastas da home que a detecção nem abre.
    static let skippedHomeFolders: Set<String> = [
        "Library", "Documents", "Desktop", "Downloads", "Pictures", "Movies", "Music", "Public", "Applications",
    ]
    /// Pastas de nuvem, por prefixo (`Dropbox (Pessoal)`, `OneDrive - Empresa`).
    static let skippedHomePrefixes = [
        "Dropbox", "Box", "OneDrive", "Google Drive", "Creative Cloud Files", "iCloud", "Nextcloud", "Sync",
        "MEGA", "SynologyDrive", "Proton Drive", "pCloud", "Yandex.Disk", "Seafile",
    ]
    /// Projetos mínimos para a pasta contar: direto na home basta 1 (~/Projects,
    /// ~/AndroidStudioProjects); um nível abaixo, 2 (uma pasta qualquer com um
    /// repo dentro não vira pasta de projetos).
    static let minProjectsTop = 1
    static let minProjectsNested = 2

    enum Origin: String { case detected, added }

    /// Uma pasta da lista dos ajustes. `excluded`: o usuário tirou da busca.
    struct Folder: Equatable, Identifiable {
        let url: URL
        let origin: Origin
        let excluded: Bool
        var id: String { url.path }
    }

    // MARK: detecção

    static func isProject(_ url: URL) -> Bool {
        markers.contains { name in
            var st = stat()
            return lstat(url.appendingPathComponent(name).path, &st) == 0
        }
    }

    /// Subpastas visíveis (sem links e sem as que começam com ponto).
    static func visibleSubfolders(_ url: URL) -> [URL] {
        DiskScanner.subdirectories(of: url.path)
            .filter { !$0.hasPrefix(".") }
            .map { url.appendingPathComponent($0, isDirectory: true) }
    }

    /// `url` tem pelo menos `n` projetos direto dentro? Para de contar ao chegar lá.
    static func hasProjects(_ url: URL, atLeast n: Int) -> Bool {
        var found = 0
        for sub in visibleSubfolders(url) where isProject(sub) {
            found += 1
            if found >= n { return true }
        }
        return false
    }

    static func isSkipped(_ name: String) -> Bool {
        skippedHomeFolders.contains(name) || skippedHomePrefixes.contains(where: name.hasPrefix)
    }

    /// Pastas de projeto achadas sozinhas, `~/Development` primeiro.
    static func detected(home: URL) -> [URL] {
        var out: [URL] = []
        let always = home.appendingPathComponent(alwaysName, isDirectory: true)
        if identity(always, followLink: true) != nil { out.append(always) }
        guard let homeDevice = device(home) else { return out }
        func sameVolume(_ u: URL) -> Bool { device(u) == homeDevice }
        for top in visibleSubfolders(home) where !isSkipped(top.lastPathComponent) && sameVolume(top) {
            if top.lastPathComponent == alwaysName { continue }
            if isProject(top) || hasProjects(top, atLeast: minProjectsTop) {
                out.append(top)
                continue
            }
            for nested in visibleSubfolders(top) where sameVolume(nested)
                && hasProjects(nested, atLeast: minProjectsNested) {
                out.append(nested)
            }
        }
        return out
    }

    /// Volume (`st_dev`) de uma pasta, sem seguir link.
    static func device(_ url: URL) -> dev_t? {
        var st = stat()
        return lstat(url.path, &st) == 0 ? st.st_dev : nil
    }

    /// O artifact está dentro de um projeto: a pasta-mãe dele, ou alguma acima
    /// até a raiz (inclusive), tem `.git` ou arquivo de projeto. Uma pasta `build`
    /// solta numa pasta de trabalho (fotos, PDFs) não é build de nada.
    static func isInsideProject(_ item: URL, root: URL) -> Bool {
        let rootPath = root.standardizedFileURL.path
        var dir = item.deletingLastPathComponent().standardizedFileURL
        while dir.path == rootPath || dir.path.hasPrefix(rootPath + "/") {
            if isProject(dir) { return true }
            if dir.path == rootPath { break }
            dir = dir.deletingLastPathComponent()
        }
        return false
    }

    /// A pasta pode ser pasta de projeto escolhida pelo usuário? Só dentro da
    /// home (não ela mesma, não a Library, não uma pasta escondida dela) ou
    /// dentro de um disco em /Volumes (não a raiz do disco). A home inteira
    /// levaria ~/.gradle (credenciais) e os node_modules das extensões do editor.
    static func isAllowedFolder(_ url: URL, home: URL) -> Bool {
        let path = url.standardizedFileURL.path
        let homePath = home.standardizedFileURL.path
        if path.hasPrefix(homePath + "/") {
            let rest = path.dropFirst(homePath.count + 1).split(separator: "/")
            guard let first = rest.first else { return false }
            return !first.hasPrefix(".") && first != "Library"
        }
        let comps = url.standardizedFileURL.pathComponents   // ["/", "Volumes", "<disco>", …]
        return comps.count >= 4 && comps[1] == "Volumes"
    }

    /// O caminho é uma pasta tirada da busca, ou está dentro de uma.
    static func isUnderExcluded(_ path: String, _ excluded: Set<String>) -> Bool {
        excluded.contains { path == $0 || path.hasPrefix($0 + "/") }
    }

    // MARK: ajustes do usuário

    static func added(_ d: UserDefaults) -> [String] { d.stringArray(forKey: Prefs.projectFoldersAdded) ?? [] }
    static func excludedPaths(_ d: UserDefaults) -> Set<String> {
        Set(d.stringArray(forKey: Prefs.projectFoldersExcluded) ?? [])
    }

    /// Detectadas + acrescentadas, cada pasta uma vez só (o APFS não diferencia
    /// maiúsculas e uma pode ser link para outra). Inclui as que o usuário tirou,
    /// marcadas, para a tela poder devolvê-las, mesmo que a detecção não as ache
    /// mais (uma pasta-mãe pode ter virado pasta de projetos).
    static func folders(home: URL, defaults d: UserDefaults = .standard) -> [Folder] {
        let excluded = excludedPaths(d)
        var out: [Folder] = []
        var seen = Set<String>()
        let addedURLs = added(d).map { URL(fileURLWithPath: $0, isDirectory: true) }
            .filter { isAllowedFolder($0, home: home) }   // os defaults podem ter sido editados à mão
        let candidates = detected(home: home).map { ($0, Origin.detected) }
            + addedURLs.map { ($0, Origin.added) }
            + excluded.sorted().map { (URL(fileURLWithPath: $0, isDirectory: true), Origin.detected) }
        for (url, origin) in candidates {
            guard let id = identity(url, followLink: true), seen.insert(id).inserted else { continue }
            out.append(Folder(url: url, origin: origin, excluded: excluded.contains(url.path)))
        }
        return out
    }

    /// O que o scanner percorre: as pastas da lista que não foram tiradas.
    static func existing(home: URL, defaults: UserDefaults = .standard) -> [URL] {
        folders(home: home, defaults: defaults).filter { !$0.excluded }.map(\.url)
    }

    /// Acrescenta uma pasta escolhida pelo usuário. Se ela estava tirada da
    /// busca, só volta; se já está na lista, não repete. false = pasta recusada
    /// (ver `isAllowedFolder`).
    @discardableResult
    static func add(_ url: URL, home: URL, defaults d: UserDefaults = .standard) -> Bool {
        guard isAllowedFolder(url, home: home) else { return false }
        let path = url.standardizedFileURL.path
        var excluded = excludedPaths(d)
        if let current = folders(home: home, defaults: d).first(where: {
            identity($0.url, followLink: true) == identity(url, followLink: true)
        }) {
            excluded.remove(current.url.path)
            d.set(Array(excluded).sorted(), forKey: Prefs.projectFoldersExcluded)
            return true
        }
        d.set(added(d) + [path], forKey: Prefs.projectFoldersAdded)
        return true
    }

    /// Liga ou desliga a busca numa pasta da lista.
    static func setExcluded(_ folder: Folder, _ excluded: Bool, defaults d: UserDefaults = .standard) {
        var set = excludedPaths(d)
        if excluded { set.insert(folder.url.path) } else { set.remove(folder.url.path) }
        d.set(Array(set).sorted(), forKey: Prefs.projectFoldersExcluded)
    }

    /// Esquece uma pasta acrescentada pelo usuário.
    static func forget(_ folder: Folder, defaults d: UserDefaults = .standard) {
        d.set(added(d).filter { $0 != folder.url.path }, forKey: Prefs.projectFoldersAdded)
        var set = excludedPaths(d)
        set.remove(folder.url.path)
        d.set(Array(set).sorted(), forKey: Prefs.projectFoldersExcluded)
    }

    // MARK: utilitários

    /// `dispositivo:inode` de uma pasta (nil se não existe ou não é pasta).
    static func identity(_ url: URL, followLink: Bool) -> String? {
        var st = stat()
        let r = followLink ? stat(url.path, &st) : lstat(url.path, &st)
        guard r == 0, st.st_mode & S_IFMT == S_IFDIR else { return nil }
        return "\(st.st_dev):\(st.st_ino)"
    }

    /// O caminho está dentro de alguma das raízes?
    static func contains(_ path: String, roots: [URL]) -> Bool {
        roots.contains { path.hasPrefix($0.path + "/") }
    }
}
