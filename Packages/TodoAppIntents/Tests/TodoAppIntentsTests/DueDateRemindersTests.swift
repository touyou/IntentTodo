// The plan decides which reminders exist at all; scheduling just mirrors it, so this is
// where a missing or doubled reminder would show.

import Foundation
import Testing
@testable import TodoAppIntents

@Suite("Due date reminders")
struct DueDateRemindersTests {
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    private static func date(_ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private static let now = date(21, 9)

    private func plan(_ sources: [DueDateReminders.Source]) -> [DueDateReminders.Reminder] {
        DueDateReminders.plan(for: sources, now: Self.now, calendar: Self.calendar)
    }

    @Test("期限の前日と期限の時刻に 1 件ずつ出す")
    func remindsTheDayBeforeAndAtTheDueTime() {
        let source = DueDateReminders.Source(todoId: "a", title: "Pay rent", dueDate: Self.date(25, 15))
        let reminders = plan([source])
        #expect(reminders.map(\.kind) == [.dayBefore, .due])
        #expect(reminders.map(\.fireDate) == [Self.date(24, 15), Self.date(25, 15)])
    }

    @Test("過ぎた時刻の通知は出さない")
    func dropsPastFireDates() {
        let dueTomorrowMorning = DueDateReminders.Source(todoId: "a", title: "A", dueDate: Self.date(22, 8))
        let overdue = DueDateReminders.Source(todoId: "b", title: "B", dueDate: Self.date(20, 8))
        let reminders = plan([dueTomorrowMorning, overdue])
        #expect(reminders.map(\.todoId) == ["a"])
        #expect(reminders.map(\.kind) == [.due])
    }

    @Test("早い順に並べ、上限で切る")
    func keepsTheSoonestUpToTheLimit() {
        let sources = (0..<40).map { index in
            DueDateReminders.Source(
                todoId: "\(index)",
                title: "\(index)",
                dueDate: Self.now.addingTimeInterval(TimeInterval(2 + index) * 24 * 3600)
            )
        }
        let reminders = plan(sources.reversed())
        #expect(reminders.count == DueDateReminders.maximumCount)
        #expect(reminders.map(\.fireDate) == reminders.map(\.fireDate).sorted())
        #expect(reminders.first?.todoId == "0")
    }

    @Test("識別子は todo と種類ごとに 1 つ")
    func identifiersAreUniquePerTodoAndKind() {
        let source = DueDateReminders.Source(todoId: "a", title: "A", dueDate: Self.date(25, 15))
        let identifiers = plan([source]).map(\.identifier)
        #expect(Set(identifiers).count == 2)
        #expect(identifiers.allSatisfy { $0.hasPrefix(DueDateReminders.identifierPrefix) })
    }
}
