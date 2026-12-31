#if os(macOS)
import AppKit
import Testing
@testable import UI

@MainActor
@Suite("UnfinishedTextInput Tests")
struct UnfinishedTextInputTests {
    private final class ChangeRecorder: NSObject, NSTextViewDelegate {
        var finishedTexts: [String] = []

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView, !textView.hasMarkedText() else { return }
            finishedTexts.append(textView.string)
        }
    }

    @Test("Text still being converted is kept and reported")
    func keepsUnfinishedText() {
        let textView = NSTextView()
        let recorder = ChangeRecorder()
        textView.string = "牛乳"
        textView.setSelectedRange(NSRange(location: 2, length: 0))
        textView.setMarkedText(
            "を買う",
            selectedRange: NSRange(location: 3, length: 0),
            replacementRange: NSRange(location: NSNotFound, length: 0)
        )
        textView.delegate = recorder
        #expect(textView.hasMarkedText())

        UnfinishedTextInput.finish(in: textView)

        #expect(!textView.hasMarkedText())
        #expect(textView.string == "牛乳を買う")
        #expect(recorder.finishedTexts.last == "牛乳を買う")
    }

    @Test("Finished text is left alone")
    func leavesFinishedText() {
        let textView = NSTextView()
        let recorder = ChangeRecorder()
        textView.string = "牛乳"
        textView.delegate = recorder

        UnfinishedTextInput.finish(in: textView)

        #expect(textView.string == "牛乳")
        #expect(recorder.finishedTexts.isEmpty)
    }
}
#endif
