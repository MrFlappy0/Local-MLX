import SwiftUI

/// Modal presentation of `ModelCatalogDetailView` for narrow layouts.
struct ModelCatalogDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let detail: ModelCatalogDetailView

    var body: some View {
        NavigationStack {
            detail
                .localizedNavigationTitle("Model Details")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Close") { dismiss() }
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 520, idealWidth: 640, minHeight: 480, idealHeight: 620)
        #endif
    }
}
