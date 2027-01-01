#if os(macOS)
import AppKit
import Domain
import SwiftData
import SwiftUI
import Testing
import TodoAppIntents
@testable import UI

@MainActor
@Suite("Todo List Row Height Tests")
struct TodoListRowHeightTests {
    @Test("A todo added to the top of the list gets a full-height row")
    func addedRowHeight() async throws {
        let container = try SharedModelContainer.createInMemoryContainer()
        let context = container.mainContext
        for number in 1...3 {
            context.insert(TodoItem(title: "Sample \(number)"))
        }
        try context.save()
        let defaults = try #require(UserDefaults(suiteName: "TodoListRowHeightTests"))

        _ = NSApplication.shared
        let window = NSWindow(
            contentRect: NSRect(x: 100, y: 100, width: 1100, height: 700),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(
            rootView: TodoListView()
                .environment(NavigationModel(defaults: defaults))
                .modelContainer(container)
        )
        window.orderFrontRegardless()
        defer { window.close() }
        let before = await rowHeights(in: window, rowCount: { $0 >= 3 })
        let fullHeight = try #require(before.last)
        // The height a row has before it is measured.
        #expect(fullHeight > 24)

        context.insert(TodoItem(title: "Added"))
        try context.save()
        let after = await rowHeights(in: window, rowCount: { $0 > before.count })

        #expect(after == before + [fullHeight])
    }

    /// Waits for the rows to arrive, then a little longer for the table to measure them.
    private func rowHeights(in window: NSWindow, rowCount isReady: (Int) -> Bool) async -> [CGFloat] {
        for _ in 0..<100 where !isReady(rowHeights(in: window).count) {
            await runLoopTurn()
        }
        for _ in 0..<10 {
            await runLoopTurn()
        }
        return rowHeights(in: window)
    }

    /// The table needs the run loop and SwiftUI's tasks need the main actor, so each gets a turn.
    private func runLoopTurn() async {
        spinRunLoop()
        try? await Task.sleep(for: .milliseconds(10))
    }

    private func spinRunLoop() {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
    }

    /// The todo list is the first table in the window; the lists column holds the other one.
    private func rowHeights(in window: NSWindow) -> [CGFloat] {
        guard let root = window.contentView, let table = firstTable(in: root) else { return [] }
        return (0..<table.numberOfRows).map { table.rect(ofRow: $0).height }
    }

    private func firstTable(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView { return table }
        for subview in view.subviews {
            if let table = firstTable(in: subview) { return table }
        }
        return nil
    }
}
#endif
