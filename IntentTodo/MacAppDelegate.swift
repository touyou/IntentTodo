// The macOS `NSApplicationDelegate`. The delegate body lives in `NotificationHandler`, so
// this only installs what has to be there at launch. Native macOS has no `UIScene`, hence no
// SceneDelegate.

#if os(macOS)
import AppKit
import UI

final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NotificationHandler.shared.install()
        UnfinishedTextInput.finishOnClick()
    }
}
#endif
