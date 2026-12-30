import SwiftUI

/// Downloads the suggested model while the avatar charges, then lights it up.
struct OnboardingModelStep: View {
    let goal: OnboardingGoal
    let downloads: ModelCenterViewModel?
    let library: LocalModelLibrary?
    let onFinish: (OnboardingOutcome) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var burst = false

    private var recommendation: RecommendedModel? { goal.recommendation() }

    private var installedModel: LocalModel? {
        library?.models.first { $0.name == recommendation?.id }
    }

    private var isDownloading: Bool {
        downloads?.downloadingModelID != nil && downloads?.downloadingModelID == recommendation?.id
    }

    private var confirmation: ModelDownloadConfirmation? {
        downloads?.pendingConfirmation.flatMap { $0.model.id == recommendation?.id ? $0 : nil }
    }

    private var fraction: Double? {
        isDownloading ? downloads?.downloadProgress?.fractionCompleted : nil
    }

    var body: some View {
        if let installedModel {
            finale(installedModel)
        } else {
            charging
        }
    }

    private var charging: some View {
        Group {
            PointerFollowingAvatar(
                size: 110,
                mood: isDownloading ? .thinking : .idle,
                charge: isDownloading ? fraction ?? 0.05 : nil
            )
            .padding(.top, 12)

            if isDownloading {
                OnboardingHeading(title: "Charging up…", subtitle: "You can leave this screen: the download carries on.")
                OnboardingMemoryCard(model: recommendation)
                progress
                appleShortcut
                Button("Cancel Download", role: .destructive) { downloads?.cancelDownload() }
                    .buttonStyle(.borderless)
                    .disabled(downloads?.isFinalizingDownload == true)
            } else {
                OnboardingHeading(title: "One model and we're ready", subtitle: "It is downloaded once, then works offline.")
                OnboardingMemoryCard(model: recommendation)
                if let recommendation {
                    offer(recommendation)
                }
                appleShortcut
                Button("Choose Another in the Catalog") { onFinish(.browseCatalog) }
                    .buttonStyle(.borderless)
            }
        }
    }

    private var progress: some View {
        VStack(spacing: 8) {
            ProgressView(value: fraction)
                .progressViewStyle(.linear)
            HStack {
                if let fraction {
                    Text(fraction, format: .percent.precision(.fractionLength(0)))
                        .contentTransition(.numericText(value: fraction))
                } else {
                    Text("Preparing…")
                }
                Spacer()
                if let seconds = downloads?.downloadProgress?.estimatedRemainingTime {
                    Text("About \(Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .abbreviated, maximumUnitCount: 2))) left")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline.monospacedDigit())
            Button("Continue in Background") { onFinish(.skipped) }
                .buttonStyle(.bordered)
                .controlSize(.large)
        }
    }

    @ViewBuilder
    private func offer(_ recommendation: RecommendedModel) -> some View {
        if let confirmation {
            VStack(spacing: 10) {
                ForEach(confirmation.warnings, id: \.self) { warning in
                    Label(warning.message, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(LocalMLXTheme.warningTint)
                }
                Button("Download Anyway") {
                    if let library { downloads?.download(confirmation.model, into: library) }
                }
                .localMLXProminentButton()
                .controlSize(.large)
                Button("Cancel") { downloads?.cancelPendingDownload() }
                    .buttonStyle(.borderless)
            }
        } else {
            if let error = downloads?.downloadError {
                Label(error, systemImage: "exclamationmark.triangle.fill")
                    .font(.subheadline)
                    .foregroundStyle(LocalMLXTheme.warningTint)
                    .multilineTextAlignment(.center)
            }
            Button {
                guard let library else { return }
                downloads?.requestDownload(
                    repositoryID: recommendation.id,
                    kind: recommendation.useCase.modelKind,
                    into: library
                )
            } label: {
                Group {
                    if downloads?.isCheckingDownload == true {
                        ProgressView()
                    } else {
                        Label(
                            "Download \(recommendation.name) (\(recommendation.approximateGigabytes.formatted(.number.precision(.fractionLength(0...1)))) GB)",
                            systemImage: "arrow.down.circle.fill"
                        )
                        // The model's name is what is being agreed to: never cut it.
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .localMLXProminentButton()
            .controlSize(.large)
            // Another download, started elsewhere, must end first.
            .disabled(downloads?.isCheckingDownload == true || downloads?.downloadingModelID != nil)
        }
    }

    @ViewBuilder
    private var appleShortcut: some View {
        if AppleModelAvailability.current == .available {
            Button("Chat with Apple Intelligence Now", systemImage: "apple.intelligence") {
                onFinish(.startChat(model: .appleIntelligence, prompt: goal.firstPrompt))
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        }
    }

    private func finale(_ model: LocalModel) -> some View {
        Group {
            ZStack {
                if !reduceMotion {
                    ForEach(0..<3, id: \.self) { ring in
                        Circle()
                            .stroke(Color.accentColor.opacity(0.45), lineWidth: 3)
                            .frame(width: 170, height: 170)
                            .scaleEffect(burst ? 1.7 + Double(ring) * 0.35 : 0.6)
                            .opacity(burst ? 0 : 0.9)
                            .animation(.easeOut(duration: 1.3).delay(Double(ring) * 0.18), value: burst)
                    }
                }
                PointerFollowingAvatar(size: 180, mood: burst ? .speaking : .idle, charge: burst ? 1 : 0.15)
                    .scaleEffect(burst && !reduceMotion ? 1.06 : 1)
                    .animation(.bouncy(duration: 0.7), value: burst)
            }
            .frame(height: 260)
            .task {
                try? await Task.sleep(for: .milliseconds(250))
                burst = true
                #if os(iOS)
                IOSHaptics.notifySuccess()
                #endif
                AccessibilityNotification.Announcement(localizedString("Your model is ready.")).post()
            }

            OnboardingHeading(title: "I'm ready!", subtitle: "Your first question is waiting. Send it, or write your own.")
            Text(verbatim: goal.firstPrompt)
                .font(.body)
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .localMLXSurface(cornerRadius: LocalMLXTheme.mediumCornerRadius)
            Button {
                library?.selectModel(model)
                downloads?.dismissCompletedDownload()
                onFinish(.startChat(model: model, prompt: goal.firstPrompt))
            } label: {
                Text("Start Chatting").frame(maxWidth: .infinity)
            }
            .localMLXProminentButton()
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
        }
    }
}
