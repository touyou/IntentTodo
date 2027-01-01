#if os(macOS)
import AppKit

/// Finishes a text conversion when the person clicks somewhere else.
///
/// SwiftUI's text fields leave text that an input method is still converting out of their
/// binding, and clicking a button does not finish the conversion. A button that saves the
/// binding would drop text that is visible in the field.
@MainActor
public enum UnfinishedTextInput {
    private static var monitor: Any?

    /// Watches the app's clicks, and finishes the conversion before the button sees them.
    public static func finishOnClick() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            if let window = event.window,
               let textView = window.firstResponder as? NSTextView,
               textView.hasMarkedText(),
               !isInside(textView, event: event) {
                finish(in: textView)
                // A button keeps the intent and the disabled state it was last drawn with.
                window.layoutIfNeeded()
            }
            return event
        }
    }

    /// Inserts the text being converted as it stands, the way an input method does.
    static func finish(in textView: NSTextView) {
        guard let text = textView.textStorage?.attributedSubstring(from: textView.markedRange()).string else { return }
        textView.insertText(text, replacementRange: textView.markedRange())
        textView.inputContext?.discardMarkedText()
    }

    /// A click in the text itself belongs to the input method, which may move its selection.
    private static func isInside(_ textView: NSTextView, event: NSEvent) -> Bool {
        textView.visibleRect.contains(textView.convert(event.locationInWindow, from: nil))
    }
}
#endif
