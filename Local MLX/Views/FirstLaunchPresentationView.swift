import SwiftUI

/// A short first-run introduction. The app shell owns persistence and routing so this
/// presentation can also be previewed without touching real user preferences.
struct FirstLaunchPresentationView: View {
    @ScaledMetric(relativeTo: .title3) private var titleIconSize: CGFloat = 18
    @ScaledMetric(relativeTo: .largeTitle) private var heroIconSize: CGFloat = 26
    let onChooseModel: () -> Void
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var page = 0

    private let pageCount = 3

    var body: some View {
        VStack(spacing: 0) {
            header
                .padding(.bottom, 22)

            ProgressView(value: Double(page + 1), total: Double(pageCount))
                .tint(LocalMLXTheme.accent)
                .accessibilityLabel("Presentation progress")
                .padding(.bottom, 22)

            Group {
                switch page {
                case 0: privacyPage
                case 1: workspacePage
                default: modelPage
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .id(page)
            .transition(reduceMotion ? .identity : .opacity.combined(with: .move(edge: .trailing)))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: page)

            footer
                .padding(.top, 20)
        }
        .padding(28)
        .background(LocalMLXTheme.canvasBackground)
        #if os(macOS)
        .frame(minWidth: 560, idealWidth: 720, maxWidth: 820, minHeight: 540, idealHeight: 620)
        #endif
    }

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "cpu.fill")
                .font(.system(size: titleIconSize, weight: .semibold))
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 42, height: 42)
                .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.medium, style: .continuous)
                        .strokeBorder(LocalMLXTheme.accentOutline, lineWidth: 1)
                }

            VStack(alignment: .leading, spacing: 2) {
                Text("Local MLX")
                    .font(.headline)
                Text("A private AI workspace for your devices")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text("\(page + 1) / \(pageCount)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel("Step \(page + 1) of \(pageCount)")
        }
    }

    private var privacyPage: some View {
        presentationPage(
            symbol: "lock.shield.fill",
            title: "Your conversations stay on your device",
            subtitle: "Local MLX runs compatible language models on your Mac, iPad, or iPhone.",
            detail: "Your conversations and documents are processed locally. The model catalog and model downloads use the internet; chat content is not sent to an AI service."
        ) {
            VStack(alignment: .leading, spacing: 0) {
                capabilityRow("bubble.left.and.bubble.right", "Local generation", "Replies are produced by the model you choose.")
                capabilityRow("doc.text.magnifyingglass", "Private documents", "Files and extracted passages stay on this device.")
            }
        }
    }

    private var workspacePage: some View {
        presentationPage(
            symbol: "square.grid.2x2.fill",
            title: "A workspace for more than chat",
            subtitle: "Keep everyday work in one place, with clear control over each tool.",
            detail: "Choose which features you use. Optional microphone, iCloud conversation sync, MCP integrations, and local API access remain under your control."
        ) {
            VStack(alignment: .leading, spacing: 0) {
                capabilityRow("bubble.left.and.bubble.right", "Conversations", "Keep, search, export, and restore your local history.")
                capabilityRow("books.vertical", "Document collections", "Search local passages and open their source excerpts.")
                capabilityRow("sparkles.rectangle.stack", "Skills & Integrations", "Attach Markdown skills or approve local MCP tools per call.")
                capabilityRow("photo", "Images and voice", "Use a compatible vision model or on-device dictation when available.")
                capabilityRow("network", "Optional local API", "Connect tools on this device when you choose to enable it.")
            }
        }
    }

    private var modelPage: some View {
        presentationPage(
            symbol: "square.stack.3d.up.fill",
            title: "Choose a model that fits your device",
            subtitle: "Model size, memory, and the task all affect speed and quality.",
            detail: "Local MLX can suggest a catalog search for your use case. You review the model and start its download yourself; nothing is installed automatically."
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Label("Your first model is not included", systemImage: "info.circle")
                    .font(.subheadline.weight(.semibold))
                Text("You can browse compatible models, import a model folder you already have, or continue and choose later.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
        }
    }

    private func presentationPage<Content: View>(
        symbol: String,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        detail: LocalizedStringKey,
        @ViewBuilder content: () -> Content
    ) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: symbol)
                        .font(.system(size: heroIconSize, weight: .medium))
                        .foregroundStyle(LocalMLXTheme.accent)
                        .frame(width: 60, height: 60)
                        .background(LocalMLXTheme.accentWash, in: RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.panel, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: LocalMLXTheme.Radius.panel, style: .continuous)
                                .strokeBorder(LocalMLXTheme.accentOutline, lineWidth: 1)
                        }
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 6) {
                        Text(title)
                            .font(.title.weight(.bold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(subtitle)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Text(detail)
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                content()
            }
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollIndicators(.hidden)
    }

    private func capabilityRow(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(LocalMLXTheme.accent)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            LocalMLXTheme.hairline.frame(height: 1)
        }
    }

    private var footer: some View {
        ViewThatFits(in: .horizontal) {
            horizontalFooter

            VStack(alignment: .leading, spacing: 10) {
                if page == pageCount - 1 {
                    Button(action: onChooseModel) {
                        Label("Choose My First Model", systemImage: "arrow.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(LocalMLXTheme.accent)

                    HStack(spacing: 10) {
                        Button("Back") { page -= 1 }
                            .buttonStyle(.bordered)
                        Button(action: onContinue) {
                            Text("Start Without a Model")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    HStack {
                        Button("Back") { page -= 1 }
                            .buttonStyle(.bordered)
                            .disabled(page == 0)
                        Spacer()
                        Button("Continue") { page += 1 }
                            .buttonStyle(.borderedProminent)
                            .tint(LocalMLXTheme.accent)
                            .keyboardShortcut(.defaultAction)
                    }
                    Button("Skip Introduction", action: onContinue)
                        .buttonStyle(.borderless)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var horizontalFooter: some View {
        HStack(spacing: 12) {
            if page < pageCount - 1 {
                Button("Skip Introduction", action: onContinue)
                    .buttonStyle(.borderless)
            }

            Spacer()

            if page > 0 {
                Button("Back") {
                    page -= 1
                }
                .buttonStyle(.bordered)
            }

            if page < pageCount - 1 {
                Button("Continue") {
                    page += 1
                }
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
                .keyboardShortcut(.defaultAction)
            } else {
                Button(action: onContinue) {
                    Text("Start Without a Model")
                }
                .buttonStyle(.bordered)

                Button(action: onChooseModel) {
                    Label("Choose My First Model", systemImage: "arrow.right")
                }
                .buttonStyle(.borderedProminent)
                .tint(LocalMLXTheme.accent)
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}

#Preview("First Launch") {
    FirstLaunchPresentationView(onChooseModel: {}, onContinue: {})
}
