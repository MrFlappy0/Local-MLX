import Foundation

/// The placeholders a saved prompt may hold, filled in when the prompt is used.
nonisolated enum PromptVariables {
    static let selection = "{selection}"
    static let clipboard = "{clipboard}"
    static let date = "{date}"

    /// Replaces every placeholder in one pass, so that pasted text is never expanded again.
    static func expand(
        _ template: String,
        selection selectedText: String,
        clipboard clipboardText: () -> String?,
        now: Date = .now,
        locale: Locale = .current
    ) -> String {
        var result = ""
        var rest = Substring(template)
        var pasted: String?
        while let brace = rest.firstIndex(of: "{") {
            result += rest[..<brace]
            rest = rest[brace...]
            if rest.hasPrefix(selection) {
                result += selectedText
                rest = rest.dropFirst(selection.count)
            } else if rest.hasPrefix(clipboard) {
                // Read once, and only for a prompt that asks for it.
                if pasted == nil { pasted = clipboardText() ?? "" }
                result += pasted ?? ""
                rest = rest.dropFirst(clipboard.count)
            } else if rest.hasPrefix(date) {
                result += now.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: locale))
                rest = rest.dropFirst(date.count)
            } else {
                result += "{"
                rest = rest.dropFirst()
            }
        }
        return result + rest
    }

    /// The message field after a saved prompt is chosen. What was already typed is the selection;
    /// a prompt without that placeholder keeps it underneath.
    static func draft(
        applying template: String,
        to current: String,
        clipboard clipboardText: () -> String?,
        now: Date = .now,
        locale: Locale = .current
    ) -> String {
        let expanded = expand(template, selection: current, clipboard: clipboardText, now: now, locale: locale)
        guard !template.contains(selection), !current.isEmpty else { return expanded }
        return expanded + "\n\n" + current
    }
}
