import SwiftUI

/// Sidebar buckets for recent chats, newest first.
enum ConversationDateGroup: Int, CaseIterable, Identifiable {
    case today, yesterday, previousWeek, older

    var id: Int { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .today: "Today"
        case .yesterday: "Yesterday"
        case .previousWeek: "Previous 7 Days"
        case .older: "Older"
        }
    }

    init(date: Date, now: Date, calendar: Calendar) {
        let startOfToday = calendar.startOfDay(for: now)
        let startOfYesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday) ?? startOfToday
        let weekAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? .distantPast
        if date >= startOfToday {
            self = .today
        } else if date >= startOfYesterday {
            self = .yesterday
        } else if date >= weekAgo {
            self = .previousWeek
        } else {
            self = .older
        }
    }

    struct Section: Identifiable {
        let group: ConversationDateGroup
        let conversations: [ConversationSummary]
        var id: ConversationDateGroup { group }
    }

    /// Non-empty sections in display order.
    static func sections(
        for conversations: [ConversationSummary],
        now: Date = .now,
        calendar: Calendar = .current
    ) -> [Section] {
        let buckets = Dictionary(grouping: conversations.sorted { $0.updatedAt > $1.updatedAt }) {
            ConversationDateGroup(date: $0.updatedAt, now: now, calendar: calendar)
        }
        return allCases.compactMap { group in
            buckets[group].map { Section(group: group, conversations: $0) }
        }
    }
}
