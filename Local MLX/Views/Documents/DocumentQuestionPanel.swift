import SwiftUI

/// The point of the screen: a question about the files, asked or only looked up.
struct DocumentQuestionPanel: View {
    @Binding var question: String
    /// Nil where there is no chat to send to.
    let askTitle: LocalizedStringKey?
    let isBusy: Bool
    let onAsk: () -> Void
    let onFind: () -> Void

    private var isEmpty: Bool {
        question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: LocalMLXTheme.Spacing.md) {
            TextField("Ask a question about these documents", text: $question)
                .textFieldStyle(.plain)
                .frame(minHeight: LocalMLXTheme.Metrics.rowHeight)
                .onSubmit(askTitle == nil ? onFind : onAsk)
                .disabled(isBusy)

            // Side by side while both labels fit on one line, stacked at large text sizes.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: LocalMLXTheme.Spacing.sm) {
                    busyIndicator
                    actions
                }
                .fixedSize(horizontal: true, vertical: false)
                VStack(alignment: .trailing, spacing: LocalMLXTheme.Spacing.sm) {
                    busyIndicator
                    actions
                }
                .buttonBorderShape(.roundedRectangle)
            }
            .disabled(isEmpty || isBusy)
            #if os(iOS)
            .controlSize(.large)
            #endif
        }
        .padding(LocalMLXTheme.Spacing.lg)
        .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
    }

    @ViewBuilder
    private var busyIndicator: some View {
        if isBusy {
            ProgressView()
                .controlSize(.small)
                .accessibilityLabel("Searching passages…")
        }
    }

    @ViewBuilder
    private var actions: some View {
        Button("Find Passages", action: onFind)
            .buttonStyle(.bordered)
        if let askTitle {
            Button(askTitle, action: onAsk)
                .localMLXProminentButton()
        }
    }
}
