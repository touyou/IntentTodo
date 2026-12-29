// Live Activity for showing todos with approaching deadlines.
// Displays tasks that are due within 1 hour.

import ActivityKit
import AppIntents
import Domain
import LiveActivity
import SwiftUI
import TodoAppIntents
import WidgetKit

// Note: TodoDeadlineActivityAttributes is defined in Domain package
// to allow the main app to start Live Activities.

// MARK: - Live Activity Widget

struct TodoDeadlineLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TodoDeadlineActivityAttributes.self) { context in
            // Lock screen / banner view
            // No `activityBackgroundTint`: a translucent one lets the wallpaper through, and no text
            // color stays readable on every wallpaper.
            LockScreenLiveActivityView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded region
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "clock.badge.exclamationmark.fill")
                        .foregroundStyle(.orange)
                        .font(.title2)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    TimeRemainingView(dueDate: context.state.dueDate, style: .compact)
                }

                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.title)
                        .font(.headline)
                        .lineLimit(1)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    // The activity only knows the id and title, which is enough: the system
                    // re-resolves the entity from its id before `perform()` runs.
                    let todoEntity = TodoAppEntity(
                        id: context.attributes.todoId,
                        title: context.state.title
                    )

                    HStack(spacing: 16) {
                        Button(intent: ToggleTodoCompletionIntent(todo: todoEntity)) {
                            // White is only about 2:1 on system green.
                            Label("Complete", systemImage: "checkmark.circle.fill")
                                .foregroundStyle(.black)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.green)

                        Button(intent: QuickSnoozeTodoIntent(todo: todoEntity)) {
                            Label("Snooze", systemImage: "clock.arrow.circlepath")
                        }
                        .buttonStyle(.bordered)
                        .tint(Color.primary)
                    }
                    .font(.caption)
                }
            } compactLeading: {
                Image(systemName: "clock.badge.exclamationmark.fill")
                    .foregroundStyle(.orange)
            } compactTrailing: {
                TimeRemainingView(dueDate: context.state.dueDate, style: .minimal)
            } minimal: {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.orange)
            }
        }
    }
}

// MARK: - Previews

#Preview("Notification", as: .content, using: TodoDeadlineActivityAttributes(todoId: "preview")) {
    TodoDeadlineLiveActivity()
} contentStates: {
    TodoDeadlineActivityAttributes.ContentState(
        title: "Submit project proposal",
        dueDate: Date().addingTimeInterval(45 * 60)
    )
    TodoDeadlineActivityAttributes.ContentState(
        title: "Call client about meeting",
        dueDate: Date().addingTimeInterval(-5 * 60)
    )
}
