import Foundation

/// "Hibernar" artefatos de build de projetos parados: compacta a pasta (ex.:
/// node_modules) num .zip guardado pelo app e manda o original pra Lixeira.
/// Restaurar devolve a pasta exata, sem baixar nada de novo. O código do
/// projeto nunca é tocado: só pastas que o scanner já classifica como artifact.
///
/// Ordem de segurança: o original só sai depois que o zip foi conferido
/// (mesmo nº de arquivos dentro dele e na pasta); a restauração só manda o zip
/// pra Lixeira depois de conferir a pasta descompactada.
enum Hibernation {
    struct Record: Codable, Equatable, Identifiable {
        let id: String
        let originalPath: String
        let archivePath: String
        let originalBytes: Int64
        let archiveBytes: Int64
        /// Arquivos e symlinks (sem contar pastas) na pasta original.
        let files: Int
        let date: Double
        var name: String {
            let u = URL(fileURLWithPath: originalPath)
            return "\(u.deletingLastPathComponent().lastPathComponent)/\(u.lastPathComponent)"
        }
    }

    enum Failure: Error, Equatable {
        case notADirectory, symlink, destinationExists, parentMissing, archiveMissing
        case tool(String)
        /// Alguma parte da pasta não pôde ser lida (permissão): não hiberna.
        case unreadable
        /// Restaurado e conferido, mas o zip não foi pra Lixeira (continua guardado).
        case archiveKept(String)
        /// Conferência falhou: arquivos esperados × encontrados.
        case mismatch(expected: Int, found: Int)
        case trash(String)
    }

    static let dittoPath = "/usr/bin/ditto"
    static let zipinfoPath = "/usr/bin/zipinfo"
    static let unzipPath = "/usr/bin/unzip"
    /// Pasta de metadados que o `ditto --sequesterRsrc` cria no zip.
    static let sequesterPrefix = "__MACOSX/"
    static let indexName = "index.json"

    static var defaultDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Harbofly/Hibernated")
    }

    // MARK: elegibilidade

    /// Artefato de build (do scanner de desenvolvimento) de projeto parado e
    /// sem trabalho não salvo.
    static func eligible(_ t: CleanTarget, devRoot: URL, staleDays: Int = Prefs.staleThresholdDays,
                         watched: [String] = WatchedFolders.paths()) -> Bool {
        guard !WatchedFolders.blocksDelete(t, watched: watched) else { return false }
        guard t.tier == .safe, !t.unsavedWork, !t.isWorktree, !t.isGitGC, !t.isDocker,
              let days = t.staleDays, days >= staleDays else { return false }
        let root = devRoot.standardizedFileURL.path + "/"
        return t.url.standardizedFileURL.path.hasPrefix(root)
            && DiskScanner.artifactNames.contains(t.url.lastPathComponent)
    }

    // MARK: índice

    /// Pra UI: índice ausente ou ilegível = lista vazia.
    static func records(in dir: URL = defaultDirectory) -> [Record] {
        ((try? loadRecords(in: dir)) ?? []).sorted { $0.date > $1.date }
    }

    /// Pro caminho de gravação: ausente = vazio, mas ilegível LANÇA. Sem isso a
    /// próxima gravação sobrescreveria o índice e os zips antigos sumiriam da
    /// lista (com os originais talvez já fora da Lixeira).
    static func loadRecords(in dir: URL) throws -> [Record] {
        let url = dir.appendingPathComponent(indexName)
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        return try JSONDecoder().decode([Record].self, from: Data(contentsOf: url))
    }

    private static func save(_ list: [Record], in dir: URL) throws {
        let data = try JSONEncoder().encode(list)
        try data.write(to: dir.appendingPathComponent(indexName), options: .atomic)
    }

    // MARK: hibernar

    /// `trash` recebe a pasta original depois do zip conferido (injetado nos testes).
    static func hibernate(_ src: URL, in dir: URL = defaultDirectory,
                          now: Double = Date().timeIntervalSince1970,
                          trash: (URL) throws -> Void) throws -> Record {
        let fm = FileManager.default
        let values = try? src.resourceValues(forKeys: [.isSymbolicLinkKey, .isDirectoryKey])
        guard values?.isSymbolicLink != true else { throw Failure.symlink }
        guard values?.isDirectory == true else { throw Failure.notADirectory }
        // Índice ilegível: para antes de mexer em qualquer coisa.
        let existing = try loadRecords(in: dir)

        guard let (files, bytes) = countFiles(src) else { throw Failure.unreadable }
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let id = UUID().uuidString
        let partial = dir.appendingPathComponent("\(id).zip.partial")
        let archive = dir.appendingPathComponent("\(id).zip")
        func discard() { try? fm.removeItem(at: partial); try? fm.removeItem(at: archive) }

        let out = run(dittoPath, ["-c", "-k", "--sequesterRsrc", "--keepParent", src.path, partial.path])
        guard out.ok else { discard(); throw Failure.tool(out.err) }
        let found = archiveFileCount(partial)
        guard found == files else { discard(); throw Failure.mismatch(expected: files, found: found ?? -1) }
        // A contagem lê só o índice do zip; o CRC de cada entrada prova os dados.
        let crc = run(unzipPath, ["-tqq", partial.path])
        guard crc.ok else { discard(); throw Failure.tool(crc.err.isEmpty ? "CRC" : crc.err) }
        do { try fm.moveItem(at: partial, to: archive) } catch { discard(); throw Failure.tool(error.localizedDescription) }

        let archiveBytes = ((try? fm.attributesOfItem(atPath: archive.path))?[.size] as? NSNumber)?.int64Value ?? 0
        let record = Record(id: id, originalPath: src.standardizedFileURL.path, archivePath: archive.path,
                            originalBytes: bytes, archiveBytes: archiveBytes, files: files, date: now)
        // O original só sai depois do zip conferido e registrado.
        do { try save(existing + [record], in: dir) } catch { discard(); throw Failure.tool(error.localizedDescription) }
        do {
            try trash(src)
        } catch {
            // Sem o original na Lixeira, o zip seria uma cópia a mais: desfaz.
            try? save(existing, in: dir)
            discard()
            throw Failure.trash(error.localizedDescription)
        }
        return record
    }

    // MARK: restaurar

    /// Prefixo da pasta temporária de restauração, ao lado do destino.
    static let restoreTempPrefix = ".harbofly-restore-"

    /// Descompacta numa pasta temporária ao lado do destino, confere ali e só
    /// então renomeia pro lugar (o rename falha se o destino reapareceu no meio).
    /// `trash` recebe o zip depois da pasta restaurada e conferida.
    static func restore(_ r: Record, in dir: URL = defaultDirectory,
                        trash: (URL) throws -> Void) throws {
        let fm = FileManager.default
        let dest = URL(fileURLWithPath: r.originalPath)
        let archive = URL(fileURLWithPath: r.archivePath)
        let existing = try loadRecords(in: dir)
        guard fm.fileExists(atPath: archive.path) else { throw Failure.archiveMissing }
        // Nunca sobrescreve: se o projeto já recriou a pasta (npm install), para.
        // (destinationOfSymbolicLink pega também symlink quebrado no destino.)
        guard !fm.fileExists(atPath: dest.path),
              (try? fm.destinationOfSymbolicLink(atPath: dest.path)) == nil else { throw Failure.destinationExists }
        let parent = dest.deletingLastPathComponent()
        guard fm.fileExists(atPath: parent.path) else { throw Failure.parentMissing }

        let temp = parent.appendingPathComponent(restoreTempPrefix + r.id)
        let staged = temp.appendingPathComponent(dest.lastPathComponent)
        // A temporária é só nossa (nome com o id do registro): pode sair inteira.
        func dropTemp() { try? fm.removeItem(at: temp) }
        dropTemp()
        let out = run(dittoPath, ["-x", "-k", archive.path, temp.path])
        guard out.ok else { dropTemp(); throw Failure.tool(out.err) }
        guard let found = countFiles(staged)?.files, found == r.files else {
            let found = countFiles(staged)?.files ?? -1
            dropTemp()
            throw Failure.mismatch(expected: r.files, found: found)
        }
        do { try fm.moveItem(at: staged, to: dest) } catch { dropTemp(); throw Failure.destinationExists }
        dropTemp()
        // Restaurado e conferido. Daqui pra frente nada desfaz a pasta: se o zip
        // não for pra Lixeira, fica no lugar, mas o registro sai (a pasta voltou).
        try? save(existing.filter { $0.id != r.id }, in: dir)
        do { try trash(archive) } catch { throw Failure.archiveKept(error.localizedDescription) }
    }

    // MARK: contagem

    /// Arquivos + symlinks (sem pastas) e bytes alocados. Não segue symlinks.
    /// nil se alguma parte não pôde ser lida: conferir só o que deu pra ler
    /// deixaria passar uma subpasta sem permissão que o zip também pulou.
    static func countFiles(_ dir: URL) -> (files: Int, bytes: Int64)? {
        let keys: [URLResourceKey] = [.isDirectoryKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey]
        var failed = false
        guard let en = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: keys, options: [],
                                                      errorHandler: { _, _ in failed = true; return false }) else {
            return nil
        }
        var files = 0
        var bytes: Int64 = 0
        for case let u as URL in en {
            guard let v = try? u.resourceValues(forKeys: Set(keys)) else { failed = true; break }
            if v.isDirectory == true && v.isSymbolicLink != true { continue }
            files += 1
            bytes += Int64(v.totalFileAllocatedSize ?? 0)
        }
        return failed ? nil : (files, bytes)
    }

    /// Entradas de arquivo no zip (sem pastas e sem os metadados do ditto).
    static func archiveFileCount(_ zip: URL) -> Int? {
        let out = run(zipinfoPath, ["-1", zip.path])
        guard out.ok else { return nil }
        return countArchiveEntries(out.out)
    }

    static func countArchiveEntries(_ listing: String) -> Int {
        listing.split(separator: "\n").filter {
            !$0.hasSuffix("/") && !$0.hasPrefix(sequesterPrefix)
        }.count
    }

    /// stdout por pipe (lido até o fim antes de esperar); stderr vai pra um
    /// arquivo, pra milhares de avisos nunca encherem um pipe e travarem a ferramenta.
    private static func run(_ tool: String, _ args: [String]) -> (ok: Bool, out: String, err: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool)
        p.arguments = args
        p.standardInput = FileHandle.nullDevice
        let out = Pipe()
        p.standardOutput = out
        let errURL = FileManager.default.temporaryDirectory.appendingPathComponent("harbofly-\(UUID().uuidString).err")
        FileManager.default.createFile(atPath: errURL.path, contents: nil)
        defer { try? FileManager.default.removeItem(at: errURL) }
        guard let errHandle = try? FileHandle(forWritingTo: errURL) else { return (false, "", "stderr") }
        p.standardError = errHandle
        do { try p.run() } catch { return (false, "", error.localizedDescription) }
        let o = out.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        try? errHandle.close()
        let e = (try? Data(contentsOf: errURL)) ?? Data()
        let errText = String(decoding: e.prefix(2_000), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return (p.terminationStatus == 0, String(decoding: o, as: UTF8.self), errText)
    }
}

/// Estado da hibernação pra UI: lista de hibernados e a operação em andamento.
/// O trabalho (zip + conferência) roda fora da main.
final class HibernationManager: ObservableObject {
    static let shared = HibernationManager()

    @Published private(set) var records: [Hibernation.Record] = Hibernation.records()
    /// Caminho sendo hibernado ou restaurado agora (nil = nada rodando).
    @Published private(set) var busyPath: String?
    @Published var lastError: String?

    static var devRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Development")
    }

    private static func moveToTrash(_ u: URL) throws {
        try FileManager.default.trashItem(at: u, resultingItemURL: nil)
    }

    func hibernate(_ t: CleanTarget, scanner: DiskScanner) {
        guard busyPath == nil, Hibernation.eligible(t, devRoot: Self.devRoot) else { return }
        busyPath = t.url.path
        lastError = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Hibernation.hibernate(t.url, trash: Self.moveToTrash) }
            DispatchQueue.main.async {
                self.busyPath = nil
                self.records = Hibernation.records()
                switch result {
                case .success(let r):
                    scanner.targets.removeAll { $0.url == t.url }
                    Analytics.hibernation("hibernated", bytes: r.originalBytes - r.archiveBytes)
                case .failure(let e):
                    self.lastError = L10n.hibernateFailed(Self.describe(e))
                    Analytics.hibernation("failed", bytes: 0)
                }
            }
        }
    }

    func restore(_ r: Hibernation.Record) {
        guard busyPath == nil else { return }
        busyPath = r.originalPath
        lastError = nil
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Hibernation.restore(r, trash: Self.moveToTrash) }
            DispatchQueue.main.async {
                self.busyPath = nil
                self.records = Hibernation.records()
                switch result {
                case .success: Analytics.hibernation("restored", bytes: r.originalBytes)
                case .failure(Hibernation.Failure.archiveKept(let msg)):
                    // A pasta voltou; só o zip ficou guardado (não foi pra Lixeira).
                    self.lastError = L10n.restoredArchiveKept(msg)
                    Analytics.hibernation("restored", bytes: r.originalBytes)
                case .failure(let e):
                    self.lastError = L10n.restoreFailed(Self.describe(e))
                    Analytics.hibernation("restore_failed", bytes: 0)
                }
            }
        }
    }

    private static func describe(_ e: Error) -> String {
        switch e as? Hibernation.Failure {
        case .destinationExists?: return L10n.hibernateDestinationExists
        case .parentMissing?: return L10n.hibernateParentMissing
        case .archiveMissing?: return L10n.hibernateArchiveMissing
        case .mismatch(let expected, let found)?: return L10n.hibernateMismatch(expected: expected, found: found)
        case .symlink?, .notADirectory?: return L10n.hibernateNotAFolder
        case .unreadable?: return L10n.hibernateUnreadable
        case .tool(let msg)?, .trash(let msg)?, .archiveKept(let msg)?: return msg
        case nil: return e.localizedDescription
        }
    }
}
