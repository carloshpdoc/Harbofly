import XCTest
@testable import Harbofly

/// Leitura das duplicatas (2.1.1): erro de leitura nunca vira "igual". Antes, o
/// erro no meio da leitura virava "fim do arquivo": um arquivo só na nuvem com o
/// iCloud fora do ar abre, mas a leitura falha, e dois desses saíam idênticos.
final class DuplicatesReadTests: XCTestCase {
    private struct ReadFailed: Error {}

    /// Leitor que entrega os pedaços e depois termina (`nil`), como o FileHandle.
    private func reader(_ chunks: [Data], failAt: Int? = nil) -> () throws -> Data? {
        var i = 0
        return {
            defer { i += 1 }
            if i == failAt { throw ReadFailed() }
            return i < chunks.count ? chunks[i] : nil
        }
    }

    /// Vale para as duplicatas e para o clone, que conferem com a mesma função.
    func testReadErrorIsNeverEqual() {
        let a = Data(repeating: 1, count: 10)
        // Os dois falham no mesmo ponto: antes, os dois viravam "vazios" e "iguais".
        XCTAssertFalse(APFSClone.streamsEqual(reader([a, a], failAt: 1), reader([a, a], failAt: 1)))
        XCTAssertFalse(APFSClone.streamsEqual(reader([a]), reader([a], failAt: 0)))
        XCTAssertTrue(APFSClone.streamsEqual(reader([a, a]), reader([a, a])), "sem erro, iguais continuam iguais")
        XCTAssertFalse(APFSClone.streamsEqual(reader([a]), reader([a, a])), "um termina antes: diferentes")
    }

    func testReadErrorHasNoHash() {
        let s = DuplicateScanner()
        let a = Data(repeating: 2, count: 10)
        XCTAssertNil(s.hashStream(reader([a, a], failAt: 1)))
        XCTAssertEqual(s.hashStream(reader([a, a])), s.hashStream(reader([a + a])),
                       "o hash é do conteúdo, não de como foi lido")
    }
}
