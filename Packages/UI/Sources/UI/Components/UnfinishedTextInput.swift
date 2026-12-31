#if os(macOS)
import AppKit

/// Finishes a text conversion when the person clicks somewhere else.
///
/// SwiftUI's text fields leave text that an input method is still converting out of their
/// binding, and clicking a button neither finishes the conversion nor moves the focus. A
/// button that saves the binding would drop text that is visible in the field.
@MainActor
public enum UnfinishedTextInput {
    private static var monitor: Any?

    /// Watches the app's clicks. The conversion is finished on the way down, so the button is
    /// drawn again with the whole text before the click ends and its intent runs.
    public static func finishOnClick() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { event in
            if let textView = event.window?.firstResponder as? NSTextView,
               !isInside(textView, event: event) {
                finish(in: textView)
            }
            return event
        }
    }

    /// Accepts the text being converted as it stands, and tells the field about it.
    static func finish(in textView: NSTextView) {
        guard textView.hasMarkedText() else { return }
        textView.unmarkText()
        textView.inputContext?.discardMarkedText()
        // Unmarking changes no characters, so nothing else reports that the text is final.
        textView.didChangeText()
    }

    /// A click in the text itself belongs to the input method, which may move its selection.
    private static func isInside(_ textView: NSTextView, event: NSEvent) -> Bool {
        textView.visibleRect.contains(textView.convert(event.locationInWindow, from: nil))
    }
}
#endif
