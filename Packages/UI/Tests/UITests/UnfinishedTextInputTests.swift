#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import UI

@MainActor
@Suite("UnfinishedTextInput Tests")
struct UnfinishedTextInputTests {
    @MainActor
    private final class Draft {
        var title = "牛乳"
    }

    @Test("Text still being converted reaches the field's binding")
    func unfinishedTextReachesBinding() throws {
        let draft = Draft()
        let hostingView = NSHostingView(
            rootView: TextField("", text: Binding(get: { draft.title }, set: { draft.title = $0 }))
        )
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 300, height: 60),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = hostingView
        defer { window.close() }
        window.layoutIfNeeded()

        let field = try #require(textField(in: hostingView))
        #expect(window.makeFirstResponder(field))
        let editor = try #require(window.firstResponder as? NSTextView)
        editor.setSelectedRange(NSRange(location: 2, length: 0))
        editor.setMarkedText(
            "を買う",
            selectedRange: NSRange(location: 3, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        #expect(editor.hasMarkedText())
        #expect(draft.title == "牛乳")

        UnfinishedTextInput.finish(in: editor)

        #expect(!editor.hasMarkedText())
        #expect(editor.string == "牛乳を買う")
        #expect(draft.title == "牛乳を買う")
    }

    private func textField(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField { return field }
        return view.subviews.lazy.compactMap { textField(in: $0) }.first
    }
}
#endif
