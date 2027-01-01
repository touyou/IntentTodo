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
        await settle()
        let before = try #require(rowHeights(in: window))
        let fullHeight = try #require(before.last)

        context.insert(TodoItem(title: "Added"))
        try context.save()
        await settle()

        #expect(rowHeights(in: window) == before + [fullHeight])
    }

    private func settle() async {
        for _ in 0..<25 {
            spinRunLoop()
            try? await Task.sleep(for: .milliseconds(20))
        }
    }

    private func spinRunLoop() {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.03))
    }

    /// The todo list is the first table in the window; the lists column holds the other one.
    private func rowHeights(in window: NSWindow) -> [CGFloat]? {
        guard let root = window.contentView, let table = firstTable(in: root) else { return nil }
        return (0..<table.numberOfRows).map { table.rect(ofRow: $0).height }
    }

    private func firstTable(in view: NSView) -> NSTableView? {
        if let table = view as? NSTableView { return table }
        return view.subviews.lazy.compactMap { firstTable(in: $0) }.first
    }
}
#endif
