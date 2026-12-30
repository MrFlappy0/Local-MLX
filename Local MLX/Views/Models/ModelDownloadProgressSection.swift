import SwiftUI

struct ModelDownloadProgressSection: View {
    let progress: ModelCenterDownloadProgress?
    let isFinalizingDownload: Bool
    let locale: Locale

    var body: some View {
        if let progress {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(progress.stage.displayTitle)
                        .font(.caption.weight(.semibold))
                    if let currentFile = progress.currentFileName {
                        Text(currentFile)
                            .font(.caption2.monospaced())
                            .foregroundStyle(LocalMLXTheme.Ink.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer(minLength: 0)
                    if let percentText = progress.formattedPercentage(locale: locale) {
                        Text(percentText)
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(LocalMLXTheme.accent)
                    }
                }

                if let fraction = progress.displayFraction {
                    ProgressView(value: fraction)
                        .tint(LocalMLXTheme.accent)
                } else {
                    ProgressView()
                        .controlSize(.small)
                }

                HStack(spacing: 8) {
                    if let byteText = progress.formattedByteProgress(locale: locale) {
                        Text(byteText)
                            .monospacedDigit()
                    } else {
                        Text("Calculating download size…")
                    }
                    Spacer(minLength: 0)
                    if let rateText = progress.formattedSpeed(locale: locale) {
                        if let etaText = progress.formattedETA(locale: locale) {
                            Text("\(rateText) · \(etaText)")
                                .monospacedDigit()
                        } else {
                            Text(rateText)
                                .monospacedDigit()
                        }
                    } else if progress.isCalculatingSpeed {
                        Text("Calculating speed…")
                    } else if progress.isWaitingForData {
                        Text("Waiting for data…")
                    }
                }
                .font(.caption)
                .foregroundStyle(LocalMLXTheme.Ink.secondary)

                let inactiveDuration = progress.secondsSinceLastByteUpdate
                    ?? progress.secondsSinceTransferStarted
                if progress.stage == .downloading && inactiveDuration >= 60 {
                    Label(
                        progress.completedBytes == 0
                            ? "Waiting for the first data from the model host."
                            : "No new data has arrived for over a minute.",
                        systemImage: "clock"
                    )
                    .font(.caption)
                    .foregroundStyle(LocalMLXTheme.Ink.secondary)
                }
            }
            .padding(LocalMLXTheme.Spacing.md)
            .localMLXSurface(cornerRadius: LocalMLXTheme.Radius.control)
        } else if isFinalizingDownload {
            ProgressView("Installing model…")
                .controlSize(.small)
        } else {
            ProgressView("Preparing download…")
                .controlSize(.small)
        }
    }
}
