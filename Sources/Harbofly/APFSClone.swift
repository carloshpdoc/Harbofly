import Foundation
import Darwin

/// "Liberar sem apagar": troca uma cópia duplicada por um clone APFS do
/// original. Os dois caminhos continuam existindo com o mesmo conteúdo, mas o
/// disco guarda os blocos uma vez só. Nada vai pra Lixeira.
///
/// Cada passo falha fechado: qualquer dúvida deixa a cópia como estava.
enum APFSClone {

    enum Outcome: Equatable {
        case cloned
        /// Não elegível; a cópia fica intacta. Motivo genérico pro analytics.
        case skipped(String)
        /// Tentou e não conseguiu; a cópia fica intacta (o temporário é removido).
        case failed(String)
    }

    /// Troca `copy` por um clone de `keeper`, preservando os metadados da cópia
    /// (permissões, xattrs/etiquetas, datas). Pré-condições, todas reconferidas
    /// aqui na hora (o scan pode ser velho):
    /// - os dois são arquivos comuns, no mesmo volume APFS;
    /// - a cópia não tem outro hard link nem flag de imutável/append;
    /// - os dois têm `expectedSize` bytes e conteúdo idêntico byte a byte.
    /// A troca final é um rename(2) atômico do temporário por cima da cópia.
    static func replaceWithClone(copy: URL, keeper: URL, expectedSize: Int64) -> Outcome {
        var sc = stat(), sk = stat()
        guard lstat(copy.path, &sc) == 0, lstat(keeper.path, &sk) == 0 else { return .skipped("notFound") }
        guard (sc.st_mode & S_IFMT) == S_IFREG, (sk.st_mode & S_IFMT) == S_IFREG else { return .skipped("notRegular") }
        guard sc.st_dev == sk.st_dev else { return .skipped("otherVolume") }
        guard !(sc.st_dev == sk.st_dev && sc.st_ino == sk.st_ino) else { return .skipped("sameFile") }
        guard sc.st_nlink == 1 else { return .skipped("hardLink") }
        let lockFlags = UInt32(UF_IMMUTABLE | UF_APPEND | SF_IMMUTABLE | SF_APPEND)
        guard sc.st_flags & lockFlags == 0, sk.st_flags & lockFlags == 0 else { return .skipped("locked") }
        guard Int64(sc.st_size) == expectedSize, Int64(sk.st_size) == expectedSize else { return .skipped("changed") }
        guard isAPFS(copy.deletingLastPathComponent()) else { return .skipped("notAPFS") }
        guard bytesEqual(copy, keeper) else { return .skipped("changed") }

        let tmp = copy.deletingLastPathComponent()
            .appendingPathComponent(".harbofly-clone-\(UUID().uuidString).tmp")
        func fail(_ why: String) -> Outcome {
            unlink(tmp.path)
            return .failed(why)
        }
        guard clonefile(keeper.path, tmp.path, UInt32(CLONE_NOFOLLOW)) == 0 else { return fail("clone") }
        // Metadados da cópia por cima do clone: modo, flags (ex.: oculto), dono,
        // ACL, xattrs (etiquetas).
        let meta = copyfile_flags_t(COPYFILE_METADATA) | copyfile_flags_t(COPYFILE_STAT)
        guard copyfile(copy.path, tmp.path, nil, meta) == 0 else { return fail("metadata") }
        // Datas da cópia (criação/modificação). Falhar aqui aborta: não troca
        // um arquivo por outro com data diferente sem avisar.
        do {
            let attrs = try FileManager.default.attributesOfItem(atPath: copy.path)
            var dates: [FileAttributeKey: Any] = [:]
            if let m = attrs[.modificationDate] { dates[.modificationDate] = m }
            if let c = attrs[.creationDate] { dates[.creationDate] = c }
            try FileManager.default.setAttributes(dates, ofItemAtPath: tmp.path)
        } catch { return fail("metadata") }
        var st = stat()
        guard lstat(tmp.path, &st) == 0, Int64(st.st_size) == expectedSize else { return fail("verify") }
        // O original pode ter sido salvo/editado depois da verificação (inclusive
        // mantendo o tamanho): o clone teria o conteúdo NOVO. Confere o clone
        // contra a cópia byte a byte — só troca se for exatamente o mesmo conteúdo.
        guard bytesEqual(tmp, copy) else { return fail("changed") }
        // Última conferência: a cópia não mudou desde a verificação. ctime não
        // dá pra forjar com utimes (mtime dá).
        var sc2 = stat()
        guard lstat(copy.path, &sc2) == 0, sc2.st_ino == sc.st_ino, sc2.st_size == sc.st_size,
              sc2.st_mtimespec.tv_sec == sc.st_mtimespec.tv_sec,
              sc2.st_mtimespec.tv_nsec == sc.st_mtimespec.tv_nsec,
              sc2.st_ctimespec.tv_sec == sc.st_ctimespec.tv_sec,
              sc2.st_ctimespec.tv_nsec == sc.st_ctimespec.tv_nsec else { return fail("changed") }
        guard rename(tmp.path, copy.path) == 0 else { return fail("rename") }
        return .cloned
    }

    static func isAPFS(_ dir: URL) -> Bool {
        var fs = statfs()
        guard statfs(dir.path, &fs) == 0 else { return false }
        let name = withUnsafeBytes(of: fs.f_fstypename) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        return name == "apfs"
    }

    /// Espaço livre do volume (statfs), pra medir o liberado de verdade.
    static func freeBytes(_ url: URL) -> Int64 {
        var fs = statfs()
        guard statfs(url.path, &fs) == 0 else { return 0 }
        return Int64(fs.f_bavail) * Int64(fs.f_bsize)
    }

    static func bytesEqual(_ a: URL, _ b: URL) -> Bool {
        guard let fa = try? FileHandle(forReadingFrom: a),
              let fb = try? FileHandle(forReadingFrom: b) else { return false }
        defer { try? fa.close(); try? fb.close() }
        return streamsEqual({ try autoreleasepool { try fa.read(upToCount: 1 << 20) } },
                            { try autoreleasepool { try fb.read(upToCount: 1 << 20) } })
    }

    /// Compara dois fluxos pedaço a pedaço (`nil` do leitor = fim). Erro de
    /// leitura em qualquer um é "diferente", nunca "igual": antes o erro virava
    /// "fim do arquivo", e dois arquivos que davam erro no mesmo ponto (só na
    /// nuvem com o iCloud fora do ar, EIO) saíam idênticos. Aqui isso deixava
    /// trocar uma cópia editada pelo clone do original; nas duplicatas, punha a
    /// cópia na lista de apagar.
    static func streamsEqual(_ a: () throws -> Data?, _ b: () throws -> Data?) -> Bool {
        while true {
            let da: Data, db: Data
            do {
                da = try a() ?? Data()
                db = try b() ?? Data()
            } catch {
                return false
            }
            if da != db { return false }
            if da.isEmpty { return true }
        }
    }
}
