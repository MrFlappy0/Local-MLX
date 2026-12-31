import SwiftUI

/// The filters people reach for, always in sight. The rest stays in the filter menu.
struct ModelCatalogFilterChips: View {
    @Binding var filters: ModelCatalogFilters
    @Binding var kind: LocalModelKind

    var body: some View {
        LocalMLXFlowLayout(spacing: LocalMLXTheme.Spacing.sm, lineSpacing: LocalMLXTheme.Spacing.sm) {
            chip(fitsTitle, isOn: filters.onlyFitsMemory) { filters.onlyFitsMemory.toggle() }
            chip("Vision", isOn: kind == .vision) { kind = kind == .vision ? .text : .vision }
            chip("Code", isOn: filters.section == .coding) { filters.toggle(.coding) }
            chip("Reasoning", isOn: filters.section == .reasoning) { filters.toggle(.reasoning) }
            chip("Lightweight", isOn: filters.section == .lightweight) { filters.toggle(.lightweight) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var fitsTitle: LocalizedStringKey {
        #if os(macOS)
        "Fits this Mac"
        #else
        UIDevice.current.userInterfaceIdiom == .pad ? "Fits this iPad" : "Fits this iPhone"
        #endif
    }

    private func chip(_ title: LocalizedStringKey, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: LocalMLXTheme.Spacing.xs) {
                // A mark, so the state does not rest on colour alone.
                if isOn {
                    Image(systemName: "checkmark")
                        .accessibilityHidden(true)
                }
                Text(title)
            }
        }
        .buttonStyle(.gaugeFilterChip(isActive: isOn))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

#Preview("Model Catalog Filter Chips") {
    @Previewable @State var filters = ModelCatalogFilters(section: .coding)
    @Previewable @State var kind = LocalModelKind.text
    ModelCatalogFilterChips(filters: $filters, kind: $kind)
        .padding()
        .frame(width: 340)
}
