import SwiftUI
import WidgetKit

/// The last memory measure the app shared, ready to be drawn.
struct WidgetMemory {
    let measure: LocalMLXWidgetMemory
    let updatedAt: Date
    let isStale: Bool
    private let physicalBytes = Int64(clamping: ProcessInfo.processInfo.physicalMemory)

    /// Nil when nothing was measured: no gauge is better than an invented one.
    init?(_ snapshot: LocalMLXWidgetSnapshot?, at date: Date) {
        guard let snapshot, let measure = snapshot.memory else { return nil }
        self.measure = measure
        updatedAt = snapshot.updatedAt
        isStale = snapshot.isStale(at: date)
    }

    /// No model holds anything: "0 of 16 GB" would say less than the device's memory alone.
    var isEmpty: Bool { measure.usedBytes == 0 }
    var scale: MemoryScale { measure.scale(physicalBytes: physicalBytes) }
    var used: String { measure.usedBytes.formatted(.byteCount(style: .memory)) }
    var total: String { MemoryScale.nominalBytes(physicalBytes).formatted(.byteCount(style: .memory)) }

    /// Everything the bar shows, for a widget that writes no figure. A fixed time, because a
    /// widget is drawn ahead of when it is read.
    var spokenDescription: String {
        var parts = [isEmpty ? total : String(localized: "\(used) of \(total)")]
        if measure.isOverLimit { parts.append(String(localized: "Above the GPU limit")) }
        if isStale {
            let time = updatedAt.formatted(date: .abbreviated, time: .shortened)
            parts.append(String(localized: "Updated \(time)"))
        }
        return parts.formatted(.list(type: .and, width: .narrow))
    }
}

/// The large figure of a small widget: what is used, then out of how much.
struct WidgetMemoryFigure: View {
    let memory: WidgetMemory

    var body: some View {
        // One text, so a narrow widget shrinks the whole line and never cuts the figure.
        Text("\(figure) \(unit)")
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .spokenAsMemory(memory)
    }

    private var figure: Text {
        Text(memory.isEmpty ? memory.total : memory.used)
            .font(.title2.weight(.semibold).monospacedDigit())
            .foregroundStyle(WidgetInk.primary)
    }

    private var unit: Text {
        (memory.isEmpty ? Text("Device Memory") : Text("of \(memory.total)"))
            .font(.caption)
            .foregroundStyle(WidgetInk.secondary)
    }
}

/// The same measure on one line, beside a model name.
struct WidgetMemorySummary: View {
    let memory: WidgetMemory

    var body: some View {
        Group {
            if memory.isEmpty {
                Text(memory.total)
            } else {
                Text("\(memory.used) of \(memory.total)")
            }
        }
        .font(.caption.weight(.regular).monospacedDigit())
        .foregroundStyle(WidgetInk.secondary)
        .lineLimit(1)
        .spokenAsMemory(memory)
    }
}

/// The app's gauge, dimmed once its measure is old.
struct WidgetMemoryBar: View {
    let memory: WidgetMemory
    var size = MemoryGauge.Size.bar

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        MemoryGauge(scale: memory.scale, size: size, isMonochrome: renderingMode != .fullColor)
            .opacity(memory.isStale ? 0.5 : 1)
    }
}

/// What must be known about the figure: that it is above the GPU limit, that it is old, or both.
struct WidgetMemoryNotice: View {
    let memory: WidgetMemory
    /// A small widget writes the age alone: the clock says what it is, and VoiceOver hears it all.
    var isCompact = false

    static func isNeeded(for memory: WidgetMemory) -> Bool {
        memory.isStale || memory.measure.isOverLimit
    }

    var body: some View {
        // Side by side where the widget is wide enough.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { lines }
            VStack(alignment: .leading, spacing: 2) { lines }
        }
        .font(.caption)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    @ViewBuilder
    private var lines: some View {
        if memory.measure.isOverLimit {
            line("exclamationmark.triangle.fill") {
                Text("Above the GPU limit")
            }
            .foregroundStyle(GaugePalette.critical.color)
            .widgetAccentable()
        }
        if memory.isStale {
            // Counts on its own: "Updated 20 minutes ago".
            line("clock") {
                let elapsed = Text(TimeDataSource<Date>.currentDate, format: age)
                if isCompact {
                    elapsed.accessibilityLabel(Text("Updated \(elapsed)"))
                } else {
                    Text("Updated \(elapsed)")
                }
            }
            .foregroundStyle(WidgetInk.secondary)
        }
    }

    private var age: SystemFormatStyle.DateReference {
        .reference(to: memory.updatedAt, allowedFields: [.day, .hour, .minute], maxFieldCount: 1)
    }

    private func line(_ symbol: String, @ViewBuilder text: () -> some View) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .accessibilityHidden(true)
            text()
        }
    }
}

private extension View {
    /// The bar is silent: the figure says what it measures.
    func spokenAsMemory(_ memory: WidgetMemory) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("Device Memory"))
            .accessibilityValue(memory.isEmpty ? Text(memory.total) : Text("\(memory.used) of \(memory.total)"))
    }
}
