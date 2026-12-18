import SwiftUI

// MARK: - Painel lateral das telas da janela

/// Lista à esquerda e painel à direita, como na Limpeza: o painel mostra o item
/// em destaque e a ação principal (desenho da 2.0, Claude Design, 2026-12-16).
struct ListWithInspector<List: View, Panel: View>: View {
    private let list: List
    private let panel: Panel

    init(@ViewBuilder list: () -> List, @ViewBuilder inspector: () -> Panel) {
        self.list = list()
        self.panel = inspector()
    }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            list.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) { panel }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: ContentView.inspectorWidth)
        }
    }
}

extension View {
    /// Cartão do painel lateral, com o mesmo visual dos cartões da Limpeza.
    func inspectorCard() -> some View {
        padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.10)))
    }
}
