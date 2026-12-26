import SwiftUI

extension EnvironmentValues {
    /// Off in previews, which must not reach the network.
    @Entry var loadsPublisherAvatars = true
}

/// The publisher's avatar, with a monogram while it loads or when there is none.
struct ModelFamilyIcon: View {
    let family: ModelFamily?
    var publisher: String?
    var size: CGFloat = 40

    @Environment(\.loadsPublisherAvatars) private var loadsAvatars
    @State private var avatar: CGImage?

    init(family: ModelFamily?, size: CGFloat = 40) {
        self.family = family
        publisher = family?.publisher
        self.size = size
    }

    init(repositoryID: String, size: CGFloat = 40) {
        family = ModelFamily.matching(repositoryID: repositoryID)
        publisher = ModelFamily.publisher(forRepositoryID: repositoryID)
        self.size = size
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        ZStack {
            if let avatar {
                Color.white
                Image(decorative: avatar, scale: 1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
            } else {
                monogram
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay { shape.strokeBorder(LocalMLXTheme.hairline, lineWidth: 1) }
        .accessibilityHidden(true)
        .task(id: publisher) {
            avatar = nil
            guard loadsAvatars, let publisher else { return }
            avatar = await PublisherAvatarStore.shared.image(for: publisher)
        }
    }

    private var monogram: some View {
        ZStack {
            Rectangle().fill((family?.tint ?? LocalMLXTheme.accent).gradient)
            if let initial = family?.name.first {
                Text(verbatim: String(initial).uppercased())
                    .font(.system(size: size * 0.5, weight: .bold, design: .rounded))
            } else {
                Image(systemName: "cpu")
                    .font(.system(size: size * 0.46, weight: .semibold))
            }
        }
        .foregroundStyle(.white)
    }
}

struct ModelCapabilityBadge: View {
    let capability: ModelFamily.Capability
    var showsTitle = true

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: capability.symbol)
            if showsTitle {
                Text(capability.title)
            }
        }
        .font(.caption2.weight(.semibold))
        .foregroundStyle(capability.tint)
        .padding(.horizontal, showsTitle ? 7 : 4)
        .padding(.vertical, 3)
        .background(capability.tint.opacity(0.14), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(capability.title))
    }
}

extension ModelCatalogEntry {
    /// Capabilities that the repository metadata actually supports.
    var capabilities: [ModelFamily.Capability] {
        var result: [ModelFamily.Capability] = []
        if kind == .vision { result.append(.vision) }
        if ModelCenterCatalogPolicy.isReasoningModel(repositoryID: id, tags: tags) { result.append(.reasoning) }
        if tags.contains(where: { $0.localizedCaseInsensitiveContains("tool") || $0.localizedCaseInsensitiveContains("function-calling") }) {
            result.append(.tools)
        }
        if ModelCenterCatalogPolicy.isLightweightModel(parameterCount: parameterCount, weightBytes: estimatedWeightBytes) {
            result.append(.compact)
        }
        return result
    }
}

struct ModelMemoryFitLabel: View {
    let weightBytes: Int64?
    var kvCacheBytesPerToken: Int64?
    @Environment(\.locale) private var locale

    var body: some View {
        let fit = ModelCenterCatalogPolicy.memoryFit(
            weightBytes: weightBytes,
            kvCacheBytesPerToken: kvCacheBytesPerToken,
            physicalMemoryBytes: ProcessInfo.processInfo.physicalMemory
        )
        Label(localizedString(String.LocalizationValue(fit.titleKey), locale: locale), systemImage: symbol(fit))
            .foregroundStyle(tint(fit))
    }

    private func symbol(_ fit: ModelMemoryFit) -> String {
        switch fit {
        case .likelyFits: "checkmark.circle"
        case .tight: "exclamationmark.circle"
        case .mayExceed: "xmark.circle"
        case .unknown: "questionmark.circle"
        }
    }

    private func tint(_ fit: ModelMemoryFit) -> Color {
        switch fit {
        case .likelyFits: LocalMLXTheme.successTint
        case .tight: LocalMLXTheme.warningTint
        case .mayExceed: LocalMLXTheme.dangerTint
        case .unknown: .secondary
        }
    }
}

struct ModelFamilyRow: View {
    let family: ModelFamily
    let installedCount: Int
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(alignment: .top, spacing: 12) {
                ModelFamilyIcon(family: family, size: 44)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(verbatim: family.name)
                            .font(.headline)
                        if installedCount > 0 {
                            Text("\(installedCount) installed")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Text(family.summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                    LocalMLXFlowLayout(spacing: 5, lineSpacing: 5) {
                        ForEach(family.capabilities) { ModelCapabilityBadge(capability: $0) }
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
