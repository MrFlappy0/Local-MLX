import SwiftUI

/// The tile of a preset, or of a server that matches none.
struct MCPIcon: View {
    let preset: LocalMCPServerPreset?

    private var tint: Color {
        switch preset?.category {
        case .filesAndDocuments: .blue
        case .development: .indigo
        case .productivity: .purple
        case .research: .teal
        case .data: .orange
        case nil: .gray
        }
    }

    var body: some View {
        LocalMLXIconTile(symbol: preset?.symbolName ?? "server.rack", tint: tint)
    }
}
