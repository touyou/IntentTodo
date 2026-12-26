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
    @AppStorage("ageRangeRequested") private var isRequested = false

    func body(content: Content) -> some View {
        content.task { await requestIfRequired() }
    }

    private func requestIfRequired() async {
        guard !isRequested, await isRequestRequired() else { return }
        do {
            _ = try await requestAgeRange(ageGates: 13, 16, 18)
            isRequested = true
        } catch AgeRangeService.Error.declinedOnboarding {
            isRequested = true
        } catch {
            // Offline, for example: ask again on the next launch.
        }
    }

    /// `isEligibleForAgeFeatures` is always `false` on macOS, so the required features are
    /// checked as well.
    private func isRequestRequired() async -> Bool {
        if (try? await AgeRangeService.shared.isEligibleForAgeFeatures) == true { return true }
        let features = try? await AgeRangeService.shared.requiredRegulatoryFeatures
        return features?.contains(.declaredAgeRangeRequired) == true
    }
}
#endif
