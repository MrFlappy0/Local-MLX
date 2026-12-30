import AppIntents
import SwiftUI
import WidgetKit

/// Talk, Write and Summarize, side by side or one above the other.
struct WidgetActionButtons: View {
    let style: WidgetActionButton.Style
    var isStacked = false

    var body: some View {
        let layout = isStacked ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            ForEach(LocalMLXQuickAction.allCases, id: \.self) { action in
                WidgetActionButton(action: action, style: style)
            }
        }
    }
}

struct WidgetActionButton: View {
    enum Style {
        /// The symbol alone.
        case icon
        /// Symbol and name side by side, in a short capsule.
        case compact
        /// Symbol above name.
        case tile
        /// A full-width line.
        case row
    }

    let action: LocalMLXQuickAction
    let style: Style

    var body: some View {
        switch action {
        case .talk: button(LocalMLXTalkIntent(), title: "Talk", symbol: "waveform")
        case .write: button(LocalMLXWriteIntent(), title: "Write", symbol: "square.and.pencil")
        case .summarizeClipboard:
            button(
                LocalMLXSummarizeClipboardIntent(),
                title: "Summarize",
                symbol: "doc.on.clipboard",
                spokenTitle: "Summarize Clipboard"
            )
        }
    }

    private var shape: AnyShape {
        style == .compact
            ? AnyShape(Capsule())
            : AnyShape(RoundedRectangle(cornerRadius: LocalMLXWidgetStyle.cornerRadius, style: .continuous))
    }

    private func button(
        _ intent: some AppIntent,
        title: LocalizedStringKey,
        symbol: String,
        spokenTitle: LocalizedStringKey? = nil
    ) -> some View {
        Button(intent: intent) {
            label(title: title, symbol: symbol)
                .foregroundStyle(WidgetInk.primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(WidgetInk.well, in: shape)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(spokenTitle ?? title))
    }

    @ViewBuilder
    private func label(title: LocalizedStringKey, symbol: String) -> some View {
        let icon = Image(systemName: symbol)
            .foregroundStyle(LocalMLXWidgetStyle.accent)
            .widgetAccentable()
        let name = Text(title)
            .lineLimit(1)
            .minimumScaleFactor(0.7)

        switch style {
        case .icon:
            icon.font(.body.weight(.semibold))
        case .compact:
            HStack(spacing: 4) {
                icon
                name
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
        case .tile:
            VStack(spacing: 4) {
                // One height for every symbol, so the three names share a baseline.
                icon.font(.title3.weight(.semibold))
                    .frame(height: 24)
                name.font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 4)
        case .row:
            HStack(spacing: 8) {
                icon.frame(width: 18)
                name
                Spacer(minLength: 0)
            }
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
        }
    }
}
