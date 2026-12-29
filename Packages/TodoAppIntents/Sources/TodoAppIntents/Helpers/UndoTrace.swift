// Throwaway probe, never merged: logs every undo group from launch, and picks which form of
// closing them runs. Launch with `-undo-form now`, `window`, `after` or `none`.

import Foundation
import os.log

public enum UndoTrace {
    private static let logger = Logger(subsystem: "dev.touyou.IntentTodo", category: "UndoTrace")

    /// `now` is the form of `fix/undo-crash`.
    static let form: String = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-undo-form"), index + 1 < arguments.count else {
            return "now"
        }
        return arguments[index + 1]
    }()

    static func log(_ line: String) {
        logger.notice("\(line, privacy: .public)")
    }

    @MainActor
    static func log(_ line: String, _ undoManager: UndoManager) {
        log("""
            \(line) manager=\(id(undoManager)) window=\(environmentUndoManager.map(id) ?? "nil") \
            class=\(type(of: undoManager)) byEvent=\(undoManager.groupsByEvent) level=\(undoManager.groupingLevel)
            """)
    }

    private static func id(_ undoManager: UndoManager) -> String {
        String(UInt(bitPattern: ObjectIdentifier(undoManager).hashValue) % 100_000)
    }

    /// `EnvironmentValues.undoManager` of the app's root view.
    @MainActor public static weak var environmentUndoManager: UndoManager? {
        didSet { log("WINDOW \(environmentUndoManager.map(id) ?? "nil")") }
    }

    /// The manager to register on. `window` never reads the one App Intents provides, so nothing
    /// is left open for it to close.
    @MainActor
    static func manager(_ given: @autoclosure () -> UndoManager?) -> UndoManager? {
        guard form != "window" else {
            if environmentUndoManager == nil { log("no window manager") }
            return environmentUndoManager
        }
        let undoManager = given()
        if let undoManager {
            log("GIVEN", undoManager)
        } else {
            log("GIVEN nil")
        }
        return undoManager
    }

    public static func start() {
        log("LAUNCH form=\(form)")
        for (event, name) in [
            ("OPEN", Notification.Name.NSUndoManagerDidOpenUndoGroup),
            ("CLOSE", Notification.Name.NSUndoManagerDidCloseUndoGroup),
            ("UNDO", Notification.Name.NSUndoManagerWillUndoChange),
            ("UNDONE", Notification.Name.NSUndoManagerDidUndoChange)
        ] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                nonisolated(unsafe) let object = note.object
                let callers = UndoTrace.callers()
                guard Thread.isMainThread else { return }
                MainActor.assumeIsolated {
                    guard let undoManager = object as? UndoManager else { return }
                    log("\(event) by \(callers)", undoManager)
                }
            }
        }
    }

    /// `image:symbol` for the frames outside Foundation's notification plumbing.
    private static func callers() -> String {
        Thread.callStackSymbols
            .map { $0.split(separator: " ", omittingEmptySubsequences: true) }
            .filter { $0.count > 3 && !["CoreFoundation", "Foundation"].contains(String($0[1])) }
            .map { "\($0[1]):\($0[3...].joined(separator: " ").prefix(70))" }
            .filter { !$0.contains("UndoTrace") }
            .prefix(5)
            .joined(separator: " < ")
    }
}
