#if os(iOS) || os(macOS)
import DeclaredAgeRange
import SwiftUI

extension View {
    /// Some US state laws require every app, even one with nothing age-dependent, to request
    /// an age range on launch. Nothing here depends on age, so the app asks only where that
    /// is required and discards the answer unread.
    func requestsAgeRangeWhereRequired() -> some View {
        modifier(AgeRangeRequest())
    }
}

private struct AgeRangeRequest: ViewModifier {
    @Environment(\.requestAgeRange) private var requestAgeRange

    func body(content: Content) -> some View {
        content.task {
            guard !isDisabledForTesting,
                  let features = try? await AgeRangeService.shared.requiredRegulatoryFeatures,
                  features.contains(.declaredAgeRangeRequired) else { return }
            _ = try? await requestAgeRange(ageGates: 18)
        }
    }

    /// A simulator with no Apple Account reports the request as required on every launch, and
    /// the failing system sheet swallows taps for about a second.
    private var isDisabledForTesting: Bool {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        return arguments.contains("-uitest-ephemeral-store") || arguments.contains("-reviewPromptDisabled")
        #else
        return false
        #endif
    }
}
#endif
