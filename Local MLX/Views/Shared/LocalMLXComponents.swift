import SwiftUI

/// Wrapping horizontal layout that adapts cleanly across window widths and longer translations.
nonisolated struct LocalMLXFlowLayout: Layout {
    var spacing: CGFloat = 8
    var lineSpacing: CGFloat = 6

    private nonisolated struct RowLayout {
        var indices: [Int] = []
        var sizes: [CGSize] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    nonisolated func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let computed = layoutRows(maxWidth: proposal.width, subviews: subviews)
        let resolvedWidth: CGFloat
        if let proposedWidth = proposal.width, proposedWidth.isFinite {
            resolvedWidth = min(proposedWidth, computed.maxRowWidth)
        } else {
            resolvedWidth = computed.maxRowWidth
        }
        return CGSize(
            width: resolvedWidth,
            height: computed.totalHeight
        )
    }

    nonisolated func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        let computed = layoutRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in computed.rows {
            var x = bounds.minX
            for (offset, subviewIndex) in row.indices.enumerated() {
                let size = row.sizes[offset]
                let yOffset = (row.height - size.height) / 2
                subviews[subviewIndex].place(
                    at: CGPoint(x: x, y: y + yOffset),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: size.width, height: size.height)
                )
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private nonisolated func layoutRows(
        maxWidth: CGFloat?,
        subviews: Subviews
    ) -> (rows: [RowLayout], totalHeight: CGFloat, maxRowWidth: CGFloat) {
        let availableWidth = maxWidth.flatMap { $0.isFinite && $0 > 0 ? $0 : nil }
        let childProposal = availableWidth.map { ProposedViewSize(width: $0, height: nil) } ?? .unspecified

        var rows: [RowLayout] = []
        var current = RowLayout()

        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(childProposal)
            let neededWidth = current.indices.isEmpty ? size.width : current.width + spacing + size.width
            if let availableWidth, !current.indices.isEmpty, neededWidth > availableWidth {
                rows.append(current)
                current = RowLayout()
            }
            if !current.indices.isEmpty {
                current.width += spacing
            }
            current.indices.append(index)
            current.sizes.append(size)
            current.width += size.width
            current.height = max(current.height, size.height)
        }

        if !current.indices.isEmpty {
            rows.append(current)
        }

        let maxRowWidth = rows.map(\.width).max() ?? 0
        let totalHeight = rows.enumerated().reduce(CGFloat.zero) { partial, item in
            partial + item.element.height + (item.offset > 0 ? lineSpacing : 0)
        }
        return (rows, totalHeight, maxRowWidth)
    }
}

struct LocalMLXPageHeader<Actions: View>: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.isSettingsAreaPresented) private var isInSettings
    private let titleText: Text
    var subtitle: LocalizedStringKey? = nil
    var statusTitle: LocalizedStringKey? = nil
    var statusSymbol: String? = nil
    var statusTint: Color = LocalMLXTheme.accent
    @ViewBuilder let actions: () -> Actions
    private var isTitleInNavigationBar = false

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        statusTitle: LocalizedStringKey? = nil,
        statusSymbol: String? = nil,
        statusTint: Color = LocalMLXTheme.accent,
        @ViewBuilder actions: @escaping () -> Actions
    ) {
        self.titleText = Text(title)
        self.subtitle = subtitle
        self.statusTitle = statusTitle
        self.statusSymbol = statusSymbol
        self.statusTint = statusTint
        self.actions = actions
    }

    init(
        verbatim title: String,
        subtitle: LocalizedStringKey? = nil,
        statusTitle: LocalizedStringKey? = nil,
        statusSymbol: String? = nil,
        statusTint: Color = LocalMLXTheme.accent,
        @ViewBuilder actions: @escaping () -> Actions
    ) {
        self.titleText = Text(verbatim: title)
        self.subtitle = subtitle
        self.statusTitle = statusTitle
        self.statusSymbol = statusSymbol
        self.statusTint = statusTint
        self.actions = actions
    }

    /// For screens where iPad already shows the title large in the navigation bar.
    func titleInNavigationBar() -> Self {
        var header = self
        #if os(iOS)
        header.isTitleInNavigationBar = true
        #endif
        return header
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: LocalMLXTheme.Spacing.md) {
                titleBlock
                Spacer(minLength: LocalMLXTheme.Spacing.sm)
                actions()
            }

            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.md) {
                titleBlock
                actions()
            }
        }
        .padding(.bottom, LocalMLXTheme.Spacing.sm)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.xs) {
            HStack(spacing: LocalMLXTheme.Spacing.sm) {
                // The navigation bar already shows the title on iPhone and in Settings.
                if horizontalSizeClass != .compact && !isInSettings && !isTitleInNavigationBar {
                    titleText
                        .font(.title2.weight(.semibold))
                }
                if let statusTitle, let statusSymbol {
                    LocalMLXStatusPill(title: statusTitle, symbol: statusSymbol, tint: statusTint)
                }
            }
            if let subtitle, horizontalSizeClass != .compact {
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

extension LocalMLXPageHeader where Actions == EmptyView {
    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        statusTitle: LocalizedStringKey? = nil,
        statusSymbol: String? = nil,
        statusTint: Color = LocalMLXTheme.accent
    ) {
        self.init(
            title,
            subtitle: subtitle,
            statusTitle: statusTitle,
            statusSymbol: statusSymbol,
            statusTint: statusTint
        ) {
            EmptyView()
        }
    }

    init(
        verbatim title: String,
        subtitle: LocalizedStringKey? = nil,
        statusTitle: LocalizedStringKey? = nil,
        statusSymbol: String? = nil,
        statusTint: Color = LocalMLXTheme.accent
    ) {
        self.init(
            verbatim: title,
            subtitle: subtitle,
            statusTitle: statusTitle,
            statusSymbol: statusSymbol,
            statusTint: statusTint
        ) {
            EmptyView()
        }
    }
}

enum LocalMLXNoticeTone {
    case info
    case success
    case warning
    case error

    var symbol: String {
        switch self {
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }

    var tint: Color {
        switch self {
        case .info: LocalMLXTheme.accent
        case .success: LocalMLXTheme.successTint
        case .warning: LocalMLXTheme.warningTint
        case .error: LocalMLXTheme.dangerTint
        }
    }
}

struct LocalMLXInlineNotice: View {
    let tone: LocalMLXNoticeTone
    var title: LocalizedStringKey? = nil
    let message: String
    var actionTitle: LocalizedStringKey? = nil
    var onAction: (() -> Void)? = nil
    var secondaryActionTitle: LocalizedStringKey? = nil
    var onSecondaryAction: (() -> Void)? = nil
    var onDismiss: (() -> Void)? = nil

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: LocalMLXTheme.Spacing.sm) {
                noticeIcon
                noticeBody
                Spacer(minLength: LocalMLXTheme.Spacing.xs)
                noticeControls
            }

            VStack(alignment: .leading, spacing: LocalMLXTheme.Spacing.sm) {
                HStack(alignment: .top, spacing: LocalMLXTheme.Spacing.sm) {
                    noticeIcon
                    noticeBody
                    Spacer(minLength: 0)
                    if let onDismiss {
                        dismissButton(onDismiss)
                    }
                }
                if actionTitle != nil || secondaryActionTitle != nil {
                    HStack(spacing: LocalMLXTheme.Spacing.sm) {
                        if let actionTitle, let onAction {
                            Button(actionTitle, action: onAction)
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                        if let secondaryActionTitle, let onSecondaryAction {
                            Button(secondaryActionTitle, action: onSecondaryAction)
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, LocalMLXTheme.Spacing.md)
        .padding(.vertical, 10)
        .background(LocalMLXTheme.Surface.card, in: RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: LocalMLXTheme.mediumCornerRadius, style: .continuous)
                .strokeBorder(LocalMLXTheme.hairline, lineWidth: 1)
        }
    }

    private var noticeIcon: some View {
        Image(systemName: tone.symbol)
            .font(.subheadline)
            .foregroundStyle(tone.tint)
            .padding(.top, 1)
            .accessibilityHidden(true)
    }

    private var noticeBody: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(LocalMLXTheme.Ink.primary)
            }
            Text(message)
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var noticeControls: some View {
        HStack(spacing: LocalMLXTheme.Spacing.sm) {
            if let actionTitle, let onAction {
                Button(actionTitle, action: onAction)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            if let secondaryActionTitle, let onSecondaryAction {
                Button(secondaryActionTitle, action: onSecondaryAction)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            if let onDismiss {
                dismissButton(onDismiss)
            }
        }
    }

    private func dismissButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.caption.weight(.semibold))
                .foregroundStyle(LocalMLXTheme.Ink.secondary)
                #if os(iOS)
                .frame(minWidth: 44, minHeight: 44)
                #else
                .frame(width: 24, height: 24)
                #endif
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dismiss")
    }
}

struct LocalMLXFilterChip: View {
    private let labelText: Text
    var symbol: String?
    let isSelected: Bool
    let action: () -> Void

    init(
        title: LocalizedStringKey,
        symbol: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.labelText = Text(title)
        self.symbol = symbol
        self.isSelected = isSelected
        self.action = action
    }

    init(
        verbatim title: String,
        symbol: String? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.labelText = Text(verbatim: title)
        self.symbol = symbol
        self.isSelected = isSelected
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                if let symbol {
                    Label {
                        labelText
                    } icon: {
                        Image(systemName: symbol)
                    }
                } else {
                    labelText
                }
            }
            .font(.caption.weight(isSelected ? .semibold : .medium))
            .lineLimit(1)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(isSelected ? LocalMLXTheme.accentFill : LocalMLXTheme.subtleFill, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(isSelected ? Color.white : LocalMLXTheme.Ink.secondary)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct LocalMLXSectionHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    var subtitle: LocalizedStringKey? = nil
    @ViewBuilder let trailing: () -> Trailing

    init(
        _ title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: LocalMLXTheme.Spacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: LocalMLXTheme.Spacing.sm)
            trailing()
        }
    }
}

extension LocalMLXSectionHeader where Trailing == EmptyView {
    init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil) {
        self.init(title, subtitle: subtitle) {
            EmptyView()
        }
    }
}
