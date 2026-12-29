// Throwaway probe, never merged: which way of writing an UndoableIntent leaves undo groups open.
// Launch with `-undo-probe`.

#if DEBUG && os(iOS)
import AppIntents
import SwiftUI

@MainActor
@Observable
final class UndoProbeLog {
    static let shared = UndoProbeLog()
    nonisolated static var isRequested: Bool {
        ProcessInfo.processInfo.arguments.contains("-undo-probe")
    }

    private(set) var lines: [String] = []
    private(set) var undoneCount = 0
    private(set) var finishedCount = 0
    @ObservationIgnored weak var windowUndoManager: UndoManager?
    @ObservationIgnored private var isObserving = false

    func add(_ line: String) { lines.append(line) }
    func finished() { add("perform end"); finishedCount += 1 }
    func markUndone() { undoneCount += 1 }

    func register(on undoManager: UndoManager?, from caller: String) {
        guard let undoManager else { return add("\(caller): undoManager is nil") }
        add("\(caller): got \(Self.name(undoManager)) level=\(undoManager.groupingLevel)")
        undoManager.registerUndo(withTarget: self) { $0.markUndone() }
        undoManager.setActionName("Probe")
        add("\(caller): registered level=\(undoManager.groupingLevel)")
    }

    func observeGroups() {
        guard !isObserving else { return }
        isObserving = true
        for (event, name) in [
            ("OPEN", Notification.Name.NSUndoManagerDidOpenUndoGroup),
            ("CLOSE", Notification.Name.NSUndoManagerDidCloseUndoGroup)
        ] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                nonisolated(unsafe) let object = note.object
                let callers = Self.callers()
                guard Thread.isMainThread else { return }
                MainActor.assumeIsolated {
                    guard let undoManager = object as? UndoManager else { return }
                    UndoProbeLog.shared.add(
                        "\(event) \(Self.name(undoManager)) level=\(undoManager.groupingLevel) by \(callers)"
                    )
                }
            }
        }
    }

    static func name(_ undoManager: UndoManager) -> String {
        let isWindow = undoManager === shared.windowUndoManager
        return "\(isWindow ? "window" : "other")@\(UInt(bitPattern: ObjectIdentifier(undoManager).hashValue) % 100_000)"
            + " byEvent=\(undoManager.groupsByEvent)"
    }

    /// `image:symbol` for the frames outside Foundation's notification plumbing.
    nonisolated private static func callers() -> String {
        Thread.callStackSymbols
            .map { $0.split(separator: " ", omittingEmptySubsequences: true) }
            .filter { $0.count > 3 && !["CoreFoundation", "Foundation"].contains(String($0[1])) }
            .map { "\($0[1]):\($0[3].prefix(70))" }
            .filter { !$0.contains("UndoProbeLog") }
            .prefix(6)
            .joined(separator: " < ")
    }
}

// MARK: - Variants

/// Conforms, but never reads `undoManager`.
struct ProbeConformOnlyIntent: UndoableIntent {
    static let title: LocalizedStringResource = "Probe Conform Only"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult {
        UndoProbeLog.shared.finished()
        return .result()
    }
}

/// The form of WWDC25 session 275: a nonisolated `perform()` that registers and sets the name.
struct ProbeAppleFormIntent: UndoableIntent {
    static let title: LocalizedStringResource = "Probe Apple Form"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .background }

    func perform() async throws -> some IntentResult {
        await undoManager?.registerUndo(withTarget: UndoProbeLog.shared) { $0.markUndone() }
        await undoManager?.setActionName("Probe")
        await UndoProbeLog.shared.finished()
        return .result()
    }
}

/// This app's form: a main actor `perform()` that reads `undoManager` once.
struct ProbeMainActorIntent: UndoableIntent {
    static let title: LocalizedStringResource = "Probe Main Actor"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult {
        UndoProbeLog.shared.register(on: undoManager, from: "intent")
        UndoProbeLog.shared.finished()
        return .result()
    }
}

/// The form in Apple's iOS 27 sample article: an `undo()` method and no registration.
struct ProbeUndoMethodIntent: UndoableIntent {
    static let title: LocalizedStringResource = "Probe Undo Method"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult {
        UndoProbeLog.shared.finished()
        return .result()
    }

    @MainActor
    func undo() async throws {
        UndoProbeLog.shared.markUndone()
    }
}

/// `ProbeMainActorIntent` plus the candidate fix: close what is left in the next main actor job.
struct ProbeCloseAfterIntent: UndoableIntent {
    static let title: LocalizedStringResource = "Probe Close After"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult {
        let undoManager = undoManager
        UndoProbeLog.shared.register(on: undoManager, from: "intent")
        Task { @MainActor in
            guard let undoManager else { return }
            UndoProbeLog.shared.add("closing from level=\(undoManager.groupingLevel)")
            while undoManager.groupingLevel > 0 {
                undoManager.endUndoGrouping()
            }
        }
        UndoProbeLog.shared.finished()
        return .result()
    }
}

/// Not undoable to the system; registers on the window's own undo manager instead.
struct ProbeWindowManagerIntent: AppIntent {
    static let title: LocalizedStringResource = "Probe Window Manager"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .background }

    @MainActor
    func perform() async throws -> some IntentResult {
        UndoProbeLog.shared.register(on: UndoProbeLog.shared.windowUndoManager, from: "window")
        UndoProbeLog.shared.finished()
        return .result()
    }
}

// MARK: - View

struct UndoProbeView: View {
    @Environment(\.undoManager) private var undoManager
    private let log = UndoProbeLog.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("finished=\(log.finishedCount) undone=\(log.undoneCount)")
                .accessibilityIdentifier("probeStatus")
            Button("ConformOnly", intent: ProbeConformOnlyIntent())
            Button("AppleForm", intent: ProbeAppleFormIntent())
            Button("MainActor", intent: ProbeMainActorIntent())
            Button("UndoMethod", intent: ProbeUndoMethodIntent())
            Button("CloseAfter", intent: ProbeCloseAfterIntent())
            Button("WindowManager", intent: ProbeWindowManagerIntent())
            Button("PlainButton") {
                log.register(on: undoManager, from: "button")
                log.finished()
            }
            ScrollView {
                Text(log.lines.joined(separator: "\n"))
                    .font(.caption2)
                    .accessibilityIdentifier("probeTrace")
            }
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.background)
        .onChange(of: undoManager.map(ObjectIdentifier.init), initial: true) {
            log.windowUndoManager = undoManager
        }
        .onAppear { log.observeGroups() }
    }
}
#endif
