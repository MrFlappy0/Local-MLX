import EventKit
import Foundation

/// Calendar and Reminders, offered to the model as built-in tools. Reading runs once the user has
/// turned the tools on; anything that writes is confirmed call by call.
nonisolated enum AgendaTools {
    static let enabledKey = "localMLX.agendaToolsEnabled"
    static let serverID = UUID(uuidString: "A6E4DA00-0000-4000-8000-000000000001")!
    static let server = LocalMCPServerConfiguration(
        id: serverID,
        name: "Calendar & Reminders",
        transport: .stdio,
        commandOrURL: "",
        isEnabled: true
    )

    static func descriptors(now: Date = .now) -> [LocalMCPToolDescriptor] {
        let today = now.formatted(.iso8601.year().month().day())
        func tool(_ name: String, _ description: String, _ schema: String, confirms: Bool = false) -> LocalMCPToolDescriptor {
            LocalMCPToolDescriptor(
                serverID: serverID,
                serverName: server.name,
                name: name,
                description: description,
                requiresExplicitConfirmation: confirms,
                inputSchemaSummary: schema
            )
        }
        return [
            tool("list_events", "List the user's calendar events. Today is \(today).", #"{"days": number}"#),
            tool("list_reminders", "List the user's open reminders.", "{}"),
            tool(
                "create_reminder",
                "Create a reminder. Today is \(today).",
                #"{"title": string, "due": "yyyy-MM-dd HH:mm" (optional)}"#,
                confirms: true
            )
        ]
    }

    /// Asks for the system permissions. Returns false when either one is refused.
    static func requestAccess() async throws -> Bool {
        let store = EKEventStore()
        let events = try await store.requestFullAccessToEvents()
        let reminders = try await store.requestFullAccessToReminders()
        return events && reminders
    }

    static func call(name: String, arguments: [String: Any]) async throws -> String {
        switch name {
        case "list_events":
            let days = min(max((arguments["days"] as? NSNumber)?.intValue ?? 7, 1), 60)
            return try await events(days: days)
        case "list_reminders":
            return try await reminders()
        case "create_reminder":
            let title = (arguments["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !title.isEmpty else { throw AgendaError.missingTitle }
            let due = (arguments["due"] as? String).flatMap(dueComponents)
            return try await createReminder(title: String(title.prefix(200)), due: due)
        default:
            throw AgendaError.unknownTool
        }
    }

    /// Reads "yyyy-MM-dd" or "yyyy-MM-dd HH:mm" without guessing a time that wasn't given.
    static func dueComponents(_ text: String) -> DateComponents? {
        let pattern = #"^\s*(\d{4})-(\d{2})-(\d{2})(?:[ T](\d{2}):(\d{2}))?"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
        else { return nil }
        let values = (1...5).map { index in
            Range(match.range(at: index), in: text).flatMap { Int(text[$0]) }
        }
        var components = DateComponents(year: values[0], month: values[1], day: values[2])
        components.hour = values[3]
        components.minute = values[4]
        components.calendar = Calendar(identifier: .gregorian)
        return components.isValidDate ? components : nil
    }

    private static func events(days: Int) async throws -> String {
        let store = EKEventStore()
        guard try await store.requestFullAccessToEvents() else { throw AgendaError.accessDenied }
        let start = Calendar.current.startOfDay(for: .now)
        guard let end = Calendar.current.date(byAdding: .day, value: days, to: start) else { return "No events." }
        let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
            .sorted { $0.startDate < $1.startDate }
            .prefix(40)
        guard !events.isEmpty else { return "No events in the next \(days) day(s)." }
        return events.map { event in
            let when = event.startDate.formatted(date: .abbreviated, time: event.isAllDay ? .omitted : .shortened)
            return "- \(when): \(event.title ?? "Untitled")"
        }.joined(separator: "\n")
    }

    private static func reminders() async throws -> String {
        let store = EKEventStore()
        guard try await store.requestFullAccessToReminders() else { throw AgendaError.accessDenied }
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        let lines: [String] = await withCheckedContinuation { continuation in
            _ = store.fetchReminders(matching: predicate) { reminders in
                continuation.resume(returning: (reminders ?? []).prefix(40).map { reminder in
                    let due = reminder.dueDateComponents.flatMap { Calendar.current.date(from: $0) }
                    let suffix = due.map { " (due \($0.formatted(date: .abbreviated, time: .omitted)))" } ?? ""
                    return "- \(reminder.title ?? "Untitled")\(suffix)"
                })
            }
        }
        return lines.isEmpty ? "No open reminders." : lines.joined(separator: "\n")
    }

    private static func createReminder(title: String, due: DateComponents?) async throws -> String {
        let store = EKEventStore()
        guard try await store.requestFullAccessToReminders() else { throw AgendaError.accessDenied }
        guard let calendar = store.defaultCalendarForNewReminders() else { throw AgendaError.accessDenied }
        let reminder = EKReminder(eventStore: store)
        reminder.title = title
        reminder.calendar = calendar
        reminder.dueDateComponents = due
        if let due, due.hour != nil, let date = due.date {
            reminder.addAlarm(EKAlarm(absoluteDate: date))
        }
        try store.save(reminder, commit: true)
        return "Reminder created: \(title)"
    }
}

nonisolated enum AgendaError: LocalizedError, Sendable {
    case accessDenied
    case missingTitle
    case unknownTool

    var errorDescription: String? {
        switch self {
        case .accessDenied: localizedString("Allow Calendar and Reminders access for Local MLX in Settings.")
        case .missingTitle: localizedString("The reminder has no title.")
        case .unknownTool: localizedString("This tool isn't available.")
        }
    }
}
