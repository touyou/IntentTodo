// Local notifications on a todo's due date and the day before.
//
// Rescheduled as a whole from `TodoService.dataDidChange()`, so no intent has to know about
// them, and on foregrounding so todos synced from another device are picked up too.

import AppIntents
import Domain
import Foundation
import os.log
import UserNotifications

private let logger = Logger(subsystem: "dev.touyou.IntentTodo", category: "DueDateReminders")

/// Schedules a reminder at each incomplete todo's due time and one a day before it.
///
/// Only the processes that register a service schedule anything. The watch app does not:
/// notifications scheduled on the iPhone are already forwarded to the watch, and a second
/// copy from the watch would arrive twice.
@MainActor
public enum DueDateReminders {
    struct Source: Equatable, Sendable {
        let todoId: String
        let title: String
        let dueDate: Date
    }

    struct Reminder: Equatable, Sendable {
        enum Kind: String, Sendable {
            case dayBefore = "day-before"
            case due
        }

        let todoId: String
        let title: String
        let dueDate: Date
        let kind: Kind
        let fireDate: Date

        var identifier: String { "\(DueDateReminders.identifierPrefix)\(kind.rawValue)-\(todoId)" }
    }

    nonisolated static let identifierPrefix = "due-reminder-"

    /// The system keeps only the soonest 64 pending requests per app; this leaves room for
    /// the control failure notifications.
    nonisolated static let maximumCount = 60

    /// `userInfo` key carrying the todo id, read by the app's notification delegate.
    public nonisolated static let todoIdKey = "todoId"

    private static weak var service: TodoService?
    private static var applying: Task<Void, Never>?

    /// The app passes its `TodoService` at launch.
    public static func register(_ service: TodoService) {
        self.service = service
    }

    /// Replaces every pending due-date reminder with ones for the current todos.
    /// A no-op in processes that never registered a service.
    public static func refresh(now: Date = .now) {
        guard let service else { return }
        let reminders = plan(for: service.dueDateReminderSources(), now: now)
        applying?.cancel()
        applying = Task { await apply(reminders) }
    }

    /// Soonest first, past ones dropped, capped at `maximumCount`.
    nonisolated static func plan(for sources: [Source], now: Date, calendar: Calendar = .current) -> [Reminder] {
        let reminders = sources.flatMap { source in
            [
                calendar.date(byAdding: .day, value: -1, to: source.dueDate).map {
                    Reminder(todoId: source.todoId, title: source.title, dueDate: source.dueDate, kind: .dayBefore, fireDate: $0)
                },
                Reminder(todoId: source.todoId, title: source.title, dueDate: source.dueDate, kind: .due, fireDate: source.dueDate)
            ].compactMap { $0 }
        }
        return Array(
            reminders
                .filter { $0.fireDate > now }
                .sorted { $0.fireDate < $1.fireDate }
                .prefix(maximumCount)
        )
    }

    // Off the main actor: the notification center's requests are not Sendable.
    private nonisolated static func apply(_ reminders: [Reminder]) async {
        let center = UNUserNotificationCenter.current()
        let stale = await center.pendingNotificationRequests()
            .map(\.identifier)
            .filter { $0.hasPrefix(identifierPrefix) }
        guard !Task.isCancelled else { return }
        center.removePendingNotificationRequests(withIdentifiers: stale)

        // Asking for permission belongs to the app's launch flow; without it the requests
        // would be dropped silently, so there is nothing to schedule.
        let status = await center.notificationSettings().authorizationStatus
        guard status == .authorized || status == .provisional else { return }

        for reminder in reminders {
            guard !Task.isCancelled else { return }
            do {
                try await center.add(request(for: reminder))
            } catch {
                logger.error("due reminder schedule failed: \(String(reflecting: error))")
            }
        }
    }

    private nonisolated static func request(for reminder: Reminder) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        switch reminder.kind {
        case .dayBefore:
            let time = reminder.dueDate.formatted(date: .omitted, time: .shortened)
            content.body = String(localized: "Due tomorrow at \(time)")
        case .due:
            content.body = String(localized: "This todo is due now")
        }
        content.sound = .default
        content.userInfo = [todoIdKey: reminder.todoId]
        content.appEntityIdentifiers = [EntityIdentifier(for: TodoAppEntity.self, identifier: reminder.todoId)]

        let components = Calendar.current.dateComponents(
            [.year, .month, .day, .hour, .minute, .second],
            from: reminder.fireDate
        )
        return UNNotificationRequest(
            identifier: reminder.identifier,
            content: content,
            trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        )
    }
}

extension TodoService {
    func dueDateReminderSources() -> [DueDateReminders.Source] {
        do {
            return try repository.fetchIncomplete().compactMap { item in
                item.dueDate.map { DueDateReminders.Source(todoId: item.id.uuidString, title: item.title, dueDate: $0) }
            }
        } catch {
            logger.error("due reminder fetch failed: \(String(reflecting: error))")
            return []
        }
    }
}
